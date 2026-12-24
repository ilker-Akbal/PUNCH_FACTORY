import {test} from 'node:test'
import {readFileSync} from 'node:fs'
import {DatabaseSync} from 'node:sqlite'
import {generateKeyPairSync,sign} from 'node:crypto'
import assert from 'node:assert/strict'
import worker,{distribution,award,balances,cleanup,command,deletionStatus,entry,eraseLocal,quota,reserve,settle,spend,strictJSON} from './index.mjs'
import {cut,start,ordersFor,offers,validate,bundle} from './game.mjs'
import {digest,signedReward,verifyFact} from './providers.mjs'
import levels from '../../data/levels.json' with {type:'json'}
import layout from './placements.json' with {type:'json'}

// Exercise the same prepared statements and trigger constraints as D1.
function storage(scope='Sandbox'){
  const conn=new DatabaseSync(':memory:')
  conn.exec(readFileSync(new URL('schema.sql',import.meta.url),'utf8'))
  conn.prepare('INSERT INTO realm VALUES(?)').run(scope)
  return {conn,prepare(query){
    const stmt=conn.prepare(query)
    let args=[]
    return {bind(...values){args=values;return this},
      async first(){return stmt.get(...args)},async all(){return {results:stmt.all(...args)}},
      execute(){return {meta:stmt.run(...args)}},async run(){return this.execute()}}
  },async batch(items){
    conn.exec('BEGIN IMMEDIATE')
    try{const rs=items.map(s=>s.execute());conn.exec('COMMIT');return rs}
    catch(e){conn.exec('ROLLBACK');throw e}
  }}
}
const t=1735689600
const id={owner:'one',authTime:t,provider:'apple',eligible:true,ads:true}, uid=id.owner
const coins={product:bundle+'.coins_500',transaction:digest('101'),revoked:false}
const diamonds={product:bundle+'.diamonds_10',transaction:digest('201'),revoked:false}
const key=n=>String(n).padStart(32,'0')
const settings={sound:true,haptics:true,high_contrast:false,reduced_motion:false,effects:'standard',
  language:'tr',text_size:'normal',music_volume:0.35,sfx_volume:0.7}
async function setup(scope){
  const db=storage(scope)
  await command({DB:db},id,'session',{},t)
  return db
}
test('all 300 solutions and 291 trap paths replay, changed states are denied',()=>{
  let count=0
  for(const level of levels){
    for(const path of [level.solution,level.trap_path].filter(p=>p?.length)){
      let board=start(level)
      const history=[]
      for(const move of path){
        history.push(board)
        board=cut(board,level.recipes.find(r=>r.id===move.recipe),move.x,move.y,move.rotation)
        assert.ok(board)
      }
      if(path===level.solution)assert.ok(Object.values(board.remaining).every(v=>v===0))
      const s={board:{...board,history},settings,completed:levels.slice(0,level.id-1).map(l=>l.id)}
      validate(s)
      s.board.produced=['invalid']
      assert.throws(()=>validate(s))
      count++
    }
  }
  assert.equal(count,591)
})
test('same account, separate calls, replay, repeated SKU and refund',async()=>{
  const db=await setup()
  assert.equal((await settle(db,uid,coins,t)).wallet.coins,500)
  const action={city_step:0}
  const orders=await Promise.all([1,2].map(()=>spend(db,uid,key(1),action,t)))
  assert.ok(orders.every(o=>o.wallet.coins===200 && o.built===1))
  const again=await command({DB:db},id,'session',{},t)
  assert.equal(again.wallet.coins,200)
  assert.equal((await settle(db,uid,coins,t)).wallet.coins,200)
  assert.equal((await settle(db,uid,{...coins,transaction:digest('102')},t)).wallet.coins,700)
  await assert.rejects(spend(db,uid,key(1),{city_step:1},t))
  await assert.rejects(spend(db,uid,key(2),{amount:150},t))
  await assert.rejects(spend(db,uid,key(2),{city_step:0},t))
  assert.equal((await settle(db,uid,{...coins,revoked:true},t)).wallet.coins,200)
  assert.equal((await settle(db,uid,coins,t)).verified,false)
  await assert.rejects(settle(db,uid,diamondsWithSameId(),t))
  function diamondsWithSameId(){return {...diamonds,transaction:coins.transaction}}
})
test('two trusted debits against 200, one successful, rollback leaves 50',async()=>{
  const db=await setup()
  await settle(db,uid,coins,t)
  await spend(db,uid,key(1),{city_step:0},t)
  const calls=await Promise.allSettled([1,2].map(n=>entry(db,key(n),uid,'coins',-150,'test','trusted',t).run()))
  assert.equal(calls.filter(c=>c.status==='fulfilled').length,1)
  assert.equal((await balances(db,uid)).wallet.coins,50)
})
test('server-priced hint, undo, free use and cross-account replay',async()=>{
  const db=await setup()
  await settle(db,uid,diamonds,t)
  for(const [n,helper] of ['hint','undo'].entries()){
    const action={helper,fund:'diamonds',binding:digest('board')}
    await spend(db,uid,key(n),action,t)
    await spend(db,uid,key(n),action,t)
    await assert.rejects(spend(db,uid,key(n+2),{...action,fund:helper},t))
    await entry(db,'free:'+helper,uid,helper,1,'reward',helper,t).run()
    const use=await spend(db,uid,key(n+2),{...action,fund:helper},t)
    assert.equal(use.wallet[helper],0)
  }
  assert.equal((await settle(db,uid,diamonds,t)).wallet.diamonds,7)
  assert.equal((await settle(db,uid,{...diamonds,transaction:digest('202')},t)).wallet.diamonds,17)
  await command({DB:db},{...id,owner:'two'},'session',{},t)
  await assert.rejects(settle(db,'two',diamonds,t))
})
test('fresh ID, strict fields, revision race, deletion and retention',async()=>{
  const DB=await setup('Production')
  const req={choice:'local',rev:0,snapshot:{settings,completed:[1,2],board:{}}}
  const results=await Promise.allSettled([1,2].map(()=>command({DB,SCOPE:'Production'},id,'merge',req,t)))
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1)
  await assert.rejects(command({DB,SCOPE:'Production'},id,'merge',{...req,rev:1,snapshot:{...req.snapshot,wallet:999}},t))
  await assert.rejects(command({DB,SCOPE:'Production'},id,'delete',{code:''},t+301))
  await settle(DB,uid,coins,t)
  await command({DB,SCOPE:'Production'},{...id,erase:async()=>true},'delete',{code:''},t)
  await assert.rejects(command({DB,SCOPE:'Production'},id,'session',{},t+10))
  assert.equal(DB.conn.prepare('select count(*) n from ledger').get().n,0)
  assert.equal(DB.conn.prepare('select count(*) n from fences').get().n,2)
  await cleanup(DB,t+86401)
  assert.equal(DB.conn.prepare('select count(*) n from fences').get().n,1)
  await cleanup(DB,t+181*86400)
  assert.equal(DB.conn.prepare('select count(*) n from fences').get().n,0)
})
test('deletion retries after identity service failure without touching a second account',async()=>{
  const DB=storage('Production')
  const player={owner:'target',provider:'google',standard:true,authTime:t}
  const other={...player,owner:'other'}
  const session=await command({DB,SCOPE:'Production'},player,'session',{},t)
  const otherSession=await command({DB,SCOPE:'Production'},other,'session',{},t)
  await settle(DB,player.owner,coins,t)
  await settle(DB,other.owner,diamonds,t)
  await command({DB,SCOPE:'Production'},player,'merge',{choice:'local',rev:0,snapshot:{settings,completed:[1,2],board:{}}},t)
  const attempt={...player,erase:async()=>{throw Error('offline')}}
  await assert.rejects(command({DB,SCOPE:'Production'},attempt,'delete',{code:''},t),/offline/)
  const retry=await command({DB,SCOPE:'Production'},player,'session',{},t+1)
  assert.equal(retry.account,session.account)
  assert.equal(retry.delete_only,true)
  await assert.rejects(command({DB,SCOPE:'Production'},player,'sync',{},t+1))
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM players').get().n,2)
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM fences').get().n,0)
  let calls=0
  const fresh={...player,authTime:t+5,erase:async()=>{calls++}}
  assert.deepEqual(await command({DB,SCOPE:'Production'},fresh,'delete',{code:''},t+5),{deleted:true})
  await assert.rejects(command({DB,SCOPE:'Production'},fresh,'delete',{code:''},t+6))
  assert.equal(calls,1)
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM players WHERE owner=?').get(player.owner).n,0)
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM ledger WHERE owner=?').get(player.owner).n,0)
  const kept=await command({DB,SCOPE:'Production'},other,'session',{},t+6)
  assert.equal(kept.account,otherSession.account)
  assert.equal(kept.wallet.diamonds,10)
})
test('loss of adult and ad claims permits erasure only, with fresh credentials',async()=>{
  for(const eligible of [true,false]){
    const DB=await setup('Production')
    await settle(DB,uid,coins,t)
    let erased=0
    const user={...id,eligible,ads:false,erase:async()=>{erased++}}
    if(!eligible){
      const view=await command({DB,SCOPE:'Production'},user,'session',{},t)
      assert.ok(view.delete_only && !view.wallet && !view.progress)
      await assert.rejects(command({DB,SCOPE:'Production'},user,'session',{eligible_adult:true},t))
      for(const op of ['sync','spend','purchase','merge'])await assert.rejects(command({DB,SCOPE:'Production'},user,op,{},t))
    }
    await assert.rejects(command({DB,SCOPE:'Production'},user,'quota',{},t))
    await assert.rejects(command({DB,SCOPE:'Production'},user,'delete',{code:''},t+301))
    await assert.rejects(command({DB,SCOPE:'Production'},user,'delete',{code:'',owner:'two'},t))
    assert.equal(erased,0)
    assert.ok((await command({DB,SCOPE:'Production'},user,'delete',{code:''},t)).deleted)
    assert.equal(erased,1)
    await assert.rejects(command({DB,SCOPE:'Production'},user,'session',{},t+1))
    await assert.rejects(command({DB,SCOPE:'Production'},user,'delete',{code:''},t+1))
    assert.equal(DB.conn.prepare('select count(*) n from players').get().n,0)
  }
})
test('all ten units, quota, late SSV, race, duplicate events, distinct UTC days',async()=>{
  for(const platform of ['ios','android']){
    const db=await setup()
    db.conn.prepare('INSERT INTO daily VALUES(?,?)').run(uid,'2025-01-01')
    let i=0
    for(const slot of ['coins','diamond','hint','undo','undo','daily_bonus']){
      const payload={platform,slot,day:slot==='daily_bonus'?'2025-01-01':''}
      const at=t+(i++)*125
      const results=await Promise.allSettled([1,2].map(()=>reserve(db,uid,payload,at)))
      assert.equal(results.filter(r=>r.status==='fulfilled').length,1)
      const {ticket}=results.find(r=>r.status==='fulfilled').value
      const event={ticket,at,quantity:offers[slot].qty,item:offers[slot].item,
        event:'ad:'+digest(String(i)),unit:layout[platform][slot].split('/')[1]}
      await assert.rejects(award(db,{...event,quantity:999},at))
      await assert.rejects(award(db,{...event,unit:layout[platform==='ios'?'android':'ios'][slot].split('/')[1]},at))
      const probe=await award(db,{...event,ticket:'pf_panel_check'},at)
      assert.equal(probe.credited,false)
      await Promise.all([1,2].map(()=>award(db,event,at+86400)))
      await assert.rejects(award(db,{...event,event:'changed'},at+86400))
    }
    assert.equal((await quota(db,uid,t+1000)).remaining,0)
    await assert.rejects(reserve(db,uid,{slot:'undo',platform,day:''},t+1100))
    assert.equal((await quota(db,uid,t+86400)).remaining,6)
    assert.deepEqual((await balances(db,uid)).wallet,{coins:350,diamonds:1,hint:1,undo:2})
  }
})
test('verify original Google bytes, reject altered query and duplicate fields',async()=>{
  const {publicKey,privateKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'})
  const load=async()=>new Map([['12',publicKey]])
  const raw='ad_unit=123&reward_item=%48int&reward_amount=1&timestamp=1735689600000&transaction_id=abc'
  function signed(s){return s+'&signature='+sign('sha256',Buffer.from(s),privateKey).toString('base64url')+'&key_id=12'}
  const msg=signed(raw)
  assert.equal((await signedReward(msg,load)).item,'Hint')
  assert.equal((await signedReward(msg,load)).at,1735689600)
  const micros=raw.replace('1735689600000','1735689600000123')
  assert.equal((await signedReward(signed(micros),load)).at,1735689600)
  await assert.rejects(signedReward(signed(raw.replace('1735689600000','17356896000001')),load))
  let stage=''
  await assert.rejects(signedReward(msg,async()=>{throw Error('offline')},s=>stage=s))
  assert.equal(stage,'ssv_keys')
  await assert.rejects(signedReward(msg.replace('123','124'),load,s=>stage=s))
  assert.equal(stage,'ssv_signature')
  await assert.rejects(signedReward(msg.replace('%48','H'),load))
  await assert.rejects(signedReward(signed(raw+'&reward_amount=1'),load))
  assert.throws(()=>strictJSON('{"x":1,"x":2}'))
})
test('health, closed endpoints and scoped Apple facts',async()=>{
  const DB=await setup()
  const r=async path=>worker.fetch(new Request('https://localhost/v1/'+path),{DB,SCOPE:'Sandbox'})
  assert.equal((await r('health')).status,200)
  assert.equal((await r('ssv')).status,400)
  assert.equal((await r('session')).status,403)
  const fact={appAccountToken:'handle',bundleId:bundle,environment:'Sandbox',productId:coins.product,
    quantity:1,type:'Consumable',transactionId:'1',inAppOwnershipType:'PURCHASED'}
  verifyFact(fact,'Sandbox','handle')
  for(const bad of [{quantity:2},{environment:'Production'},{appAccountToken:'other'},{type:'NonConsumable'},{bundleId:'other'}]){
    assert.throws(()=>verifyFact({...fact,...bad},'Sandbox','handle'))
  }
})

test('three different daily orders, UTC, undo path, one reservation per series',async()=>{
  const db=await setup(), day='2025-01-01', env={DB:db,SCOPE:'Production',LIVE_ADS:'approved',REVIEWED_MARKETS:reviewed}
  const orders=ordersFor(day).map(level=>level.solution)
  const submit=(orders,t0=t)=>command(env,id,'daily',{day,orders},t0,ios)
  await assert.rejects(submit(orders,t-1))
  await assert.rejects(submit(orders,t+31*86400))
  await assert.rejects(submit(orders.slice(0,2)))
  const wrong=structuredClone(orders)
  wrong[0][0].x=9
  await assert.rejects(submit(wrong))
  await assert.rejects(command(env,{...id,ads:false},'daily',{day,orders},t,ios))
  await assert.rejects(command({...env,SCOPE:'Sandbox'},id,'daily',{day,orders},t,ios))
  assert.deepEqual((await submit(orders)).series,[day])
  const ticket={day,platform:'ios',slot:'daily_bonus'}
  await reserve(db,uid,ticket,t)
  assert.deepEqual((await submit(orders)).series,[])
  await assert.rejects(reserve(db,uid,ticket,t+86400))
})

import {applyReview} from './permissions.mjs'
test('admin-only grants, scope, unrelated claims, denial invalidates sessions',async()=>{
  const user={localId:'fixture',customAttributes:JSON.stringify({other:true})}
  const admin=async(op,data)=>{
    if(op==='update')Object.assign(user,data)
    return {users:[user]}
  }
  const request={project:'punch-factory',uid:'fixture',decision:'adult-with-ads'}
  await assert.rejects(applyReview(request,admin,t))
  request.ageEvidenceChecked=true
  await assert.rejects(applyReview(request,admin,t))
  request.adPermissionChecked=true
  await assert.rejects(applyReview({...request,project:'other'},admin,t))
  await assert.rejects(applyReview({...request,uid:'different'},admin,t))
  assert.ok((await applyReview(request,admin,t)).changed)
  assert.equal((await applyReview(request,admin,t)).changed,false)
  assert.deepEqual(JSON.parse(user.customAttributes),{other:true,eligible_adult:true,ads_allowed:true})
  await applyReview({...request,decision:'deny'},admin,t+10)
  assert.ok(Number(user.validSince)>t+10)
  assert.deepEqual(JSON.parse(user.customAttributes),{other:true,eligible_adult:false,ads_allowed:false})
})

test('Firebase and Apple decisions through the HTTP boundary, no real credentials',async ctx=>{
  const now=Math.floor(Date.now()/1000)
  const env={DB:storage(),SCOPE:'Sandbox',FIREBASE_WEB_API_KEY:'test'}
  const issuer='https://securetoken.google.com/punch-factory'
  const backends=['google.com','apple.com']
  const rsa=generateKeyPairSync('rsa',{modulusLength:2048})
  const key={...rsa.publicKey.export({format:'jwk'}),kid:'local-issuer',alg:'RS256'}
  const encoded=x=>Buffer.from(JSON.stringify(x)).toString('base64url')
  const signed=claim=>{
    const input=encoded({alg:key.alg,kid:key.kid})+'.'+encoded({exp:now+1200,iat:now,...claim})
    return input+'.'+sign('sha256',Buffer.from(input),rsa.privateKey).toString('base64url')
  }
  const ec=generateKeyPairSync('ec',{namedCurve:'P-256'})
  env.APPLE_SIGN_IN_P8=ec.privateKey.export({format:'pem',type:'pkcs8'}).toString()
  const apple='https://appleid.apple.com'
  let subject, auth, events, record, denyApple
  ctx.mock.method(globalThis,'fetch',async(url,options)=>{
    assert.equal(options.redirect,'manual','workerd supports only follow/manual, no forwarding credentials')
    if(url==='https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com' ||
       url===apple+'/auth/keys')return Response.json({keys:[key]})
    if(url===apple+'/auth/token'){
      events.push('exchange')
      return Response.json({id_token:signed({iss:apple,aud:bundle,sub:subject}),refresh_token:'synthetic'})
    }
    if(url===apple+'/auth/revoke'){
      events.push('revoke')
      return new Response(null,{status:denyApple?400:200})
    }
    if(url.startsWith('https://identitytoolkit.googleapis.com/v1/accounts:')){
      if(JSON.parse(options.body).idToken!==auth)throw Error('wrong token')
      if(url.endsWith(':lookup?key=test'))return Response.json({users:[record]})
      if(url.endsWith(':delete?key=test')){events.push('delete');return Response.json({})}
    }
    throw Error('unexpected request')
  })
  const post=async(path,payload={})=>{
    const body=JSON.stringify(payload)
    return worker.fetch(new Request('https://localhost/v1/'+path,{method:'POST',body,headers:{
      authorization:'Bearer '+auth,'content-length':String(Buffer.byteLength(body)),'content-type':'application/json'
    }}),env)
  }
  for(const provider of backends){
    env.SCOPE='Sandbox'
    env.DB=storage()
    events=[]
    record={localId:'fixture-'+provider,validSince:now-300,providerUserInfo:[{providerId:provider,rawId:'fixture-subject'}]}
    const identity={aud:'punch-factory',iss:issuer,sub:record.localId,auth_time:now,firebase:{sign_in_provider:provider}}
    auth=signed(identity)
    const valid=auth
    auth='malformed'
    assert.deepEqual(await (await post('session')).json(),{error:'operation_denied',stage:'firebase_token'})
    auth=valid
    record.disabled=true
    assert.deepEqual(await (await post('session')).json(),{error:'operation_denied',stage:'firebase_lookup'})
    record.disabled=false
    const initial=await (await post('session')).json()
    assert.ok(initial.progress && initial.wallet && !initial.delete_only)
    assert.equal(initial.advertising.enabled,false)
    assert.deepEqual(await (await post('ad-policy')).json(),{advertising:{enabled:false}})
    assert.equal((await post('ad-policy',{region:'CA'})).status,403)
    assert.equal(Object.hasOwn(initial,'eligible_adult'),false)
    assert.equal((await post('session',{ads_allowed:true})).status,403)
    assert.equal((await post('quota')).status,403)
    assert.equal((await post('sync')).status,200)
    auth=signed({...identity,auth_time:now-700,eligible_adult:true,ads_allowed:true})
    assert.equal((await post('session')).status,403)
    auth=signed({...identity,eligible_adult:true,ads_allowed:true})
    const normal=await (await post('session')).json()
    assert.ok(normal.wallet)
    assert.equal((await post('quota')).status,200)
    auth=signed({...identity,eligible_adult:true,ads_allowed:false})
    assert.equal((await post('quota')).status,403)
    assert.equal((await post('sync')).status,200)
    auth=signed(identity)
    assert.equal((await post('session',{eligible_adult:true,ads_allowed:true})).status,403)
    assert.equal((await post('review',{decision:'adult'})).status,403)
    const limited=await (await post('session')).json()
    assert.equal(limited.account,normal.account)
    assert.equal(limited.delete_only,true)
    assert.equal(limited.wallet,undefined)
    for(const route of ['merge','purchase','sync','quota','reserve','spend'])
      assert.equal((await post(route)).status,403)
    const code={code:provider==='apple.com'?'fixture':''}
    // Same Firebase user in both realms. Count all provider calls before
    // separately exercising real Production dispatch with mocked providers.
    const sandbox=env.DB, production=storage('Production')
    env.DB=production
    env.SCOPE='Production'
    const untouched=await (await post('session')).json()
    assert.ok(untouched.wallet && untouched.progress && untouched.account!==initial.account)
    env.DB=sandbox
    env.SCOPE='Sandbox'
    const receipt='c'.repeat(64)
    for(const wrong of [code,{receipt,scope:'Production'},{receipt,code:'x'},{receipt,owner:normal.account}])
      assert.equal((await post('delete',wrong)).status,403)
    assert.deepEqual(await (await post('delete',{receipt})).json(),{deleted:true,sandbox:true})
    assert.deepEqual(events,[],'no Apple token exchange/revoke or Firebase deletion')
    assert.equal((await post('session')).status,403)
    assert.equal(env.DB.conn.prepare('SELECT count(*) n FROM players').get().n,0)
    env.DB=production
    env.SCOPE='Production'
    assert.equal((await (await post('session')).json()).account,untouched.account)
    assert.equal((await post('delete',{receipt})).status,403)
    assert.deepEqual(events,[])
    if(provider==='apple.com'){
      subject='different-subject'
      assert.equal((await post('delete',code)).status,403)
      subject='fixture-subject'
      denyApple=true
      assert.equal((await post('delete',code)).status,403)
      assert.deepEqual(events,['exchange','exchange','revoke'])
      events=[];denyApple=false
    }
    assert.equal((await post('delete',code)).status,200)
    assert.deepEqual(events,provider==='apple.com'?['exchange','revoke','delete']:['delete'])
    assert.equal((await post('session')).status,403)
    assert.equal((await post('delete',code)).status,403)
  }
})

const ios={country:'TR',platform:'ios',os:'26.2'}
const reviewed=JSON.stringify({TR:{ios:{approved:true,age_signal:'not_required',min_version:16}}})

test('ad policy is restricted to reviewed regions, platform and both admin grants',()=>{
  const scope={SCOPE:'Production',LIVE_ADS:'approved'}
  const row={approved:true,age_signal:'not_required',min_version:16}
  assert.equal(distribution(scope,id,ios).enabled,false)
  scope.REVIEWED_MARKETS=JSON.stringify({TR:{ios:row,android:{...row,age_signal:'adult'}}})
  assert.equal(distribution({...scope,LIVE_ADS:undefined},id,ios).enabled,false)
  assert.deepEqual(distribution(scope,id,ios),{enabled:true,country:'TR',rules:{ios:row}})
  for(const bad of [undefined,'XX','tr','TR-1'])assert.equal(distribution(scope,id,{...ios,country:bad}).enabled,false)
  for(const bad of [{ads:false},{eligible:false}])assert.equal(distribution(scope,{...id,...bad},ios).enabled,false)
  assert.equal(distribution({...scope,SCOPE:'Sandbox'},id,ios).enabled,false)
  assert.equal(distribution({...scope,REVIEWED_MARKETS:'{'},id,ios).enabled,false)
})

test('ordinary account, separate edge rules, signed ad settlement and loss of permissions',async()=>{
  const DB=storage()
  DB.conn.exec("UPDATE realm SET name='Production'")
  const env={SCOPE:'Production',LIVE_ADS:'approved',DB,REVIEWED_MARKETS:JSON.stringify({TR:{ios:{approved:true,age_signal:'not_required',min_version:16}}})}
  const identity={provider:'google',owner:'new-player',authTime:t,eligible:false,ads:false,standard:true}
  const session=await command(env,identity,'session',{},t,ios)
  assert.equal(session.advertising.enabled,true)
  assert.equal((await command(env,identity,'sync',{},t,{...ios,country:'XX'})).advertising.enabled,false)
  await assert.rejects(command(env,identity,'quota',{},t,{...ios,country:'XX'}))
  await assert.rejects(command(env,identity,'session',{country:'TR'},t,{...ios,country:'XX'}))
  const user={platform:'ios',slot:'coins',day:''}
  await assert.rejects(command(env,identity,'reserve',user,t,{...ios,country:'XX'}))
  await assert.rejects(command(env,identity,'reserve',{...user,platform:'android'},t,ios))
  const {ticket}=await command(env,identity,'reserve',user,t,ios)
  assert.equal((await balances(DB,identity.owner)).wallet.coins,0)
  const proof={ticket,at:t,item:'Jeton',quantity:300,event:'ad:'+digest('official-fixture'),unit:layout.ios.coins.split('/')[1]}
  await award(DB,proof,t)
  await award(DB,proof,t)
  assert.equal((await balances(DB,identity.owner)).wallet.coins,300)
  await command(env,{...identity,standard:false,eligible:true,ads:false},'session',{},t,ios)
  assert.equal((await command(env,identity,'session',{},t,ios)).delete_only,true)
  await assert.rejects(command(env,identity,'sync',{},t,ios))
  const revoked={...identity,erase:async()=>{}}
  assert.ok((await command(env,revoked,'delete',{code:''},t,ios)).deleted)
  assert.equal(DB.conn.prepare('SELECT count(*) AS n FROM access_overrides').get().n,0)
})

test('edge lookup ignores locale, spoofed geolocation and client flags, applies reviewed OS bounds',async()=>{
  const DB=storage()
  DB.conn.exec("UPDATE realm SET name='Production'")
  const row={approved:true,age_signal:'not_required',min_version:'16.2',max_version:'26.2.1'}
  const market={ios:row,regions:{CA:{ios:row,android:{...row,min_version:13}}}}
  const env={DB,SCOPE:'Production',LIVE_ADS:'approved',REVIEWED_MARKETS:JSON.stringify({US:market})}
  async function get(country,regionCode,platform='ios',os='26.2'){
    const request=new Request('https://localhost/v1/ad-policy',{headers:{
      'Accept-Language':'en-US','CF-IPCountry':'US','X-State':'CA','X-PF-Platform':platform,'X-PF-Version':os}})
    Object.defineProperty(request,'cf',{value:{country,regionCode}})
    const res=await worker.fetch(request,env)
    assert.equal(res.status,200)
    assert.equal(res.headers.get('Cache-Control'),'no-store')
    return (await res.json()).advertising.enabled
  }
  for(const [country,state] of [['US'],['XX','CA'],['US','TX'],['US','ca'],['CA','CA'],[undefined,'CA']])
    assert.equal(await get(country,state),false)
  for(const bad of ['','15','16.1.99','26.2.2','26.3','26.2/CA','26.2.1.0','x','0','026.2'])
    assert.equal(await get('US','CA','ios',bad),false)
  for(const good of ['16.2','16.2.1','26','26.2.1'])assert.equal(await get('US','CA','ios',good),true)
  assert.equal(await get('US','CA','android','14'),true)
  assert.equal(await get('US','CA','web','18'),false)
  assert.equal((await command(env,id,'session',{},t,ios)).advertising.enabled,false)
  await assert.rejects(command(env,id,'quota',{},t,ios))
  for(const bad of [{max_version:null},{max_version:'26.1'},{age_signal:'adult'},{approved:1},{min_version:'0.5'}]){
    env.REVIEWED_MARKETS=JSON.stringify({US:{ios:{...row,...bad}}})
    assert.equal(await get('US','CA'),false)
  }
  env.REVIEWED_MARKETS='{}'
  assert.equal(await get('US','CA'),false)
})

test('interrupted D1 erase recovers from scheduled cleanup or a receipt, never a second Firebase call',async()=>{
  for(const mode of ['scheduled','status','lost_confirmation']){
    const DB=await setup('Production'), receipt='b'.repeat(64)
    await settle(DB,uid,coins,t)
    await command({DB,SCOPE:'Production'},id,'merge',{choice:'local',rev:0,snapshot:{settings,completed:[1,2],board:{}}},t)
    let calls=0
    const player={...id,erase:async()=>{
      calls++
      DB.conn.exec(mode==='lost_confirmation'?
        "CREATE TRIGGER fault BEFORE UPDATE ON deletion_jobs WHEN NEW.phase='confirmed' BEGIN SELECT RAISE(ABORT,'outage'); END":
        "CREATE TRIGGER fault BEFORE DELETE ON players BEGIN SELECT RAISE(ABORT,'outage'); END")
    }}
    await assert.rejects(command({DB,SCOPE:'Production'},player,'delete',{code:'',receipt},t),/outage/)
    assert.equal(DB.conn.prepare('SELECT deleting FROM players').get().deleting,1)
    assert.equal(DB.conn.prepare('SELECT count(*) n FROM fences').get().n,0)
    assert.equal(DB.conn.prepare('SELECT receipt FROM deletion_jobs').get().receipt,digest(receipt))
    await assert.rejects(command({DB,SCOPE:'Production'},player,'delete',{code:'',receipt},t+1))
    assert.equal(calls,1)
    DB.conn.exec('DROP TRIGGER fault')
    if(mode!=='status')await cleanup(DB,t+601)
    assert.deepEqual(await deletionStatus(DB,{receipt:'c'.repeat(64)},t+602),{deleted:false})
    assert.deepEqual(await deletionStatus(DB,{receipt},t+602),mode==='lost_confirmation'?{deleted:false,cloud_purged:true}:{deleted:true})
    for(const table of ['players','access_overrides','ledger','daily','tickets'])
      assert.equal(DB.conn.prepare('SELECT count(*) n FROM '+table).get().n,0)
    assert.equal(DB.conn.prepare("SELECT expires FROM fences WHERE reference='uid:one'").get().expires,t+86400)
    assert.equal(DB.conn.prepare("SELECT expires FROM fences WHERE reference LIKE 'ios:%'").get().expires,t+180*86400)
    assert.equal(DB.conn.prepare('SELECT count(*) n FROM deletion_jobs WHERE owner IS NOT NULL').get().n,0)
    await cleanup(DB,t+86400)
    assert.deepEqual(await deletionStatus(DB,{receipt},t+86400),{deleted:false})
    assert.equal(DB.conn.prepare('SELECT count(*) n FROM deletion_jobs').get().n,0)
  }
})
test('single deletion claim, wrong or stale receipt and missing Apple authorization fail closed',async()=>{
  const DB=await setup('Production')
  let calls=0
  const provider={...id,erase:async()=>{calls++}}
  for(const code of ['','   '])await assert.rejects(command({DB,SCOPE:'Production'},{...provider,apple:'linked'},'delete',{code},t))
  await assert.rejects(command({DB,SCOPE:'Production'},provider,'delete',{code:'',receipt:'weak'},t))
  assert.equal(calls,0)
  const attempts=await Promise.allSettled(['a','b'].map(x=>command({DB,SCOPE:'Production'},provider,'delete',{code:'',receipt:x.repeat(64)},t)))
  assert.equal(attempts.filter(r=>r.status==='fulfilled').length,1)
  assert.equal(calls,1)
  const body=JSON.stringify({receipt:'a'.repeat(64)})
  const status=async extra=>worker.fetch(new Request('https://localhost/v1/delete-status',{method:'POST',body,
    headers:{'content-type':'application/json','content-length':String(body.length),...extra}}),{SCOPE:'Production',DB})
  assert.equal((await status({authorization:'Bearer forbidden'})).status,403)
  assert.deepEqual(await (await status({})).json(),{deleted:false})
})
test('a redirect from a provider never receives an identity or follows a Location',async ctx=>{
  let calls=0, status=301
  ctx.mock.method(globalThis,'fetch',async(url,options)=>{
    calls++
    assert.equal(options.redirect,'manual')
    return new Response(null,{status,headers:{Location:'https://invalid.example/'}})
  })
  const header=Buffer.from(JSON.stringify({alg:'RS256',kid:'redirect'})).toString('base64url')
  // Test a fresh verifier cache rather than reusing a previous issuer fixture.
  const verifier=await import('./providers.mjs?redirect')
  for(status of [301,302,303,307,308]){
    const stages=[]
    await assert.rejects(verifier.identify({FIREBASE_WEB_API_KEY:'fixture'},'Bearer '+header+'.x.y',s=>stages.push(s)),/provider rejected/)
    assert.deepEqual(stages,['firebase_token','firebase_keys'])
  }
  assert.equal(calls,5)
})

test('Sandbox scoped deletion survives failed D1 cleanup without provider calls or stale logins',async()=>{
  const DB=await setup(), env={SCOPE:'Sandbox',DB}
  let calls=0
  const player={...id,apple:'linked',erase:async()=>{calls++}}
  const other={...id,owner:'second'}
  const receipt='a'.repeat(64)
  await command(env,other,'session',{},t)
  await settle(DB,uid,coins,t)
  await settle(DB,other.owner,diamonds,t)
  await command(env,player,'merge',{choice:'local',rev:0,snapshot:{settings,completed:[1],board:{}}},t)
  await assert.rejects(command(env,player,'delete',{receipt},t+301))
  await assert.rejects(command(env,{...player,provider:'google'},'delete',{receipt},t))
  await assert.rejects(command({...env,SCOPE:'Production'},player,'delete',{code:'x',receipt},t))
  DB.conn.exec("CREATE TRIGGER fault BEFORE DELETE ON players BEGIN SELECT RAISE(ABORT,'outage'); END")
  await assert.rejects(command(env,player,'delete',{receipt},t),/outage/)
  await assert.rejects(command(env,player,'sync',{},t))
  await assert.rejects(command(env,player,'delete',{receipt},t))
  DB.conn.exec("DROP TRIGGER fault")
  await cleanup(DB,t+5)
  assert.deepEqual(await deletionStatus(DB,{receipt},t+7),{deleted:true})
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM players WHERE owner=?').get(uid).n,0)
  assert.equal((await balances(DB,uid)).wallet.coins,0)
  assert.equal((await command(env,other,'sync',{},t+9)).wallet.diamonds,10)
  await assert.rejects(command(env,player,'session',{},t+86399))
  await cleanup(DB,t+86401)
  assert.deepEqual(await deletionStatus(DB,{receipt},t+86401),{deleted:false})
  await assert.rejects(command(env,player,'session',{},t+86402))
  const fresh={...player,authTime:t+86402}
  const user=await command(env,fresh,'session',{},fresh.authTime)
  assert.equal(user.wallet.coins,0)
  assert.deepEqual(user.progress.state,{})
  assert.equal(DB.conn.prepare('SELECT expires FROM fences').get().expires,t+180*86400)
  assert.equal(calls,0)
})

test('stalled pre-revocation deletion expires without erasing the player',async()=>{
  const DB=await setup()
  DB.conn.prepare("INSERT INTO deletion_jobs VALUES (?,?,?,'revoking')").run('a',uid,t)
  await cleanup(DB,t+601)
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM deletion_jobs').get().n,0)
  assert.equal(DB.conn.prepare('SELECT deleting FROM players WHERE owner=?').get(uid).deleting,0)
})

test('Build 7 explicit new login after erasure, persistent provider sessions and replay boundaries',async()=>{
  for (const provider of ['apple','google']){
    const DB=storage(),env={SCOPE:'Sandbox',DB}, before={...id,provider}
    const old=await command(env,before,'session',{mode:'login'},t)
    await settle(DB,uid,coins,t)
    const erased=t+90000
    assert.equal((await command(env,before,'session',{mode:'restore'},erased)).wallet.coins,500)
    await assert.rejects(command(env,before,'delete',{receipt:'b'.repeat(64)},erased))
    const fresh={...before,authTime:erased}
    assert.deepEqual(await command(env,fresh,'delete',{receipt:'b'.repeat(64)},erased),{deleted:true,sandbox:true})
    await assert.rejects(command(env,{...fresh,iat:erased+3},'session',{mode:'login'},erased+5))
    const next={...before,authTime:erased+5}
    assert.deepEqual(await command(env,next,'session',{mode:'restore'},erased+5),{absent:true})
    const player=await command(env,next,'session',{mode:'login'},erased+5)
    assert.notEqual(player.account,old.account)
    assert.equal(player.recreated,true)
    assert.equal(player.wallet.coins,0)
    assert.equal(player.progress.rev,0)
    await assert.rejects(settle(DB,uid,coins,erased+12))
    await cleanup(DB,erased+86401)
    for(const path of ['session','sync','delete'])
      await assert.rejects(command(env,{...fresh,iat:erased+86402},path,{},erased+86402))
    assert.equal((await command(env,next,'session',{mode:'restore'},erased+86402)).account,player.account)
    assert.equal((await command(env,{...next,authTime:erased+86403},'delete',{receipt:'c'.repeat(64)},erased+86403)).deleted,true)
  }
})
test('Build 7 remove ads verifies its own type, account, refund and idempotence without minting currency',async()=>{
  const product=bundle+'.remove_ads', transaction=digest('333')
  const row={productId:product,appAccountToken:'holder',type:'Non-Consumable',bundleId:bundle,environment:'Production',
    inAppOwnershipType:'PURCHASED',quantity:1,transactionId:'333'}
  verifyFact(row,'Production','holder')
  for(const bad of [{type:'Consumable'},{productId:coins.product},{environment:'Sandbox'},{appAccountToken:'other'},{quantity:2}])
    assert.throws(()=>verifyFact({...row,...bad},'Production','holder'))
  const DB=await setup()
  await command({DB},{...id,owner:'two'},'session',{},t)
  for(const revoked of [false,false,true,false]){
    const fact=await settle(DB,uid,{product,transaction,revoked},t)
    assert.equal(fact.verified,true)
    await assert.rejects(settle(DB,'two',{product,transaction,revoked},t))
  }
  assert.equal(DB.conn.prepare('SELECT revoked FROM entitlements').get().revoked,1)
  assert.equal((await balances(DB,uid)).wallet.coins,0)
  assert.equal(DB.conn.prepare('SELECT count(*) n FROM ledger').get().n,0)
})

test('city after a local step, mixed funds, replay and insufficient balance',async()=>{
  const db=await setup()
  await settle(db,uid,coins,t)
  const act={city_step:1,contribution:200}
  for(let i=0;i<2;i++){
    const bill=await spend(db,uid,key(40),act,t)
    assert.equal(bill.wallet.coins,300)
    assert.equal(bill.applied,200)
    assert.deepEqual(bill.city_funds,{'1':200})
    assert.equal(bill.built,0)
  }
  for(const input of [act,{city_step:1,contribution:1},{city_step:2,contribution:301},{city_step:0,contribution:0},
      {city_step:0,contribution:301},{city_step:36,contribution:1},{city_step:2,contribution:-1}]){
    await assert.rejects(spend(db,uid,key(41),input,t))
  }
  await settle(db,uid,diamonds,t)
  const hint={helper:'hint',fund:'diamonds',binding:digest('first'),contribution:1}
  for(let i=0;i<2;i++)assert.equal((await spend(db,uid,key(42),hint,t)).wallet.diamonds,9)
  await assert.rejects(spend(db,uid,key(43),{...hint,helper:'undo'},t))
  assert.equal((await balances(db,uid)).wallet.coins,300)
})

test('AdMob panel sample is signed, time limited, and never receives a reward',async()=>{
  const db=await setup('Production')
  const env={DB:db,SCOPE:'Production'}
  const at=Math.floor(Date.now()/1000)
  const {publicKey,privateKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'})
  const previous=globalThis.fetch
  const sample='1234567890'
  assert.ok(!Object.values(layout).some(p=>Object.values(p).some(unit=>unit.endsWith('/'+sample))))
  const original=db.conn.prepare('SELECT total_changes() AS n').get().n
  const url='https://www.gstatic.com/admob/reward/verifier-keys.json'
  const request=raw=>worker.fetch(new Request('https://example.test/v1/ssv?'+raw),env)
  const query=(data={})=>{
    const body=new URLSearchParams({ad_network:'1',ad_unit:sample,custom_data:'pf_panel_check',
      reward_amount:300,reward_item:'Jeton',timestamp:at*1000,transaction_id:'panel-example',...data}).toString()
    return body+'&signature='+sign('sha256',Buffer.from(body),privateKey).toString('base64url')+'&key_id=42'
  }
  try{
    globalThis.fetch=async endpoint=>{
      assert.equal(endpoint,url)
      return Response.json({keys:[{keyId:42,pem:publicKey.export({format:'pem',type:'spki'})}]})
    }
    for(const {item,qty} of Object.values(offers)){
      const raw=query({reward_amount:qty,reward_item:item})
      const response=await request(raw)
      assert.equal(response.status,200)
      assert.deepEqual(await response.json(),{accepted:true,credited:false})
    }
    for(const update of [{custom_data:''},{custom_data:'a'.repeat(43)},{ad_unit:'9999999999'},
      {timestamp:(at-3601)*1000},{timestamp:(at+90)*1000},{reward_amount:301},{reward_item:'Wrong'}]){
      assert.equal((await request(query(update))).status,400)
    }
    assert.equal((await request(query().replace('reward_amount=300','reward_amount=50'))).status,400)
    assert.equal((await request('ad_unit=1234567890&custom_data=pf_panel_check')).status,400)
    assert.equal(db.conn.prepare('SELECT total_changes() AS n').get().n,original)
  }finally{
    globalThis.fetch=previous
  }
})
