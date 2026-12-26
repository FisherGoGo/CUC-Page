import { readAcademic } from './academic.mjs'
import { readLms } from './lms.mjs'

// Probe only pages explicitly supplied by the caller. The browser owns the
// session. Never export raw errors (they may include a URL) or a global flag.
async function check(page, reader) {
  if (!page) return 'not_checked'
  try {
    const result = await page.evaluate(reader, { part: 'status' })
    return result?.status === 'ready' ? 'ready' : 'invalid_response'
  } catch (error) {
    const text = String(error?.message ?? '')
    if (/\bACCESS_DENIED\b/.test(text)) return 'forbidden'
    if (/\bCHECK_LOGIN\b/.test(text)) return 'check_login'
    if (/\bWRONG_ORIGIN\b/.test(text)) return 'wrong_page'
    if (/\b(EXPECTED_JSON|EXPECTED_ARRAY|NO_ROWS_FIELD|EXPECTED_SINGLE_ROW|MISSING_FIELD|INVALID_COURSE|INVALID_TERM)\b/.test(text)) {
      return 'invalid_response'
    }
    return 'unverified'
  }
}

/** Real business requests, not a check of the underlying SSO session. */
export async function checkCampusAccess({ jwPage, lmsPage } = {}) {
  const [academic, lms] = await Promise.all([
    check(jwPage, readAcademic), check(lmsPage, readLms)
  ])
  return { academic, lms }
}
