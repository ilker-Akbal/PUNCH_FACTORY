class_name FactoryCommerce
extends RefCounted
## Pure, whole-profile transactions. Only the native provider supplies receipts
## and earned callbacks; this module never invents either from timers/UI state.
const LOOKS := {"assembly":"pastel_workshop","showroom":"stained_glass_gallery","shipping":"retro_dispatch"}
static var _catalog: Dictionary={}

static func product_id(platform: String="android") -> String:
	if _catalog.is_empty(): _catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/store_catalog.json"))
	return str(_catalog.platform_products.get(platform,""))

static func fresh() -> Dictionary:
	return {"version":1,"receipts":{},"premium_equipped":{"assembly":"","showroom":"","shipping":""},"ad_pending":{},"ad_rewards":{}}

static func owns(profile: Dictionary) -> bool:
	for receipt in profile.get("commerce",fresh()).receipts.values():
		if not receipt.revoked: return true
	return false

static func effective_look(profile: Dictionary,room: String) -> String:
	if owns(profile) and profile.economy.rooms.has(room):
		var selected=str(profile.commerce.premium_equipped.get(room,""))
		if not selected.is_empty(): return selected
	return str(profile.economy.get("room_looks_equipped",{}).get(room,""))

static func validate(profile: Dictionary) -> bool:
	if not profile.get("economy") is Dictionary: return false
	if not profile.economy.get("rooms") is Array or not profile.economy.get("daily_rewarded_ids") is Array: return false
	var c=profile.get("commerce")
	if not c is Dictionary or c.get("version")!=1 or FactoryPacks.total(profile,"coins")<0: return false
	if not c.get("receipts") is Dictionary or not c.get("premium_equipped") is Dictionary: return false
	for key in c.receipts:
		var r=c.receipts[key]
		if not valid_receipt(r) or key!=r.platform+":"+r.id: return false
		if c.get("purchases",{}).has(FactoryPacks.identity(r.platform,r.id)): return false
	if c.premium_equipped.size()!=3: return false
	for room in LOOKS:
		var look=c.premium_equipped.get(room)
		if not look is String or look not in ["",LOOKS[room]]: return false
		if not look.is_empty() and (not owns(profile) or not profile.economy.rooms.has(room)): return false
	if not c.get("ad_pending") is Dictionary or not c.get("ad_rewards") is Dictionary: return false
	if not c.ad_pending.is_empty():
		if not _valid_request(c.ad_pending) or not profile.economy.daily_rewarded_ids.has("daily:"+c.ad_pending.day): return false
	var ids=profile.economy.get("rewarded_daily_bonus_ids",[])
	if not ids is Array or ids.size()!=c.ad_rewards.size(): return false
	for key in c.ad_rewards:
		var reward=c.ad_rewards[key]
		if not _valid_request(reward) or key!="rewarded_daily_bonus:"+reward.day or not ids.has(key): return false
		if not profile.economy.daily_rewarded_ids.has("daily:"+reward.day): return false
	return true

static func valid_receipt(r: Variant) -> bool:
	if not r is Dictionary: return false
	for key in ["platform","id","product","bundle","proof"]:
		if not r.get(key) is String or r[key].is_empty() or r[key].length()>65536: return false
	return r.platform in ["android","ios"] and r.product==product_id(r.platform) and r.get("revoked") is bool

static func _valid_request(r: Variant) -> bool:
	return r is Dictionary and r.get("day") is String and FactoryEconomy.valid_day(r.day) and r.get("id") is String and r.id.length()>=16 and r.id.length()<=128

static func receipt(profile: Dictionary,verified: Dictionary) -> Dictionary:
	if not valid_receipt(verified): return _result(profile,false,"invalid_purchase")
	if profile.commerce.get("purchases",{}).has(FactoryPacks.identity(verified.platform,verified.id)): return _result(profile,false,"invalid_purchase")
	var next=profile.duplicate(true)
	var key=verified.platform+":"+verified.id
	var old: Dictionary=next.commerce.receipts.get(key,{})
	# A verified revocation is a permanent tombstone for that transaction.
	if not old.is_empty() and old.revoked and not verified.revoked: return _result(profile,true)
	if old==verified: return _result(profile,true)
	next.commerce.receipts[key]=verified.duplicate(true)
	if not owns(next):
		for room in LOOKS: next.commerce.premium_equipped[room]=""
	return _result(next,true)

static func equip(profile: Dictionary,room: String,enabled: bool) -> Dictionary:
	if not LOOKS.has(room) or not profile.economy.rooms.has(room): return _result(profile,false,"room_locked")
	if enabled and not owns(profile): return _result(profile,false,"not_owned")
	var next=profile.duplicate(true)
	next.commerce.premium_equipped[room]=LOOKS[room] if enabled else ""
	return _result(next,true)

static func request_ad(profile: Dictionary,day: String,id: String) -> Dictionary:
	var request={"day":day,"id":id}
	if not _valid_request(request) or not profile.economy.daily_rewarded_ids.has("daily:"+day): return _result(profile,false,"daily_incomplete")
	if profile.commerce.ad_rewards.has("rewarded_daily_bonus:"+day): return _result(profile,false,"already_rewarded")
	var next=profile.duplicate(true)
	next.commerce.ad_pending=request
	return _result(next,true)

static func earned_ad(profile: Dictionary,id: String) -> Dictionary:
	for reward in profile.commerce.ad_rewards.values():
		if reward.id==id: return _result(profile,true)
	var request: Dictionary=profile.commerce.ad_pending
	if request.is_empty() or request.id!=id: return _result(profile,false,"unmatched_reward")
	var key="rewarded_daily_bonus:"+request.day
	if profile.commerce.ad_rewards.has(key): return _result(profile,true)
	var next=profile.duplicate(true)
	next.commerce.ad_rewards[key]=request.duplicate(true)
	next.economy.rewarded_daily_bonus_ids.append(key)
	next.economy.wallet+=50
	next.commerce.ad_pending={}
	return _result(next,true)

static func _result(profile: Dictionary,ok: bool,error: String="") -> Dictionary:
	return {"ok":ok,"profile":profile,"error":error,"event":{}}
