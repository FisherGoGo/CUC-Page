// Runs in the LMS document. Never expand an ambiguous selection to prior years.
export async function readSemester(reader) {
  const { semesters, courses } = await reader({ part: 'courses', client: true })
  const current = semesters.filter(s => s.is_active === true)
  if (current.length !== 1 || !current[0].id) throw new Error('NO_ACTIVE_TERM')
  const selected = courses.filter(c => String(c.semester?.id) === String(current[0].id))
  const book = { schema: 'cuc-courses/1', courses: [] }
  for (let i = 0; i < selected.length; i += 12) {
    const batch = selected.slice(i, i + 12)
    // Both the homework list and the material index come from the same
    // modules + activities requests. No file or preview URLs are needed.
    const result = await reader({ part: 'book', client: true, includeResources: true, courseIds: batch.map(c => c.id) })
    if (result.schema !== book.schema || result.courses.length !== batch.length ||
        result.courses.some((c,j) => String(c.id) !== String(batch[j].id) || c.name !== batch[j].name ||
          String(c.semester?.id) !== String(current[0].id))) {
      throw new Error('PARTIAL_RESULT')
    }
    book.courses.push(...result.courses)
  }
  return book
}
