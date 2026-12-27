// 全部使用构造响应。node --test readers/test/lms-course.test.mjs 不访问畅课或下载附件。
import test from 'node:test'
import assert from 'node:assert/strict'
import { readLms } from '../lms.mjs'

const origin = 'https://courses.cuc.edu.cn'
const myCourses = '/api/my-courses'
const mySemesters = '/api/my-semesters'
const modules = '/api/courses/13/modules'
const activities = '/api/courses/13/activities'
const grading = '/api/courses/13/student/score-item-groups'
const rollcalls = page => '/api/course/13/student/77/rollcalls?page=' + page + '&page_size=100'
const courseParts = ['resources', 'homeworks', 'attendance', 'grading', 'course']
const read = part => readLms({ part, courseId: '13' })
const secret = 'private-only'
const noSecrets = value => assert.doesNotMatch(JSON.stringify(value), /private-only|https?:\/\//)

const semester = { id: 8, name: '秋季', users: [secret], url: secret }
const course = {
  id: 13, course_code: 'CS013', name: '交互设计', semester,
  instructors: [{ id: secret, name: '周老师', email: secret, avatar: secret }],
  user_id: secret, students: [secret], cover: secret, url: secret
}
const visible = { id: 4, name: '第一章', sort: 0, is_hidden: 0, creator_id: secret }
const file = { id: 20, name: '课堂示例.pdf', type: 'pdf', size: 0, allow_download: false }
const upload = { ...file, url: 'https://example.invalid/' + secret, user_id: secret, preview_url: secret }
const material = {
  id: 31, course_id: '13', module_id: 4, type: 'material', title: '课件', published: true,
  is_locked: false, uploads: [upload], author: secret, data: { answers: [secret] }
}
const hw = {
  ...material, id: 32, type: 'homework', title: '第一次作业', is_closed: true,
  end_time: '2024-12-01T10:00:00Z', submit_by_group: false, user_submit_count: 0,
  data: { description: '提交作品 https://example.invalid/' + secret, answers: [secret] },
  submissions: [{ answer: secret }], assign_student_ids: [secret]
}
const attendance = {
  rollcall_id: 51, title: '第二周', rollcall_time: '2024-09-10T09:00:00Z',
  student_status: 'unfamiliar_status', rollcall_status: 'done', status: 0,
  student_rollcall_id: secret, student_name: secret, student_id: '77', course_id: 13, geolocation: secret
}
const rows = items => ({ activities: items })
const base = {
  [myCourses]: { courses: [course] },
  [mySemesters]: { semesters: [semester] },
  [modules]: { modules: [visible, { ...visible, id: 5, name: secret, is_hidden: 1 }] },
  [activities]: rows([material, hw]),
  [rollcalls(1)]: { rollcalls: [attendance] },
  [grading]: { items: [{ name: '平时成绩', percentage: 0, user_id: secret, score: secret }] }
}

// 记录实际请求并在测试结束时核对，避免综合查询把 mock 断言误当作可降级的分项错误。
function setup(t, overrides = {}) {
  const saved = new Map(['location', 'fetch', 'globalData'].map(key =>
    [key, Object.getOwnPropertyDescriptor(globalThis, key)]))
  const calls = []
  const routes = { ...base, ...overrides }
  globalThis.location = { origin }
  globalThis.globalData = { user: { id: 77, name: secret } }
  globalThis.fetch = async (target, options = {}) => {
    const url = new URL(target, origin)
    const path = url.pathname + url.search
    calls.push({ url, path, options })
    const reply = typeof routes[path] === 'function' ? routes[path]() : routes[path]
    return reply instanceof Response ? reply : Response.json(reply ?? {}, { status: path in routes ? 200 : 404 })
  }
  t.after(() => {
    for (const [key, desc] of saved) {
      if (desc) Object.defineProperty(globalThis, key, desc)
      else delete globalThis[key]
    }
    for (const { url, path, options } of calls) {
      assert.equal(url.origin, origin)
      assert.ok(Object.hasOwn(routes, path), '未预期的请求 ' + path)
      assert.equal(options.method ?? 'GET', 'GET')
      assert.equal(options.credentials, 'same-origin')
      assert.equal(options.redirect, 'manual')
      assert.equal(options.body, undefined)
    }
  })
  return () => calls.map(c => c.path)
}

test('课程及学期只保留展示字段，教师对象只取姓名', async t => {
  const calls = setup(t)
  const result = await readLms({ part: 'courses' })
  assert.deepEqual(calls().sort(), [myCourses, mySemesters].sort())
  assert.equal(result.courses.length, 1)
  const [item] = result.courses
  assert.equal(item.id, 13)
  assert.equal(item.name, course.name)
  assert.equal(item.course_code, course.course_code)
  assert.deepEqual(item.instructors, ['周老师'])
  assert.equal(item.semester.name, semester.name)
  assert.equal(result.semesters[0].name, semester.name)
  noSecrets(result)
})

test('缺少课程号、非法编号、跨站或传入学生身份时不发请求', async t => {
  const calls = setup(t)
  for (const part of courseParts) {
    for (const courseId of [undefined, 0, -1, true, '13/../14', '1e2', Number.MAX_SAFE_INTEGER + 1])
      await assert.rejects(readLms({ part, courseId }))
    for (const key of ['studentId', 'userId', 'student_id', 'user_id', 'uid', 'url'])
      await assert.rejects(readLms({ part, courseId: 13, [key]: 88 }), /UNSUPPORTED_PARAMETER/)
  }
  globalThis.location = { origin: 'https://example.invalid' }
  await assert.rejects(read('course'), /WRONG_ORIGIN/)
  assert.deepEqual(calls(), [])
})

test('全部课程分项均先核验本人课程，拒绝异课、伪造、重号和缺失课程列表', async t => {
  let courses
  const calls = setup(t, { [myCourses]: () => ({ courses }) })
  for (const part of courseParts) {
    for (courses of [[], [{ ...course, id: 14 }], [course, { ...course, id: '13' }], undefined,
      [{ ...course, course_attributes: { published: false } }]])
      await assert.rejects(readLms({ part, courseId: 13, course }), /COURSE_NOT_FOUND|DUPLICATE_ID|EXPECTED_ARRAY/)
  }
  assert.deepEqual(calls(), Array(courseParts.length * 5).fill(myCourses))
})

test('资源仅来自可见模块的已发布活动，禁止下载的附件仅显示元数据', async t => {
  const invalid = [{ module_id: 5 }, { module_id: undefined }, { module_id: 99 }, { module_id: 6 },
    { module_id: 0 }, { module_id: null }, { start_time: '2099-12-01T00:00:00Z' },
    { published: false }, { published: undefined }, { published: 'true' }]
  const calls = setup(t, { [activities]: rows([
    { ...material, uploads: [upload, { ...upload, id: 21, deleted: true, name: secret }] },
    ...invalid.map((changes, i) => ({ ...material, id: 100 + i, title: secret, ...changes }))
  ]), [modules]: { modules: [...base[modules].modules, { id: 6, name: secret }] } })
  const result = await read('resources')
  assert.deepEqual(calls().sort(), [myCourses, modules, activities].sort())
  assert.deepEqual(result.modules, [{ id: 4, name: '第一章', sort: 0 }])
  assert.deepEqual(result.resources, [{
    ...file, activity_id: 31, activity_title: '课件', module_id: 4, section: '第一章'
  }])
  noSecrets(result)
})

test('未分章节的作业与章节隐藏、章节缺失或引用不存在的作业分开处理', async t => {
  setup(t, { [activities]: rows([0, '0', null, 5, undefined, 99].map((module_id, i) =>
    ({ ...hw, id: 100 + i, module_id }))) })
  const { homeworks } = await read('homeworks')
  assert.deepEqual(homeworks.map(item => [item.id, item.section]), [[100, null], [101, null], [102, null]])
})

test('活动编号异常或课程不符时整项失败，不将跨课资源混入结果', async t => {
  let reply
  setup(t, { [activities]: () => reply })
  for (const [changes, error] of [
    [{ course_id: 14 }, /COURSE_MISMATCH/], [{ course_id: undefined }, /COURSE_MISMATCH/],
    [{ id: null }, /INVALID_ID/], [{ id: '../2' }, /INVALID_ID/], [{ id: '31' }, /DUPLICATE_ID/]
  ]) {
    reply = rows([material, { ...material, ...changes }])
    await assert.rejects(read('resources'), error)
  }
})

test('下载许可缺失或非布尔值保留为未知，错误附件只影响所属分项', async t => {
  let reply = rows([{ ...material, uploads: [
    { ...upload, allow_download: undefined }, { ...upload, id: 21, allow_download: 'false' }
  ] }])
  setup(t, { [activities]: () => reply })
  const { resources } = await read('resources')
  assert.deepEqual(resources.map(f => f.allow_download), [null, null])
  reply = rows([{ ...material, uploads: [{ name: secret }] }, hw])
  const result = await read('course')
  assert.equal(result.resources, null)
  assert.deepEqual(result.warnings, ['resources INVALID_UPLOAD'])
  assert.equal(result.homeworks[0].id, hw.id)
  noSecrets(result)
})

test('课程作业允许已截止且不在待办中的作业，过滤测验答案、提交记录和外链', async t => {
  const calls = setup(t, { [activities]: rows([
    hw, { ...hw, id: 33, type: 'exam', exam_submissions: [secret] },
    { ...hw, id: 34, module_id: 5 }, { ...hw, id: 35, published: false }
  ]) })
  const result = await read('homeworks')
  assert.deepEqual(calls().sort(), [myCourses, modules, activities].sort())
  assert.equal(result.homeworks.length, 1)
  const [item] = result.homeworks
  assert.equal(item.id, hw.id)
  assert.equal(item.title, hw.title)
  assert.equal(item.deadline, hw.end_time)
  assert.equal(item.is_closed, true)
  assert.equal(item.submit_by_group, false)
  assert.equal(item.description, '提交作品 [链接]')
  assert.deepEqual(item.uploads, [file])
  noSecrets(result)
})

test('锁定、未开始的活动不展示正文或附件，综合页复用同一次模块及活动查询', async t => {
  const locked = { uploads: [{ ...upload, name: secret }], data: { description: secret } }
  const calls = setup(t, { [activities]: rows([material, hw].flatMap(item => [
    { ...item, ...locked, is_locked: true },
    { ...item, ...locked, id: item.id + 10, is_started: false, start_time: '2099-12-01T00:00:00Z' }
  ])) })
  const result = await read('course')
  assert.deepEqual(calls().sort(), [myCourses, modules, activities, rollcalls(1), grading].sort())
  assert.equal(result.course.id, course.id)
  assert.deepEqual(result.warnings, [])
  assert.deepEqual(result.resources, [])
  assert.equal(result.homeworks.length, 2)
  assert.ok(result.homeworks.every(item => item.restricted && item.description === null && !item.uploads.length))
  noSecrets(result)
})

test('课程包复用活动请求，按北京时间判断开放窗口，忽略已删除条目', async t => {
  t.mock.method(Date, 'now', () => Date.parse('2026-10-12T02:00:00Z'))
  const hidden = { name: secret, title: secret, uploads: [{ ...upload, name: secret }] }
  const calls = setup(t, { [activities]: rows([
    { ...material, visible_start_at: '2026-10-12 10:00:00', visible_end_at: '2026-10-12T02:01:00Z' },
    { ...material, id: 33, ...hidden, visible_start_at: '2026-10-12T10:01:00' },
    { ...material, id: 34, ...hidden, visible_end_at: '2026-10-12T10:00:00+08:00' },
    { ...material, id: 35, ...hidden, visible_end_at: 'unknown' },
    { ...material, id: 36, ...hidden, deleted: 1 },
    { ...hw, id: 37, ...hidden, deleted_at: '2026-10-12T09:00:00' },
    { ...hw, uploads: [{ ...upload, deleted: '0' }, { ...upload, id: 22, name: secret, deleted: '1' }] },
  ]) })
  const { courses: [item] } = await readLms({ part: 'book', courseIds: [13], client: true, includeResources: true })
  assert.deepEqual(calls().sort(), [myCourses, modules, activities, rollcalls(1), grading].sort())
  assert.deepEqual(item.resources.map(f => f.activity_id), [31])
  assert.deepEqual(item.homeworks.map(h => h.uploads), [[file]])
  noSecrets(item)
})

test('资料编号和某一作业附件异常时仍保留两项作业及其他附件', async t => {
  setup(t, { [activities]: rows([
    { ...material, id: null }, hw, { ...hw, id: 33, uploads: [{ id: 0, name: secret }] }
  ]) })
  const result = await read('course')
  assert.equal(result.resources, null)
  assert.deepEqual(result.warnings, ['resources INVALID_ID', 'uploads INVALID_UPLOAD'])
  assert.deepEqual(result.homeworks.map(h => h.uploads), [[file], null])
  assert.ok(result.homeworks.every(h => h.description === '提交作品 [链接]'))
  noSecrets(result)
})

test('考勤严格取当前页面身份，缺失或非法时不访问考勤路径', async t => {
  const calls = setup(t)
  for (const id of [undefined, 0, '../77', true, Number.MAX_SAFE_INTEGER + 1]) {
    globalThis.globalData = { user: { id } }
    await assert.rejects(read('attendance'))
  }
  delete globalThis.globalData
  await assert.rejects(read('attendance'))
  assert.ok(calls().every(path => path === myCourses))
})

test('考勤满页继续，保留未知枚举和零值，移除学生身份和个人考勤编号', async t => {
  const page = Array.from({ length: 100 }, (_, i) => ({ ...attendance, rollcall_id: i + 1 }))
  const calls = setup(t, {
    [rollcalls(1)]: { rollcalls: page },
    [rollcalls(2)]: { rollcalls: [{ ...attendance, rollcall_id: 101 }] }
  })
  const result = await read('attendance')
  assert.deepEqual(calls(), [myCourses, rollcalls(1), rollcalls(2)])
  assert.equal(result.attendance.length, 101)
  const item = result.attendance.at(-1)
  assert.equal(item.rollcall_id, 101)
  assert.ok(!Object.hasOwn(item, 'student_id'))
  for (const key of ['title', 'rollcall_time', 'student_status', 'rollcall_status', 'status'])
    assert.equal(item[key], attendance[key])
  noSecrets(result)
})

test('考勤拒绝跨课、异人和无效总数，不把缺失记录当空列表', async t => {
  let reply
  setup(t, { [rollcalls(1)]: () => reply })
  for (const [response, error] of [
    [{ rollcalls: [{ ...attendance, course_id: 99 }] }, /COURSE_MISMATCH/],
    [{ rollcalls: [{ ...attendance, student_id: 88 }] }, /STUDENT_MISMATCH/],
    [{ rollcalls: [attendance], total: 0 }, /INVALID_COUNT/],
    [{ rollcalls: [], total: 1 }, /PARTIAL_RESULT/],
    [{}, /EXPECTED_ARRAY/]
  ]) {
    reply = response
    await assert.rejects(read('attendance'), error)
  }
})

test('考勤重复满页终止，不把重复记录拼成成功响应', async t => {
  const page = { rollcalls: Array.from({ length: 100 }, (_, i) => ({ ...attendance, rollcall_id: i + 1 })) }
  const calls = setup(t, { [rollcalls(1)]: page, [rollcalls(2)]: page })
  await assert.rejects(read('attendance'), /INVALID_ROLLCALL_PAGE/)
  assert.deepEqual(calls(), [myCourses, rollcalls(1), rollcalls(2)])
})

test('考勤总数恰好一页时直接停止，无总数且持续满页时触发上限', async t => {
  let total = 100
  const pages = Array.from({ length: 10 }, (_, i) => rollcalls(i + 1))
  const calls = setup(t, Object.fromEntries(pages.map((path, i) => [path, () => ({
    total, rollcalls: Array.from({ length: 100 }, (_, j) => ({ rollcall_id: i * 100 + j + 1 }))
  })])))
  assert.equal((await read('attendance')).attendance.length, 100)
  assert.deepEqual(calls(), [myCourses, rollcalls(1)])
  total = undefined
  await assert.rejects(read('attendance'), /PARTIAL_RESULT/)
  assert.deepEqual(calls().slice(2), [myCourses, ...pages])
})

test('计分项仅保留名称和占比，不把零权重当成缺失，也不展示成绩', async t => {
  const calls = setup(t)
  assert.deepEqual((await read('grading')).grading, [{ name: '平时成绩', percentage: 0 }])
  assert.deepEqual(calls(), [myCourses, grading])
})

test('综合查询的成功空列表、分项失败和登录过期分别处理', async t => {
  let reply = { items: [] }
  setup(t, {
    [grading]: () => reply, [activities]: rows([]), [modules]: { modules: [] },
    [rollcalls(1)]: { rollcalls: [] }
  })
  const empty = await read('course')
  for (const field of ['modules', 'resources', 'homeworks', 'attendance', 'grading', 'warnings'])
    assert.deepEqual(empty[field], [])
  reply = { items: null }
  await assert.rejects(read('grading'), /EXPECTED_ARRAY/)
  const result = await read('course')
  assert.equal(result.grading, null)
  assert.deepEqual(result.attendance, [])
  assert.ok(result.warnings.length > 0)
  for (const status of [401, 403]) {
    reply = new Response(null, { status })
    await assert.rejects(read('course'), /CHECK_LOGIN/)
  }
})

test('活动接口异常时综合页保留独立考勤和计分项，单项查询明确失败', async t => {
  setup(t, { [activities]: () => new Response(secret, { status: 503 }) })
  await assert.rejects(read('resources'), /HTTP_503/)
  const result = await read('course')
  assert.equal(result.modules, null)
  assert.equal(result.resources, null)
  assert.equal(result.homeworks, null)
  assert.equal(result.attendance.length, 1)
  assert.equal(result.grading.length, 1)
  assert.ok(result.warnings.length > 0)
  noSecrets(result)
})

test('课程包为空不遍历历史课，仅加载显式选择的本人课程，拒绝重号、超限和越权', async t => {
  const calls = setup(t, { [myCourses]: { courses: [course, { ...course, id: 14, name: secret }] } })
  const book = courseIds => readLms({ part: 'book', courseIds })
  for (const ids of [undefined, [13, '13'], [0], Array.from({ length: 13 }, (_, i) => i + 1)])
    await assert.rejects(book(ids), /INVALID_COURSE_ID/)
  assert.deepEqual(calls(), [])
  assert.deepEqual(await book([]), { schema: 'cuc-courses/1', courses: [] })
  await assert.rejects(book([13, 99]), /COURSE_NOT_FOUND/)
  assert.deepEqual(calls(), [myCourses, myCourses])
  const result = await book(['13'])
  assert.equal(result.courses.length, 1)
  assert.equal(result.courses[0].id, 13)
  assert.equal(result.courses[0].resources.length, 1)
  assert.equal(result.courses[0].homeworks.length, 1)
  assert.deepEqual(result.courses[0].warnings, [])
  noSecrets(result)
})

test('客户端可省略课程资料，仍按可见章节读取作业，并保留考勤和计分占比', async t => {
  setup(t)
  const { courses: [item] } = await readLms({ part: 'book', courseIds: [13], includeResources: false })
  assert.equal(Object.hasOwn(item, 'resources'), false)
  assert.equal(item.homeworks.length, 1)
  assert.equal(item.attendance.length, 1)
  assert.equal(item.grading.length, 1)
  noSecrets(item)
})

test('声明还有分页的目录或计分项不能当完整列表使用，登录页中止整包', async t => {
  let catalog = { ...base[myCourses], next_page: 2 }
  setup(t, {
    [myCourses]: () => catalog, [grading]: { ...base[grading], total: 2 },
    [modules]: new Response('<html>login</html>', { headers: { 'content-type': 'text/html' } })
  })
  await assert.rejects(read('grading'), /PARTIAL_RESULT courses/)
  catalog = base[myCourses]
  await assert.rejects(read('grading'), /PARTIAL_RESULT items/)
  await assert.rejects(readLms({ part: 'book', courseIds: [13] }), /CHECK_LOGIN/)
})

const active = { ...semester, is_active: true }
const term = { [mySemesters]: { semesters: [active] } }
const page = { page: 1, page_size: 10, pages: 1, total: 1 }
const notice = { id: 1, title: '下周上机', course_id: 13, created_at: '2026-09-10T09:00:00Z',
  content: '附件 https://example.invalid/' + secret, uploads: [upload], targets: [secret], created_by: secret }
const notices = (scope = 'term', page = 1, extra = {}) => readLms({ part: 'bulletins', scope, page, ...extra })
const filters = { start_date: '', end_date: '', keyword: '' }
const noticePath = (platform = false, number = 1) =>
  (platform ? '/api/org-bulletin/bulletins?bulletin_id=&' : '/api/course-bulletins?') +
  'conditions=' + encodeURIComponent(JSON.stringify(platform
    ? { ...filters, classification_ids: [], read_count: false }
    : { ...filters, course_ids: [13] })) + '&page=' + number + '&page_size=10'

test('课程公告按唯一当前学期限定课程，排除撤回、未开启、已过期的行和用户字段', async t => {
  const rows = [notice, { ...notice, id: 2, deleted: 1 }, { ...notice, id: 3, start_time: '2099-12-01' },
    { ...notice, id: 4, end_time: '2020-12-01' }, { ...notice, id: 5, published: false }]
  const calls = setup(t, { ...term, [noticePath()]: { ...page, total: rows.length, bulletins: rows },
    [myCourses]: { courses: [course, { ...course, id: 99, semester: { id: 2 } },
      { ...course, id: 101, course_attributes: { published: false } }] } })
  const data = await notices()
  assert.deepEqual(calls(), [myCourses, mySemesters, noticePath()])
  assert.equal(data.bulletins.length, 1)
  assert.equal(data.bulletins[0].course_name, course.name)
  assert.equal(data.bulletins[0].content, '附件 [链接]')
  assert.deepEqual(data.bulletins[0].uploads, [file])
  noSecrets(data)
})

test('平台公告仅读指定一页，不查询课程、不带已读与推送对象', async t => {
  const calls = setup(t, { [noticePath(true, 2)]: { ...page, page: 2, total: 11, pages: 2, bulletins: [notice] } })
  const data = await notices('platform', 2)
  assert.deepEqual(calls(), [noticePath(true, 2)])
  assert.equal(data.bulletins[0].course_id, null)
  assert.equal(data.page, 2)
  noSecrets(data)
})

test('拒绝任意课程范围；本学期无课程时不会把空数组作为所有学期查询', async t => {
  let semesters = [active]
  const calls = setup(t, { [myCourses]: { courses: [] }, [mySemesters]: () => ({ semesters }) })
  for (const bad of [0, -1, 10001, '1', 1.5]) await assert.rejects(notices('platform', bad), /INVALID_BULLETIN/)
  for (const extra of [{ userId: 7 }, { courseIds: [13] }, { url: 'https://example.invalid' }]) {
    await assert.rejects(notices('term', 1, extra))
  }
  await assert.rejects(notices('any'), /INVALID_BULLETIN/)
  assert.deepEqual(calls(), [])
  assert.deepEqual((await notices()).bulletins, [])
  semesters = [active, active]
  await assert.rejects(notices(), /NO_ACTIVE_TERM/)
  assert.deepEqual(calls(), [myCourses, mySemesters, myCourses, mySemesters])
})

test('公告拒绝异课、重号、错页、残缺返回和过频响应', async t => {
  let response
  setup(t, { ...term, [noticePath()]: () => response })
  for (const overrides of [{ total: 2 }, { page: 2 }, { pages: 0 }, { page_size: 12 },
    { bulletins: [{ ...notice, course_id: 14 }] }, { bulletins: [{ ...notice, title: ' ' }] },
    { total: 2, bulletins: [notice, notice] }]) {
    response = { ...page, bulletins: [notice], ...overrides }
    await assert.rejects(notices())
  }
  response = new Response('', { status: 429 })
  await assert.rejects(notices(), /HTTP_429/)
})

test('学习分析只取当前课本人完成数，允许已看公告多于要求数，不带全班比较', async t => {
  const stats = { study_completeness: 81.5, student_count: secret, course_avg: secret, student_stats: {
    complete_homework_count: 2, should_submitted_homework_count: 3,
    complete_bulletin_count: 1, should_viewed_bulletin_count: 0, exam_submission: secret } }
  const path = '/api/stat/students/77/courses/13'
  const calls = setup(t, { ...term, [path]: stats })
  const result = await read('learning')
  assert.deepEqual(calls(), [myCourses, mySemesters, path])
  assert.deepEqual(result, { course_id: 13, percent: 81.5, activities: [
    { type: 'homework', completed: 2, total: 3 }, { type: 'bulletin', completed: 1, total: 0 }
  ] })
  noSecrets(result)
  stats.student_id = 78
  await assert.rejects(read('learning'), /STUDENT_MISMATCH/)
  delete stats.student_id
  stats.study_completeness = 101
  await assert.rejects(read('learning'), /INVALID_LEARNING_PROGRESS/)
  stats.study_completeness = 50
  stats.student_stats.complete_homework_count = -1
  await assert.rejects(read('learning'), /INVALID_LEARNING_COUNT/)
  globalThis.globalData = {}
  await assert.rejects(read('learning'), /NO_CURRENT_USER/)
})
