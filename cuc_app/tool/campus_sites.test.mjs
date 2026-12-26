import { test } from 'node:test'
import assert from 'node:assert/strict'
import { sites, siteFiles } from './campus_sites.mjs'

test('stored session slots and Android IDs remain compatible with v0.6.1', () => {
  assert.deepEqual(sites.slice(0, 2).map(s => [s.slot, s.id, s.host]), [
    [1, 'academic', 'bkjw.cuc.edu.cn'],
    [2, 'lms', 'courses.cuc.edu.cn'],
  ])
  const output = [...siteFiles().values()]
  for (const { host, id } of sites) {
    for (const file of output) {
      assert.ok(file.includes(host))
      assert.ok(file.includes(id))
    }
  }
  assert.ok(!output[0].includes('sso.cuc.edu.cn'))
  assert.ok(!output[0].includes('i.cuc.edu.cn'))
})

test('an additional source produces aligned native and Dart definitions', () => {
  const sample = { slot: 3, id: 'sample', label: '样例', host: 'sample.cuc.edu.cn', landing: '/index' }
  for (const source of siteFiles([...sites.slice(0, 2), sample]).values()) {
    assert.ok(source.includes(sample.host) && source.includes(sample.id))
  }
  for (const bad of [{id:'sso'}, {id:'academic'}, {slot:2}, {host:'invalid.example'},
    {host:sites[0].host}, {host:'sso.cuc.edu.cn'}, {landing:'//elsewhere'},
    {landing:'/../index'}, {primary:true}]) {
    assert.throws(() => siteFiles([...sites.slice(0, 2), {...sample,...bad}]), /Invalid campus site/)
  }
})
