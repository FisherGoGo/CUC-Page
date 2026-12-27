// Synthetic responses only. No campus login, card record or personal identifier.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readService } from '../services.mjs'

const rooms = 'https://workflow.cuc.edu.cn/reservation/fe/site/special/special?id=33'
const labs = 'https://lemdsys.cuc.edu.cn/App/model/LabOpen/lablist.html'
const account = 'https://pcard.cuc.edu.cn/servicehall/casClient/login'
const trades = 'https://pcard.cuc.edu.cn/servicehall/ykt/query?code=5'
const day = '2026-11-18'
const room = { part: 'rooms', date: day }
const secret = 'secret-fixture'
function setup(t, url, doc = {}, handler) {
  const snapshot = new Map(['location', 'document', 'fetch', 'MutationObserver'].map(k => [k, Object.getOwnPropertyDescriptor(globalThis, k)]))
  globalThis.location = new URL(url)
  globalThis.document = doc
  const calls = []
  globalThis.fetch = async (target, options) => {
    const u = new URL(target)
    calls.push(u)
    assert.equal(u.origin, 'https://workflow.cuc.edu.cn')
    assert.equal(options.method, 'GET')
    assert.equal(options.credentials, 'same-origin')
    assert.equal(options.redirect, 'manual')
    assert.equal(options.body, undefined)
    assert.match(u.pathname, /^\/reservation\/(?:api\/topic\/resource-list|site\/resource\/calendar)$/)
    return handler(u)
  }
  t.after(() => {
    for (const [k,v] of snapshot) {
      if (v) Object.defineProperty(globalThis, k, v)
      else delete globalThis[k]
    }
  })
  return calls
}
const reply = d => Response.json({ e: 'OK', d, m: secret })
const catalog = { resources: [{ id: 8, name: '教室借用（立德楼1教）' }], total: 1, page: '1' }
const grid = () => ({
  resource: [{ id: 10, name: '示例101@座位数量42', images: secret }, { id: 11, name: '示例102' }],
  time: Array.from({ length: 5 }, (_, i) => {
    const hour = String(i + 8).padStart(2, '0')
    return { id: i + 1, str_time: hour + ':00-' + hour + ':50', start_time: hour + ':00:00', end_time: hour + ':50:00' }
  }),
  day: [day],
  data: { [day]: Object.fromEntries([10,11].map(id => [id, Object.fromEntries([0,1,3,5,0].map((status,i) => [i+1, {
    status, read_only: i === 4, amount: id === 10 ? 0 : 1, total: 1, num: 1, extra: secret
  }]))])) }
})

test('fixed origins, topics, calendar dates and options only', async t => {
  const calls = setup(t, rooms)
  for(const date of ['2026-02-29','2026-11-181','11/18','2026-01-01&token=1',0,null]) {
    await assert.rejects(readService({...room,date}), /INVALID_DATE/)
  }
  for(const key of ['userId','id','url','openid','roomId','scope','callback']) {
    await assert.rejects(readService({...room,[key]:secret}), /UNSUPPORTED_PARAMETER/)
  }
  for(const part of ['grades','login','submit','__proto__','balance','labs','card']) {
    await assert.rejects(readService({part}), /WRONG_ORIGIN|UNKNOWN_PART/)
  }
  for(const url of [rooms.replace('https:', 'http:'),rooms.replace('id=33','id=32'),rooms.replace('.cn/','.cn.invalid/'),rooms.replace('special','other')]) {
    globalThis.location = new URL(url)
    await assert.rejects(readService(room), /WRONG_ORIGIN/)
  }
  assert.equal(calls.length, 0)
})

test('only explicit reservable cells survive, capacity stays unknown when missing', async t => {
  const calls = setup(t,rooms,{},u => {
    if(u.pathname.endsWith('resource-list')){
      assert.equal(u.searchParams.get('id'),'33')
      return reply(catalog)
    }
    assert.equal(u.searchParams.get('id'),'8')
    assert.equal(u.searchParams.get('collective'),'0')
    assert.deepEqual(JSON.parse(u.searchParams.get('date')),{start_date:day,end_date:day})
    return reply(grid())
  })
  const value = await readService(room)
  assert.deepEqual(value.groups[0].rooms,[
    {name:'示例101',seats:42,available:[0]},
    {name:'示例102',seats:null,available:[]}
  ])
  assert.deepEqual(value.groups[0].times[0],[480,530])
  assert.equal(calls.length,2)
  assert.ok(!JSON.stringify(value).includes(secret))
})

test('incomplete groups, off-date results, malformed slots and rate limits fail closed', async t => {
  let res, dirs=catalog
  const calls=setup(t,rooms,{},u=>u.pathname.endsWith('resource-list')?reply(dirs):res)
  for(const change of [
    d=>{d.day=['2026-11-19']},
    d=>{d.data={}},
    d=>{d.resource[1].id=10},
    d=>{d.time[1].end_time='13:00:00'},
    d=>{delete d.data[day][10][1]},
    d=>{d.data[day][11][2].status='0'}
  ]){
    const value=grid()
    change(value)
    res=reply(value)
    await assert.rejects(readService(room),/INVALID_ROOM|ROOM_DATE/)
  }
  dirs={...catalog,total:2}
  await assert.rejects(readService(room),/INVALID_ROOM_LIST/)
  dirs={...dirs,resources:[...catalog.resources,{id:9,name:'教室借用（博学楼）'}]}
  for(const [status,reason] of [[429,/HTTP_429/],[401,/CHECK_LOGIN/],[403,/ACCESS_DENIED/]]){
    res=new Response('',{status})
    const count=calls.length
    await assert.rejects(readService(room),reason)
    assert.equal(calls.length-count,2)
  }
})

function dom(nodes,lists={}){
  return {querySelector:k=>nodes[k]??null,querySelectorAll:k=>lists[k]??[]}
}
const text = innerText=>({innerText})
test('card summary returns only integer cents and an approved status',async t=>{
  const cards=[text('卡余额：￥0.07\n账户状态正常\n'+secret)]
  const calls=setup(t,account,dom({},{'.card1':cards}))
  assert.deepEqual(await readService({part:'balance'}),{cents:7,status:'正常'})
  cards[0]=text('卡余额：￥10.005\n账户状态正常')
  await assert.rejects(readService({part:'balance'}),/INVALID_AMOUNT/)
  cards.push(text('卡余额：￥0.00'))
  await assert.rejects(readService({part:'balance'}),/AMBIGUOUS_CARD/)
  await assert.rejects(readService({part:'balance',openid:'1'}),/UNSUPPORTED_PARAMETER/)
  assert.equal(calls.length,0)
})

test('card transactions retain sign and real page dates; reject column changes and out-of-range records',async t=>{
  const cols=['商户名称','交易金额（元）','交易时间','交易事件'].map(text)
  const cells=['示例餐厅','-12.40','2026-11-17 19:10:30','消费'].map(text)
  const nodes={'#starttime':{value:'2026-11-11'},'#endtime':{value:day},'#showTotal':{value:'共2条'},'#showPage':{value:'第1/2页'}}
  const lists={'table.result th':cols,'table.result tr.aslist':[dom({},{td:cells})]}
  const calls=setup(t,trades,dom(nodes,lists))
  const query={part:'transactions'}
  const result=await readService(query)
  assert.equal(result.total,2)
  assert.equal(result.items.length,1)
  assert.equal(result.items[0].cents,-1240)
  cells[1]=text('+10')
  assert.equal((await readService(query)).items[0].cents,1000)
  cells[2]=text('2026-11-19 18:25:00')
  await assert.rejects(readService(query),/INVALID_TRANSACTION/)
  cols[1]=text('交易金额（分）')
  await assert.rejects(readService(query),/INVALID_TRANSACTION_COLUMNS/)
  assert.equal(calls.length,0)
})

test('card date picker uses only official controls, full reads are opt-in and page totals must agree',async t=>{
  const cols=['商户名称','交易金额（元）','交易时间','交易事件'].map(text)
  const input={tagName:'INPUT',closest:()=>null,type:'button'}
  const start={value:'2026-11-11',type:'date',dispatchEvent(){}}
  const page={value:'第1/2页',isConnected:true}, count={value:'共2条'}
  const list=[]
  const draw=i=>{
    if(list[0]) list[0].isConnected=false
    const cells=['示例餐厅',i===1?'-12.40':'+1',day+' 13:15:00', '示例事件'].map(text)
    list[0]={...dom({},{td:cells}),isConnected:true}
    page.value='第'+i+'/2页'
  }
  draw(1)
  let mark,disconnected=0,searches=0,advances=0
  const submit={...input,value:'查询',type:'submit',click(){searches++;draw(1);mark()}}
  const next={...input,value:'下一页',getClientRects:()=>[1],click(){advances++;draw(2);mark()}}
  const nodes={'#starttime':start,'#endtime':{value:day},'#showTotal':count,'#showPage':page,'#querybtn':submit}
  const lists={'table.result th':cols,'table.result tr.aslist':list,'input[type=button]':[next]}
  const calls=setup(t,trades,dom(nodes,lists))
  globalThis.MutationObserver=class {
    constructor(cb){mark=cb}
    observe(target){assert.equal(target,page)}
    disconnect(){disconnected++}
  }
  const query={part:'transactions',days:7}
  const small=await readService(query)
  assert.equal(small.start,'2026-11-12')
  assert.equal(small.canExpand,true)
  assert.equal(advances,0)
  const full=await readService({...query,complete:true})
  assert.deepEqual(full.items.map(r=>r.cents),[-1240,100])
  assert.equal(full.canExpand,false)
  assert.equal(advances,1)
  assert.equal(disconnected,2)
  assert.equal(searches,1)
  draw(1)
  assert.equal((await readService({...query,days:1})).start,day)
  assert.equal((await readService({...query,days:30})).start,'2026-10-20')
  for(const days of [0,2,365,'7',null]) {
    await assert.rejects(readService({...query,days}),/INVALID_CARD_QUERY/)
  }
  next.click=()=>{draw(2);count.value='共3条';mark()}
  await assert.rejects(readService({...query,complete:true}),/INVALID_TRANSACTION_PAGE/)
  draw(1)
  submit.closest=()=>({})
  await assert.rejects(readService({...query,days:1}),/INVALID_CARD_QUERY/)
  assert.equal(calls.length,0)
})

test('lab availability reads the daily flag, not the general flag; restricts details and pagination',async t=>{
  const makeLab=(id,daily)=>{
    const anchor=new URL(labs.replace('lablist.html','Lab_detail.html')+'?SYSBH='+id+'&opentype=1')
    anchor.textContent='详情'
    return {...dom({'h2':{...dom({span:text(daily)}),firstChild:{nodeType:3,textContent:'实验室'+id}},'h2 span':text(daily),
      '.sysdz':text('教学楼'),'.zt':text('已开放'),'.wdyy_info':text(secret)}),
      parentElement:dom({},{'.kg_box a':[anchor]})}
  }
  const labsShown=[makeLab(20,'当日未开放')]
  const footer=text('加载更多')
  const more={...text('加载更多'),click:()=>{labsShown.push(makeLab(21,'当日可约'));footer.innerText='没有更多了'}}
  const calls=setup(t,labs,dom({'#txtkey':{value:''},'#devlist .layui-flow-more':footer,'#devlist .layui-flow-more cite':more},
    {'#devlist > li.kg .wdyy_box':labsShown}))
  const result=await readService({part:'labs'})
  assert.deepEqual(result,{labs:[{id:'20',name:'实验室20',address:'教学楼',daily:'当日未开放'}],more:true})
  await assert.rejects(readService({part:'labs',previous:3}),/STALE_LIST/)
  const next=await readService({part:'labs',previous:1})
  assert.equal(next.more,false)
  assert.equal(next.labs[1].daily,'当日可约')
  assert.ok(!JSON.stringify(next).includes(secret))
  labsShown.push(makeLab(21,'当日可约'))
  await assert.rejects(readService({part:'labs'}),/INVALID_LAB/)
  assert.equal(calls.length,0)
})
