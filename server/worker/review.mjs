// Run in a trusted administrative process, outside the public Worker.
// Supply a Google OAuth access token and a reviewed decision on protected
// stdin. No private service-account key or client-facing grant endpoint.
import {applyReview,administer} from './permissions.mjs'
import {stdin} from 'node:process'

try {
  if(stdin.isTTY || process.argv.length!==2)throw Error()
  let raw=''
  for await(const part of stdin){
    raw+=part
    if(raw.length>16384)throw Error()
  }
  const {accessToken,review}=JSON.parse(raw)
  const result=await applyReview(review,(op,body)=>administer(accessToken,op,body))
  console.log(JSON.stringify(result))
}catch{
  console.error('Account review failed. No claim values logged.')
  process.exitCode=1
}
