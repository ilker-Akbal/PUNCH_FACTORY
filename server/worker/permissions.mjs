// Trusted operator process only. It is intentionally outside the Worker
// dependency graph. No end-user token, URL or in-game age choice can grant
// these privileges. The caller must already hold Firebase Auth admin access.
import {Buffer} from 'node:buffer'
import {isDeepStrictEqual} from 'node:util'

const base='https://identitytoolkit.googleapis.com/v1/projects/punch-factory/accounts:'
const check=value=>{if(!value)throw Error('Access review refused')}
export async function administer(accessToken,operation,payload){
  check(typeof accessToken==='string' && accessToken.length>32)
  check(['lookup','update'].includes(operation))
  const response=await fetch(base+operation,{redirect:'error',signal:AbortSignal.timeout(12000),
    method:'POST',headers:{Authorization:'Bearer '+accessToken,'Content-Type':'application/json'},
    body:JSON.stringify(payload)})
  check(response.ok)
  return response.json()
}

export async function applyReview(review,admin,now=Math.floor(Date.now()/1000)){
  const {uid,decision}=review
  check(typeof uid==='string' && uid.length>0 && uid.length<=128)
  check(review.project==='punch-factory' && ['deny','adult','adult-with-ads'].includes(decision))
  check(decision==='deny'||review.ageEvidenceChecked===true)
  check(decision!=='adult-with-ads'||review.adPermissionChecked===true)
  const lookup=async()=>{
    const {users}=await admin('lookup',{localId:[uid]})
    check(users?.length===1 && users[0].localId===uid)
    return users[0]
  }
  const record=await lookup()
  check(decision==='deny'||!record.disabled)
  const claims=JSON.parse(record.customAttributes||'{}')
  check(claims && typeof claims==='object' && !Array.isArray(claims))
  const values={...claims,eligible_adult:decision!=='deny',ads_allowed:decision==='adult-with-ads'}
  if(isDeepStrictEqual(values,claims))return {changed:false}
  const customAttributes=JSON.stringify(values)
  check(Buffer.byteLength(customAttributes)<=1000)
  const invalidates=(claims.eligible_adult&&!values.eligible_adult)||(claims.ads_allowed&&!values.ads_allowed)
  const update={localId:uid,customAttributes}
  if(invalidates)update.validSince=String(Math.max(now+1,Number(record.validSince||0)))
  await admin('update',update)
  const current=await lookup()
  check(isDeepStrictEqual(JSON.parse(current.customAttributes),values))
  if(invalidates)check(Number(current.validSince)>=now)
  return {changed:true,revoked:!!invalidates}
}
