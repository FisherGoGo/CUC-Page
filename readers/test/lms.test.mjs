// 全部使用构造响应，运行 node --test readers/test/lms.test.mjs 不访问畅课。
import test from 'node:test'
import assert from 'node:assert/strict'
import { readLms } from '../lms.mjs'

const origin = 'https://courses.cuc.edu.cn'
const todos = '/api/todos'
const hw = { id: 21, course_id: '13', type: 'homework', title: '实验报告',
  course_code: '001', course_name: '测试课', end_time: '2099-01-01T10:00:00Z', is_locked: false }
const exam = { ...hw, type: 'exam', title: '小测' }
const detail = ({ id, course_id, type }) => readLms({ part: 'detail', task: { id, course_id, type } })
const list = (...items) => ({ todo_list: items })

function setup(t, ...replies) {
  const { location, fetch } = globalThis
  const calls = []
  globalThis.location = { origin }
  globalThis.fetch = async (target, options = {}) => {
    const url = new URL(target, origin)
    calls.push(url.pathname)
    assert.equal(url.origin, origin)
    assert.equal(url.search, '')
    assert.equal(options.method ?? 'GET', 'GET')
    assert.equal(options.credentials, 'same-origin')
    assert.equal(options.redirect, 'manual')
    assert.equal(options.body, undefined)
    const reply = replies.shift()
    return reply instanceof Response ? reply : Response.json(reply)
  }
  t.after(() => {
    if (location === undefined) delete globalThis.location
    else globalThis.location = location
    globalThis.fetch = fetch
  })
  return calls
}

test('待办保留原始编号和锁定状态，过滤身份和链接，区分空列表和失败', async t => {
  const calls = setup(t, list({ ...hw, url: 'private', h5_url: 'private', user_name: 'private' }),
    list(), {}, { todo_list: null }, new Response('<html>login</html>'), new Response('', { status: 403 }))
  assert.deepEqual((await readLms()).courseTasks, [hw])
  assert.deepEqual((await readLms({ part: 'tasks' })).courseTasks, [])
  for (let i = 0; i < 4; i++) await assert.rejects(readLms())
  assert.deepEqual(calls, Array(6).fill(todos))
})

test('跨站、非法编号或不支持的类型不发请求', async t => {
  const calls = setup(t)
  globalThis.location = { origin: 'https://example.invalid' }
  await assert.rejects(readLms())
  globalThis.location = { origin }
  await assert.rejects(readLms({ part: 'unknown' }), /UNKNOWN_PART/)
  for (const bad of [{ id: 0 }, { id: true }, { id: '1e3' }, { id: '../1' },
    { id: Number.MAX_SAFE_INTEGER + 1 }, { course_id: '1.2' }, { type: 'other' }])
    await assert.rejects(detail({ ...hw, ...bad }))
  assert.deepEqual(calls, [])
})

test('待办已消失、锁定、重复或课程及类型不符时不查详情', async t => {
  const cases = [list(), list({ ...hw, is_locked: true }), list({ ...hw, is_locked: null }),
    list(hw, hw), list({ ...hw, course_id: 14 }), list(exam)]
  const calls = setup(t, ...cases)
  for (const ignored of cases) await assert.rejects(detail(hw))
  assert.deepEqual(calls, cases.map(() => todos))
})

test('作业详情保留零值、权重与附件元数据，不暴露链接或请求附件', async t => {
  const file = { id: 7, name: '说明.pdf', size: 12, type: 'pdf', allow_download: false }
  const calls = setup(t, list(hw), { ...hw, data: { description: '提交实验报告' },
    score_percentage: '0.2', submit_by_group: false, user_submit_count: 0, is_closed: false,
    uploads: [{ ...file, url: 'private' }], student_name: 'private' })
  const result = await detail(hw)
  const d = result.detail
  assert.deepEqual(result.task, hw)
  assert.equal(d.description, '提交实验报告')
  assert.equal(d.score_percentage, '0.2')
  assert.equal(d.submit_by_group, false)
  assert.equal(d.user_submit_count, 0)
  assert.equal(d.submit_times, null)
  assert.equal(d.is_closed, false)
  assert.deepEqual(d.uploads, [file])
  assert.ok(!JSON.stringify(result).includes('private'))
  assert.deepEqual(calls, [todos, '/api/activities/21'])
})

test('分页不全的待办和测验列表不能用作唯一匹配依据', async t => {
  const calls = setup(t, { ...list(hw), has_more: true }, { ...list(hw), total: 3 },
    list(exam), { exams: [exam], next_page: 2 })
  await assert.rejects(readLms(), /PARTIAL_RESULT/)
  await assert.rejects(detail(hw), /PARTIAL_RESULT/)
  await assert.rejects(detail(exam), /PARTIAL_RESULT/)
  assert.deepEqual(calls, [todos, todos, todos, '/api/courses/13/exams'])
})

test('二次读取时新受限、隐藏、已删除的详情停止展示', async t => {
  const changed = [{ is_locked: true }, { is_started: false }, { published: false },
    { deleted: 1 }, { visible_end_at: '2020-03-01T10:00:00Z' }]
  const calls = setup(t, ...changed.flatMap(state => [list(hw), { ...hw, ...state }]))
  for (const ignored of changed) await assert.rejects(detail(hw), /TASK_LOCKED_OR_UNKNOWN/)
  assert.deepEqual(calls, changed.flatMap(() => [todos, '/api/activities/21']))
})

test('详情的计分和提交字段只保留标量', async t => {
  const nested = { url: 'private' }
  setup(t, list(hw), { ...hw, data: { submit_times: nested, score_percentage: [nested] }, user_submit_count: nested })
  const result = await detail(hw)
  assert.doesNotMatch(JSON.stringify(result), /private/)
  assert.equal(result.detail.submit_times, null)
  assert.equal(result.detail.user_submit_count, null)
})

test('作业详情必须匹配最新待办', async t => {
  const conflicts = [{ id: 22 }, { course_id: 14 }, { type: 'exam' }, { title: '另一项' }]
  const calls = setup(t, ...conflicts.flatMap(bad => [list(hw), { ...hw, ...bad }]))
  for (const ignored of conflicts) await assert.rejects(detail(hw))
  assert.deepEqual(calls, conflicts.flatMap(() => [todos, '/api/activities/21']))
})

test('考试从课程考试列表匹配，未找到时不回退到作业接口', async t => {
  const row = { id: 21, type: 'exam', title: '小测', description: '随堂测试' }
  const calls = setup(t, list(exam), { exams: [{ ...row, id: 22, description: '其他' }, row] },
    list(exam), { exams: [] })
  const { detail: d } = await detail(exam)
  assert.equal(d.description, '随堂测试')
  assert.deepEqual(d.uploads, [])
  assert.equal(d.user_submit_count, null)
  await assert.rejects(detail(exam))
  assert.deepEqual(calls, [todos, '/api/courses/13/exams', todos, '/api/courses/13/exams'])
})

test('小组作业未知次数原样保留，不把零权重、零提交限制或小组状态替换为默认值', async t => {
  const task = { ...hw, id: '99999999999999999999' }
  const calls = setup(t, list(task), { ...task, submit_by_group: true,
    data: { description: '材料 https://example.invalid/?private=1', submit_times: 0, score_percentage: 0 } })
  const { detail: d } = await detail({ ...task, course_id: 13 })
  assert.equal(d.user_submit_count, null)
  assert.equal(d.submit_by_group, true)
  assert.equal(d.submit_times, 0)
  assert.equal(d.score_percentage, 0)
  assert.equal(d.description, '材料 [链接]')
  assert.equal(calls.at(-1), '/api/activities/' + task.id)
})

test('测验拒绝异课、重号和缺失数组，不输出答题记录或未选中的测验', async t => {
  const row = { ...exam, exam_submissions: ['private'], assign_student_ids: ['private'] }
  setup(t, list(exam), { exams: [row] }, list(exam), { exams: [{ ...row, course_id: 44 }] },
    list(exam), { exams: [row, row] }, list(exam), {}, list(exam), new Response(null, { status: 401 }))
  assert.doesNotMatch(JSON.stringify(await detail(exam)), /private/)
  await assert.rejects(detail(exam), /TASK_MISMATCH/)
  await assert.rejects(detail(exam), /EXAM_NOT_UNIQUE_OR_MISSING/)
  await assert.rejects(detail(exam), /EXPECTED_ARRAY/)
  await assert.rejects(detail(exam), /CHECK_LOGIN/)
})
