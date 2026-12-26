import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdtemp, readFile, rmdir, unlink } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { auditSnapshot, courseSnapshot, saveSnapshot } from '../snapshots.mjs'

function fixture() {
  const calls = []
  const courses = Array.from({ length: 14 }, (_, i) =>
    ({ name: '模拟课' + i, id: i + 1, semester: { id: i < 13 ? 9 : 8 } }))
  const page = { async evaluate(fn, opts) {
    calls.push(opts)
    if (opts.part === 'courses') return { courses }
    if (opts.part === 'tasks') return { courseTasks: [{ course_id: 1 }, { course_id: '1' }] }
    if (opts.part === 'audit') return { schema: 'cuc-audit/1', groups: [], roots: [] }
    if (opts.part === 'book') return { schema: 'cuc-courses/1',
      courses: opts.courseIds.map(id => ({ ...courses[Number(id) - 1], attendance: [] })) }
    throw new Error('UNEXPECTED_PART')
  } }
  return { page, calls }
}

test('按学期分批读，保留目录时未加载项不写成空数组', async () => {
  const { page, calls } = fixture()
  const book = await courseSnapshot(page, { semesterId: '9', includeCatalog: true })
  assert.equal(book.courses.length, 14)
  assert.deepEqual(book.courses[12].attendance, [])
  assert.equal(book.courses[13].attendance, undefined)
  assert.deepEqual(calls.slice(1).map(c => c.courseIds.length), [12, 1])
  assert.equal((await courseSnapshot(page, { pending: true })).courses.length, 1)
  assert.deepEqual((await courseSnapshot(page, { courseIds: ['2', 4] })).courses.map(c => c.id), [2, 4])
})

test('课程选项冲突、空选、越界与不可用方案不发明细请求', async () => {
  const { page, calls } = fixture()
  for (const opts of [{}, { pending: true, semesterId: '1' }, { courseIds: [] }, { courseIds: ['100'] }]) {
    await assert.rejects(courseSnapshot(page, opts))
  }
  await assert.rejects(auditSnapshot(page, { planIndex: 2, available: false }))
  assert(calls.every(c => c.part === 'courses'))
  await auditSnapshot(page, { planIndex: 1, available: true, plan: '样例方案' })
  assert.deepEqual(calls.at(-1), { part: 'audit', planIndex: 1, includeRules: true, expectedPlan: '样例方案' })
})

test('选择性保存仅创建新的 JSON，不覆盖历史文件', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'cuc-snapshot-'))
  const file = join(dir, 'synthetic.json')
  t.after(async () => { await unlink(file); await rmdir(dir) })
  const data = await courseSnapshot(fixture().page, { pending: true })
  await saveSnapshot(data, file)
  await assert.rejects(saveSnapshot(data, file), { code: 'EEXIST' })
  await assert.rejects(saveSnapshot(data, 'test.json'))
  await assert.rejects(saveSnapshot({ unexpected: true }, file))
  assert.deepEqual(JSON.parse(await readFile(file, 'utf8')), data)
})
