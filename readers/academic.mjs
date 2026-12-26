/**
 * 在当前账号已打开的本科教务页面中调用。保持自包含，便于传入 page.evaluate。
 * 不接收学号、原始请求、任意 URL 或凭据。学分按教务“学业完成查询”口径读取。
 */
export async function readAcademic(options = {}) {
  const { part = 'progress', planIndex, groupId, pageNumber = 1, week } = options
  const origin = 'https://bkjw.cuc.edu.cn'
  if (globalThis.location?.origin !== origin) throw new Error('WRONG_ORIGIN 请先打开本科生教务')
  const base = origin + '/dtjwapp/sys/'
  const progress = 'xywccx/modules/xywccx/'
  const schedule = 'wdkb/modules/xskcb/'
  const slots = 'wdkb/modules/jshkcb/'
  const safeInt = n => Number.isSafeInteger(n) && n > 0
  const required = (v, name) => {
    if (v == null || String(v).trim() === '') throw new Error('MISSING_FIELD ' + name)
    return v
  }
  const number = (v, name) => {
    const n = Number(required(v, name))
    if (!Number.isFinite(n)) throw new Error('INVALID_NUMBER ' + name)
    return n
  }
  const pick = (row, fields) => Object.fromEntries(fields.split(' ').map(k => [k, row[k] ?? null]))
  const project = (rows, fields) => rows.map(r => pick(r, fields))
  const one = (rows, name) => {
    if (rows.length !== 1) throw new Error('EXPECTED_SINGLE_ROW ' + name)
    return rows[0]
  }
  const choose = (rows, listPart = 'plans') => {
    if (!rows.length) throw new Error('NO_PLAN 当前账号没有可读的方案')
    if (rows.length !== 1 && planIndex == null) throw new Error('MULTIPLE_PLANS 请先读取 ' + listPart + '，再指定 planIndex')
    const index = planIndex ?? 0
    if (!Number.isSafeInteger(index) || index < 0 || !rows[index]) throw new Error('INVALID_PLAN_INDEX')
    return rows[index]
  }
  async function post(prefix, key, fields = {}) {
    const params = new URLSearchParams()
    for (const [k, v] of Object.entries(fields)) params.set(k, String(required(v, k)))
    const res = await fetch(base + prefix + key + '.do', {
      method: 'POST', credentials: 'same-origin', redirect: 'manual', cache: 'no-store',
      signal: AbortSignal.timeout(15000),
      headers: { Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest',
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8' },
      body: params.toString() || undefined
    })
    if ((part === 'status' || options.client === true) && res.status === 403) throw new Error('ACCESS_DENIED')
    if (res.type === 'opaqueredirect' || [401, 403].includes(res.status)) throw new Error('CHECK_LOGIN ' + key)
    if (!res.ok) throw new Error('HTTP_' + res.status + ' ' + key)
    let obj
    try { obj = await res.json() } catch { throw new Error('EXPECTED_JSON 请检查登录状态 ' + key) }
    if (obj?.loginURL) throw new Error('CHECK_LOGIN ' + key)
    if (String(obj?.code) !== '0') throw new Error('BUSINESS_ERROR ' + key)
    const table = obj.datas?.[key]
    if (!Array.isArray(table?.rows)) throw new Error('NO_ROWS_FIELD ' + key)
    if (table.totalSize != null && Number(table.totalSize) > table.rows.length && !fields.pageNumber) {
      throw new Error('PARTIAL_RESULT 请核对分页 ' + key)
    }
    return table
  }
  const rows = async (...args) => (await post(...args)).rows
  // Parallelize independent reads only after term / scope validation. Drain
  // both requests before propagating a failure to the shared WebView.
  async function pair(left, right) {
    if (options.client !== true) return [await left(), await right()]
    const both = await Promise.allSettled([left(), right()])
    const errors = both.filter(r => r.status === 'rejected').map(r => r.reason)
    if (errors.length) throw errors.find(e => e?.message?.startsWith('HTTP_429')) ?? errors[0]
    return both.map(r => r.value)
  }
  const getTerm = async (prefix, name = 'dqxnxq') => {
    const t = one(await rows(prefix, name), name)
    return { id: required(t.DM, 'DM'), year: t.XNDM, semester: t.XQDM, label: t.MC }
  }

  if (part === 'status') {
    // Validate the term without collecting the student's timetable or profile.
    const term = await getTerm(slots)
    if (!['string', 'number'].includes(typeof term.id)) throw new Error('INVALID_TERM')
    return { status: 'ready' }
  }
  if (part === 'exams') {
    const examModule = 'studentWdksapApp/modules/wdksap/'
    const term = await getTerm(examModule)
    const records = await rows('studentWdksapApp/WdksapController/', 'cxxsksap', {
      requestParamStr: JSON.stringify({ XNXQDM: term.id })
    })
    const exams = project(records, 'XNXQDM KCH KCM KSMC KSLXDM_DISPLAY KSRQ KSSJMS JXLDM_DISPLAY JASMC ZWH SFAPSJ_DISPLAY')
    if (options.includePending !== true) return { term, exams }

    // “安排中”和“已选课未安排”是不同栏目。批次号只从本次汇总中取得。
    const warnings = []
    const query = { XNXQDM: term.id }
    const count = v => {
      if (!['string', 'number'].includes(typeof v) || !/^\d+$/.test(String(v)) ||
          !Number.isSafeInteger(Number(v))) throw new Error('INVALID_COUNT')
      return Number(v)
    }
    const optional = async (label, read) => {
      try { return await read() }
      catch (err) {
        const code = err.message?.split(' ')[0]
        if (code === 'HTTP_429' || code === 'CHECK_LOGIN' || code === 'EXPECTED_JSON' || code === 'ACCESS_DENIED') throw err
        warnings.push(label + ' ' + (/^[A-Z_0-9]+$/.test(code) ? code : 'READ_FAILED'))
        return null
      }
    }
    let batches = []
    const examSummary = await optional('examSummary', async () => {
      const stats = await rows(examModule, 'cxwapdksrwtj', query)
      const summary = stats.map(row => ({
        KSMC: row.KSMC ?? null, YAPKSKC: count(row.YAPKSKC), WAPKSKC: count(row.WAPKSKC)
      }))
      if (stats.every(row => row.KSDM)) batches = [...new Set(stats.map(row => row.KSDM))]
      return summary
    })
    const pendingExams = await optional('pendingExams', async () => {
      const pending = []
      const pageSize = 100
      let budget = 10
      for (const batch of batches.length ? batches : [null]) {
        const fields = batch ? { ...query, KSDM: batch } : query
        let received = 0
        let total = null
        for (let pageNumber = 1; ; pageNumber++) {
          if (budget-- <= 0) throw new Error('PARTIAL_RESULT')
          const page = await post(examModule, 'cxwapdksrw', { ...fields, pageSize, pageNumber })
          if (page.totalSize != null && Number(page.totalSize) >= 0) total = count(page.totalSize)
          if (page.rows.some(row => !row?.KCH && !row?.KCM)) throw new Error('MISSING_FIELD')
          received += page.rows.length
          pending.push(...project(page.rows, 'KCH KCM KSMC KXH SKJS ZJJSXM XF KSFSDM_DISPLAY TSYYDM_DISPLAY'))
          if (total !== null && received === total) break
          if (total === null && page.rows.length < pageSize) break
          if (!page.rows.length || (total !== null && received > total)) throw new Error('PARTIAL_RESULT')
        }
      }
      if (examSummary?.length && examSummary.reduce((n, r) => n + r.WAPKSKC, 0) !== pending.length) {
        throw new Error('COUNT_MISMATCH')
      }
      return pending
    })
    if (examSummary?.length && examSummary.reduce((n, r) => n + r.YAPKSKC, 0) !== exams.length) {
      warnings.push('exams COUNT_MISMATCH')
    }
    return { term, exams, pendingExams, examSummary, warnings }
  }
  if (part === 'timetable') {
    const term = await getTerm(slots)
    const year = { XN: term.year, XQ: term.semester }
    const calendar = one(await rows(schedule, 'cxxljc', year), 'cxxljc')
    let selectedWeek = week
    if (week === 'current') {
      const now = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Asia/Shanghai' }).format(new Date())
      const current = one(await rows(slots, 'dqzc', { ...year, RQ: now }), 'dqzc')
      selectedWeek = number(current.ZC, 'ZC')
    }
    if (selectedWeek != null && !safeInt(selectedWeek)) throw new Error('INVALID_WEEK')
    const form = { XNXQDM: term.id }
    if (selectedWeek != null) form.SKZC = selectedWeek
    const [classes, changes] = await pair(
      () => rows(schedule, 'cxxszhxqkb', form), () => rows(schedule, 'xsdkkc', form))
    const [unscheduled, periods] = await pair(
      () => rows(schedule, 'xswpkc', form), () => rows(slots, 'cxjcdysj'))
    const fields = 'XNXQDM KCH KCM JXBID KBID KXH SKXQ SKXQ_DISPLAY KSJC JSJC SKZC ZCMC SKJS JXLDM_DISPLAY JASMC ISTK ISTK_DISPLAY XF'
    const changeFields = 'KCH KCM JXBID KBID TKLXDM SKXQ KSJC JSJC SKZC JASMC YSKJS XSKXQ XKSJC XJSJC XSKZC XJASMC XSKJS'
    // Keep the school's resolved week even if the secondary term request fails.
    const extra = {}
    if (options.includeTerm && selectedWeek != null) {
      try {
        const scope = { XNXQDM: term.id }
        await pair(
          async () => { extra.termClasses = project(await rows(schedule, 'cxxszhxqkb', scope), fields) },
          async () => { extra.termChanges = project(await rows(schedule, 'xsdkkc', scope), changeFields) })
      } catch (err) {
        if (err?.message?.startsWith('HTTP_429')) throw err
        if (!extra.termClasses) delete extra.termChanges
        extra.warnings = ['TERM_PARTIAL']
      }
    }
    return {
      ...extra,
      term, week: selectedWeek ?? null, calendar: pick(calendar, 'XQKSRQ ZJXZC ZZC'),
      periods: project(periods, 'DM MC KSSJ JSSJ'),
      classes: project(classes, fields),
      changes: project(changes, changeFields),
      unscheduledCount: unscheduled.length
    }
  }

  if (part === 'plans' || part === 'curriculum') {
    const plans = await rows('xsfacx/modules/pyfacxepg/', 'grpyfacx')
    if (part === 'plans') return project(plans, 'PYFAMC XDLXDM_DISPLAY ZYDM_DISPLAY XZNJ_DISPLAY ZSYQXF')
    const plan = choose(plans)
    const get = key => rows('jwpubapp/modules/pyfa/', key, { PYFADM: plan.PYFADM })
    const info = one(await get('qxpyfacx'), 'qxpyfacx')
    const groups = await get('kzcx')
    const courses = await get('kzkccx')
    return {
      plan: pick(info, 'PYFAMC NJDM_DISPLAY ZYDM_DISPLAY XZNX XWDM_DISPLAY ZSYQXF PYMB XDYQ'),
      groups: project(groups, 'KZH FKZH KZM KZLXDM_DISPLAY ZSXDMS ZSXDXF ZDXDXF ZSWCKZS KCXZDM_DISPLAY KCLBDM_DISPLAY XDYQ'),
      courses: project(courses, 'KZH KZM KCH KCM XF XS KCXZDM_DISPLAY XNXQ_DISPLAY XDXQ KKDWDM_DISPLAY')
    }
  }

  if (!['progress', 'groups', 'group', 'auditPlans', 'audit'].includes(part)) throw new Error('UNKNOWN_PART')
  const hasId = v => (typeof v === 'string' && v.trim() !== '') || Number.isSafeInteger(v)
  const sameId = (a, b) => hasId(a) && hasId(b) && String(a) === String(b)
  if (part === 'group' && (!safeInt(pageNumber) || !hasId(groupId))) throw new Error('NEED_GROUP_AND_PAGE')
  const query = (key, fields) => rows(progress, key, fields)
  const checks = await query('cxxsscfa', { SCLBDM: '04' })
  const myPlans = await query('grpyfacx')
  // 两个模块各有自己的 grpyfacx。审核索引只取本模块的原始顺序，不按名称或行号关联审核记录。
  const matches = plan => checks.filter(c => sameId(c.XH, plan.XH) && sameId(c.PYFADM, plan.PYFADM))
  const nameOf = (plan, state) => state?.PYFAMC ?? plan.PYFAMC ?? null
  // XZNJ、ZYDM 来自本模块的个人方案，不以毕业年级或方案名推断。
  const planInfo = plan => ({
    year: hasId(plan.XZNJ) ? plan.XZNJ : null,
    majorCode: hasId(plan.ZYDM) ? plan.ZYDM : null,
    planType: hasId(plan.XDLXDM_DISPLAY) ? plan.XDLXDM_DISPLAY : null
  })
  if (new Set(myPlans.map(p => p.XH).filter(hasId).map(String)).size > 1) throw new Error('ACCOUNT_MISMATCH')
  if (part === 'auditPlans') return myPlans.map((plan, planIndex) => {
    const found = matches(plan)
    const state = found.length === 1 ? found[0] : null
    return { planIndex, plan: nameOf(plan, state), ...planInfo(plan),
      available: hasId(state?.BYNJDM) && hasId(state?.SCLBDM) }
  })
  const plan = choose(myPlans, 'auditPlans')
  const state = one(matches(plan), 'cxxsscfa')
  if (options.expectedPlan != null && options.expectedPlan !== nameOf(plan, state)) throw new Error('PLAN_CHANGED')
  const ctx = pick(state, 'XH PYFADM BYNJDM SCLBDM')
  const checkScope = (records, key) => {
    if (records.some(row => ['XH', 'PYFADM'].some(k => row[k] != null && !sameId(row[k], ctx[k])))) {
      throw new Error('PLAN_MISMATCH ' + key)
    }
  }
  const scopedTable = async (key, extra) => {
    const table = await post(progress, key, { ...ctx, ...extra })
    checkScope(table.rows, key)
    return table
  }
  const scoped = async (key, extra) => (await scopedTable(key, extra)).rows
  const current = await getTerm(progress, 'cxdqxnxq')
  const selectedValue = async group => {
    const params = { XNXQDM: current.id }
    if (group) Object.assign(params, pick(group, 'KZH KZLXDM'))
    return one(await scoped('cxfakzyxxfgj', params), 'cxfakzyxxfgj').XKXF
  }
  const audit = part === 'audit'
  const warnings = new Set()
  // 0 是有效值。审核快照中的缺项、非法数字保留为未知，不用其他组的值填补。
  const metric = (v, key, issues) => {
    if (v == null || (typeof v === 'string' && !v.trim())) return null
    const n = typeof v === 'string' && /^(?:\d+\.?\d*|\.\d+)$/.test(v.trim()) ? Number(v) : v
    // 学分可有小数，课程门数和课程组数只能是非负整数。
    if (Number.isFinite(n) && n >= 0 && (key.endsWith('XF') || Number.isSafeInteger(n))) return n
    const issue = 'INVALID_' + key
    issues?.push(issue)
    warnings.add(issue)
    return null
  }
  let summary
  if (part === 'progress' || audit) {
    const total = one(await scoped('cxscfa'), 'cxscfa')
    const read = audit ? metric : number
    const needed = read(total.YQXF, 'YQXF')
    const earned = read(total.WCXF, 'WCXF')
    const enrolled = read(await selectedValue(), 'XKXF')
    const reference = audit ? metric(plan.YWCXF, 'YWCXF') : plan.YWCXF
    summary = { plan: nameOf(plan, state), term: current.id, needed, earned, enrolled,
      remaining: needed == null || earned == null ? null : Math.max(0, needed - earned),
      planValueDiffers: audit && (reference == null || earned == null) ? null : reference != null && Number(reference) !== earned }
    if (!audit) return summary
    if ([needed, earned, enrolled].includes(null)) warnings.add('INCOMPLETE_TOTALS')
  }
  const selection = await getTerm(progress, 'cxxkxnxq')
  const groups = await scoped('cxscfakz', { XNXQDM: selection.id })
  if (audit) {
    // 使用行下标连接节点，原始 KZH 和 FKZH 保持原类型、前导零和返回顺序。
    const lookup = new Map()
    const nodes = groups.map((row, i) => {
      const node = pick(row, 'KZH FKZH KZM KZLXDM KCXZDM_DISPLAY SFTG')
      node.issues = []
      for (const k of ['YQXF', 'WCXF', 'YQWCKZS', 'WCKZS', 'YQMS', 'WCMS', 'KXKCS']) {
        node[k] = metric(row[k], k, node.issues)
      }
      if (hasId(row.KZH)) {
        const key = String(row.KZH)
        lookup.set(key, lookup.has(key) ? null : i)
      }
      return { ...node, parentIndex: null, childIndexes: [], depth: 0 }
    })
    if (options.includeRules === true && nodes.length) {
      // 只查审核记录对应的组定义。定义中可能有未进入审核的备选组，不补入审核树。
      for (const node of nodes) node.rule = null
      let definitions
      try {
        const records = await rows('jwpubapp/modules/pyfa/', 'kzcx', { PYFADM: ctx.PYFADM })
        checkScope(records, 'kzcx')
        definitions = records
      } catch (err) {
        const code = err?.message?.split(' ')[0]
        if (code === 'HTTP_429' || code === 'CHECK_LOGIN' || code === 'EXPECTED_JSON') throw err
        warnings.add(code === 'PLAN_MISMATCH' ? 'RULE_PLAN_MISMATCH' : 'RULES_READ_FAILED')
      }
      if (definitions) {
        const byId = new Map()
        for (const row of definitions) {
          if (!hasId(row.KZH)) continue
          const key = String(row.KZH)
          byId.set(key, byId.has(key) ? null : row)
        }
        for (const node of nodes) {
          const key = String(node.KZH)
          const row = hasId(node.KZH) ? byId.get(key) : undefined
          if (row === undefined) node.issues.push('MISSING_RULE')
          else if (row === null || lookup.get(key) === null) node.issues.push('DUPLICATE_RULE')
          else if (typeof row.KZM !== 'string' || !row.KZM.trim() || row.KZM !== node.KZM) node.issues.push('RULE_NAME_MISMATCH')
          else {
            // XDYQ 可能是跨模块组合条件，原文保留，不能凭门数、学分或子组数替学校判定达标。
            const rule = node.rule = {
              XDYQ: typeof row.XDYQ === 'string' ? row.XDYQ : null,
              KZLXDM_DISPLAY: typeof row.KZLXDM_DISPLAY === 'string' ? row.KZLXDM_DISPLAY : null
            }
            for (const k of ['ZSXDMS', 'ZSXDXF', 'ZDXDXF', 'ZSWCKZS']) {
              rule[k] = metric(row[k], k, node.issues)
            }
            for (const [actual, defined] of [['YQMS', 'ZSXDMS'], ['YQXF', 'ZSXDXF'], ['YQWCKZS', 'ZSWCKZS']]) {
              if (node[actual] != null && rule[defined] != null && node[actual] !== rule[defined]) {
                node.issues.push('RULE_MISMATCH_' + actual)
              }
            }
          }
        }
      }
    }
    for (const node of nodes) {
      if (!hasId(node.KZH)) node.issues.push('MISSING_ID')
      else if (lookup.get(String(node.KZH)) === null) node.issues.push('DUPLICATE_ID')
      // 学业完成查询以 -1 标记顶层。0 仍可作为有效的父组号。
      if (node.FKZH == null || String(node.FKZH).trim() === '' || sameId(node.FKZH, '-1')) continue
      const parent = hasId(node.FKZH) ? lookup.get(String(node.FKZH)) : undefined
      if (parent == null) node.issues.push(parent === null ? 'AMBIGUOUS_PARENT' : 'MISSING_PARENT')
      else node.parentIndex = parent
    }
    // 迭代走父链。环中的每条父边都断开，整棵树可遍历且不丢失挂在环外的课程组。
    const visited = new Set()
    for (let i = 0; i < nodes.length; i++) {
      if (visited.has(i)) continue
      const path = new Set()
      let next = i
      while (next !== null && !visited.has(next) && !path.has(next)) {
        path.add(next)
        next = nodes[next].parentIndex
      }
      while (path.has(next) && nodes[next].parentIndex !== null) {
        const node = nodes[next]
        next = node.parentIndex
        node.parentIndex = null
        node.issues.push('PARENT_CYCLE')
      }
      for (const index of path) visited.add(index)
    }
    const roots = []
    nodes.forEach((node, i) => {
      if (node.parentIndex === null) roots.push(i)
      else nodes[node.parentIndex].childIndexes.push(i)
      for (const issue of node.issues) warnings.add(issue)
    })
    const queue = [...roots]
    for (const i of queue) {
      for (const child of nodes[i].childIndexes) {
        nodes[child].depth = nodes[i].depth + 1
        queue.push(child)
      }
    }
    if (!nodes.length) warnings.add('NO_GROUPS')
    return { schema: 'cuc-audit/1', ...summary, planIndex: planIndex ?? 0, ...planInfo(plan), selectionTerm: selection.id,
      groups: nodes, roots, warnings: [...warnings] }
  }
  if (part === 'groups') {
    return { term: current.id, selectionTerm: selection.id,
      groups: project(groups, 'KZH FKZH KZM KZLXDM KCXZDM_DISPLAY YQXF WCXF SFTG YQWCKZS WCKZS') }
  }
  const group = one(groups.filter(g => sameId(g.KZH, groupId)), 'groupId')
  const table = await scopedTable('cxscfakzkchxkqkx', {
    KZH: group.KZH, '*order': '+SFTG', pageSize: 10, pageNumber
  })
  const map = { '1': '通过', '2': '未修读', '4': '已选课' }
  const courses = table.rows.map(c => ({
    ...pick(c, 'KCH KCM XF XS KCXZDM_DISPLAY XNXQDM XNXQDM_DISPLAY SFTG SFTG_DISPLAY'),
    status: c.SFTG_DISPLAY && !/^\d+$/.test(c.SFTG_DISPLAY) ? c.SFTG_DISPLAY : map[c.SFTG] ?? '待核对'
  }))
  const size = Number(table.totalSize)
  return { group: group.KZM, term: current.id, enrolled: number(await selectedValue(group), 'XKXF'), pageNumber,
    total: table.totalSize != null && size >= 0 ? size : null, courses }
}
