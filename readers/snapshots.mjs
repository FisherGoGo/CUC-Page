// Node-side snapshots for offline model checks. The readers inside
// page.evaluate use only the school's current first-party session.
import { writeFile } from 'node:fs/promises'
import { isAbsolute } from 'node:path'
import { readLms } from './lms.mjs'
import { readAcademic } from './academic.mjs'

// Each request must be tied to a selection. "pending" selects courses with
// current tasks, not all the courses in that semester.
export async function courseSnapshot(page, { courseIds, semesterId, pending = false, includeCatalog = false } = {}) {
  const valid = id => typeof id === 'string' ? /^[1-9]\d*$/.test(id) : Number.isSafeInteger(id) && id > 0
  if ([courseIds != null, semesterId != null, pending === true].filter(Boolean).length !== 1 ||
      (courseIds != null && (!Array.isArray(courseIds) || !courseIds.every(valid))) ||
      (semesterId != null && !valid(semesterId))) throw new Error('SELECT_COURSES')
  const { courses } = await page.evaluate(readLms, { part: 'courses' })
  const catalog = new Map(courses.map(c => [String(c.id), c]))
  let ids = courseIds
  if (pending === true) {
    const { courseTasks } = await page.evaluate(readLms, { part: 'tasks' })
    ids = courseTasks.map(t => t.course_id)
  } else if (semesterId != null) {
    ids = courses.filter(c => String(c.semester?.id) === String(semesterId)).map(c => c.id)
  }
  const unique = [...new Set(ids.map(String))]
  if (!unique.length) throw new Error('EMPTY_SELECTION')
  if (unique.some(id => !catalog.has(id))) throw new Error('COURSE_NOT_FOUND')
  const loaded = new Map()
  for (let i = 0; i < unique.length; i += 12) {
    const batch = unique.slice(i, i + 12)
    const data = await page.evaluate(readLms, { part: 'book', courseIds: batch })
    if (data.schema !== 'cuc-courses/1' || data.courses.length !== batch.length) throw new Error('PARTIAL_RESULT')
    for (const [j, course] of data.courses.entries()) {
      if (String(course.id) !== batch[j] || course.name !== catalog.get(batch[j]).name) throw new Error('COURSE_CHANGED')
      loaded.set(batch[j], course)
    }
  }
  const selected = includeCatalog ? [...catalog.keys()] : unique
  return { schema: 'cuc-courses/1', courses: selected.map(id => loaded.get(id) ?? catalog.get(id)) }
}

export async function auditSnapshot(page, choice) {
  if (choice != null && (choice.available !== true || !Number.isSafeInteger(choice.planIndex) || !choice.plan)) {
    throw new Error('SELECT_PLAN')
  }
  return page.evaluate(readAcademic, { part: 'audit', includeRules: true,
    planIndex: choice?.planIndex, expectedPlan: choice?.plan })
}

// No file is written until the caller explicitly supplies a destination.
export async function saveSnapshot(snapshot, file) {
  if (!isAbsolute(file) || !/\.json$/i.test(file)) throw new Error('EXPECTED_ABSOLUTE_JSON_PATH')
  if (!(snapshot?.schema === 'cuc-courses/1' && Array.isArray(snapshot.courses) && snapshot.courses.length ||
        snapshot?.schema === 'cuc-audit/1' && Array.isArray(snapshot.groups) && Array.isArray(snapshot.roots))) {
    throw new Error('UNSUPPORTED_SNAPSHOT')
  }
  const json = JSON.stringify(snapshot)
  if (Buffer.byteLength(json) > 8 * 1024 * 1024) throw new Error('SNAPSHOT_TOO_LARGE')
  await writeFile(file, json, { flag: 'wx', mode: 0o600 })
}
