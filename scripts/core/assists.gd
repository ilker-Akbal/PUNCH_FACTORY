class_name FactoryAssists
extends RefCounted
## Separate helper ledger: never included in a puzzle/history snapshot.
const Rules = preload("res://scripts/core/rules.gd")
const Solver = preload("res://scripts/core/solver.gd")
const MODES = ["campaign","daily","endless","rush"]
const UNDO_COST = 1
const HINT_COST = 2
const REWARD_IDS = [5,10,15,20,25,30,35,40,45,50,55,60,65,70,75,80,85,90,95,100,105,110,115,120,125,130,135,140,145,150,155,160,165,170,175,180,185,190,195,200,205,210,215,220,225,230,235,240,245,250,255,260,265,270,275,280,285,290,295,300]

static func fresh() -> Dictionary:
	return {"wallet":8,"campaign_ids":[],"daily_ids":[],"legacy_daily_ids":[],"operations":{},"attempts":{},
		"migration_amount":0,"notice_seen":true,"factory_intro_seen":false}

static func migrate(profile: Dictionary) -> Dictionary:
	var value=fresh()
	for id in REWARD_IDS:
		if profile.completed.has(id): value.campaign_ids.append(id)
	value.wallet=8+2*value.campaign_ids.size()
	value.migration_amount=value.wallet
	value.notice_seen=false
	value.legacy_daily_ids=profile.economy.daily_rewarded_ids.duplicate()
	return value

static func rewards(profile: Dictionary,event: Dictionary) -> void:
	if not profile.has("assists"): return # Historical schema fixtures remain historical.
	var a: Dictionary=profile.assists
	var added=0
	for id in REWARD_IDS:
		if profile.completed.has(id) and not a.campaign_ids.has(id):
			a.campaign_ids.append(id)
			added+=2
	a.campaign_ids.sort()
	for id in profile.economy.daily_rewarded_ids:
		if not a.legacy_daily_ids.has(id) and not a.daily_ids.has(id):
			a.daily_ids.append(id)
			added+=1
	a.daily_ids.sort()
	a.wallet+=added
	event.diamonds=added

static func state(profile: Dictionary,mode: String) -> Dictionary:
	return profile.active if mode=="campaign" else profile.modes.get(mode,{}).get("active",{})

static func level(profile: Dictionary,mode: String,levels: Array) -> Dictionary:
	if mode!="campaign": return profile.modes.get(mode,{}).get("level",{})
	var active=state(profile,mode)
	if active.is_empty(): return {}
	for entry in levels:
		if int(entry.id)==int(active.level_id): return entry
	return {}

static func identity(profile: Dictionary,mode: String) -> String:
	if mode=="campaign": return "campaign:%d"%int(state(profile,mode).get("level_id",0))
	var run: Dictionary=profile.modes.get(mode,{})
	return "%s:%s:%d"%[mode,str(run.get("run_id","")),int(run.get("order_index",0))]

static func sync(profile: Dictionary,levels: Array,reset_mode: String="") -> void:
	if not profile.has("assists"): return
	for mode in MODES:
		var active=state(profile,mode)
		if active.is_empty():
			profile.assists.attempts.erase(mode)
			continue
		var source_key=JSON.stringify(active,"",true).sha256_text()
		var ctx: Dictionary=profile.assists.attempts.get(mode,{})
		var changed_attempt=ctx.is_empty() or ctx.get("identity","")!=identity(profile,mode) or reset_mode==mode
		if changed_attempt:
			ctx={"id":Crypto.new().generate_random_bytes(16).hex_encode(),"identity":identity(profile,mode),"serial":0,"paid_hints":{},"assisted":false,"failed":false,"source_key":""}
		if ctx.source_key!=source_key:
			var data=level(profile,mode,levels)
			if data.is_empty(): continue
			ctx.erase("trial")
			ctx.serial+=1
			ctx.source_key=source_key
			# A bounded legal-cut scan, once per changed position; no solver search.
			ctx.failed=Rules.is_stuck(active,data)
		profile.assists.attempts[mode]=ctx

static func paid_hint(profile: Dictionary,mode: String,levels: Array) -> Dictionary:
	var active=state(profile,mode)
	if active.is_empty(): return {}
	var data=level(profile,mode,levels)
	var key=Solver.state_key(active,data)
	return profile.assists.attempts.get(mode,{}).get("paid_hints",{}).get(key,{}).duplicate(true)

static func proof_valid(active: Dictionary,data: Dictionary,path: Array) -> bool:
	if path.is_empty() or path.size()>32: return false
	var cursor=active.duplicate(true)
	for move in path:
		if not move is Dictionary or not valid_move_shape(move): return false
		var anchor=Vector2i(int(move.x),int(move.y))
		if not Rules.can_cut(cursor,data,str(move.recipe),anchor,int(move.rotation)): return false
		cursor=Rules.cut(cursor,data,str(move.recipe),anchor,int(move.rotation))
	return Rules.is_complete(cursor)

static func valid_move_shape(move: Dictionary) -> bool:
	return move.get("recipe") is String and natural(move.get("x")) and natural(move.get("y")) and natural(move.get("rotation")) and int(move.x)<6 and int(move.y)<6 and int(move.rotation)<4

static func validate(profile: Dictionary) -> bool:
	if not profile.get("completed") is Array or not profile.get("economy") is Dictionary or not profile.economy.get("daily_rewarded_ids") is Array: return false
	var a=profile.get("assists")
	if not a is Dictionary or not natural(a.get("wallet")): return false
	for key in ["campaign_ids","daily_ids","legacy_daily_ids"]:
		if not a.get(key) is Array: return false
	var expected=[]
	for id in REWARD_IDS:
		if profile.completed.has(id): expected.append(id)
	if a.campaign_ids!=expected: return false
	var days=[]
	for key in ["legacy_daily_ids","daily_ids"]:
		for day in a[key]:
			if not day is String or days.has(day) or not profile.economy.daily_rewarded_ids.has(day): return false
			days.append(day)
	if days.size()!=profile.economy.daily_rewarded_ids.size(): return false
	if not a.get("operations") is Dictionary or not a.get("attempts") is Dictionary: return false
	var spent=0
	var free={"undo":[],"hint":[]}
	var circuits=CircuitBook.present(profile)
	if circuits and not CircuitBook.free_receipts_match(profile): return false
	for id in a.operations:
		var op=a.operations[id]
		if not id is String or id.is_empty() or id.length()>256 or not op is Dictionary: return false
		if op.get("kind") not in ["undo","hint"] or not op.get("attempt") is String or not op.get("state_key") is String: return false
		var cost=UNDO_COST if op.kind=="undo" else HINT_COST
		if not natural(op.get("cost")): return false
		if op.has("track_at"):
			if not TrackPilot.validate_free(profile,free,id,op): return false
		elif circuits and op.cost==0:
			if not profile.economy.circuits.uses.has(id) and not profile.economy.get("ad_trial",{}).get("uses",{}).has(id): return false
		elif int(op.cost)==cost: spent+=cost
		else: return false
	for kind in free:
		free[kind].sort()
		for i in free[kind].size():
			if i+1>TrackPilot.awarded(profile,kind,free[kind][i]): return false
	var paid=FactoryPacks.accounted(profile,"diamonds")
	var trial=preload("res://scripts/core/trial_ads.gd").totals(profile.economy).diamond if profile.economy.has("ad_trial") else 0
	if paid<0 or int(a.wallet)!=8+2*expected.size()+a.daily_ids.size()+paid+trial-spent: return false
	if not natural(a.get("migration_amount")) or int(a.migration_amount)>88: return false
	for key in ["notice_seen","factory_intro_seen"]:
		if not a.get(key) is bool: return false
	if a.has("restarted_id") and (not natural(a.restarted_id) or int(a.restarted_id)>(200 if profile.get("schema_version")==6 else 300)): return false
	for mode in a.attempts:
		var ctx=a.attempts[mode]
		if mode not in MODES or not ctx is Dictionary: return false
		for key in ["id","identity","source_key"]:
			if not ctx.get(key) is String or ctx[key].is_empty(): return false
		if not natural(ctx.get("serial")) or not ctx.get("failed") is bool or not ctx.get("assisted") is bool or not ctx.get("paid_hints") is Dictionary: return false
		if mode=="campaign" and profile.get("schema_version")==7:
			var journal=profile.economy.get("production",{})
			if not journal is Dictionary or not journal.get("operations") is Array: return false
			for purchase in journal.operations:
				if not purchase is Dictionary or not purchase.get("binding") is Dictionary: return false
				if purchase.binding.get("attempt")!=ctx.id: continue
				if not natural(purchase.binding.get("serial")) or purchase.binding.serial>ctx.serial: return false
				if purchase.binding.serial==ctx.serial and (purchase.get("kind")!="trial" or ctx.get("trial")!=purchase.get("seq")): return false
		if ctx.has("trial"):
			if mode!="campaign" or not ctx.assisted or not profile.get("active") is Dictionary: return false
			if not FactoryProduction.trial_paid(profile): return false
			var ops=profile.economy.get("production",{}).get("operations",[])
			if not ops is Array or not natural(ctx.trial) or ctx.trial>=ops.size(): return false
			var op=ops[ctx.trial]
			if not op is Dictionary or op.get("kind")!="trial" or op.get("used")!=1 or op.get("binding")!=FactoryProduction.access(profile): return false
		var orientations=ctx.get("rotations",{})
		if not orientations is Dictionary or orientations.size()>3: return false
		for id in orientations:
			if not id is String or not natural(orientations[id]) or int(orientations[id])>3: return false
		for key in ctx.paid_hints:
			var hint=ctx.paid_hints[key]
			if not key is String or key.length()!=64 or not hint is Dictionary or not valid_move_shape(hint): return false
			var receipt=a.operations.get(ctx.id+":hint:"+key,{})
			if receipt.get("kind")!="hint" or receipt.get("state_key")!=key: return false
	return true

static func natural(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floor(float(value)) and float(value)>=0
