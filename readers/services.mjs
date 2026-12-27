/**
 * On-demand campus tools. Run only in the corresponding school page after CAS.
 * No cookies, session parameters, card numbers, raw HTML or action links are returned.
 */
export async function readService(query = {}) {
  const { part } = query
  const routes = {
    rooms: ['workflow.cuc.edu.cn', '/reservation/fe/site/special/special', 'date'],
    labs: ['lemdsys.cuc.edu.cn', '/App/model/LabOpen/lablist.html', 'keyword', 'previous'],
    balance: ['pcard.cuc.edu.cn', '/servicehall/casClient/login'],
    transactions: ['pcard.cuc.edu.cn', '/servicehall/ykt/query', 'days', 'complete']
  }
  if (!Object.hasOwn(routes, part)) throw new Error('UNKNOWN_PART')
  const [host, path, ...allowed] = routes[part]
  if (Object.keys(query).some(k => k !== 'part' && !allowed.includes(k))) throw new Error('UNSUPPORTED_PARAMETER')
  if (globalThis.location?.origin !== 'https://' + host || location.pathname !== path) throw new Error('WRONG_ORIGIN')
  const ensure = (ok, code = 'INVALID_SERVICE_RESULT') => {
    if (!ok) throw new Error(code)
  }
  const realDate = value => {
    if (typeof value !== 'string' || !/^20\d\d-\d\d-\d\d$/.test(value)) return false
    const millis = Date.parse(value + 'T00:00:00Z')
    return Number.isFinite(millis) && new Date(millis).toISOString().slice(0, 10) === value
  }
  const wait = async predicate => {
    const until = Date.now() + 13000
    do {
      if (document.querySelector('input[type=password]')) throw new Error('CHECK_LOGIN')
      if (predicate()) return
      await new Promise(resolve => setTimeout(resolve, 150))
    } while (Date.now() < until)
    throw new Error('PAGE_TIMEOUT')
  }
  const text = node => node?.innerText?.trim() ?? ''
  const all = (root, selector) => [...root.querySelectorAll(selector)]

  if (part === 'rooms') {
    const { date } = query
    ensure(new URLSearchParams(location.search).get('id') === '33', 'WRONG_ORIGIN')
    ensure(realDate(date), 'INVALID_DATE')
    const get = async suffix => {
      const response = await fetch('https://' + host + '/reservation/' + suffix, {
        method: 'GET', credentials: 'same-origin', redirect: 'manual', cache: 'no-store',
        signal: AbortSignal.timeout(12000), headers: { Accept: 'application/json' }
      })
      if (response.status === 401 || response.type === 'opaqueredirect' ||
          response.headers.get('content-type')?.includes('text/html')) throw new Error('CHECK_LOGIN')
      if (response.status === 403) throw new Error('ACCESS_DENIED')
      if (!response.ok) throw new Error('HTTP_' + response.status)
      const json = await response.json()
      ensure(json?.e === 'OK' && json?.d != null, 'ROOM_QUERY_FAILED')
      return json.d
    }
    // Topic 33 is the official classroom lending directory, not a room ID supplied by the caller.
    const directory = await get('api/topic/resource-list?id=33&p=1&pageSize=10')
    const groups = directory.resources
    ensure(Array.isArray(groups) && groups.length > 0 && groups.length <= 10 &&
      Number(directory.page) === 1 && directory.total === groups.length &&
      groups.every(g => Number.isSafeInteger(g?.id) && g.id > 0 &&
        typeof g.name === 'string' && g.name.startsWith('教室借用')) &&
      new Set(groups.map(g => g.id)).size === groups.length, 'INVALID_ROOM_LIST')
    const result = []
    const range = encodeURIComponent(JSON.stringify({ start_date: date, end_date: date }))
    for (const group of groups) {
      const data = await get('site/resource/calendar?id=' + group.id + '&collective=0&date=' + range)
      // Some campus services fall back to their first open date. Never substitute it.
      ensure(Array.isArray(data.day) && data.day.length === 1 && data.day[0] === date &&
        data.data && Object.hasOwn(data.data, date), 'ROOM_DATE_MISMATCH')
      const byRoom = data.data[date]
      const slots = data.time
      const validIds = rows => Array.isArray(rows) && rows.every(r => Number.isSafeInteger(r?.id) && r.id > 0) &&
        new Set(rows.map(r => r.id)).size === rows.length
      ensure(validIds(slots) && validIds(data.resource) && byRoom && slots.length > 0 &&
        data.resource.length > 0 && Object.keys(byRoom).length === data.resource.length, 'INVALID_ROOM_GRID')
      const times = slots.map(s => {
        const toMinutes = str => {
          ensure(typeof str === 'string' && /^(?:[01]\d|2[0-3]):[0-5]\d:00$/.test(str), 'INVALID_ROOM_TIME')
          return Number(str.slice(0, 2)) * 60 + Number(str.slice(3, 5))
        }
        const start = toMinutes(s.start_time), end = toMinutes(s.end_time)
        ensure(end > start && s.str_time === s.start_time.slice(0, 5) + '-' + s.end_time.slice(0, 5), 'INVALID_ROOM_TIME')
        return [start, end]
      })
      ensure(times.every(([s], i) => !i || s >= times[i - 1][1]), 'INVALID_ROOM_TIME')
      const rooms = data.resource.map(r => {
        const grid = byRoom[r.id]
        ensure(grid && typeof r.name === 'string' && r.name.trim() &&
          Object.keys(grid).length === times.length, 'INVALID_ROOM_GRID')
        const available = []
        for (const [i, slot] of slots.entries()) {
          const cell = grid[slot.id]
          ensure(Number.isSafeInteger(cell?.status), 'INVALID_ROOM_CELL')
          // Only the explicit "可预约" combination is known to indicate availability.
          // An occupied, read-only or unknown cell is never promoted to free.
          if (cell.status === 0 && cell.read_only === false && Number.isSafeInteger(cell.num) && cell.num > 0 &&
              Number.isSafeInteger(cell.total) && cell.total > 0 && Number.isSafeInteger(cell.amount) &&
              cell.amount >= 0 && cell.amount < cell.total) available.push(i)
        }
        const match = r.name.trim().match(/^(.+?)@座位数量\s*(\d+)$/)
        return { name: match ? match[1].trim() : r.name.trim(), seats: match ? Number(match[2]) : null, available }
      })
      result.push({ group: group.name, times, rooms })
    }
    return { date, groups: result }
  }

  if (part === 'labs') {
    const { keyword = '', previous = 0 } = query
    ensure(typeof keyword === 'string' && keyword.length <= 60 && !/[\u0000-\u001f]/.test(keyword) &&
      Number.isSafeInteger(previous) && previous >= 0, 'INVALID_LAB_QUERY')
    const rows = () => all(document, '#devlist > li.kg .wdyy_box')
    const footer = () => text(document.querySelector('#devlist .layui-flow-more'))
    const ready = () => ['加载更多', '没有更多了'].includes(footer()) &&
      rows().every(el => text(el.querySelector('h2 span')))
    await wait(ready)
    const input = document.querySelector('#txtkey')
    ensure(input && typeof input.value === 'string')
    if (previous > 0) {
      // Only a user asking for the next page can trigger a read on this listing.
      const next = document.querySelector('#devlist .layui-flow-more cite')
      ensure(input.value === keyword && rows().length === previous && text(next) === '加载更多', 'STALE_LIST')
      next.click()
      await wait(() => ready() && (rows().length > previous || footer() === '没有更多了'))
    } else if (input.value !== keyword) {
      const search = document.querySelector('#search')
      ensure(text(search) === '搜索' && search.tagName === 'A' && !search.closest('form'))
      const old = document.querySelector('#devlist .layui-flow-more')
      input.value = keyword
      input.dispatchEvent(new Event('input', { bubbles: true }))
      search.click()
      await wait(() => !old.isConnected && ready())
    }
    const ids = new Set()
    const labs = rows().map(el => {
      const title = el.querySelector('h2')
      const name = title.firstChild?.nodeType === 3 ? title.firstChild.textContent.trim() : ''
      const daily = text(title.querySelector('span'))
      const link = all(el.parentElement, '.kg_box a').find(a => a.textContent.trim() === '详情')
      ensure(name && daily && daily.length <= 32 && link && link.origin === location.origin &&
        link.pathname === '/App/model/LabOpen/Lab_detail.html', 'INVALID_LAB')
      const params = new URL(link.href).searchParams
      const id = params.get('SYSBH')
      ensure(/^[0-9]{1,20}$/.test(id) && params.get('opentype') === '1' && !ids.has(id), 'INVALID_LAB')
      ids.add(id)
      // The generic "已开放" flag is not an indication of availability TODAY.
      return { id, name, address: text(el.querySelector('.sysdz')), daily }
    })
    ensure(!previous || labs.length >= previous, 'STALE_LIST')
    return { labs, more: footer() === '加载更多' }
  }

  // Read only what the card portal renders. Never call account APIs with a
  // supplied user identifier, or return any card number, user or payment URL.
  const cents = str => {
    const m = /^([+-]?)(\d+)(?:\.(\d{1,2}))?$/.exec(str)
    ensure(m, 'INVALID_AMOUNT')
    const value = Number(m[2]) * 100 + Number((m[3] ?? '').padEnd(2, '0'))
    ensure(Number.isSafeInteger(value), 'INVALID_AMOUNT')
    return m[1] === '-' ? -value : value
  }
  if (part === 'balance') {
    await wait(() => all(document, '.card1').some(e => /卡余额[：:]\s*[¥￥]\s*-?\d/.test(text(e))))
    const cards = all(document, '.card1').filter(e => text(e).includes('卡余额'))
    ensure(cards.length === 1, 'AMBIGUOUS_CARD')
    const value = text(cards[0])
    const match = /卡余额[：:]\s*[¥￥]\s*(-?\d+(?:\.\d{1,2})?)(?=\s|元|$)/.exec(value)
    ensure(match, 'INVALID_AMOUNT')
    const status = /账户状态[：:\s]*(正常|挂失|冻结|注销|停用|异常)/.exec(value)?.[1] ?? null
    return { cents: cents(match[1]), status }
  }

  ensure(new URLSearchParams(location.search).get('code') === '5', 'WRONG_ORIGIN')
  const { days, complete = false } = query
  ensure((days === undefined || [1, 7, 30].includes(days)) && typeof complete === 'boolean', 'INVALID_CARD_QUERY')
  const field = selector => document.querySelector(selector)?.value?.trim()
  const records = () => all(document, 'table.result tr.aslist')
  const noRows = () => document.querySelector('#noData')?.getClientRects().length > 0
  const pageNumber = () => /^第\s*(\d+)\s*\/\s*(\d+)\s*页$/.exec(field('#showPage'))
  const count = () => Number(/^共\s*(\d+)\s*条$/.exec(field('#showTotal'))?.[1])
  const ready = () => records().length > 0 && pageNumber() || noRows() && count() === 0
  await wait(ready)

  // The school updates these controls only after replacing the table. An
  // empty result can be followed by another empty result with the same label.
  const update = async button => {
    const marker = document.querySelector('#showPage')
    ensure(marker && button?.tagName === 'INPUT' && !button.disabled && !button.closest('form'),
      'INVALID_CARD_QUERY')
    const before = records()[0]
    let changed = false
    const observer = new MutationObserver(() => { changed = true })
    observer.observe(marker, { attributes: true, attributeFilter: ['value'] })
    try {
      button.click()
      await wait(() => (changed || !marker.isConnected) && !before?.isConnected && ready())
    } finally { observer.disconnect() }
  }
  const end = field('#endtime')
  let start = field('#starttime')
  ensure(realDate(start) && realDate(end) && start <= end, 'INVALID_DATE')
  if (days !== undefined) {
    // Anchor the inclusive range to the date shown by the card site.
    const since = new Date(Date.parse(end + 'T00:00:00Z') - (days - 1) * 86400000).toISOString().slice(0, 10)
    if (since !== start) {
      const input = document.querySelector('#starttime')
      const button = document.querySelector('#querybtn')
      ensure(input?.type === 'date' && !input.disabled && !input.readOnly &&
        button?.value === '查询' && button.type === 'submit', 'INVALID_CARD_QUERY')
      input.value = since
      input.dispatchEvent(new Event('input', { bubbles: true }))
      await update(button)
      start = since
    }
  }

  const total = count(), pages = Number(pageNumber()?.[2])
  ensure(Number.isSafeInteger(total) && total >= 0, 'INVALID_TRANSACTION_PAGE')
  const items = []
  const canExpand = pages > 1 && pages <= 5
  const limit = complete && canExpand ? pages : 1
  for (let page = 1; page <= limit; page++) {
    if (page > 1) {
      const next = all(document, 'input[type=button]').filter(b => b.value === '下一页' && b.getClientRects().length)
      ensure(next.length === 1, 'INVALID_TRANSACTION_PAGE')
      await update(next[0])
    }
    const headers = all(document, 'table.result th').map(text)
    ensure(headers.join('|') === '商户名称|交易金额（元）|交易时间|交易事件', 'INVALID_TRANSACTION_COLUMNS')
    ensure(start === field('#starttime') && end === field('#endtime'), 'INVALID_DATE')
    const rows = records()
    if (!rows.length && noRows() && total === 0) return { start, end, total, items }
    const number = pageNumber()
    ensure(Number(number?.[1]) === page && Number(number?.[2]) === pages &&
      Number.isSafeInteger(pages) && pages >= page && count() === total && rows.length > 0,
    'INVALID_TRANSACTION_PAGE')
    for (const row of rows) {
      const cells = all(row, 'td').map(text)
      const [merchant, amount, time, event] = cells
      const day = time?.slice(0, 10)
      ensure(cells.length === 4 && merchant && event && realDate(day) && day >= start && day <= end &&
        /^(?:20\d\d-\d\d-\d\d) (?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d$/.test(time), 'INVALID_TRANSACTION')
      items.push({ merchant, cents: cents(amount), time, event })
    }
    ensure(total >= items.length && (page === pages) === (total === items.length), 'INVALID_TRANSACTION_PAGE')
  }
  return { start, end, total, items, canExpand: canExpand && items.length < total }
}
