/** 只解析当前门户页面正常加载的指定数据，不输出原始网络日志。 */
const cards = new Set([
  'CUS_CARD_COURSES', 'CUS_CARD_CUC_TODAYCOURSE', 'CUS_CARD_CUC_TODOTASK',
  'CUS_CARD_MYAPP', 'CUS_CARD_CUC_ALLSERVICE'
])
const pick = (obj, fields) => Object.fromEntries(fields.split(' ').map(k => [k, obj[k] ?? null]))
const array = (value, label) => {
  if (!Array.isArray(value)) throw new Error('EXPECTED_ARRAY ' + label)
  return value
}
const service = v => pick(v, 'serviceWid serviceName permission')
const event = v => pick(v, 'eventId eventTitle startDate startTime endTime location')

/** 供自己的浏览器连接层复用。input 是解析成对象的响应 JSON。 */
export function parsePortalResponse(id, method, input) {
  if (String(input?.errcode) !== '0') throw new Error('PORTAL_ERROR ' + id)
  const data = input.data
  if (id === 'getLoginUser') return { signedIn: Boolean(data?.userAccount && data?.personWid) }
  if (id === 'getNewsNotify') return { notificationCount: array(data, id).length }
  if (id === 'CUS_CARD_CUC_TODOTASK' && method === 'getMarkNumber') {
    if (!Number.isSafeInteger(data) || data < 0) throw new Error('INVALID_COUNT')
    return { taskBadge: data }
  }
  if (id === 'CUS_CARD_CUC_TODAYCOURSE' && ['renderData', 'getLessonCal'].includes(method)) {
    if (!data?.datas || typeof data.datas !== 'object' || Array.isArray(data.datas)) throw new Error('INVALID_CALENDAR')
    const events = Object.entries(data.datas).flatMap(([date, items]) =>
      array(items, date).map(v => ({ date, ...event(v) })))
    if (method === 'getLessonCal') return { lessonEvents: events }
    return { calendarEvents: events, periods: array(data.lessonConfig, id).map(row =>
      pick(row, 'lessonCode lessonStartTime lessonEndTime')) }
  }
  if (method !== 'renderData') return {}
  if (id === 'CUS_CARD_COURSES') {
    const obj = typeof data === 'string' ? JSON.parse(data) : data
    return { courseTasks: array(obj?.todos, id).map(row =>
      pick(row, 'id type course_id course_code course_name title end_time')) }
  }
  if (id === 'CUS_CARD_MYAPP') return { myApps: array(data?.appList, id).map(service) }
  if (id === 'CUS_CARD_CUC_ALLSERVICE') return {
    serviceSections: array(data?.serviceList, id).map(group => ({
      name: group.navName, services: array(group.datas, id).map(service)
    }))
  }
  return {}
}

/** 仅传入为本次集成新开的 EgoLite 标签页。调用会重载该页并消费该页的网络事件。 */
export async function collectPortal(page) {
  const valid = value => {
    const url = new URL(value)
    return url.origin === 'https://i.cuc.edu.cn' && url.pathname === '/Newstudent-portal/index.html'
      && ['#/', '#/apps'].includes(url.hash.split('?')[0])
  }
  const start = await page.url()
  if (!valid(start)) throw new Error('WRONG_PORTAL_PAGE 请打开融合门户首页或全部服务')
  const directory = new URL(start).hash.startsWith('#/apps')
  const result = { view: directory ? 'directory' : 'home', warnings: [] }
  await page.cdp('Network.enable', { maxTotalBufferSize: 20000000, maxResourceBufferSize: 3000000 })
  try {
    await page.events()
    await page.reload({ timeout: 22000 })
    try {
      await page.waitForFunction(isDirectory => {
        if (location.host !== 'i.cuc.edu.cn' || document.querySelector('input[type=password]')) return true
        const hits = performance.getEntriesByType('resource').filter(e => e.name.includes('/execCardMethod/'))
        const need = isDirectory ? ['CUS_CARD_CUC_ALLSERVICE'] :
          ['CUS_CARD_COURSES', 'CUS_CARD_MYAPP', 'CUS_CARD_CUC_TODAYCOURSE', 'CUS_CARD_CUC_TODOTASK']
        return need.every(id => hits.some(e => e.name.endsWith('/' + id))) &&
          performance.now() - Math.max(...hits.map(e => e.responseEnd)) > 900
      }, directory, { timeout: 14500 })
    } catch { result.warnings.push('INCOMPLETE_LOAD') }
    if (!valid(await page.url()) || await page.evaluate(() => !!document.querySelector('input[type=password]'))) {
      throw new Error('CHECK_LOGIN 需要手动登录')
    }
    const events = await page.events()
    const actions = new Map()
    const responses = []
    for (const { method, params: p } of events) {
      if (!['Network.requestWillBeSent', 'Network.responseReceived'].includes(method)) continue
      const rawUrl = p.request?.url ?? p.response?.url
      if (!rawUrl) continue
      const url = new URL(rawUrl)
      if (url.origin !== 'https://i.cuc.edu.cn') continue
      const match = url.pathname.match(/^\/execCardMethod\/[^/]+\/([^/]+)$/)
      const id = match ? match[1] : url.pathname.split('/').pop()
      if (match ? !cards.has(id) : !['/getLoginUser', '/userNotify/getNewsNotify'].includes(url.pathname)) continue
      if (method === 'Network.requestWillBeSent') {
        if (match) {
          try { actions.set(p.requestId, JSON.parse(p.request.postData).method) }
          catch { result.warnings.push('NO_METHOD ' + id) }
        }
      } else if (['XHR', 'Fetch'].includes(p.type)) {
        responses.push({ id, requestId: p.requestId, status: p.response.status })
      }
    }
    for (const { id, requestId, status } of responses) {
      const action = actions.get(requestId)
      if (cards.has(id) && !['getMarkNumber', 'renderData', 'getLessonCal'].includes(action)) continue
      if (status !== 200) { result.warnings.push('HTTP_' + status + ' ' + id); continue }
      try {
        const b = await page.cdp('Network.getResponseBody', { requestId })
        const json = JSON.parse(b.base64Encoded ? Buffer.from(b.body, 'base64').toString('utf8') : b.body)
        Object.assign(result, parsePortalResponse(id, action, json))
      } catch { result.warnings.push('UNREADABLE ' + id) }
    }
    if (result.signedIn !== true) throw new Error('CHECK_LOGIN 未确认当前账号')
    const expected = directory ? ['serviceSections'] : ['courseTasks', 'myApps', 'calendarEvents', 'taskBadge']
    for (const key of expected) if (!(key in result)) result.warnings.push('MISSING ' + key)
    return result
  } finally {
    await page.cdp('Network.disable').catch(() => {})
  }
}
