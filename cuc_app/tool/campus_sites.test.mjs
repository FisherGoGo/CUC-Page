import { test } from 'node:test'
import assert from 'node:assert/strict'
import { services, sites, siteFiles } from './campus_sites.mjs'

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
  assert.ok(!output[0].split('enum SchoolService')[0].includes('i.cuc.edu.cn'))
})

test('one public link shared by all clients, optional read-only origin and no new login slot', () => {
  const sample = {id: 'sample', label: '校园服务样例', wid: '2000000000000000000'}
  const additions = [sample, {...sample, id:'extra', wid:'100', host:'extra.cuc.edu.cn'}]
  const [dart, cpp, kotlin] = siteFiles(sites, [...services,...additions]).values()
  for (const {wid,host} of [...services,...additions]) {
    for (const file of [dart,cpp,kotlin]) {
      assert.ok(file.includes('https://i.cuc.edu.cn/Newstudent-portal/index.html#/ServiceShow?isMobile=2&wid=' + wid))
      if (host) assert.ok(file.includes('https://' + host))
    }
  }
  assert.doesNotMatch(kotlin.split('companion object')[0], /EXTRA|SAMPLE/)
  assert.doesNotMatch(dart.split('enum SchoolService')[0], /extra|sample/)
  assert.doesNotMatch(cpp.split('inline bool ReaderAllowed')[0], /extra|sample/)
  for (const bad of [{id:'sso'}, {id:'card'}, {id:'academic'}, {label:"x'"}, {wid:11},
    {wid:services[0].wid}, {wid:'1&a=2'}, {host:'example.net'}, {host:'sso.cuc.edu.cn'},
    {host:'example.cuc.edu.cn/path'}, {host:'evil.cuc.edu.cn:3000'}]) {
    assert.throws(() => siteFiles(sites,[...services,{...sample,...bad}]), /Invalid campus service/)
  }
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
