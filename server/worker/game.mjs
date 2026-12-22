// Mirror FactoryRules. A client can select a save, never a price or a balance.
import {createHash} from 'node:crypto'
import templates from '../../data/mode_templates.json' with {type:'json'}
import levels from '../../data/levels.json' with {type: 'json'}
import catalog from '../../data/store_catalog.json' with {type: 'json'}
import policy from '../policy.json' with {type: 'json'}
export const offers = policy.rewards
export const removeAds = catalog.remove_ads.id
export const products = new Map(catalog.consumables.map(p => [p.id,p]))
export const bundle = 'com.ilkerakbal.punchfactory'
export function requireValid(ok) {
  if (!ok) throw new Error('invalid')
}
export function fields(obj, names) {
  requireValid(obj && typeof obj === 'object' && !Array.isArray(obj) &&
    Object.keys(obj).length === names.length && names.every(k => Object.hasOwn(obj,k)))
}
export function price(step) {
  requireValid(Number.isInteger(step) && step>=0 && step<36)
  const i=Math.floor(step/4)
  return [300*(i+1),300+50*Math.floor(i/2),400+50*Math.floor((i+1)/2),500+50*i][step%4]
}
function rotation(recipe,n) {
  let parts=recipe.cells.map(([x,y,c])=>{
    for(let i=0;i<n;i++) [x,y]=[-y,x]
    return [x,y,c]
  })
  const left=Math.min(...parts.map(p=>p[0])),top=Math.min(...parts.map(p=>p[1]))
  return parts.map(([x,y,c])=>[x-left,y-top,c])
}
export function start(level) {
  return {level_id:level.id,board:level.board.map(row=>row.map(x=>Array.isArray(x)?x:x?[x]:[])),
    remaining:Object.fromEntries(level.recipes.map(r=>[r.id,r.quantity])),produced:[],pins:level.pins||[]}
}
const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b)
export function cut(state,recipe,x,y,turn) {
  const cells=rotation(recipe,turn).map(([dx,dy,c])=>[x+dx,y+dy,c])
  const fixed=new Set(state.pins.map(p=>p.join(',')))
  if (!state.remaining[recipe.id] || !recipe.rotations.includes(turn) ||
      !cells.every(([i,j,c])=>c && !fixed.has(i+','+j) && state.board[j]?.[i]?.[0]===c)) return
  const next=structuredClone(state)
  for(const [i,j] of cells) next.board[j][i].shift()
  for(let i=0;i<6;i++){
    let dest=5
    for(let j=5;j>=0;j--){
      if(fixed.has(i+','+j)){dest=j-1;continue}
      if(next.board[j][i].length){
        if(dest!==j){next.board[dest][i]=next.board[j][i]; next.board[j][i]=[]}
        dest--
      }
    }
  }
  next.produced.push(recipe.slots[recipe.quantity-next.remaining[recipe.id]--])
  return next
}
function equalState(a,b) {
  return a && a.level_id===b.level_id && same(a.board,b.board) && same(a.pins,b.pins)
    && same(a.produced,b.produced) && Object.keys(a.remaining).length===Object.keys(b.remaining).length
    && Object.keys(a.remaining).every(k=>a.remaining[k]===b.remaining[k])
}
function reachable(level,a,b){
  for(const r of level.recipes){
    if (!a.remaining[r.id] || r.slots[r.quantity-a.remaining[r.id]]!==b.produced.at(-1))continue
    for(const turn of r.rotations)for(let y=0;y<6;y++)for(let x=0;x<6;x++){
      if(equalState(cut(a,r,x,y,turn),b))return true
    }
  }
  return false
}
export function validate(state) {
  const city=Object.hasOwn(state,'city')
  fields(state,city?['completed','board','settings','city']:['completed','board','settings'])
  if(city)requireValid(Number.isSafeInteger(state.city) && state.city>=0 && state.city<=36 &&
    (!state.city || state.completed?.length>=2))
  const {board,settings:s,completed:ids}=state
  requireValid(Array.isArray(ids) && ids.length<=300 && ids.every((v,i)=>v===i+1))
  const flags=['sound','haptics','high_contrast','reduced_motion']
  fields(s,[...flags,'language','effects','text_size','music_volume','sfx_volume'])
  requireValid(flags.every(k=>typeof s[k]==='boolean') && ['tr','en'].includes(s.language) &&
    ['standard','low'].includes(s.effects) && ['normal','large'].includes(s.text_size) &&
    [s.music_volume,s.sfx_volume].every(v=>Number.isFinite(v)&&v>=0&&v<=1))
  if (!Object.keys(board).length){fields(board,[]);return}
  const {history,...current}=board
  const level=levels[board.level_id-1]
  requireValid(level && board.level_id<=ids.length+1 && Array.isArray(history) &&
    history.length<=level.recipes.reduce((n,r)=>n+r.quantity,0))
  let prior
  for(const row of [...history,current]){
    fields(row,['level_id','remaining','board','pins','produced'])
    requireValid(prior?reachable(level,prior,row):equalState(start(level),row))
    prior=row
  }
}

// Daily variations use a bijective colour permutation. The legal sequence
// of recipe ids and rotations is identical on the unpermuted template.
export function ordersFor(day) {
  const result=[]
  for(const group of ['easy','medium','advanced']){
    const eligible=templates.filter(v=>v.allowed_modes.includes('daily') && v.difficulty_group===group &&
      !result.some(r=>r.template_id===v.template_id))
    const fresh=eligible.filter(v=>!result.some(r=>r.product===v.product))
    const pool=fresh.length?fresh:eligible
    const seed=JSON.stringify(['1','0.4.0-modes.1','daily',day,result.length+1])
    const hash=createHash('sha256').update(seed+':template').digest('hex')
    result.push(pool[parseInt(hash.slice(0,8),16)%pool.length])
  }
  return result
}
export function verifyDaily(day,orders,t){
  requireValid(/^\d{4}-\d\d-\d\d$/.test(day) && Number.isFinite(Date.parse(day)) &&
    new Date(day).toISOString().slice(0,10)===day && Date.parse(day)/1000<=t &&
    t-Date.parse(day)/1000<31*86400 && Array.isArray(orders) && orders.length===3)
  for(const [i,level] of ordersFor(day).entries()){
    let state=start(level)
    const path=orders[i]
    requireValid(Array.isArray(path) && path.length===level.recipes.reduce((n,r)=>n+r.quantity,0))
    for(const move of path){
      fields(move,['recipe','x','y','rotation'])
      requireValid([move.x,move.y,move.rotation].every(Number.isSafeInteger))
      const recipe=level.recipes.find(r=>r.id===move.recipe)
      requireValid(recipe && (state=cut(state,recipe,move.x,move.y,move.rotation)))
    }
    requireValid(Object.values(state.remaining).every(n=>n===0))
  }
}
