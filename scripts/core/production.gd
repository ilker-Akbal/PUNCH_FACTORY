class_name FactoryProduction
extends RefCounted
## Only campaign first completions supply free stock. Paid stock and consumption
## are reconstructed from the same journal that records the quoted belt tier.
const PARTS = ["press","material_rack","work_light"]
const BOOSTS = ["trial","rescue"]
const VERSION = 1

static func fresh(owned: Dictionary, refund: int=0) -> Dictionary:
	return {"initial_parts":parts(owned),"room_refund":refund,"operations":[]}

static func parts(owned: Dictionary) -> Dictionary:
	return {"press":owned.press,"material_rack":owned.material_rack,"work_light":owned.work_light}

static func belt(owned: Dictionary) -> int:
	return mini(int(owned.press),mini(int(owned.material_rack),int(owned.work_light)))

static func price(kind: String, tier: int) -> int:
	return (200 if kind=="trial" else 300)-25*tier

static func earned(count: int, kind: String) -> int:
	return floori(float(count+(5 if kind=="trial" else 0))/10.0)

static func stock(e: Dictionary, kind: String) -> int:
	var balance=earned(e.get("track",{}).get("joined",e.get("circuits",{}).get("entered",e.rewarded_ids.size())),kind)
	for op in e.production.operations:
		if op.kind==kind: balance+=op.made-op.used
	return balance

static func access(p: Dictionary) -> Dictionary:
	var ctx=p.assists.attempts.get("campaign",{})
	if ctx.is_empty() or p.active.is_empty(): return {}
	return {"attempt":ctx.id,"serial":ctx.serial,"board":ctx.source_key,"level":p.active.level_id}

static func trial_paid(p: Dictionary) -> bool:
	var ctx=p.assists.attempts.get("campaign",{})
	return ctx.has("trial") and ctx.source_key==JSON.stringify(p.active,"",true).sha256_text()

static func operation(owned: Dictionary, seq: int, count: int, kind: String, use: bool, balance: int, binding: Dictionary) -> Dictionary:
	var tier=belt(owned)
	var op={"seq":seq,"version":VERSION,"tier":tier,"count":count,"kind":kind,
		"cost":0,"made":0,"used":0,"binding":binding,"target":0,"parts":[]}
	if kind=="upgrade" or kind in PARTS:
		if use or not binding.is_empty(): return {}
		op.target=(tier if kind=="upgrade" else int(owned[kind]))+1
		if op.target>3: return {}
		for id in PARTS:
			if (kind=="upgrade" or id==kind) and int(owned[id])<op.target:
				op.parts.append(id)
				op.cost+=FactoryEconomy.price(id,op.target)
	elif kind in BOOSTS:
		if use!=(not binding.is_empty()): return {}
		op.used=int(use)
		op.made=int(not use or balance==0)
		op.cost=op.made*price(kind,tier)
	else: return {}
	op.id=JSON.stringify(op,"",true).sha256_text()
	return op

static func quote(p: Dictionary, kind: String, use: bool=false) -> Dictionary:
	var e=p.economy
	if TrackPilot.isolated(p) and (not use or kind not in BOOSTS or stock(e,kind)<=0): return {}
	var binding=access(p) if use else {}
	if use and (binding.is_empty() or binding.board!=JSON.stringify(p.active,"",true).sha256_text()): return {}
	if use and kind=="trial" and trial_paid(p): return {}
	return operation(e.owned,e.production.operations.size(),p.completed.size(),kind,use,stock(e,kind),binding)

static func apply(e: Dictionary, op: Dictionary) -> void:
	e.wallet-=op.cost
	for part in op.parts: e.owned[part]=op.target
	if not op.parts.is_empty(): e.seen.first_upgrade=true
	e.production.operations.append(op.duplicate(true))

# Belt parts are already charged by the permanent catalog. Return only the
# additional spend on boosters. Reject a receipt invalid at its own point in time.
static func audited_spend(e: Dictionary, count: int) -> int:
	var journal=e.get("production")
	if not journal is Dictionary or not journal.get("operations") is Array: return -1
	if not FactoryAssists.natural(journal.get("migration_bonus",0)) or journal.get("migration_bonus",0)>1800: return -1
	if journal.get("room_refund") not in [0,300,600,900]: return -1
	if journal.room_refund>=600 and count<60 or journal.room_refund==300 and count<20: return -1
	if not journal.get("initial_parts") is Dictionary: return -1
	var owned=journal.initial_parts.duplicate()
	for id in PARTS:
		if not FactoryAssists.natural(owned.get(id)) or owned[id]>3: return -1
	var used_positions={}
	var delta={"trial":0,"rescue":0}
	var spent=0
	var last_count=0
	for seq in range(journal.operations.size()):
		var op=journal.operations[seq]
		if not op is Dictionary or not op.get("binding") is Dictionary or not op.get("kind") is String: return -1
		for key in ["count","cost","version","seq","tier","made","used","target"]:
			if not FactoryAssists.natural(op.get(key)): return -1
		if op.count<last_count or op.count>count: return -1
		last_count=op.count
		var b=op.binding
		if not b.is_empty():
			if b.size()!=4 or not b.get("attempt") is String or b.attempt.length()!=32: return -1
			if not b.get("board") is String or b.board.length()!=64: return -1
			if not FactoryAssists.natural(b.get("level")) or b.level<1 or b.level>300: return -1
			if not FactoryAssists.natural(b.get("serial")) or b.serial<1: return -1
			var key=b.attempt+":"+str(b.serial)
			if used_positions.has(key): return -1
			used_positions[key]=true
		var earned_at=int(op.count)
		if e.has("track"):
			if not e.track is Dictionary or not FactoryAssists.natural(e.track.get("joined")): return -1
			earned_at=mini(earned_at,e.track.joined)
		if e.has("circuits"):
			if not e.circuits is Dictionary or not FactoryAssists.natural(e.circuits.get("entered")): return -1
			earned_at=mini(earned_at,e.circuits.entered)
		var balance=earned(earned_at,op.kind)+int(delta.get(op.kind,0))
		if op!=operation(owned,seq,op.count,op.kind,op.used==1,balance,b): return -1
		if op.kind in BOOSTS:
			delta[op.kind]+=op.made-op.used
			spent+=op.cost
		for id in op.parts: owned[id]=op.target
	return spent if owned==parts(e.owned) else -1
