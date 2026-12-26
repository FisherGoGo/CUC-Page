import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readSemester } from './read_semester.mjs'

test('only current classes, including empty selections', async () => {
  const calls = []
  const courses = Array.from({ length: 14 }, (_, i) =>
    ({ id: i + 1, name: String(i), semester: { id: i === 0 ? 1 : '2' } }))
  async function reader({ part, courseIds, includeResources }) {
    if (part === 'courses') return { courses, semesters: [{ id: 2, is_active: true }] }
    assert.equal(includeResources, false)
    calls.push(courseIds)
    return { schema: 'cuc-courses/1', courses: courseIds.map(id => courses[id - 1]) }
  }
  assert.deepEqual((await readSemester(reader)).courses, courses.slice(1))
  assert.deepEqual(calls.map(c => c.length), [12, 1])
  courses.length = 1
  assert.deepEqual((await readSemester(reader)).courses, [])
  assert.equal(calls.length, 2)
})
test('ambiguous term or changed courses do not replace the cache', async () => {
  const term = {id: 2, is_active:true}
  for (const semesters of [[], [term,term]]) {
    await assert.rejects(readSemester(async () => ({ semesters })), /NO_ACTIVE_TERM/)
  }
  const course = {id:4, name:'A', semester:term}
  await assert.rejects(readSemester(async ({part}) => part === 'courses' ?
    { courses:[course], semesters:[term] } :
    { schema:'cuc-courses/1', courses:[{...course, semester:{id:3}}] }), /PARTIAL_RESULT/)
  await assert.rejects(readSemester(async ({part}) => part === 'courses' ?
    { courses:[course], semesters:[term] } :
    { schema:'cuc-courses/1', courses:[{...course, name:'B'}] }), /PARTIAL_RESULT/)
})

import { confirmStudent } from './confirm_student.mjs'

test('academic module may only confirm its exact, active, sole student identity', async t => {
  const origin = 'https://bkjw.cuc.edu.cn'
  const app = 'xywccx'
  const active = {active:true, text:'本科学生组', id:'local-test'}
  const original = globalThis.location
  globalThis.location = { origin, pathname:'/dtjwapp/sys/xywccx/*default/index.do' }
  t.after(() => { if (original) globalThis.location=original; else delete globalThis.location })
  const api = origin + '/dtjwapp/sys/funauthapp/api/'
  const config = api+'getAppConfig/xywccx-123.do'
  t.mock.method(performance,'getEntriesByType',()=>[{name:config}])
  let roles, posts=0
  t.mock.method(globalThis,'fetch',async(url,init) => {
    assert.equal(init.redirect,'manual')
    assert.equal(init.credentials,'same-origin')
    if (url === config) return Response.json({HEADER:{dropMenu:roles}})
    posts++
    assert.equal(url,api+'changeAppRole/xywccx/local-test.do')
    assert.equal(init.body.get('selectedRoleId'),active.id)
    return Response.json({ success:true })
  })
  for(roles of [[],[active,active],[{...active,active:false}],[{...active,text:'其他身份'}],[{...active,id:'../'}]]) {
    await assert.rejects(confirmStudent(app),/STUDENT_UNCONFIRMED/)
  }
  await assert.rejects(confirmStudent('wdkb'),/APP_CONTEXT/)
  assert.equal(posts,0)
  roles=[active]
  assert.deepEqual(await confirmStudent(app),{confirmed:true})
  assert.equal(posts,1)
})
