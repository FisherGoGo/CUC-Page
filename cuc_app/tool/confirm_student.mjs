// Some fresh WebView sessions reach the academic module before it has
// registered its current student identity. Explicitly acknowledge only the
// sole already-active student entry from that exact official page.
// Never guess a role id, accept one from a caller or choose another role.
export async function confirmStudent(app) {
  const origin = 'https://bkjw.cuc.edu.cn'
  if (!['studentWdksapApp', 'xywccx', 'wdkb'].includes(app) ||
      location.origin !== origin || !location.pathname.startsWith('/dtjwapp/sys/' + app + '/')) {
    throw new Error('APP_CONTEXT')
  }
  const api = origin + '/dtjwapp/sys/funauthapp/api/'
  const prefix = api + 'getAppConfig/' + app + '-'
  const ids = new Set()
  for (const resource of performance.getEntriesByType('resource')) {
    if (!resource.name.startsWith(prefix)) continue
    const id = resource.name.slice(prefix.length).match(/^(\d{1,32})\.do(?:\?|$)/)?.[1]
    if (id) ids.add(id)
  }
  if (!ids.size) {
    for (const node of document.querySelectorAll('script:not([src])')) {
      const match = node.textContent.match(/\bAPPID\s*:\s*["'](\d{1,32})["']/)
      if (match) ids.add(match[1])
    }
  }
  if (ids.size !== 1) throw new Error('APP_CONTEXT')
  const headers = { 'X-Requested-With': 'XMLHttpRequest', Accept: 'application/json' }
  const options = () => ({ credentials: 'same-origin', cache: 'no-store', redirect: 'manual',
    signal: AbortSignal.timeout(12000), headers })
  const config = await fetch(prefix + [...ids][0] + '.do', options())
  if (config.status === 429) throw new Error('HTTP_429')
  if (config.type === 'opaqueredirect' || config.status === 401) throw new Error('CHECK_LOGIN')
  if (!config.ok) throw new Error('APP_CONTEXT')
  const roles = (await config.json()).HEADER?.dropMenu
  if (!Array.isArray(roles) || roles.length !== 1) throw new Error('STUDENT_UNCONFIRMED')
  const role = roles[0]
  if (role?.active !== true || role.text?.trim() !== '本科学生组' ||
      !['string','number'].includes(typeof role.id) || !/^[a-zA-Z0-9_-]{1,100}$/.test(String(role.id))) {
    throw new Error('STUDENT_UNCONFIRMED')
  }
  const res = await fetch(api + 'changeAppRole/' + app + '/' + role.id + '.do', {
    ...options(), method:'POST', body:new URLSearchParams({ selectedRoleId:String(role.id) })
  })
  if (res.status === 429) throw new Error('HTTP_429')
  if (res.type === 'opaqueredirect' || res.status === 401) throw new Error('CHECK_LOGIN')
  if (!res.ok || (await res.json()).success !== true) throw new Error('STUDENT_UNCONFIRMED')
  return { confirmed:true }
}
