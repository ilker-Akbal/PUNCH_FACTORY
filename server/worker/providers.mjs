import {createHash,createPublicKey,sign,verify} from 'node:crypto'
import {Buffer} from 'node:buffer'
import {bundle,products,removeAds,requireValid as check} from './game.mjs'

const project='punch-factory'
export const digest=s=>createHash('sha256').update(s).digest('hex')
const parse=s=>JSON.parse(Buffer.from(s,'base64url').toString())
const now=()=>Math.floor(Date.now()/1000)
const cache=new Map()
async function get(url,options={}) {
  // workerd rejects redirect:"error" before sending a request. Never follow
  // redirects with a token, OAuth authorization code or purchase proof.
  const response=await fetch(url,{...options,signal:AbortSignal.timeout(8000),redirect:'manual'})
  if(!response.ok || response.redirected)throw Object.assign(Error('provider rejected'),{rejected:response.status>=300 && response.status<500})
  return response
}
async function keys(url, kid) {
  const old=cache.get(url)
  if(old && now()-old.at<3600 && (old.values.has(kid)||now()-old.at<30))return old.values
  const {keys}=await (await get(url)).json()
  const values=new Map(keys.map(k=>[String(k.kid??k.keyId),k.pem||createPublicKey({key:k,format:'jwk'})]))
  check(values.size>0)
  cache.set(url,{values,at:now()})
  return values
}
async function jwt(token,uri,issuer,audience,stage) {
  check(typeof token==='string' && token.length<16384)
  const parts=token.split('.')
  check(parts.length===3)
  const header=parse(parts[0])
  check(header.alg==='RS256' && typeof header.kid==='string')
  stage?.('firebase_keys')
  const key=(await keys(uri,header.kid)).get(header.kid)
  stage?.('firebase_token')
  check(key && verify('SHA256',Buffer.from(parts.slice(0,2).join('.')),key,Buffer.from(parts[2],'base64url')))
  const c=parse(parts[1])
  check(c.iss===issuer && c.aud===audience && Number.isInteger(c.exp) && c.exp>now() &&
    Number.isInteger(c.iat) && c.iat<=now()+30 && typeof c.sub==='string' && c.sub.length>0 && c.sub.length<=128)
  return c
}
async function account(env,op,idToken){
  const response=await get('https://identitytoolkit.googleapis.com/v1/accounts:'+op+'?key='+encodeURIComponent(env.FIREBASE_WEB_API_KEY),
    {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken})})
  return response.json()
}
export async function identify(env,header,stage=()=>{}) {
  stage('firebase_token')
  check(env.FIREBASE_WEB_API_KEY && header?.startsWith('Bearer '))
  const idToken=header.slice(7)
  const c=await jwt(idToken,'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com',
    'https://securetoken.google.com/'+project,project,stage)
  check(['apple.com','google.com'].includes(c.firebase.sign_in_provider) &&
    Number.isInteger(c.auth_time) && c.auth_time>0 && c.auth_time<=now())
  stage('firebase_lookup')
  const users=(await account(env,'lookup',idToken)).users
  check(users?.length===1 && users[0].localId===c.sub && !users[0].disabled &&
    Number(users[0].validSince||0)<=c.auth_time)
  const providers=users[0].providerUserInfo||[]
  check(providers.some(v=>v.providerId===c.firebase.sign_in_provider))
  // A missing Apple subject must never turn a linked account into a
  // non-Apple deletion that skips token revocation.
  check(!providers.some(v=>v.providerId==='apple.com' && !v.rawId))
  return {owner:digest(project+':'+env.SCOPE+':'+c.sub),authTime:c.auth_time,provider:c.firebase.sign_in_provider.split('.')[0],
    // Firebase proves who signed in. It never proves the user's age.
    // Standard sessions carry no privileged role or ad-consent assertion.
    standard:!Object.hasOwn(c,'eligible_adult') && !Object.hasOwn(c,'ads_allowed'),
    eligible:c.eligible_adult===true,ads:c.ads_allowed===true,apple:providers.find(v=>v.providerId==='apple.com')?.rawId,
    erase:async()=>{
      check(env.SCOPE==='Production')
      try{const result=await account(env,'delete',idToken);check(result && !result.error)}
      catch(error){throw Object.assign(Error('identity deletion'),{uncertain:!error.rejected})}
    }}
}
function assertion(key,kid,claims){
  const encode=obj=>Buffer.from(JSON.stringify(obj)).toString('base64url')
  const input=encode({alg:'ES256',typ:'JWT',kid})+'.'+encode({iat:now(),exp:now()+240,...claims})
  return input+'.'+sign('sha256',Buffer.from(input),{key,dsaEncoding:'ieee-p1363'}).toString('base64url')
}
export async function revokeApple(env,subject,code){
  check(env.SCOPE==='Production' && subject && code && env.APPLE_SIGN_IN_P8)
  const aud='https://appleid.apple.com'
  const client_secret=assertion(env.APPLE_SIGN_IN_P8,'96P5D99UGD',{iss:'4WNJT722WH',sub:bundle,aud})
  const send=(op,data)=>get(aud+'/auth/'+op,{method:'POST',
    body:new URLSearchParams({client_id:bundle,client_secret,...data})})
  const tokens=await (await send('token',{code,grant_type:'authorization_code'})).json()
  const claims=await jwt(tokens.id_token,aud+'/auth/keys',aud,bundle)
  check(claims.sub===subject && tokens.refresh_token)
  await send('revoke',{token:tokens.refresh_token,token_type_hint:'refresh_token'})
}
const verifiers=new Map()
async function apple(env){
  check(['Sandbox','Production'].includes(env.SCOPE))
  if (!verifiers.has(env.SCOPE)){
    // The Apple module initializes a random source. Workers only allow
    // that inside a request, never during isolate startup.
    const {SignedDataVerifier}=await import('@apple/app-store-server-library/dist/jws_verification.js')
    const root=Buffer.from(await (await get('https://www.apple.com/certificateauthority/AppleRootCA-G3.cer')).arrayBuffer())
    check(digest(root)==='63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179')
    verifiers.set(env.SCOPE,new SignedDataVerifier([root],true,env.SCOPE,bundle,6846812876))
  }
  return verifiers.get(env.SCOPE)
}
export function verifyFact(row,scope,handle){
  const permanent=row.productId===removeAds
  check(typeof handle==='string' && handle.length>0 && row.bundleId===bundle && row.environment===scope &&
    (permanent || products.has(row.productId)) &&
    row.appAccountToken?.toLowerCase()===handle && row.inAppOwnershipType==='PURCHASED' &&
    row.type===(permanent?'Non-Consumable':'Consumable') && row.quantity===1 && /^[1-9][0-9]{0,29}$/.test(row.transactionId))
}
export async function purchase(env,proof,handle){
  check(typeof proof==='string' && proof.length<65536 && env.IAP_PRIVATE_KEY && env.IAP_KEY_ID && env.IAP_ISSUER_ID)
  const verifier=await apple(env)
  const row=await verifier.verifyAndDecodeTransaction(proof)
  verifyFact(row,env.SCOPE,handle)
  const token=assertion(env.IAP_PRIVATE_KEY,env.IAP_KEY_ID,{iss:env.IAP_ISSUER_ID,aud:'appstoreconnect-v1',bid:bundle})
  const api=env.SCOPE==='Sandbox'?'api.storekit-sandbox.apple.com':'api.storekit.apple.com'
  const latest=await (await get('https://'+api+'/inApps/v1/transactions/'+row.transactionId,
    {headers:{Authorization:'Bearer '+token}})).json()
  const fact=await verifier.verifyAndDecodeTransaction(latest.signedTransactionInfo)
  verifyFact(fact,env.SCOPE,handle)
  check(row.productId===fact.productId && row.transactionId===fact.transactionId)
  return {product:row.productId,transaction:digest(row.transactionId),revoked:fact.revocationDate!=null||row.revocationDate!=null||fact.revocationReason!=null||row.revocationReason!=null}
}
export async function refundNotification(env,signedPayload){
  const v=await apple(env)
  const info=await v.verifyAndDecodeNotification(signedPayload)
  check(['REFUND','REVOKE'].includes(info.notificationType) && info.data.bundleId===bundle &&
    info.data.environment===env.SCOPE)
  const proof=info.data.signedTransactionInfo
  const row=await v.verifyAndDecodeTransaction(proof)
  const handle=row.appAccountToken.toLowerCase()
  const fact=await purchase(env,proof,handle)
  check(fact.revoked)
  return {handle,fact}
}
export async function signedReward(raw, load=keys, stage=()=>{}) {
  stage("ssv_format")
  // Verify Google's exact bytes before decoding URL fields. Never log the URL.
  check(raw.length>0 && raw.length<8192 && !/[^!-~]/.test(raw))
  const pieces=/^(.+)&signature=([A-Za-z0-9_-]+={0,2})&key_id=([0-9]+)$/.exec(raw)
  check(pieces)
  const [,body,sig,kid]=pieces
  stage('ssv_keys')
  const key=(await load('https://www.gstatic.com/admob/reward/verifier-keys.json',kid)).get(kid)
  check(key)
  stage('ssv_signature')
  check(verify('sha256',Buffer.from(body,'ascii'),key,Buffer.from(sig,'base64url')))
  stage('ssv_fields')
  const args=new URLSearchParams(body)
  const obj=Object.fromEntries(args)
  check([...args].length===Object.keys(obj).length && !args.has('signature') && !args.has('key_id'))
  for(const k of ['reward_amount','timestamp','ad_unit'])check(/^[0-9]{1,16}$/.test(obj[k]))
  check(typeof obj.transaction_id==='string' && obj.transaction_id.length>0 && obj.transaction_id.length<=256)
  // The Google parameter table names milliseconds but its example is
  // 16 digits. Convert only those exact widths after signature validation.
  check(/^[1-9][0-9]{12}(?:[0-9]{3})?$/.test(obj.timestamp))
  const at=Number(obj.timestamp.slice(0,10))
  return {event:'ad:'+digest(obj.transaction_id),ticket:obj.custom_data,unit:obj.ad_unit,
    item:obj.reward_item,quantity:Number(obj.reward_amount),at}
}
