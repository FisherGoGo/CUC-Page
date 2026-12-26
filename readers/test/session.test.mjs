import test from 'node:test'
import assert from 'node:assert/strict'
import { checkCampusAccess } from '../session.mjs'

const page = { evaluate: (fn, input) => fn(input) }

function serve(t, origin, reply) {
  const { location, fetch } = globalThis
  const calls = []
  globalThis.location = { origin }
  globalThis.fetch = async (target, options) => {
    const url = new URL(target)
    calls.push([options.method, url.pathname + url.search])
    assert.equal(url.origin, origin)
    assert.equal(options.credentials, 'same-origin')
    assert.equal(options.redirect, 'manual')
    return reply()
  }
  t.after(() => {
    globalThis.fetch = fetch
    if (location === undefined) delete globalThis.location
    else globalThis.location = location
  })
  return calls
}

test('教务只核验本学期，不返回学期信息或触发个人课表查询', async t => {
  const queue = [{ DM: 'demo-term', XM: 'private' }, { DM: '' }]
  const calls = serve(t, 'https://bkjw.cuc.edu.cn', () =>
    Response.json({ code: '0', datas: { dqxnxq: { rows: [queue.shift()] } } }))
  assert.deepEqual(await checkCampusAccess({ jwPage: page }), { academic: 'ready', lms: 'not_checked' })
  assert.deepEqual(calls, [['POST', '/dtjwapp/sys/wdkb/modules/jshkcb/dqxnxq.do']])
  assert.equal((await checkCampusAccess({ jwPage: page })).academic, 'invalid_response')
})

test('畅课需验证课程数组，不能将缺字段和正常空列表等同', async t => {
  const queue = [{ courses: [] }, {}, { courses: [{ id: 'invalid' }] }, { courses: [{ id: 8, name: 'private' }] }]
  const calls = serve(t, 'https://courses.cuc.edu.cn', () => Response.json(queue.shift()))
  for (const lms of ['ready', 'invalid_response', 'invalid_response', 'ready']) {
    assert.deepEqual(await checkCampusAccess({ lmsPage: page }), { academic: 'not_checked', lms })
  }
  assert.deepEqual(calls, Array(4).fill(['GET', '/api/my-courses?page=1&page_size=1']))
})

test('一方异常不影响另一方，401、403、断网分开报告且不外泄错误信息', async t => {
  const queue = [401, 403, 503]
  serve(t, 'https://courses.cuc.edu.cn', () => new Response(null, { status: queue.shift() }))
  const healthy = { evaluate: async () => ({ status: 'ready', name: 'private' }) }
  for (const lms of ['check_login', 'forbidden', 'unverified']) {
    assert.deepEqual(await checkCampusAccess({ jwPage: healthy, lmsPage: page }), { academic: 'ready', lms })
  }
  const offline = { evaluate: async () => { throw new Error('offline private') } }
  assert.deepEqual(await checkCampusAccess({ jwPage: offline, lmsPage: healthy }), { academic: 'unverified', lms: 'ready' })
})

test('不在对应功能域名时不发请求', async t => {
  const calls = serve(t, 'https://example.invalid', () => assert.fail())
  assert.deepEqual(await checkCampusAccess({ jwPage: page, lmsPage: page }), { academic: 'wrong_page', lms: 'wrong_page' })
  assert.equal(calls.length, 0)
})
