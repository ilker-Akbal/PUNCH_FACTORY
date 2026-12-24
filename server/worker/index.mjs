import {randomUUID, randomBytes} from 'node:crypto'
import {Buffer} from 'node:buffer'
import {price,products,removeAds,offers,validate,verifyDaily,fields,requireValid as check} from './game.mjs'
import {digest,identify,purchase,refundNotification,revokeApple,signedReward} from './providers.mjs'
import layout from './placements.json' with {type:'json'}

const currencies=['coins','diamonds','hint','undo']
const statement=(db,sql,...args)=>args.length?db.prepare(sql).bind(...args):db.prepare(sql)
const first=(db,sql,...args)=>statement(db,sql,...args).first()
const execute=(db,sql,...args)=>statement(db,sql,...args).run()
const unix=()=>Math.floor(Date.now()/1000)
const day=t=>Math.floor(t/86400)
const match=(s,pat)=>typeof s==='string' && pat.test(s)
export const entry=(db,ref,uid,asset,delta,kind,subject,t)=>
  statement(db,'INSERT INTO ledger VALUES(?,?,?,?,?,?,?) ON CONFLICT(reference) DO NOTHING',ref,uid,asset,delta,kind,subject,t)

export async function balances(db,uid){
  const {results}=await statement(db,'SELECT currency,sum(delta) n FROM ledger WHERE owner=? GROUP BY currency',uid).all()
  const wallet=Object.fromEntries(currencies.map(k=>[k,0]))
  for(const row of results)wallet[row.currency]=Math.max(0,row.n)
  const {n:built}=await first(db,"SELECT count(*) n FROM ledger WHERE owner=? AND kind='city'",uid)
  const {results:parts}=await statement(db,"SELECT subject,-delta AS paid FROM ledger WHERE owner=? AND kind='city_part'",uid).all()
  return {wallet,built,city_funds:Object.fromEntries(parts.map(row=>[row.subject.slice(5),row.paid]))}
}
export async function settle(db,uid,fact,t){
  const {product,transaction,revoked}=fact
  if(product===removeAds){
    check(match(transaction,/^[0-9a-f]{64}$/) && typeof revoked==='boolean')
    const ref='ios:'+transaction
    const r=await execute(db,`INSERT INTO entitlements(reference,owner,product,revoked,checked)
      SELECT ?,?,?,?,? WHERE EXISTS(SELECT 1 FROM players WHERE owner=? AND deleting=0)
      ON CONFLICT(reference) DO UPDATE SET revoked=max(revoked,excluded.revoked),checked=max(checked,excluded.checked)
      WHERE owner=excluded.owner AND product=excluded.product`,ref,uid,product,+revoked,t,uid)
    check(r.meta.changes===1)
    const current=await first(db,'SELECT revoked FROM entitlements WHERE owner=? AND reference=?',uid,ref)
    return {verified:true,product,transaction,revoked:!!current.revoked}
  }
  const pack=products.get(product)
  check(pack && match(transaction,/^[0-9a-f]{64}$/) && typeof revoked==='boolean')
  const key='ios:'+transaction
  if(revoked){
    const paid=await first(db,'SELECT * FROM ledger WHERE reference=? AND owner=? AND subject=?',key,uid,product)
    check(paid)
    await entry(db,'refund:'+key,uid,pack.currency,-pack.amount,'refund',product,t).run()
  }else{
    await entry(db,key,uid,pack.currency,pack.amount,'purchase',product,t).run()
  }
  const reversal=await first(db,'SELECT 1 FROM ledger WHERE reference=?','refund:'+key)
  return {verified:!reversal,product,transaction,...await balances(db,uid)}
}
export async function spend(db,uid,command,action,t){
  check(match(command,/^[a-f0-9]{32}$/))
  const key='spend:'+uid+':'+command
  let applied=0
  if(Object.hasOwn(action,'contribution')){
    // No currency grant or unlock. This receipt attests only to the actual
    // server debit. Local progress must independently fund the remainder.
    const {contribution:part}=action
    if(Object.hasOwn(action,'city_step')){
      fields(action,['city_step','contribution'])
      check(Number.isSafeInteger(part) && part>0 && part<=price(action.city_step))
      await entry(db,key,uid,'coins',-part,'city_part','city:'+action.city_step,t).run()
    }else{
      fields(action,['helper','fund','binding','contribution'])
      check(action.helper==='hint' && action.fund==='diamonds' && part===1 && match(action.binding,/^[0-9a-f]{64}$/))
      await entry(db,key,uid,'diamonds',-1,'assist','hint:'+action.binding,t).run()
    }
    applied=part
  }else if(Object.hasOwn(action,'city_step')){
    fields(action,['city_step'])
    const step=action.city_step
    await entry(db,key,uid,'coins',-price(step),'city','city:'+step,t).run()
  }else{
    fields(action,['helper','fund','binding'])
    const {helper,fund,binding}=action
    check(['hint','undo'].includes(helper) && [helper,'diamonds'].includes(fund) && match(binding,/^[0-9a-f]{64}$/))
    const cost=fund==='diamonds'&&helper==='hint'?2:1
    await entry(db,key,uid,fund,-cost,'assist',helper+':'+binding,t).run()
  }
  return {command,applied,...await balances(db,uid)}
}
export async function quota(db,uid,t) {
  const used=Object.fromEntries(Object.keys(offers).map(k=>[k,0]))
  const {results}=await statement(db,'SELECT slot,count(*) n FROM tickets WHERE owner=? AND bucket=? GROUP BY slot',uid,day(t)).all()
  for(const row of results)used[row.slot]=row.n
  const days=await statement(db,'SELECT day FROM daily WHERE owner=? EXCEPT SELECT series FROM tickets WHERE owner=?',uid,uid).all()
  const row=await first(db,'SELECT cooldown FROM players WHERE owner=? AND deleting=0',uid)
  return {valid:true,now_s:t,utc_day:day(t),used,reset_s:(day(t)+1)*86400,series:days.results.map(x=>x.day),
    remaining:6-results.reduce((n,row)=>n+row.n,0),next_fullscreen_s:row.cooldown}
}
export async function reserve(db,uid,data,t){
  fields(data,['slot','day','platform'])
  check(Object.hasOwn(offers,data.slot) && ['ios','android'].includes(data.platform))
  const daily=data.slot==='daily_bonus'
  check(daily?match(data.day,/^\d{4}-\d\d-\d\d$/):data.day==='')
  const ticket=randomBytes(32).toString('base64url')
  await execute(db,'INSERT INTO tickets VALUES(?,?,?,?,?,?,?,NULL)',digest(ticket),uid,data.slot,data.platform,day(t),t,daily?data.day:null)
  return {ticket}
}
export async function award(db,event,t) {
  // AdMob uses a sample unit for its signed setup probe. Never settle a ticket here.
  if(event.unit==='1234567890'){
    check(event.ticket==='pf_panel_check' && Number.isSafeInteger(event.at) && event.at>=t-3600 && event.at<=t+60)
    check(Object.values(offers).some(o=>o.item===event.item && o.qty===event.quantity))
    return {accepted:true,credited:false}
  }
  const pairs=[]
  for(const platform of ['ios','android'])for(const [slot,offer] of Object.entries(offers)){
    if(layout[platform][slot].split('/')[1]===event.unit) pairs.push({platform,slot,offer})
  }
  check(pairs.length===1)
  const {platform,slot,offer}=pairs[0]
  check(event.item===offer.item && event.quantity===offer.qty && Number.isSafeInteger(event.at) && event.at<=t+60)
  // Only an explicitly marked, signed panel probe can succeed without a ticket.
  if(event.ticket==='pf_panel_check'){
    check(event.at>=t-3600)
    return {accepted:true,credited:false}
  }
  check(match(event.ticket,/^[\w-]{43}$/))
  const ticket=digest(event.ticket)
  const row=await first(db,'SELECT * FROM tickets WHERE ticket=? AND platform=? AND slot=?',ticket,platform,slot)
  check(row && row.created-60<=event.at && event.at<=row.created+3600)
  // D1 batches are transactional. A reused event or a different event on a
  // settled ticket aborts the entire batch (unique constraint + trigger).
  await db.batch([
    statement(db,'UPDATE tickets SET event=? WHERE ticket=?',event.event,ticket),
    statement(db,`INSERT INTO ledger SELECT ?,owner,?,?,'reward',?,? FROM tickets
      WHERE ticket=? AND event=? ON CONFLICT(reference) DO NOTHING`,event.event,offer.credit,offer.qty,ticket,t,ticket,event.event)
  ])
  check(await first(db,'SELECT 1 FROM ledger WHERE reference=? AND subject=? AND owner=?',event.event,ticket,row.owner))
  return {accepted:true}
}
function progress(row){return {rev:row.revision,state:row.progress?JSON.parse(row.progress):{}}}
export async function merge(db,uid,row,data){
  fields(data,['rev','choice','snapshot'])
  check(data.rev===row.revision && ['local','remote','rollback'].includes(data.choice))
  validate(data.snapshot)
  const old=progress(row).state
  const selected=data.choice==='local'?data.snapshot:data.choice==='remote'?old:JSON.parse(row.previous||'null')
  check(selected?.completed)
  const state={...selected,completed:[...new Set([...(old.completed||[]),...data.snapshot.completed])].sort((a,b)=>a-b)}
  if(old.city || data.snapshot.city)state.city=Math.max(old.city||0,data.snapshot.city||0)
  validate(state)
  const text=JSON.stringify(state)
  check(Buffer.byteLength(text)<120000)
  const result=await execute(db,`UPDATE players SET previous=progress,progress=?,revision=revision+1
    WHERE owner=? AND revision=? AND deleting=0`,text,uid,row.revision)
  check(result.meta.changes===1)
  return {rev:row.revision+1,state}
}
export async function eraseLocal(db,uid,t,receipt=null){
  await db.batch([
    statement(db,`INSERT OR IGNORE INTO fences SELECT reference,? FROM ledger WHERE owner=? AND kind IN ('purchase','reward','refund')`,t+180*86400,uid),
    statement(db,`INSERT INTO fences SELECT ?,? WHERE EXISTS(SELECT 1 FROM players WHERE owner=? AND deleting=1)
      OR EXISTS(SELECT 1 FROM deletion_jobs WHERE receipt=? AND owner=? AND phase IN ('confirmed','erasing'))
      ON CONFLICT(reference) DO UPDATE SET expires=max(expires,excluded.expires)`,'uid:'+uid,t+86400,uid,receipt,uid),
    statement(db,'DELETE FROM players WHERE owner=? AND deleting=1',uid),
    statement(db,`UPDATE deletion_jobs SET phase=CASE WHEN phase='confirmed' THEN 'done' ELSE 'purged' END,owner=NULL
      WHERE receipt=? AND owner=? AND phase IN ('confirmed','erasing')
      AND NOT EXISTS(SELECT 1 FROM players WHERE owner=?)`,receipt,uid,uid)
  ])
}
async function deleteAccount(env,id,data,t){
  // Only the deployed Worker and its bound database can select a realm.
  // Sandbox has no reason to receive an Apple code or delete a shared identity.
  check(['Sandbox','Production'].includes(env.SCOPE) &&
    (await first(env.DB,'SELECT name FROM realm'))?.name===env.SCOPE)
  const isolated=env.SCOPE==='Sandbox'
  fields(data,isolated?['receipt']:Object.hasOwn(data,'receipt')?['code','receipt']:['code'])
  const db=env.DB, uid=id.owner
  check(Number.isInteger(id.authTime) && t-id.authTime>=0 && t-id.authTime<=300 &&
    (isolated?(!id.apple || id.provider==='apple'):
      typeof data.code==='string' && data.code.length<=8192 && (!id.apple || data.code.trim())))
  const secret=Object.hasOwn(data,'receipt')?data.receipt:randomBytes(32).toString('hex')
  check(match(secret,/^[0-9a-f]{64}$/))
  const receipt=digest(secret)
  if(isolated){
    // Commit the sole deletion instruction with a write lock. A failed
    // cascade is recoverable by the status endpoint or the scheduled event.
    const [claim]=await db.batch([
      statement(db,`INSERT INTO deletion_jobs SELECT ?,?,?,'confirmed'
        WHERE NOT EXISTS(SELECT 1 FROM fences WHERE reference=? AND expires>=?)`,receipt,uid,t,'uid:'+uid,id.authTime+86400),
      statement(db,`UPDATE players SET deleting=1 WHERE owner=? AND EXISTS(
        SELECT 1 FROM deletion_jobs WHERE receipt=? AND owner=? AND phase='confirmed')`,uid,receipt,uid)
    ])
    check(claim.meta.changes===1)
    await eraseLocal(db,uid,t,receipt)
    check(await first(db,"SELECT 1 FROM deletion_jobs WHERE receipt=? AND phase='done'",receipt))
    return {deleted:true,sandbox:true}
  }
  // Claim before revocation. Only a fresh, verified provider may start a job.
  const claim=await execute(db,`INSERT INTO deletion_jobs SELECT ?,?,?,'revoking'
    WHERE NOT EXISTS(SELECT 1 FROM fences WHERE reference=? AND expires>=?)`,receipt,uid,t,'uid:'+uid,id.authTime+86400)
  check(claim.meta.changes===1)
  try{
    if(id.apple)await revokeApple(env,id.apple,data.code)
    const result=await db.batch([
      statement(db,'UPDATE players SET deleting=1 WHERE owner=?',uid),
      statement(db,"UPDATE deletion_jobs SET phase='erasing' WHERE receipt=? AND owner=? AND phase='revoking'",receipt,uid)
    ])
    check(result[1].meta.changes===1)
    await id.erase()
  }catch(error){
    // An explicit rejection allows a fresh authorization. An interrupted
    // provider request must never be mistaken for a confirmed deletion.
    if(!error?.uncertain)await execute(db,'DELETE FROM deletion_jobs WHERE receipt=? AND owner=?',receipt,uid)
    throw error
  }
  await execute(db,"UPDATE deletion_jobs SET phase='confirmed' WHERE receipt=? AND owner=?",receipt,uid)
  await eraseLocal(db,uid,t,receipt)
  check(await first(db,"SELECT 1 FROM deletion_jobs WHERE receipt=? AND phase='done'",receipt))
  return {deleted:true}
}
export async function deletionStatus(db,data,t){
  fields(data,['receipt'])
  check(match(data.receipt,/^[0-9a-f]{64}$/))
  const receipt=digest(data.receipt)
  const job=await first(db,'SELECT * FROM deletion_jobs WHERE receipt=? AND started>?',receipt,t-86400)
  if(job?.phase==='confirmed' || (job?.phase==='erasing' && t-job.started>=600))await eraseLocal(db,job.owner,job.started,receipt)
  const status=await first(db,"SELECT phase FROM deletion_jobs WHERE receipt=? AND started>?",receipt,t-86400)
  if(status?.phase==='purged')return {deleted:false,cloud_purged:true}
  return {deleted:status?.phase==='done'}
}
export async function cleanup(db,t){
  // Once revocation and the user's irreversible instruction are durable, an
  // isolate loss between Firebase and D1 must not strand personal data. A
  // missing Firebase acknowledgement never produces a success receipt.
  const {results}=await statement(db,`SELECT * FROM deletion_jobs WHERE phase='confirmed'
    OR (phase='erasing' AND started<=?) ORDER BY started LIMIT 10`,t-600).all()
  for(const job of results)await eraseLocal(db,job.owner,job.started,job.receipt)
  await db.batch([
    statement(db,"DELETE FROM deletion_jobs WHERE (phase IN ('done','purged') AND started<=?) OR (phase='revoking' AND started<=?)",t-86400,t-600),
    statement(db,'DELETE FROM fences WHERE expires<=?',t),
    statement(db,'DELETE FROM daily WHERE day<?',new Date((t-31*86400)*1000).toISOString().slice(0,10)),
    statement(db,'DELETE FROM tickets WHERE created<?',t-32*86400)
  ])
}
// Only Cloudflare's connection metadata selects the country / subdivision.
// Platform and OS are compatibility constraints, never proof of age, account
// ownership, location or consent. A missing or invalid rule closes the gate.
function edge(request){
  return {country:request.cf?.country,region:request.cf?.regionCode,
    platform:request.headers.get('X-PF-Platform'),os:request.headers.get('X-PF-Version')}
}
function version(input){
  if(!(Number.isSafeInteger(input)||typeof input==='string') ||
     !/^[1-9]\d{0,2}(?:\.(?:0|[1-9]\d{0,2})){0,2}$/.test(input))return null
  const [major,minor=0,patch=0]=String(input).split('.').map(Number)
  return major*1000000+minor*1000+patch
}
export function distribution(env,id,context){
  if(id.standard!==true && (id.eligible!==true || id.ads!==true))return {enabled:false}
  return publicAdPolicy(env,context)
}
function publicAdPolicy(env,context){
  const deny={enabled:false}
  const {country,region,platform,os}=context||{}
  if(env.SCOPE!=='Production'||env.LIVE_ADS!=='approved'||typeof country!=='string'||country==='XX'||
      !/^[A-Z]{2}$/.test(country)||!['ios','android'].includes(platform)||!env.REVIEWED_MARKETS)return deny
  try{
    const market=JSON.parse(env.REVIEWED_MARKETS)[country]
    // When subdivisions exist there is intentionally no country fallback.
    let area=market
    if(Object.hasOwn(market,'regions')){
      if(typeof region!=='string'||!/^[A-Z0-9]{1,3}$/.test(region))return deny
      area=market.regions[region]
    }
    const row=area[platform]
    if(row?.approved!==true||row.age_signal!=='not_required')return deny
    const min=version(row.min_version),max=Object.hasOwn(row,'max_version')?version(row.max_version):999999999
    const actual=version(os)
    if(!actual||!min||!max||actual<min||actual>max)return deny
    return {enabled:true,country,rules:{[platform]:{approved:true,age_signal:'not_required',min_version:Math.floor(min/1000000)}}}
  }catch{return deny}
}

export async function command(env,id,path,data,t,context){
  const db=env.DB, uid=id.owner
  // An ID verified against Firebase and its current linked provider suffices
  // for ordinary cloud saves. No age, UID or consent value comes from the
  // request body. Removing a previous override must not re-open access.
  // iat changes on token refresh. Only Firebase's verified auth_time proves
  // a provider sign-in after deletion. A silent restore never creates a row.
  const mode=path==='session' ? data.mode : undefined
  if(path==='session'){
    fields(data,mode===undefined?[]:['mode'])
    check(mode===undefined || ['login','restore'].includes(mode))
  }
  const saved=await first(db,'SELECT created FROM players WHERE owner=?',uid)
  const epoch=await first(db,'SELECT since FROM session_epochs WHERE owner=?',uid)
  const fence=await first(db,'SELECT expires FROM fences WHERE reference=? AND expires>?','uid:'+uid,t)
  if(env.SCOPE==='Sandbox' || epoch || fence)check(Number.isInteger(id.authTime) && id.authTime<=t)
  if(epoch)check(id.authTime>=epoch.since)
  if(fence)check(id.authTime>fence.expires-86400)
  if(path==='session' && !saved){
    if(mode==='restore')return {absent:true}
    check(Number.isInteger(id.authTime) && id.authTime<=t && t-id.authTime<=300)
    if(fence)check(mode==='login')
  }
  if(id.standard!==true && path==='session')await execute(db,
    'INSERT OR IGNORE INTO access_overrides SELECT owner FROM players WHERE owner=?',uid)
  const standard=id.standard===true && !await first(db,'SELECT 1 FROM access_overrides WHERE owner=?',uid)
  const normal=standard || id.eligible===true
  if(path==='session' && !normal){
    check(!fence || saved || mode==='login')
    const player=await first(db,"SELECT handle FROM players WHERE owner=?",uid)
    return {delete_only:true,account:player?.handle||randomUUID(),provider:id.provider,apple_linked:!!id.apple}
  }
  check(path==='delete'||normal)
  if(path==='session' && !saved){
    await execute(db,`INSERT INTO players(owner,handle,created)
      SELECT ?,?,? WHERE NOT EXISTS(SELECT 1 FROM fences WHERE reference=? AND expires>=?)
      AND NOT EXISTS(SELECT 1 FROM deletion_jobs WHERE owner=?)
      ON CONFLICT(owner) DO NOTHING`,uid,randomUUID(),t,'uid:'+uid,id.authTime+86400,uid)
  }
  const row=await first(db,'SELECT * FROM players WHERE owner=?',uid)
  if(row && id.eligible===true && path==='session')
    await execute(db,'INSERT OR IGNORE INTO access_overrides(owner) VALUES(?)',uid)
  if(path==='session' && row?.deleting)return {delete_only:true,account:row.handle,provider:id.provider,apple_linked:!!id.apple}
  check(path==='delete'||(row && !row.deleting))
  const advertising=distribution(env,id,context)
  // Only a policy for this request's edge country may enable an unprivileged
  // user's reward path. Credit still requires a single-use verified SSV.
  const rewardAccess=env.SCOPE==='Production'?advertising.enabled:id.ads===true
  switch(path){
    case 'ad-policy':fields(data,[]);return {advertising}
    case 'session':
      return {account:row.handle,recreated:!!fence && !saved,apple_linked:!!id.apple,provider:id.provider,progress:progress(row),
        advertising,...await balances(db,uid)}
    case 'sync':fields(data,[]);return {...await balances(db,uid),progress:progress(row),advertising}
    case 'progress':fields(data,[]);return progress(row)
    case 'merge':return merge(db,uid,row,data)
    case 'daily':
      fields(data,['day','orders'])
      check(rewardAccess && env.SCOPE==='Production')
      verifyDaily(data.day,data.orders,t)
      await execute(db,'INSERT OR IGNORE INTO daily(owner,day) VALUES(?,?)',uid,data.day)
      return quota(db,uid,t)
    case 'quota':fields(data,[]);check(rewardAccess);return quota(db,uid,t)
    case 'reserve':
      check(rewardAccess && env.SCOPE==='Production' && advertising.enabled && Object.hasOwn(advertising.rules,data.platform))
      return reserve(db,uid,data,t)
    case 'cancel':
      fields(data,['ticket'])
      check(await first(db,'SELECT 1 FROM tickets WHERE owner=? AND ticket=?',uid,digest(data.ticket)))
      return {cancelled:false}
    case 'purchase':
      fields(data,['platform','proof'])
      check(data.platform==='ios')
      return settle(db,uid,await purchase(env,data.proof,row.handle),t)
    case 'spend':
      fields(data,['command','action'])
      return spend(db,uid,data.command,data.action,t)
    case 'delete':return deleteAccount(env,id,data,t)
    default:throw Error('operation')
  }
}
// JSON.parse would otherwise silently overwrite duplicate (also escaped) keys.
export function strictJSON(text){
  const doc=JSON.parse(text)
  const stack=[]
  for(const token of text.matchAll(/"(?:[^"\\]|\\.)*"\s*:?[ \t]*|[{}\[\]]/g)){
    const t=token[0].trim()
    if(t==='{'||t==='['){check(stack.length<24);stack.push(new Set())}
    else if(t==='}'||t===']')stack.pop()
    else if(t.endsWith(':')){
      const name=JSON.parse(t.slice(0,-1))
      check(!stack.at(-1).has(name) && !['__proto__','constructor','prototype'].includes(name))
      stack.at(-1).add(name)
    }
  }
  return doc
}
const json=(data,status=200)=>Response.json(data,{status,headers:{'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'}})
export default {
  async fetch(request,env){
    const url=new URL(request.url), t=unix()
    const callback=url.pathname==='/v1/ssv'
    let stage='request'
    try{
      check(request.url.startsWith('https://') || ['localhost','127.0.0.1'].includes(url.hostname))
      check(['Production','Sandbox'].includes(env.SCOPE))
      const db=env.DB
      if(callback){
        check(request.method==='GET' && env.SCOPE==='Production')
        const event=await signedReward(request.url.slice(request.url.indexOf('?')+1),undefined,s=>{stage=s})
        stage='ssv_scope'
        check((await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
        stage='ssv_placement'
        return json(await award(db,event,t))
      }
      if(request.method==='GET' && url.pathname==='/v1/ad-policy'){
        check(!url.search && (await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
        // A policy response never creates a player, permission, ticket or balance.
        return json({advertising:publicAdPolicy(env,edge(request))})
      }
      if(request.method==='GET' && url.pathname==='/v1/test-ads'){
        check(env.SCOPE==='Sandbox' && !url.search && (await first(db,'SELECT name FROM realm'))?.name==='Sandbox')
        return json({units:{"banner": "ca-app-pub-3940256099942544/2435281174", "interstitial": "ca-app-pub-3940256099942544/4411468910", "rewarded": "ca-app-pub-3940256099942544/1712485313"}})
      }
      if(request.method==='GET' && url.pathname==='/v1/health'){
        check((await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
        await first(db,'SELECT count(*) n FROM session_epochs WHERE 0')
        await first(db,'SELECT count(*) n FROM entitlements WHERE 0')
        check((await first(db,"SELECT name FROM sqlite_master WHERE type='trigger' AND name='new_epoch'"))?.name==='new_epoch')
        return json({service:'punch-factory',version:1,commerce:7,liveAds:env.SCOPE==='Production' && env.LIVE_ADS==='approved',scope:env.SCOPE,db:true,sandboxDeletion:env.SCOPE==='Sandbox',
          identity:!!env.FIREBASE_WEB_API_KEY,appleRevocation:!!env.APPLE_SIGN_IN_P8,
          store:!!(env.IAP_PRIVATE_KEY && env.IAP_ISSUER_ID && env.IAP_KEY_ID)})
      }
      check(request.method==='POST' && /^\/v1\/(?:[a-z]+|ad-policy|delete-status)$/.test(url.pathname) && !url.search)
      const n=Number(request.headers.get('content-length'))
      check(n>0 && n<=131071 && /^application\/json(?:;|$)/i.test(request.headers.get('content-type')||''))
      const text=await request.text()
      check(Buffer.byteLength(text)===n)
      const body=strictJSON(text)
      if(url.pathname==='/v1/delete-status'){
        check(!request.headers.has('Authorization') && (await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
        const status=await deletionStatus(db,body,t)
        if(env.SCOPE==='Sandbox' && status.deleted)status.sandbox=true
        return json(status)
      }
      if(url.pathname==='/v1/apple'){
        fields(body,['signedPayload'])
        const {handle,fact}=await refundNotification(env,body.signedPayload)
        check((await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
        const player=await first(db,'SELECT owner FROM players WHERE handle=? AND deleting=0',handle)
        check(player)
        await settle(db,player.owner,fact,t)
        return json({accepted:true})
      }
      const id=await identify(env,request.headers.get('Authorization'),s=>{stage=s})
      stage='d1_realm'
      check((await first(db,'SELECT name FROM realm'))?.name===env.SCOPE)
      const path=url.pathname.slice(4)
      stage=path==='session'?'d1_session':'command'
      return json(await command(env,id,path,body,t,edge(request)))
    }catch{return json(callback || url.pathname==='/v1/session'?{error:'operation_denied',stage}:{error:'operation_denied'},callback?400:403)}
  },
  async scheduled(_,env){
    check((await first(env.DB,'SELECT name FROM realm'))?.name===env.SCOPE)
    await cleanup(env.DB,unix())
  }
}
