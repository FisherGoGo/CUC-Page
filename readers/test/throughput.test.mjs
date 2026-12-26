// Compare the real readers against a synthetic transport. Every request in a
// round is released together, in reverse order. No timing thresholds or network.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readLms } from '../lms.mjs'
import { readAcademic } from '../academic.mjs'

const lms = 'https://courses.cuc.edu.cn'
const academic = 'https://bkjw.cuc.edu.cn'
const ids = [31, 11, 42, 17, 15, 25]
const catalog = { courses: ids.map(id => ({ id, name: '课' + id, semester: { id: 8 } })) }
const book = { part: 'book', courseIds: ids, includeResources: false }
const term = { part: 'timetable', week: 'current', includeTerm: true }

function transport(t, origin, reply) {
  const prior = new Map(['location', 'globalData', 'fetch'].map(k => [k, Object.getOwnPropertyDescriptor(globalThis, k)]))
  globalThis.location = { origin }
  globalThis.globalData = { user: { id: 77 } }
  const rounds = [], pending = [], requests = []
  globalThis.fetch = async (target, options) => {
    const url = new URL(target)
    const field = new URLSearchParams(options.body)
    const path = url.pathname + url.search
    requests.push({ url, options })
    await new Promise(resolve => {
      if (!pending.length) setImmediate(() => {
        const batch = pending.splice(0)
        rounds.push(batch.map(r => r.path))
        for (const r of batch.reverse()) r.resolve()
      })
      pending.push({ resolve, path })
    })
    return reply(path, field)
  }
  t.after(() => {
    for (const [k,v] of prior) {
      if (v) Object.defineProperty(globalThis, k, v)
      else delete globalThis[k]
    }
    assert.equal(pending.length, 0)
    for (const { url, options } of requests) {
      assert.equal(url.origin, origin)
      assert.equal(options.credentials, 'same-origin')
      assert.equal(options.redirect, 'manual')
      assert.equal(options.method, origin === lms ? 'GET' : 'POST')
    }
  })
  return rounds
}

function courseReply(path) {
  if (path === '/api/my-courses') return Response.json(catalog)
  if (path.endsWith('/modules')) return Response.json({ modules: [] })
  if (path.endsWith('/activities')) return Response.json({ activities: [] })
  if (path.includes('/rollcalls?')) return Response.json({ rollcalls: [] })
  if (path.endsWith('/score-item-groups')) return Response.json({ items: [] })
  throw new Error('UNEXPECTED_ENDPOINT')
}

function timetableReply(path) {
  const key = path.split('/').pop().split('.')[0]
  const rows = {
    dqxnxq: [{ DM: '2097-2098-1', XNDM: '2097-2098', XQDM: '1' }],
    cxxljc: [{ XQKSRQ: '2097-09-01' }], dqzc: [{ ZC: 4 }],
    cxxszhxqkb: [{ KCM: '示例', SKZC: '0001', KSJC: 1 }],
    xsdkkc: [], xswpkc: [], cxjcdysj: [{ DM: '1' }]
  }[key]
  return Response.json({ code: '0', datas: { [key]: { rows } } })
}

for (const [name, origin, reply, reader, options, count, waves] of [
  ['6 门课程', lms, courseReply, readLms, book, 25, 13],
  ['包含周次与调课的学期课表', academic, timetableReply, readAcademic, term, 9, 6]
]) {
  test(name + '保持请求范围、输出内容和顺序，同时最多两项在途', async t => {
    const rounds = transport(t, origin, reply)
    const serial = await reader(options)
    const before = rounds.splice(0)
    const client = await reader({ ...options, client: true })
    assert.deepEqual(client, serial)
    assert.equal(before.length, count)
    assert.equal(rounds.length, waves)
    assert.equal(Math.max(...rounds.map(r => r.length)), 2)
    assert.deepEqual(rounds.flat().sort(), before.flat().sort())
    if (origin === lms) {
      assert.deepEqual(client.courses.map(c => c.id), ids)
      assert.ok(client.courses.every(c => c.warnings.length === 0))
    }
  })
}

for (const status of [429, 401]) {
  test('畅课收到 ' + status + ' 时停止后续课程和同批的下一步', async t => {
    const rounds = transport(t, lms, path => path === '/api/courses/11/modules'
      ? new Response(null, { status }) : courseReply(path))
    await assert.rejects(readLms({ ...book, client: true }), status === 429 ? /HTTP_429/ : /CHECK_LOGIN/)
    assert.equal(rounds.flat().length, 3)
    assert.equal(rounds.length, 2)
  })
}

test('教务的 429 不会被可选的学期课表覆盖', async t => {
  const rounds = transport(t, academic, (path, form) =>
    path.endsWith('xsdkkc.do') && !form.has('SKZC')
      ? new Response(null, { status: 429 }) : timetableReply(path))
  await assert.rejects(readAcademic({ ...term, client: true }), /HTTP_429/)
  assert.equal(rounds.flat().length, 9)
})

test('单独的调课查询失败仍保留已读的学期和本周课程', async t => {
  transport(t, academic, (path, form) =>
    path.endsWith('xsdkkc.do') && !form.has('SKZC')
      ? new Response(null, { status: 503 }) : timetableReply(path))
  const result = await readAcademic({ ...term, client: true })
  assert.equal(result.termClasses[0].KCM, '示例')
  assert.equal(result.classes[0].KCM, '示例')
  assert.equal(result.termChanges, undefined)
  assert.deepEqual(result.warnings, ['TERM_PARTIAL'])
})
