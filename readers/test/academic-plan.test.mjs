// 全部在内存中构造，替换 fetch，不访问学校系统。node --test readers/test/academic-plan.test.mjs
import test from 'node:test'
import assert from 'node:assert/strict'
import { readAcademic } from '../academic.mjs'

const self = { XH: 'mock-self', BYNJDM: '2099', SCLBDM: '04', PYFADM: 'mock-A' }
const prefix = 'https://bkjw.cuc.edu.cn/dtjwapp/sys/xywccx/modules/xywccx/'
const definitions = 'https://bkjw.cuc.edu.cn/dtjwapp/sys/jwpubapp/modules/pyfa/'

function fixture(t, changes = {}, curriculum = false) {
  const data = {
    cxxsscfa: [{ ...self, PYFAMC: '构造主修方案' }],
    grpyfacx: [{ ...self, PYFAMC: '构造主修方案', YWCXF: 1, XM: 'mock-private' }],
    cxdqxnxq: [{ DM: 'term-current' }],
    cxxkxnxq: [{ DM: 'term-selection' }],
    cxscfa: [{ YQXF: '126.5', WCXF: '112', XKXF: 0 }],
    cxfakzyxxfgj: [{ XKXF: '8.5' }],
    cxscfakz: [],
    ...changes
  }
  const original = globalThis.location
  globalThis.location = { origin: new URL(prefix).origin }
  t.after(() => {
    if (original === undefined) delete globalThis.location
    else globalThis.location = original
  })
  const calls = []
  t.mock.method(globalThis, 'fetch', async (url, opts) => {
    const key = new URL(url).pathname.split('/').at(-1).replace(/\.do$/, '')
    if (curriculum && key === 'grpyfacx') {
      assert.equal(url, 'https://bkjw.cuc.edu.cn/dtjwapp/sys/xsfacx/modules/pyfacxepg/grpyfacx.do')
    } else {
      const base = key === 'kzcx' || curriculum ? definitions : prefix
      assert.equal(url, base + key + '.do')
    }
    assert.equal(opts.method, 'POST')
    assert.equal(opts.credentials, 'same-origin')
    assert.equal(opts.redirect, 'manual')
    const fields = Object.fromEntries(new URLSearchParams(opts.body))
    calls.push({ key, fields })
    assert.ok(Object.hasOwn(data, key), '未预期的请求 ' + key)
    const rows = typeof data[key] === 'function' ? data[key](fields) : data[key]
    if (rows instanceof Response) return rows
    return Response.json({ code: 0, datas: { [key]: { rows, totalSize: rows.length } } })
  })
  return { calls, data }
}

const audit = options => readAcademic({ part: 'audit', ...options })

test('按本模块选择本人方案，审核记录顺序不同，方案和课程组均不串线', async t => {
  const second = { ...self, PYFADM: 'mock-B', BYNJDM: '2100' }
  const { calls } = fixture(t, {
    grpyfacx: [
      { ...self, PYFAMC: '甲方案', XZNJ: 2095, ZYDM: '005', XDLXDM_DISPLAY: '主修' },
      { ...second, PYFAMC: '乙方案', XZNJ: '2096', ZYDM: '007', XDLXDM_DISPLAY: '辅修' }
    ],
    cxxsscfa: [{ ...second }, { ...self }, { ...second, XH: 'mock-other' }],
    cxscfakz: fields => fields.PYFADM === self.PYFADM
      ? [{ ...self, KZH: '0001', KZM: '甲组', FKZH: '-1' }]
      : [{ ...second, KZH: '0001', KZM: '乙组', FKZH: '-1', XM: 'mock-private', CJ: 'mock-grade' }]
  })
  const plans = await readAcademic({ part: 'auditPlans' })
  assert.deepEqual(plans, [
    { planIndex: 0, plan: '甲方案', year: 2095, majorCode: '005', planType: '主修', available: true },
    { planIndex: 1, plan: '乙方案', year: '2096', majorCode: '007', planType: '辅修', available: true }
  ])
  assert.equal(calls.length, 2)
  await assert.rejects(audit(), /MULTIPLE_PLANS.*auditPlans/)
  await assert.rejects(audit({ planIndex: 2 }), /INVALID_PLAN_INDEX/)
  await assert.rejects(audit({ planIndex: 1, expectedPlan: '甲方案' }), /PLAN_CHANGED/)
  const start = calls.length
  const result = await audit({ planIndex: 1, expectedPlan: plans[1].plan, XH: 'mock-other', PYFADM: 'mock-A' })
  assert.equal(result.schema, 'cuc-audit/1')
  assert.equal(result.planIndex, 1)
  assert.equal(result.plan, '乙方案')
  assert.deepEqual([result.year, result.majorCode, result.planType], ['2096', '007', '辅修'])
  assert.equal(result.groups[0].KZH, '0001')
  assert.equal(result.groups[0].KZM, '乙组')
  assert.equal(result.term, 'term-current')
  assert.equal(result.selectionTerm, 'term-selection')
  assert.doesNotMatch(JSON.stringify([plans, result]), /mock-|XH|PYFADM|BYNJDM|SCLBDM/)
  assert.deepEqual(calls.slice(start), [
    { key: 'cxxsscfa', fields: { SCLBDM: '04' } },
    { key: 'grpyfacx', fields: {} },
    { key: 'cxdqxnxq', fields: {} },
    { key: 'cxscfa', fields: second },
    { key: 'cxfakzyxxfgj', fields: { ...second, XNXQDM: 'term-current' } },
    { key: 'cxxkxnxq', fields: {} },
    { key: 'cxscfakz', fields: { ...second, XNXQDM: 'term-selection' } }
  ])
  const first = await audit({ planIndex: 0, expectedPlan: plans[0].plan })
  assert.deepEqual([first.year, first.majorCode, first.planType], [2095, '005', '主修'])
  assert.equal(first.groups[0].KZM, '甲组')
  assert.deepEqual(calls.at(-1).fields, { ...self, XNXQDM: 'term-selection' })
})

test('负一为顶层标记，保留原始编号和 0/1 达标代码，缺少专业字段不推断', async t => {
  const { data } = fixture(t, { cxscfakz: [
    { KZH: 'c', FKZH: 'b', SFTG: '0', YQWCKZS: null, WCKZS: 0 },
    { KZH: 'b', FKZH: '-1', SFTG: '1', YQWCKZS: 1, WCKZS: 1, SFTG_DISPLAY: 'mock-private' },
    { KZH: 'a', FKZH: -1, KZLXDM_DISPLAY: 'mock-private' }
  ] })
  Object.assign(data.grpyfacx[0], { XZNJ_DISPLAY: 'mock-year', ZYDM_DISPLAY: 'mock-major' })
  const r = await audit()
  assert.deepEqual([r.year, r.majorCode, r.planType], [null, null, null])
  assert.deepEqual(r.roots, [1, 2])
  assert.deepEqual(r.groups.map(g => g.FKZH), ['b', '-1', -1])
  assert.deepEqual(r.groups.map(g => g.parentIndex), [1, null, null])
  assert.deepEqual(r.groups.map(g => g.SFTG), ['0', '1', null])
  assert.deepEqual(r.warnings, [])
  assert.doesNotMatch(JSON.stringify(r), /mock-|SFTG_DISPLAY|KZLXDM_DISPLAY/)
})

test('无法唯一匹配本人审核记录时，只能看见不可选状态，不继续查学分', async t => {
  const { data, calls } = fixture(t)
  for (const checks of [[], [{ ...self, XH: 'other' }], [{ ...self, PYFADM: 'other' }], [self, self]]) {
    data.cxxsscfa = checks
    const [option] = await readAcademic({ part: 'auditPlans' })
    assert.equal(option.available, false)
    await assert.rejects(audit(), /EXPECTED_SINGLE_ROW cxxsscfa/)
  }
  data.grpyfacx.push({ ...self, XH: 'mock-other' })
  await assert.rejects(audit({ planIndex: 0 }), /ACCOUNT_MISMATCH/)
  assert.ok(calls.every(({ key }) => ['cxxsscfa', 'grpyfacx'].includes(key)))
})

test('拒绝响应中出现不属于当前账号或所选方案的记录', async t => {
  const { data } = fixture(t)
  for (const key of ['cxscfa', 'cxfakzyxxfgj', 'cxscfakz']) {
    const saved = data[key]
    data[key] = [{ PYFADM: 'foreign' }]
    await assert.rejects(audit(), /PLAN_MISMATCH/)
    data[key] = [{ XH: 'foreign' }]
    await assert.rejects(audit(), /PLAN_MISMATCH/)
    data[key] = saved
  }
})

test('从无序父子关系建立索引，保留前导零、子组门槛和独立的达标原值', async t => {
  const { calls } = fixture(t, { cxscfakz: [
    { KZH: '01', FKZH: 'p', KZM: '同名', YQXF: '0.0', WCXF: '8.5', SFTG: '0', WCKZS: '0' },
    { KZH: 'p', FKZH: '0', KZM: '方向', YQXF: 4, WCXF: 6, SFTG: 0, YQWCKZS: '2', WCKZS: '1' },
    { KZH: 0, FKZH: null, KZM: '核心', YQXF: 40, WCXF: 32, SFTG: null },
    { KZH: 1, FKZH: 'p', KZM: '同名', SFTG: '1', YQWCKZS: 0, WCKZS: null },
    { KZH: 'other', FKZH: '', YQXF: 0, WCXF: 0, SFTG: '待核定' },
    { KZH: '__proto__', FKZH: '01', YQXF: '0.5', WCXF: null }
  ] })
  const r = await audit()
  assert.deepEqual(r.roots, [2, 4])
  assert.deepEqual(r.groups.map(g => g.parentIndex), [1, 2, null, 1, null, 0])
  assert.deepEqual(r.groups.map(g => g.depth), [2, 1, 0, 2, 0, 3])
  assert.deepEqual(r.groups.map(g => g.childIndexes), [[5], [0, 3], [1], [], [], []])
  assert.deepEqual(r.groups.map(g => g.SFTG), ['0', 0, null, '1', '待核定', null])
  assert.deepEqual(r.groups.map(g => g.YQWCKZS), [null, 2, null, 0, null, null])
  assert.deepEqual(r.groups.map(g => g.WCKZS), [0, 1, null, null, null, null])
  assert.deepEqual(r.groups.map(g => g.YQXF), [0, 4, 40, null, 0, 0.5])
  assert.deepEqual(r.groups.map(g => g.WCXF), [8.5, 6, 32, null, 0, null])
  assert.deepEqual([r.needed, r.earned, r.enrolled, r.remaining], [126.5, 112, 8.5, 14.5])
  assert.equal(r.planValueDiffers, true)
  assert.deepEqual(r.warnings, [])
  assert.equal(calls.length, 7)
})

test('空值和非法值不填零，未修学分只按总表计算，普通 progress 仍严格校验', async t => {
  const { data } = fixture(t, {
    cxscfa: [{ YQXF: ' ', WCXF: 0 }],
    cxfakzyxxfgj: [{ XKXF: null }],
    cxscfakz: [{ KZH: 'x', YQXF: ' ', WCXF: false, YQWCKZS: '1.5', WCKZS: -1 }]
  })
  const r = await audit()
  assert.deepEqual([r.needed, r.earned, r.enrolled, r.remaining], [null, 0, null, null])
  for (const k of ['YQXF', 'WCXF', 'YQWCKZS', 'WCKZS']) assert.equal(r.groups[0][k], null)
  assert.ok(r.warnings.includes('INCOMPLETE_TOTALS'))
  assert.deepEqual(r.groups[0].issues, ['INVALID_WCXF', 'INVALID_YQWCKZS', 'INVALID_WCKZS'])
  await assert.rejects(readAcademic(), /MISSING_FIELD YQXF/)
  data.cxscfa = [{ YQXF: '0', WCXF: 1 }]
  data.cxfakzyxxfgj = [{ XKXF: '0' }]
  data.grpyfacx[0].YWCXF = ''
  const next = await audit()
  assert.deepEqual([next.needed, next.earned, next.enrolled, next.remaining], [0, 1, 0, 0])
  assert.equal(next.planValueDiffers, null)
})

test('孤儿、编号冲突、父链环和自指都保留可遍历的原行及诊断', async t => {
  const { data } = fixture(t, { cxscfakz: [
    { KZH: 'tail', FKZH: 'A' }, { KZH: 'A', FKZH: 'B' }, { KZH: 'B', FKZH: 'A' },
    { KZH: 'C', FKZH: 'C' }, { KZH: 'D', FKZH: 'missing' }, { KZH: '5' }, { KZH: 5 },
    { KZH: 'E', FKZH: 5 }, { KZH: null, FKZH: 'tail' }
  ] })
  const r = await audit()
  assert.deepEqual(r.roots, [1, 2, 3, 4, 5, 6, 7])
  assert.deepEqual(r.groups.map(g => g.issues[0]), [
    undefined, 'PARENT_CYCLE', 'PARENT_CYCLE', 'PARENT_CYCLE', 'MISSING_PARENT',
    'DUPLICATE_ID', 'DUPLICATE_ID', 'AMBIGUOUS_PARENT', 'MISSING_ID'
  ])
  assert.deepEqual(r.groups.map(g => [g.KZH, g.FKZH]), data.cxscfakz.map(g => [g.KZH, g.FKZH ?? null]))
  const queue = [...r.roots]
  for (const index of queue) {
    assert.ok(queue.length <= r.groups.length)
    queue.push(...r.groups[index].childIndexes)
  }
  assert.equal(new Set(queue).size, r.groups.length)
  assert.equal(r.groups.at(-1).depth, 2)
})

test('非固定层数，深链也保持七次读取，不查询任何课程明细', async t => {
  const depth = 12000
  const { calls } = fixture(t, {
    cxscfakz: Array.from({ length: depth }, (_, i) => ({ KZH: i, FKZH: i === depth - 1 ? null : i + 1 }))
  })
  const r = await audit()
  assert.equal(calls.length, 7)
  assert.equal(r.groups[0].depth, depth - 1)
  assert.deepEqual(r.roots, [depth - 1])
})

test('已有 group 可按审核返回的数字零组号单独展开，查询仍限本人方案', async t => {
  const { calls } = fixture(t, {
    cxscfakz: [{ KZH: 0, KZM: '零号组', KZLXDM: '01', YQXF: 0 }],
    cxscfakzkchxkqkx: [{ ...self, KCM: '示例课程', SFTG: '2', CJ: 'mock-private' }]
  })
  const r = await audit()
  const detail = await readAcademic({
    part: 'group', groupId: r.groups[0].KZH, planIndex: r.planIndex, expectedPlan: r.plan
  })
  assert.equal(detail.group, '零号组')
  assert.equal(detail.courses[0].status, '未修读')
  assert.equal(detail.courses[0].CJ, undefined)
  assert.doesNotMatch(JSON.stringify(detail), /mock-|XH|PYFADM/)
  assert.equal(calls.at(-2).fields.KZH, '0')
  assert.equal(calls.at(-1).fields.KZLXDM, '01')
  assert.equal(calls.at(-1).fields.PYFADM, self.PYFADM)
})

test('组内详情若回传别人的学号或其他方案，停止读取并拒绝整个分页', async t => {
  const { calls, data } = fixture(t, { cxscfakz: [{ ...self, KZH: 'a', KZLXDM: '01' }] })
  for (const mismatch of [{ XH: 'mock-other' }, { PYFADM: 'mock-other-plan' }]) {
    data.cxscfakzkchxkqkx = [{ ...self }, { ...self, ...mismatch }]
    await assert.rejects(readAcademic({ part: 'group', groupId: 'a' }), /PLAN_MISMATCH cxscfakzkchxkqkx/)
    assert.equal(calls.at(-1).key, 'cxscfakzkchxkqkx')
  }
})

test('空课程组保留总表并告警，没有个人方案时停止', async t => {
  const { data } = fixture(t)
  const r = await audit()
  assert.equal(r.remaining, 14.5)
  assert.deepEqual(r.groups, [])
  assert.deepEqual(r.roots, [])
  assert.deepEqual(r.warnings, ['NO_GROUPS'])
  data.grpyfacx = []
  assert.deepEqual(await readAcademic({ part: 'auditPlans' }), [])
  await assert.rejects(audit(), /NO_PLAN/)
})

test('按本轮审核的方案编号补一次组规则，保留跨模块原文，不合并多余组或请求课程目录', async t => {
  const second = { ...self, PYFADM: 'mock-B' }
  const text = '任一模块选至少3门、跨选另一个至少1门。\n  完整原文  '
  const { calls } = fixture(t, {
    grpyfacx: [{ ...self, PYFAMC: '甲方案' }, { ...second, PYFAMC: '乙方案' }],
    cxxsscfa: [second, self],
    cxscfakz: [
      { ...second, KZH: '01', KZM: '方向', YQMS: '4', WCMS: '0', KXKCS: '11', YQXF: '8.5', SFTG: '0' },
      { ...second, KZH: 1, KZM: '方向', WCMS: 2, KXKCS: null, YQWCKZS: 0 }
    ],
    kzcx: [
      { KZH: '1', KZM: '方向', ZSWCKZS: '0' },
      { KZH: 'extra', KZM: '未纳入审核的组选项', XDYQ: 'mock-private' },
      { ...second, KZH: '01', KZM: '方向', XDYQ: text, ZSXDMS: '4.0', ZSXDXF: '8.5', ZDXDXF: 12,
        KZLXDM_DISPLAY: '限选', XM: 'mock-private', SFTG: '1' }
    ]
  })
  const plain = await audit({ planIndex: 1 })
  assert.ok(plain.groups.every(g => !Object.hasOwn(g, 'rule')))
  assert.deepEqual(plain.groups.map(g => [g.YQMS, g.WCMS, g.KXKCS]), [[4, 0, 11], [null, 2, null]])
  assert.equal(calls.length, 7)
  const r = await audit({ planIndex: 1, includeRules: true, PYFADM: 'mock-other' })
  assert.equal(calls.length, 15)
  assert.deepEqual(calls.at(-1), { key: 'kzcx', fields: { PYFADM: second.PYFADM } })
  assert.deepEqual(r.groups.map(g => g.rule), [
    { XDYQ: text, ZSXDMS: 4, ZSXDXF: 8.5, ZDXDXF: 12, ZSWCKZS: null, KZLXDM_DISPLAY: '限选' },
    { XDYQ: null, ZSXDMS: null, ZSXDXF: null, ZDXDXF: null, ZSWCKZS: 0, KZLXDM_DISPLAY: null }
  ])
  assert.deepEqual(r.groups.map(({ rule, ...g }) => g), plain.groups)
  assert.deepEqual(r.warnings, [])
  assert.doesNotMatch(JSON.stringify(r), /mock-|XH|PYFADM/)
})

test('缺少、同号多条、名称冲突或审核组重号时不附加可疑规则', async t => {
  const group = id => ({ KZH: id, KZM: '方向' })
  fixture(t, {
    cxscfakz: [group('A'), group('B'), group('C'), group('D'), group('D')],
    kzcx: [group('B'), group('B'), { KZH: 'C', KZM: '其他方向' }, group('D')]
  })
  const r = await audit({ includeRules: true })
  assert.ok(r.groups.every(g => g.rule === null))
  assert.deepEqual(r.groups.map(g => g.issues[0]), [
    'MISSING_RULE', 'DUPLICATE_RULE', 'RULE_NAME_MISMATCH', 'DUPLICATE_RULE', 'DUPLICATE_RULE'
  ])
  assert.ok(r.warnings.includes('MISSING_RULE'))
  assert.ok(r.warnings.includes('DUPLICATE_RULE'))
  assert.ok(r.warnings.includes('RULE_NAME_MISMATCH'))
})

test('门数和子组数须为非负整数，规则数值不一致时两套值独立保留', async t => {
  const group = { KZH: '01', KZM: '选修' }
  fixture(t, {
    cxscfakz: [{ ...group, YQMS: '3', WCMS: '1.5', KXKCS: -1, YQXF: 0, YQWCKZS: 1, SFTG: '1' }],
    kzcx: [{ ...group, ZSXDMS: '4', ZSXDXF: '8.5', ZSWCKZS: 2, ZDXDXF: '无' }]
  })
  const { groups: [g], warnings } = await audit({ includeRules: true })
  assert.deepEqual([g.YQMS, g.WCMS, g.KXKCS, g.YQXF, g.YQWCKZS, g.SFTG], [3, null, null, 0, 1, '1'])
  assert.deepEqual([g.rule.ZSXDMS, g.rule.ZSXDXF, g.rule.ZSWCKZS, g.rule.ZDXDXF], [4, 8.5, 2, null])
  for (const code of ['INVALID_WCMS', 'INVALID_KXKCS', 'INVALID_ZDXDXF',
    'RULE_MISMATCH_YQMS', 'RULE_MISMATCH_YQXF', 'RULE_MISMATCH_YQWCKZS']) {
    assert.ok(g.issues.includes(code))
    assert.ok(warnings.includes(code))
  }
})

test('可选规则查询失败不覆盖审核，跨方案规则不挂载，登录失效一律终止', async t => {
  const group = { KZH: 'A', KZM: '限选', YQMS: 3 }
  const { data } = fixture(t, {
    cxscfakz: [group],
    kzcx: [{ ...group, PYFADM: 'mock-other' }]
  })
  const extra = () => audit({ includeRules: true })
  const foreign = await extra()
  assert.equal(foreign.groups[0].rule, null)
  assert.ok(foreign.warnings.includes('RULE_PLAN_MISMATCH'))
  data.kzcx = () => new Response(null, { status: 500 })
  const partial = await extra()
  assert.equal(partial.groups[0].YQMS, 3)
  assert.equal(partial.groups[0].rule, null)
  assert.ok(partial.warnings.includes('RULES_READ_FAILED'))
  data.kzcx = () => new Response(null, { status: 401 })
  await assert.rejects(extra(), /CHECK_LOGIN kzcx/)
  data.kzcx = () => new Response('<html>login</html>')
  await assert.rejects(extra(), /EXPECTED_JSON/)
})

test('个人方案课程组保留原始最少修读门数', async t => {
  fixture(t, {
    qxpyfacx: [{ PYFAMC: '示例' }],
    kzcx: [{ KZH: 'A', KZM: '限选', ZSXDMS: '3' }],
    kzkccx: []
  }, true)
  const r = await readAcademic({ part: 'curriculum' })
  assert.equal(r.groups[0].ZSXDMS, '3')
})
