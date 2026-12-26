// 全部使用本地构造数据，不发出网络请求。执行 node --test readers/test/reader.test.mjs
import test from 'node:test'
import assert from 'node:assert/strict'
import { readAcademic } from '../academic.mjs'
import { collectPortal, parsePortalResponse } from '../portal.mjs'

const origin = 'https://bkjw.cuc.edu.cn'
const ctx = { XH: 'mock-self', PYFADM: 'mock-plan', BYNJDM: '2099', SCLBDM: '04' }
const table = (name, rows, totalSize = rows.length) => Response.json({
  code: '0', datas: { [name]: { totalSize, rows } }
})
function setup(t, respond, site = origin) {
  const prior = { location: globalThis.location, fetch: globalThis.fetch }
  const calls = []
  globalThis.location = { origin: site }
  globalThis.fetch = async (target, options) => {
    const url = new URL(target)
    assert.equal(url.origin, origin)
    assert.equal(options.credentials, 'same-origin')
    assert.equal(options.redirect, 'manual')
    assert.equal(options.method, 'POST')
    assert.ok(url.pathname.startsWith('/dtjwapp/sys/'))
    const key = url.pathname.split('/').pop().replace(/\.do$/, '')
    const fields = Object.fromEntries(new URLSearchParams(options.body))
    calls.push({ key, fields })
    if ('XH' in fields) assert.equal(fields.XH, ctx.XH)
    return respond(key, fields, options)
  }
  t.after(() => {
    globalThis.fetch = prior.fetch
    if (prior.location == null) delete globalThis.location
    else globalThis.location = prior.location
  })
  return calls
}
const data = {
  grpyfacx: [{ ...ctx, YWCXF: 12, PYFAMC: '示例方案', XM: 'mock-name' }],
  cxxsscfa: [{ ...ctx, PYFAMC: '示例方案' }],
  cxscfa: [{ ...ctx, YQXF: '100.5', WCXF: '20.0', XKXF: 0 }],
  cxdqxnxq: [{ DM: '2097-2098-1' }], cxxkxnxq: [{ DM: '2096-2097-3' }],
  cxscfakz: [{ KZH: 'g1', KZLXDM: 'test', KZM: '示例组', XKXF: 0 }],
  cxfakzyxxfgj: [{ XKXF: '3.5' }]
}
const fixture = key => table(key, data[key] ?? assert.fail('Unexpected request ' + key))

test('跨站或未定义的操作在发请求前停止', async t => {
  const calls = setup(t, fixture, 'https://example.invalid')
  await assert.rejects(readAcademic(), /WRONG_ORIGIN/)
  globalThis.location = { origin }
  await assert.rejects(readAcademic({ part: 'unknown' }), /UNKNOWN_PART/)
  assert.equal(calls.length, 0)
})

test('完成学分、当前学期已选和剩余学分使用不同字段，忽略外部输入的学号', async t => {
  const calls = setup(t, fixture)
  const result = await readAcademic({ part: 'progress', XH: 'other' })
  assert.equal(result.earned, 20)
  assert.equal(result.needed, 100.5)
  assert.equal(result.remaining, 80.5)
  assert.equal(result.enrolled, 3.5)
  assert.equal(result.planValueDiffers, true)
  assert.equal(calls.at(-1).fields.XNXQDM, '2097-2098-1')
  assert.ok(!JSON.stringify(result).includes('mock-self'))
})

test('课程组选择范围、学期、排序、分页和状态', async t => {
  const calls = setup(t, (key, f, opts) => {
    if (key !== 'cxscfakzkchxkqkx') return fixture(key)
    assert.equal(f.KZH, 'g1')
    assert.equal(f.pageNumber, '2')
    assert.equal(f['*order'], '+SFTG')
    assert.match(opts.body, /%2BSFTG/i)
    return table(key, [{ KCM: '示例课', SFTG: '4', SFTG_DISPLAY: '4', CJ: 'mock-grade' }], 11)
  })
  const r = await readAcademic({ part: 'group', groupId: 'g1', pageNumber: 2 })
  assert.equal(r.total, 11)
  assert.equal(r.courses[0].status, '已选课')
  assert.equal(r.courses[0].CJ, undefined)
  assert.equal(calls.find(c => c.key === 'cxscfakz').fields.XNXQDM, '2096-2097-3')
  assert.equal(calls.at(-1).fields.KZLXDM, 'test')
  await assert.rejects(readAcademic({ part: 'group', groupId: 'not-mine' }), /groupId/)
  assert.equal(calls.filter(c => c.key === 'cxscfakzkchxkqkx').length, 1)
})

test('考试安排使用表单中的 JSON 参数，totalSize 为负时保留实际行', async t => {
  setup(t, (key, f) => {
    if (key === 'dqxnxq') return table(key, [{ DM: '2097-2098-1' }])
    assert.equal(key, 'cxxsksap')
    assert.deepEqual(JSON.parse(f.requestParamStr), { XNXQDM: '2097-2098-1' })
    return table(key, [{ KCM: '示例课', ZWH: '08', XM: 'mock-name' }], -1)
  })
  const { exams } = await readAcademic({ part: 'exams' })
  assert.equal(exams.length, 1)
  assert.equal(exams[0].ZWH, '08')
  assert.equal(exams[0].XM, undefined)
})

function setupExams(t, optional) {
  return setup(t, (key, fields) => {
    if (key === 'dqxnxq') return table(key, data.cxdqxnxq)
    if (key === 'cxxsksap') return table(key, [{ KCM: '已排课', ZWH: '08' }])
    assert.ok(['cxwapdksrw', 'cxwapdksrwtj'].includes(key))
    assert.equal(fields.XNXQDM, '2097-2098-1')
    return optional(key, fields)
  })
}
const withPending = { part: 'exams', includePending: true }

test('待排考试仅按需读取，正常空列表与多批次数字汇总分开返回', async t => {
  const calls = setupExams(t, key => table(key, key === 'cxwapdksrw' ? [] : [
    { KSMC: '期末', YAPKSKC: '1', WAPKSKC: '0', XH: ctx.XH },
    { KSMC: '补考', YAPKSKC: 0, WAPKSKC: 0 }
  ]))
  const basic = await readAcademic({ part: 'exams' })
  assert.deepEqual(Object.keys(basic).sort(), ['exams', 'term'])
  assert.equal(calls.length, 2)
  const r = await readAcademic(withPending)
  assert.deepEqual(r.pendingExams, [])
  assert.deepEqual(r.examSummary, [
    { KSMC: '期末', YAPKSKC: 1, WAPKSKC: 0 },
    { KSMC: '补考', YAPKSKC: 0, WAPKSKC: 0 }
  ])
  assert.deepEqual(r.warnings, [])
})

test('待排考试总数未知时读到短页，保留课程号前导零并过滤个人字段', async t => {
  const calls = setupExams(t, (key, f) => {
    if (key === 'cxwapdksrwtj') return table(key, [{ KSMC: '期末', YAPKSKC: 1, WAPKSKC: 101 }])
    assert.equal(f.pageSize, '100')
    const start = (Number(f.pageNumber) - 1) * 100
    return table(key, Array.from({ length: start === 0 ? 100 : 1 }, (_, i) => ({
      KCH: String(start + i).padStart(4, '0'), KCM: '待排课', KSMC: '期末', XF: 2, XH: ctx.XH, XM: 'mock-name'
    })), -1)
  })
  const r = await readAcademic(withPending)
  assert.deepEqual(calls.filter(c => c.key === 'cxwapdksrw').map(c => c.fields.pageNumber), ['1', '2'])
  assert.equal(r.pendingExams.length, 101)
  assert.equal(r.pendingExams[0].KCH, '0000')
  assert.equal(r.pendingExams[100].KCH, '0100')
  assert.equal(r.pendingExams[100].KCM, '待排课')
  assert.doesNotMatch(JSON.stringify(r), /mock-self|mock-name/)
  assert.deepEqual(r.warnings, [])
})

test('待排分页不完整或汇总失败时保留已排考试，缺项返回 null 并提示', async t => {
  let partial = true
  setupExams(t, (key, f) => {
    if (key === 'cxwapdksrwtj') return partial ? table(key, []) : Response.json({ code: '1' })
    return partial ? table(key, f.pageNumber === '1' ? [{ KCM: '待排课' }] : [], 2) : table(key, [])
  })
  for (partial of [true, false]) {
    const r = await readAcademic(withPending)
    assert.equal(r.exams[0].ZWH, '08')
    assert.deepEqual(r.pendingExams, partial ? null : [])
    assert.deepEqual(r.examSummary, partial ? [] : null)
    assert.ok(r.warnings.length > 0)
  }
})

test('待排或汇总查询遇到 401、403 时停止并提示检查登录', async t => {
  let blocked
  setupExams(t, key => key === blocked ? new Response(null, { status: key === 'cxwapdksrw' ? 401 : 403 }) : table(key, []))
  for (blocked of ['cxwapdksrw', 'cxwapdksrwtj']) await assert.rejects(readAcademic(withPending), /CHECK_LOGIN/)
})

test('按本次统计的考试批次查询，忽略外部批次，数量不一致不报零', async t => {
  const calls = setupExams(t, key => table(key, key === 'cxwapdksrwtj' ? [
    { KSDM: 'A', KSMC: '期末', YAPKSKC: 1, WAPKSKC: '1' },
    { KSDM: 'B', KSMC: '补考', YAPKSKC: 0, WAPKSKC: '0' }
  ] : []))
  const r = await readAcademic({ ...withPending, KSDM: 'external' })
  assert.deepEqual(calls.filter(c => c.key === 'cxwapdksrw').map(c => c.fields.KSDM), ['A', 'B'])
  assert.equal(r.pendingExams, null)
  assert.equal(r.examSummary[0].WAPKSKC, 1)
  assert.deepEqual(r.warnings, ['pendingExams COUNT_MISMATCH'])
})

test('汇总缺少计数时不补零，待排无限重复满页时有停止条件', async t => {
  const calls = setupExams(t, key => table(key, key === 'cxwapdksrwtj'
    ? [{ YAPKSKC: 1, WAPKSKC: null }]
    : Array(100).fill({ KCH: '0001' }), -1))
  const r = await readAcademic(withPending)
  assert.equal(calls.filter(c => c.key === 'cxwapdksrw').length, 10)
  assert.equal(r.examSummary, null)
  assert.equal(r.pendingExams, null)
  assert.deepEqual(r.warnings, ['examSummary INVALID_COUNT', 'pendingExams PARTIAL_RESULT'])
})

test('区分周课表、整学期课表与调课', async t => {
  const calls = setup(t, key => {
    const fixtures = {
      dqxnxq: [{ DM: '2097-2098-1', XNDM: '2097-2098', XQDM: '1' }],
      cxxljc: [{ XQKSRQ: '2097-09-01' }], dqzc: [{ ZC: 4 }],
      cxxszhxqkb: [{ KCM: '示例课', SKZC: '0001', KSJC: 1 }],
      xsdkkc: [{ XKSJC: 2 }], xswpkc: [], cxjcdysj: [{ DM: '1' }]
    }
    return table(key, fixtures[key])
  })
  const all = await readAcademic({ part: 'timetable' })
  const current = await readAcademic({ part: 'timetable', week: 'current' })
  assert.equal(all.changes.length, 1)
  assert.equal(all.week, null)
  assert.equal(current.week, 4)
  assert.deepEqual(calls.filter(x => x.key === 'cxxszhxqkb').map(x => x.fields.SKZC), [undefined, '4'])
  const expanded = await readAcademic({ part: 'timetable', week: 'current', includeTerm: true })
  assert.equal(expanded.week, 4)
  assert.deepEqual(expanded.classes, current.classes)
  assert.deepEqual(expanded.termClasses, all.classes)
  assert.deepEqual(expanded.termChanges, all.changes)
  assert.deepEqual(calls.filter(x => x.key === 'cxxszhxqkb').slice(-2).map(x => x.fields.SKZC), ['4', undefined])
})

test('整学期查询失败时保留教务解析过的本周，不伪造其余教学周', async t => {
  setup(t, (key, f) => {
    if (key === 'cxxszhxqkb' && !f.SKZC) return Response.json({ code: '1' })
    return table(key, {
      dqxnxq: [{ DM: '2097-2098-1', XNDM: '2097-2098', XQDM: '1' }],
      cxxljc: [{ XQKSRQ: '2097-09-01' }], dqzc: [{ ZC: 4 }],
      cxxszhxqkb: [{ KCM: '本周课程' }], xsdkkc: [], xswpkc: [], cxjcdysj: [{ DM: '1' }]
    }[key])
  })
  const data = await readAcademic({ part: 'timetable', week: 'current', includeTerm: true })
  assert.equal(data.classes[0].KCM, '本周课程')
  assert.equal(data.termClasses, undefined)
  assert.deepEqual(data.warnings, ['TERM_PARTIAL'])
})

test('培养方案只用账号返回的方案编号，保留课程组关联', async t => {
  setup(t, (key, f) => {
    if (key === 'grpyfacx') return fixture(key)
    assert.equal(f.PYFADM, ctx.PYFADM)
    return table(key, [{ KZH: 'g1', KCM: '示例课', KZM: '示例组', XH: 'mock-self' }])
  })
  const result = await readAcademic({ part: 'curriculum' })
  assert.equal(result.groups[0].KZH, result.courses[0].KZH)
  assert.ok(!JSON.stringify(result).includes('mock-self'))
})

test('过期会话、业务拒绝、缺行、部分结果与多方案不伪装成空数组', async t => {
  const fixtures = [
    [new Response('<html>login</html>'), /EXPECTED_JSON/],
    [new Response('', { status: 403 }), /CHECK_LOGIN/],
    [Response.json({ code: '1' }), /BUSINESS_ERROR/],
    [Response.json({ code: '0', datas: {} }), /NO_ROWS_FIELD/],
    [table('grpyfacx', [{}], 2), /PARTIAL_RESULT/],
    [table('grpyfacx', [{}, {}]), /MULTIPLE_PLANS/]
  ]
  let reply
  setup(t, () => reply)
  for (const [response, error] of fixtures) {
    reply = response
    await assert.rejects(readAcademic({ part: 'curriculum' }), error)
  }
})

test('门户任务兼容嵌套 JSON，零待办与缺失任务列表分开处理', () => {
  const todo = { id: 1, title: '示例任务', url: 'https://example.invalid/', end_time: '2099-01-01T10:00:00Z' }
  for (const data of [{ todos: [todo] }, JSON.stringify({ todos: [todo] })]) {
    const r = parsePortalResponse('CUS_CARD_COURSES', 'renderData', { errcode: '0', data })
    assert.equal(r.courseTasks[0].title, todo.title)
    assert.equal(r.courseTasks[0].url, undefined)
  }
  assert.equal(parsePortalResponse('CUS_CARD_CUC_TODOTASK', 'getMarkNumber', { errcode: 0, data: 0 }).taskBadge, 0)
  assert.throws(() => parsePortalResponse('CUS_CARD_COURSES', 'renderData', { errcode: 0, data: {} }), /EXPECTED_ARRAY/)
})

test('日程两个视图分别返回，服务目录不保留联系人', () => {
  const data = { lessonConfig: [], datas: { '2097-01-01': [{ eventId: 'demo', userAccount: 'mock-self' }] } }
  const parse = method => parsePortalResponse('CUS_CARD_CUC_TODAYCOURSE', method, { errcode: 0, data })
  assert.equal(parse('renderData').calendarEvents[0].userAccount, undefined)
  assert.equal(parse('getLessonCal').lessonEvents[0].date, '2097-01-01')
  const serviceList = [{ navName: '示例', datas: [{ serviceName: '业务', contactsName: 'mock-name' }] }]
  const apps = parsePortalResponse('CUS_CARD_CUC_ALLSERVICE', 'renderData', { errcode: 0, data: { serviceList } })
  assert.equal(apps.serviceSections[0].services[0].contactsName, undefined)
})

test('采集仅限指定门户页面，未登录时仍关闭本轮监听', async () => {
  await assert.rejects(collectPortal({ url: () => 'https://example.invalid/' }), /WRONG_PORTAL_PAGE/)
  const commands = []
  const page = {
    url: () => 'https://i.cuc.edu.cn/Newstudent-portal/index.html#/',
    events: async () => [], waitForFunction: async () => {}, reload: async () => {},
    evaluate: async () => false, cdp: async cmd => { commands.push(cmd) }
  }
  await assert.rejects(collectPortal(page), /CHECK_LOGIN/)
  assert.equal(commands.at(-1), 'Network.disable')
})
