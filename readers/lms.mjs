/**
 * 传给本人已登录的畅课页 page.evaluate。待办与本人课程目录分别校验范围。
 * 自包含，不依赖外部闭包，不读取试题、提交记录、个人分数或附件内容。
 */
export async function readLms(options = {}) {
  const origin = 'https://courses.cuc.edu.cn'
  if (globalThis.location?.origin !== origin) throw new Error('WRONG_ORIGIN 请先打开畅课')
  const { part = 'tasks', task: target } = options
  const validId = id => typeof id === 'string' ? /^[1-9]\d{0,19}$/.test(id) : Number.isSafeInteger(id) && id > 0
  const sections = ['resources', 'homeworks', 'attendance', 'grading']
  if (!['status', 'tasks', 'detail', 'courses', 'course', 'book', 'bulletins', 'learning', ...sections].includes(part)) throw new Error('UNKNOWN_PART')
  if (part === 'detail' && (!validId(target?.id) || !validId(target?.course_id) ||
      !['homework', 'exam'].includes(target?.type))) throw new Error('INVALID_TASK')

  // A rate limit or expired session stops the entire batch. Never start a
  // follow-up request from a different worker after a terminal response.
  let stopped
  function stop(error) {
    if (!stopped || error.message === 'HTTP_429') stopped = error
    throw stopped
  }
  async function get(path) {
    if (stopped) throw stopped
    const res = await fetch(origin + path, {
      method: 'GET', credentials: 'same-origin', redirect: 'manual', cache: 'no-store',
      signal: AbortSignal.timeout(15000), headers: { Accept: 'application/json' }
    })
    if (res.status === 429) stop(new Error('HTTP_429'))
    if ((part === 'status' || options.client === true) && res.status === 403) throw new Error('ACCESS_DENIED')
    if (res.type === 'opaqueredirect' || [401, 403].includes(res.status)) stop(new Error('CHECK_LOGIN'))
    if (!res.ok) throw new Error('HTTP_' + res.status)
    if (res.headers.get('content-type')?.includes('text/html')) stop(new Error('CHECK_LOGIN'))
    let json
    try { json = await res.json() } catch { stop(new Error('EXPECTED_JSON')) }
    if (!json || typeof json !== 'object' || json.error || json.errors) throw new Error('LMS_ERROR')
    return json
  }
  const list = (value, label) => {
    if (!Array.isArray(value)) throw new Error('EXPECTED_ARRAY ' + label)
    return value
  }
  const sameId = (a, b) => validId(a) && String(a) === String(b)
  const scalar = (row, keys) => Object.fromEntries(keys.split(' ').map(k => {
    const v = row?.[k]
    return [k, ['boolean', 'string', 'number'].includes(typeof v) ? v : null]
  }))
  const retained = item => item?.deleted_at == null &&
    (item?.deleted == null || [false, 0, '0'].includes(item.deleted))
  const files = a => list(a.uploads ?? [], 'uploads')
    .filter(retained)
    .map(f => {
      if (!validId(f?.id) || typeof f.name !== 'string' || !f.name.trim()) throw new Error('INVALID_UPLOAD')
      return { ...scalar(f, 'id name size type'), allow_download: typeof f.allow_download === 'boolean' ? f.allow_download : null }
    })
  // The LMS may return Beijing civil times with no explicit zone.
  const schoolTime = value => {
    if (typeof value !== 'string') return NaN
    const iso = value.trim().replace(' ', 'T')
    if (/^\d{4}-\d\d-\d\d$/.test(iso)) return Date.parse(iso + 'T00:00:00+08:00')
    if (!/^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(iso)) return NaN
    return Date.parse(/(?:Z|[+-]\d\d:?\d\d)$/i.test(iso) ? iso : iso + '+08:00')
  }
  const visible = a => retained(a) && (a.published == null || a.published === true) &&
    (a.is_locked == null || a.is_locked === false) &&
    (a.visible_start_at == null || schoolTime(a.visible_start_at) <= Date.now()) &&
    (a.visible_end_at == null || schoolTime(a.visible_end_at) > Date.now()) &&
    (a.is_started === true || (a.is_started == null &&
      (a.start_time == null || schoolTime(a.start_time) <= Date.now())))
  const unique = (rows, key, label) => {
    const ids = new Set()
    for (const r of rows) {
      if (!validId(r?.[key])) throw new Error('INVALID_ID ' + label)
      const id = String(r[key])
      if (ids.has(id)) throw new Error('DUPLICATE_ID ' + label)
      ids.add(id)
    }
    return rows
  }
  function records(data, key) {
    const items = list(data[key], key)
    if (data.has_more === true || data.next_page || (data.total != null && Number(data.total) !== items.length)) {
      throw new Error('PARTIAL_RESULT ' + key)
    }
    return items
  }
  if (part === 'status') {
    const rows = list((await get('/api/my-courses?page=1&page_size=1')).courses, 'courses')
    if (rows.some(row => !validId(row?.id))) throw new Error('INVALID_COURSE')
    return { status: 'ready' }
  }
  if (!['tasks', 'detail'].includes(part)) {
    for (const key of ['userId', 'studentId', 'user_id', 'student_id', 'uid', 'url']) {
      if (Object.hasOwn(options, key)) throw new Error('UNSUPPORTED_PARAMETER')
    }
    if (part === 'bulletins') {
      if (!['term', 'platform'].includes(options.scope) || !Number.isSafeInteger(options.page) ||
          options.page < 1 || options.page > 10000 || 'courseIds' in options || 'courseId' in options) {
        throw new Error('INVALID_BULLETIN_QUERY')
      }
      if (options.scope === 'platform') return readBulletins(null)
    }
    const requested = part === 'book' ? options.courseIds : ['courses', 'bulletins'].includes(part) ? [] : [options.courseId]
    if (!Array.isArray(requested) || requested.length > 12 || !requested.every(validId) ||
        new Set(requested.map(String)).size !== requested.length) throw new Error('INVALID_COURSE_ID')
    const raw = records(await get('/api/my-courses'), 'courses')
    const courses = unique(raw, 'id', 'courses').filter(c => c.course_attributes?.published !== false).map(c => {
      if (typeof c.name !== 'string' || !c.name.trim()) throw new Error('INVALID_COURSE')
      return {
        ...scalar(c, 'id name course_code start_date end_date credit compulsory'),
        semester: c.semester ? scalar(c.semester, 'id name code real_name') : null,
        academic_year: c.academic_year ? scalar(c.academic_year, 'id name code') : null,
        department: scalar(c.department, 'name').name,
        instructors: list(c.instructors ?? [], 'instructors').map(t => t?.name).filter(n => typeof n === 'string' && n.trim())
      }
    })
    const catalog = new Map(courses.map(c => [String(c.id), c]))
    if (requested.some(id => !catalog.has(String(id)))) throw new Error('COURSE_NOT_FOUND')
    if (part === 'courses') {
      const terms = records(await get('/api/my-semesters'), 'semesters')
      return { courses, semesters: terms.map(t => scalar(t, 'id name real_name academic_year_id is_active sort')) }
    }
    if (part === 'bulletins' || part === 'learning') {
      const active = records(await get('/api/my-semesters'), 'semesters').filter(s => s.is_active === true)
      if (active.length !== 1 || !validId(active[0].id)) throw new Error('NO_ACTIVE_TERM')
      const current = courses.filter(c => sameId(active[0].id, c.semester?.id))
      if (part === 'bulletins') return readBulletins(current)
      const course = current.find(c => sameId(c.id, options.courseId))
      if (!course) throw new Error('COURSE_NOT_FOUND')
      return readLearning(course)
    }
    if (part === 'book') {
      // 只读明确选中的课，绝不因空选项而遍历所有历史课程。
      const items = new Array(requested.length)
      let cursor = 0
      async function worker() {
        while (!stopped && cursor < requested.length) {
          const index = cursor++
          try {
            const item = catalog.get(String(requested[index]))
            const { course, ...data } = await readCourse(item, 'course')
            items[index] = { ...course, ...data }
          } catch (error) {
            stopped ??= error
          }
        }
      }
      // Only the app opts in. Within each course, visibility checks and
      // paginated reads stay sequential. Drain in-flight work before leaving.
      const count = Math.min(requested.length, options.client === true ? 2 : 1)
      await Promise.all(Array.from({ length: count }, worker))
      if (stopped) throw stopped
      return { schema: 'cuc-courses/1', courses: items }
    }
    return readCourse(catalog.get(String(options.courseId)), part)
  }

  // The LMS uses an empty course_ids array for ALL semesters. Never send
  // that query when this account has no published courses in the active one.
  async function readBulletins(courses) {
    const { page, scope } = options
    const pageSize = 10
    if (courses?.length === 0) {
      if (page !== 1) throw new Error('INVALID_BULLETIN_QUERY')
      return { scope, page, pages: 0, bulletins: [] }
    }
    const filters = { start_date: '', end_date: '', keyword: '' }
    const conditions = courses
      ? { ...filters, course_ids: courses.map(c => c.id) }
      : { ...filters, classification_ids: [], read_count: false }
    const path = courses ? '/api/course-bulletins?' : '/api/org-bulletin/bulletins?bulletin_id=&'
    const data = await get(path + 'conditions=' + encodeURIComponent(JSON.stringify(conditions)) +
      '&page=' + page + '&page_size=' + pageSize)
    const rows = unique(list(data.bulletins, 'bulletins'), 'id', 'bulletins')
    const { total, pages } = data
    if (data.page !== page || data.page_size !== pageSize || !Number.isSafeInteger(total) || total < 0 ||
        !Number.isSafeInteger(pages) || pages < 0 || pages > 10000 || page > Math.max(1, pages) ||
        (pages !== Math.ceil(total / pageSize) && !(total === 0 && pages === 1)) ||
        rows.length !== Math.min(pageSize, total - (page - 1) * pageSize)) throw new Error('INVALID_BULLETIN_PAGE')
    const bulletins = []
    for (const row of rows) {
      const course = courses?.find(c => sameId(c.id, row.course_id))
      if (courses && !course) throw new Error('COURSE_MISMATCH')
      if (!visible(row) || (row.start_time != null && !(schoolTime(row.start_time) <= Date.now())) ||
          (row.end_time != null && !(schoolTime(row.end_time) > Date.now()))) continue
      const title = plainText(row.title)
      const published = row.start_time ?? row.created_at
      if (!title || !Number.isFinite(schoolTime(published))) throw new Error('INVALID_BULLETIN')
      bulletins.push({
        id: row.id, course_id: course?.id ?? null, course_name: course?.name ?? null,
        title, content: plainText(row.content), published, uploads: files(row)
      })
    }
    return { scope, page, pages, bulletins }
  }

  // Only the logged-in student's own activity counts. No rankings, class
  // averages, submissions, answers or student identifier cross the bridge.
  async function readLearning(course) {
    const self = globalThis.globalData?.user?.id
    if (!validId(self)) throw new Error('NO_CURRENT_USER')
    const data = await get('/api/stat/students/' + self + '/courses/' + course.id)
    if (data.course_id != null && !sameId(course.id, data.course_id)) throw new Error('COURSE_MISMATCH')
    if (data.student_id != null && !sameId(self, data.student_id)) throw new Error('STUDENT_MISMATCH')
    const percent = data.study_completeness
    const stats = data.student_stats
    if (!Number.isFinite(percent) || percent < 0 || percent > 100 || !stats || typeof stats !== 'object') {
      throw new Error('INVALID_LEARNING_PROGRESS')
    }
    const activities = []
    for (const [type, action] of [
      ['homework', 'submitted'], ['exam', 'submitted'], ['courseware', 'viewed'],
      ['bulletin', 'viewed'], ['interaction', 'participated']
    ]) {
      const completed = stats['complete_' + type + '_count']
      const total = stats['should_' + action + '_' + type + '_count']
      if (completed == null && total == null) continue
      // The site can count a viewed bulletin even if none was required.
      // Treat the two counts independently; the overall percentage is its own field.
      if (!Number.isSafeInteger(completed) || !Number.isSafeInteger(total) || completed < 0 || total < 0) {
        throw new Error('INVALID_LEARNING_COUNT')
      }
      activities.push({ type, completed, total })
    }
    return { course_id: course.id, percent, activities }
  }

  async function readCourse(course, mode) {
    const base = '/api/courses/' + course.id
    const result = {}, warnings = []
    // A caller can omit material metadata while keeping homework checks.
    const want = key => (mode === 'course' || mode === key) &&
      !(part === 'book' && options.includeResources === false && key === 'resources')
    async function read(key, load) {
      try { return await load() }
      catch (err) {
        const code = err?.message?.split(' ')[0]
        if (stopped || mode !== 'course') throw stopped ?? err
        warnings.push(key + ' ' + (/^[A-Z_0-9]+$/.test(code) ? code : 'READ_FAILED'))
        return null
      }
    }
    if (want('resources') || want('homeworks')) {
      const collection = await read('activities', async () => {
        const modules = unique(records(await get(base + '/modules'), 'modules'), 'id', 'modules')
          .filter(m => retained(m) && [0, false, '0'].includes(m.is_hidden))
          .map(m => scalar(m, 'id name sort'))
        const names = new Map(modules.map(m => [String(m.id), m.name]))
        const rows = records(await get(base + '/activities'), 'activities')
        const activities = rows.filter(a => {
          if (!sameId(a?.course_id, course.id)) throw new Error('COURSE_MISMATCH')
          // 未分章节的作业可用 0 或 null；不能把它与指向隐藏章节的作业混为一谈。
          return retained(a) && a.published === true && ((a.type === 'homework' && [0, '0', null].includes(a.module_id)) ||
            (validId(a.module_id) && names.has(String(a.module_id)))) &&
            ((want('resources') && a.type === 'material') || a.type === 'homework')
        })
        return { modules, activities, names }
      })
      result.modules = collection?.modules ?? null
      const byType = type => unique(collection.activities.filter(a => a.type === type), 'id', 'activities')
      const section = a => ({ module_id: a.module_id, section: collection.names.get(String(a.module_id)) ?? null })
      if (want('resources')) result.resources = collection && await read('resources', () =>
        byType('material').filter(visible).flatMap(a =>
          files(a).map(f => ({ ...f, ...section(a), activity_id: a.id, activity_title: scalar(a, 'title').title }))))
      if (want('homeworks')) result.homeworks = collection && await read('homeworks', () =>
        byType('homework').map(a => {
          const allowed = visible(a)
          let uploads = []
          if (allowed) {
            try { uploads = files(a) }
            catch (err) {
              if (mode !== 'course') throw err
              if (!warnings.includes('uploads INVALID_UPLOAD')) warnings.push('uploads INVALID_UPLOAD')
              uploads = null
            }
          }
          return {
            ...scalar(a, 'id title start_time end_time is_closed is_started submit_by_group'), ...section(a),
            deadline: scalar(a, 'deadline').deadline ?? scalar(a, 'end_time').end_time,
            restricted: !allowed,
            description: allowed ? plainText(a.data?.description) : null,
            uploads
          }
        }))
    }
    if (want('attendance')) result.attendance = await read('attendance', async () => {
      // 用当前页面提供的本人 ID，不接收调用者指定的学号或其他同学的编号。
      const self = globalThis.globalData?.user?.id
      if (!validId(self)) throw new Error('NO_CURRENT_USER')
      const path = '/api/course/' + course.id + '/student/' + self + '/rollcalls'
      const calls = []
      const seen = new Set()
      for (let page = 1; page <= 10; page++) {
        const data = await get(path + '?page=' + page + '&page_size=100')
        const rows = list(data.rollcalls, 'rollcalls')
        for (const r of rows) {
          if (!validId(r?.rollcall_id) || seen.has(String(r.rollcall_id))) throw new Error('INVALID_ROLLCALL_PAGE')
          if (r.course_id != null && !sameId(r.course_id, course.id)) throw new Error('COURSE_MISMATCH')
          if (r.student_id != null && !sameId(r.student_id, self)) throw new Error('STUDENT_MISMATCH')
          seen.add(String(r.rollcall_id))
          calls.push(scalar(r, 'rollcall_id title rollcall_time student_status rollcall_status status type'))
        }
        const total = data.total == null ? null : Number(data.total)
        if (total !== null && (!Number.isSafeInteger(total) || total < calls.length)) throw new Error('INVALID_COUNT')
        if (total === calls.length || (total === null && !data.has_more && !data.next_page && rows.length < 100)) return calls
        if (!rows.length) break
      }
      throw new Error('PARTIAL_RESULT')
    })
    if (want('grading')) result.grading = await read('grading', async () =>
      records(await get(base + '/student/score-item-groups'), 'items')
        .map(row => scalar(row, 'name percentage')))
    return mode === 'course' ? { course, ...result, warnings } : result
  }
  const todos = await get('/api/todos')
  const courseTasks = records(todos, 'todo_list').map(row =>
    scalar(row, 'id course_id course_code course_name title type end_time is_locked'))
  if (part === 'tasks') return { courseTasks }

  // 不使用调用方传来的链接、锁定状态或课程名。只允许当前列表中唯一匹配的条目。
  const matches = courseTasks.filter(t => t.type === target.type &&
    sameId(t.id, target.id) && sameId(t.course_id, target.course_id))
  if (matches.length !== 1) throw new Error('TASK_NOT_UNIQUE_OR_STALE')
  const task = matches[0]
  if (task.is_locked !== false) throw new Error('TASK_LOCKED_OR_UNKNOWN')

  let row
  const exam = task.type === 'exam'
  if (exam) {
    // 测验列表的行可能没有 course_id，查询范围由当前待办的课程限定。
    const data = await get('/api/courses/' + task.course_id + '/exams')
    const found = records(data, 'exams').filter(e => sameId(e?.id, task.id))
    if (found.length !== 1) throw new Error('EXAM_NOT_UNIQUE_OR_MISSING')
    row = found[0]
  } else {
    row = await get('/api/activities/' + task.id)
  }
  if (!sameId(row.id, task.id) || row.type !== task.type || !task.title || row.title !== task.title ||
      ((!exam || row.course_id != null) && !sameId(row.course_id, task.course_id))) {
    throw new Error('TASK_MISMATCH')
  }
  if (!visible(row)) throw new Error('TASK_LOCKED_OR_UNKNOWN')

  // 用惰性模板读取富文本，不将节点挂载到页面，不加载图片或附件。
  function plainText(value) {
    if (typeof value !== 'string') return null
    let text = value
    if (/[<&]/.test(text)) {
      const template = document.createElement('template')
      template.innerHTML = text
      const fragment = template.content
      for (const el of fragment.querySelectorAll('script,style,iframe,noscript')) el.remove()
      for (const el of fragment.querySelectorAll('br,p,li,div,tr,h1,h2,h3')) el.after('\n')
      text = fragment.textContent
    }
    return text.replace(/https?:\/\/[^\s<>"'，。]+/gi, '[链接]')
      .replace(/\u00a0/g, ' ').replace(/\n{3,}/g, '\n\n').trim() || null
  }
  const direct = scalar(row, 'deadline end_time score_percentage submit_times')
  const nested = scalar(row.data, 'score_percentage submit_times')
  const detail = {
    ...scalar(row, 'start_time end_time is_closed submit_by_group user_submit_count'),
    deadline: direct.deadline ?? direct.end_time ?? task.end_time,
    description: plainText(exam ? row.description ?? row.data?.description : row.data?.description),
    score_percentage: direct.score_percentage ?? nested.score_percentage,
    submit_times: direct.submit_times ?? nested.submit_times,
    uploads: exam ? [] : files(row)
  }
  return { task, detail }
}
