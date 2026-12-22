class_name FactoryEconomy
extends RefCounted
## Pure profile transformations. Persistence publishes candidates only after a
## verified commit; no wallet or factory state is ever stored in puzzle history.

static var _legacy: Dictionary = {}
static func historical() -> Dictionary:
	if _legacy.is_empty():
		_legacy=JSON.parse_string(FileAccess.get_file_as_string("res://data/legacy_factory_catalog.json"))
	return _legacy

static func _entry(entries: Array,id: String) -> Dictionary:
	for row in entries:
		if row.id==id: return row
	return {}

static var _catalog: Dictionary = {}

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		_catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/factory_catalog.json"))
	return _catalog.duplicate(true)

static func room(room_id: String) -> Dictionary:
	for entry: Dictionary in catalog().rooms:
		if str(entry.id) == room_id: return entry
	return {}

static func item(item_id: String) -> Dictionary:
	for entry: Dictionary in catalog().items:
		if str(entry.id) == item_id: return entry
	return {}

static func price(item_id: String, target_tier: int) -> int:
	var entry := item(item_id)
	if entry.is_empty() or target_tier < 1 or target_tier > entry.prices.size(): return -1
	return int(entry.prices[target_tier - 1])

static func room_cost(room_id: String) -> int:
	var entry := room(room_id)
	return -1 if entry.is_empty() else int(entry.unlock_cost)

static func room_look(look_id: String) -> Dictionary:
	for entry: Dictionary in catalog().room_looks:
		if str(entry.id)==look_id: return entry
	return {}

static func look_for_room(room_id: String) -> Dictionary:
	for entry: Dictionary in catalog().room_looks:
		if str(entry.room)==room_id: return entry
	return {}

static func with_room_look_defaults(economy: Dictionary) -> Dictionary:
	var result=economy.duplicate(true)
	if not result.has("rewarded_daily_bonus_ids"): result.rewarded_daily_bonus_ids=[]
	if not result.has("room_looks_owned") and not result.has("room_looks_equipped"):
		result.room_looks_owned=[]
		result.room_looks_equipped={"assembly":"","showroom":"","shipping":""}
	return result

# Each installed shipping tier unlocks one delivery contract. Only campaign
# completions qualify. Ownership, not the currently displayed skin, survives.
static func contract(item_id: String,tier: int,book: Dictionary={}) -> Dictionary:
	if book.is_empty(): book=catalog()
	var targets=book.contracts.get(item_id,[])
	if tier<1 or tier>targets.size(): return {}
	return {"key":item_id+"/"+str(tier),"goal":int(targets[tier-1][0]),"coins":int(targets[tier-1][1])}

static func machine_bonus(e: Dictionary) -> int:
	if not e.has("deliveries"): e.deliveries=[]
	var total=0
	var book=catalog()
	for id in book.contracts:
		for tier in range(1,int(e.owned[id])+1):
			var job=contract(id,tier,book)
			if e.rewarded_ids.size()>=job.goal and not e.deliveries.has(job.key):
				e.deliveries.append(job.key)
				total+=job.coins
	e.wallet+=total
	return total

static func migrate_factory(e: Dictionary) -> void:
	# Called only on a validated pre-7 document. The former expense is removed
	# once. The refund is informational and never enters the income equation.
	var returned=0
	for entry in historical().rooms:
		if e.rooms.has(entry.id): returned+=int(entry.unlock_cost)
	e.wallet+=returned
	e.rooms=["assembly","showroom","shipping"]
	e.production=FactoryProduction.fresh(e.owned,returned)
	e.production.migration_bonus=machine_bonus(e)

static func campaign_complete(completed: Array, levels: Array) -> bool:
	if levels.is_empty(): return false
	var ids=completed_ids(completed,levels)
	if ids.size()!=levels.size(): return false
	for level in levels:
		if not ids.has(int(level.id)): return false
	return true

static func fresh() -> Dictionary:
	var result := {"wallet":0,"rewarded_ids":[],"daily_rewarded_ids":[],"rewarded_daily_bonus_ids":[],"collection":[],"rooms":["assembly","showroom","shipping"],"deliveries":[],
		"owned":{},"equipped":{},"exhibits":["","",""],"migration_version":1,
		"legacy_grant":0,"seen":{"first_reward":false,"first_upgrade":false,"migration_notice":true}}
	for entry: Dictionary in catalog().items:
		result.owned[str(entry.id)] = 0
		result.equipped[str(entry.id)] = 0
	result.production=FactoryProduction.fresh(result.owned)
	return with_room_look_defaults(result)

static func completed_ids(values: Array, levels: Array) -> Array:
	var result: Array = []
	for value in values:
		if _integer(value) and not _level(int(value), levels).is_empty() and not result.has(int(value)):
			result.append(int(value))
	result.sort()
	return result

static func products_for(completed: Array, levels: Array) -> Array:
	var result: Array = []
	for level_id in completed_ids(completed, levels):
		var product_id := str(_level(int(level_id), levels).get("product", ""))
		if not product_id.is_empty() and not result.has(product_id): result.append(product_id)
	result.sort()
	return result

static func migrate(completed: Array, levels: Array) -> Dictionary:
	var result := fresh()
	result.rewarded_ids = completed_ids(completed, levels)
	result.collection = products_for(result.rewarded_ids, levels)
	result.wallet = result.rewarded_ids.size() * int(catalog().first_completion_reward)
	result.legacy_grant = result.wallet
	result.seen.first_reward = not result.rewarded_ids.is_empty()
	result.seen.migration_notice = false
	return result

static func validate(economy: Dictionary, completed: Array, levels: Array, purchased: int=0, legacy_limit: int=0) -> bool:
	if purchased<0: return false
	var book=historical() if legacy_limit>0 else catalog()
	if legacy_limit>0 and economy.has("production"): return false
	for id in completed:
		if not _integer(id) or id>(legacy_limit if legacy_limit>0 else book.campaign_level_count): return false
	# A wallet, collection or entitlement is never repaired from another save.
	# Reject an incoherent snapshot as a whole so SaveStore can use its backup.
	var valid_ids := completed_ids(completed, levels)
	if valid_ids.size() != completed.size(): return false
	if not economy.get("rewarded_ids") is Array: return false
	for value in economy.rewarded_ids:
		if not _integer(value): return false
	if not _same_set(economy.rewarded_ids, valid_ids): return false
	if not economy.get("daily_rewarded_ids") is Array: return false
	var daily_ids: Array = []
	for reward_id in economy.daily_rewarded_ids:
		if not reward_id is String or not reward_id.begins_with("daily:") or not valid_day(reward_id.trim_prefix("daily:")) or daily_ids.has(reward_id): return false
		daily_ids.append(reward_id)
	if not economy.get("collection") is Array or not _same_set(economy.collection, products_for(valid_ids, levels)): return false
	for product_id in economy.collection:
		if not product_id is String: return false
	if not economy.get("rooms") is Array or not economy.rooms.has("assembly"): return false
	if not economy.get("owned") is Dictionary or not economy.get("equipped") is Dictionary: return false
	if economy.owned.size() != book.items.size() or economy.equipped.size() != book.items.size(): return false
	var spent := 0
	var seen_rooms: Array = []
	for room_id in economy.rooms:
		if not room_id is String or seen_rooms.has(room_id): return false
		var room_data := _entry(book.rooms,room_id)
		if room_data.is_empty() or valid_ids.size() < int(room_data.required_completed): return false
		seen_rooms.append(room_id)
		spent += int(room_data.unlock_cost)
	for entry: Dictionary in book.items:
		var owned = economy.owned.get(str(entry.id))
		var equipped = economy.equipped.get(str(entry.id))
		if not _integer(owned) or int(owned) < 0 or int(owned) > entry.prices.size(): return false
		if not _integer(equipped) or int(equipped) < 0 or int(equipped) > int(owned): return false
		if int(owned) > 0 and not economy.rooms.has(str(entry.room)): return false
		for index in range(int(owned)): spent += int(entry.prices[index])
	var looks=with_room_look_defaults(economy)
	if not looks.get("room_looks_owned") is Array or not looks.get("room_looks_equipped") is Dictionary: return false
	if looks.room_looks_equipped.size()!=book.rooms.size(): return false
	var seen_looks: Array=[]
	for look_id in looks.room_looks_owned:
		if not look_id is String or seen_looks.has(look_id): return false
		var entry=_entry(book.room_looks,look_id)
		if entry.is_empty() or not economy.rooms.has(entry.room) or valid_ids.size()<int(entry.required_completed): return false
		seen_looks.append(look_id)
		spent+=int(entry.price)
	for room_data in book.rooms:
		var equipped_look=looks.room_looks_equipped.get(room_data.id)
		if not equipped_look is String: return false
		if not equipped_look.is_empty():
			if not seen_looks.has(equipped_look) or _entry(book.room_looks,equipped_look).room!=room_data.id: return false
	var campaign_earned := valid_ids.size() * int(book.first_completion_reward)
	var earned := campaign_earned + daily_ids.size() * int(book.daily_completion_reward)
	var bonuses=economy.get("rewarded_daily_bonus_ids",[])
	if not bonuses is Array: return false
	var unique_bonuses: Array=[]
	for bonus in bonuses:
		if not bonus is String or not bonus.begins_with("rewarded_daily_bonus:") or unique_bonuses.has(bonus): return false
		if not daily_ids.has("daily:"+bonus.trim_prefix("rewarded_daily_bonus:")): return false
		unique_bonuses.append(bonus)
	earned+=unique_bonuses.size()*50
	if economy.has("ad_trial"):earned+=preload("res://scripts/core/trial_ads.gd").totals(economy).coins
	var deliveries=economy.get("deliveries",[])
	if not deliveries is Array: return false
	var eligible={}
	for item_id in book.contracts:
		for tier in range(1,int(economy.owned[item_id])+1):
			var job=contract(item_id,tier,book)
			if valid_ids.size()>=job.goal: eligible[job.key]=job.coins
	for key in deliveries:
		if not key is String or not eligible.has(key): return false
		earned+=int(eligible[key])
		eligible.erase(key)
	if not legacy_limit:
		if not eligible.is_empty() or seen_rooms.size()!=book.rooms.size(): return false
		var extra=FactoryProduction.audited_spend(economy,valid_ids.size())
		if extra<0: return false
		var track_cost=TrackPilot.audited_cost(economy,valid_ids.size())
		if track_cost<0: return false
		var circuit=CircuitBook.audit(economy,valid_ids.size())
		if circuit.is_empty(): return false
		spent+=extra+track_cost+circuit.spent
		earned+=circuit.coins
	elif economy.has("circuits") or economy.has("track"): return false
	if not _integer(economy.get("wallet")) or int(economy.wallet) < 0 or int(economy.wallet) != earned + purchased - spent: return false
	if not _integer(economy.get("migration_version")) or int(economy.migration_version) != 1: return false
	var legacy = economy.get("legacy_grant")
	if not _integer(legacy) or int(legacy) < 0 or int(legacy) > campaign_earned or int(legacy) % int(book.first_completion_reward) != 0: return false
	if not economy.get("seen") is Dictionary: return false
	for key in ["first_reward","first_upgrade","migration_notice"]:
		if not economy.seen.get(key) is bool: return false
	if not economy.get("exhibits") is Array or economy.exhibits.size() != 3: return false
	var placed: Array = []
	for product_id in economy.exhibits:
		if not product_id is String: return false
		if product_id.is_empty(): continue
		if not economy.rooms.has("showroom") or not economy.collection.has(product_id) or placed.has(product_id): return false
		placed.append(product_id)
	return true

static func migrate_phase3(economy: Dictionary) -> Dictionary:
	# Phase 3 already granted historical campaign income. Preserve every old
	# field, including spent balance and migration acknowledgement, verbatim.
	var result := economy.duplicate(true)
	result.daily_rewarded_ids = []
	return result

static func validate_phase3(economy: Dictionary, completed: Array, levels: Array) -> bool:
	if economy.has("daily_rewarded_ids"): return false
	return validate(migrate_phase3(economy), completed, levels,0,150)

static func valid_day(day: String) -> bool:
	if day.length() != 10 or day.substr(4, 1) != "-" or day.substr(7, 1) != "-": return false
	for index in [0, 1, 2, 3, 5, 6, 8, 9]:
		if day.unicode_at(index) < 48 or day.unicode_at(index) > 57: return false
	var year := int(day.substr(0, 4))
	var month := int(day.substr(5, 2))
	var date := int(day.substr(8, 2))
	if year < 1 or month < 1 or month > 12: return false
	var days: Array = [31, 29 if year % 400 == 0 or (year % 4 == 0 and year % 100 != 0) else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return date >= 1 and date <= int(days[month - 1])

static func daily_completion(profile: Dictionary, day: String, levels: Array) -> Dictionary:
	if not _valid_profile(profile, levels): return _failure(profile, "invalid_profile")
	if not valid_day(day): return _failure(profile, "invalid_daily_date")
	var result := profile.duplicate(true)
	var reward_id := "daily:" + day
	var first: bool = not result.economy.daily_rewarded_ids.has(reward_id)
	var event := {"type":"daily_completion", "reward_id":reward_id, "coins":0, "first_completion":first}
	if first:
		event.coins = int(catalog().daily_completion_reward)
		result.economy.wallet += int(event.coins)
		result.economy.daily_rewarded_ids.append(reward_id)
		result.economy.daily_rewarded_ids.sort()
	FactoryAssists.rewards(result,event)
	return _success(profile, result, event)

static func completion(profile: Dictionary, level_id: int, levels: Array) -> Dictionary:
	if not _valid_profile(profile, levels): return _failure(profile, "invalid_profile")
	var level := _level(level_id, levels)
	if level.is_empty(): return _failure(profile, "invalid_level")
	var result: Dictionary = profile.duplicate(true)
	var economy: Dictionary = result.economy
	var first: bool = not economy.rewarded_ids.has(level_id)
	var event := {"type":"completion","level_id":level_id,"coins":0,"new_product":"",
		"first_completion":first,"first_reward":false}
	if first:
		event.coins = int(catalog().first_completion_reward)
		event.first_reward = not bool(economy.seen.first_reward)
		economy.wallet += int(event.coins)
		economy.rewarded_ids.append(level_id)
		economy.rewarded_ids.sort()
		result.completed.append(level_id)
		result.completed.sort()
		var product_id := str(level.get("product", ""))
		if not product_id.is_empty() and not economy.collection.has(product_id):
			economy.collection.append(product_id)
			economy.collection.sort()
			event.new_product = product_id
		economy.seen.first_reward = true
		var n=result.completed.size()
		event.boxes=(n-1)%5+1
		event.shipment=("trial" if n%10==5 else "rescue") if n%5==0 else ""
		if TrackPilot.active(result):
			event.erase("boxes")
			event.erase("shipment")
			event.track_undo=TrackPilot.awarded(result,"undo",n)>TrackPilot.awarded(result,"undo",n-1)
		CircuitBook.first_win(economy,event)
		event.machine_bonus=machine_bonus(economy)
	result.unlocked = maxi(int(result.get("unlocked", 1)), mini(int(catalog().campaign_level_count), level_id + 1))
	result.active = {}
	result.active_signature = ""
	FactoryAssists.rewards(result,event)
	return _success(profile, result, event)

static func command(profile: Dictionary, action: Dictionary, levels: Array) -> Dictionary:
	if not _valid_profile(profile, levels): return _failure(profile, "invalid_profile")
	if CircuitBook.present(profile) and action.get("type") in ["equip","equip_room_look"]: return _failure(profile,"invalid_command")
	if TrackPilot.isolated(profile) and action.get("type") in ["purchase","purchase_room_look"]: return _failure(profile,"invalid_command")
	var result: Dictionary = profile.duplicate(true)
	result.economy=with_room_look_defaults(result.economy)
	var economy: Dictionary = result.economy
	var event := {"type":str(action.get("type", "")),"coins":0,"first_upgrade":false}
	match str(action.get("type", "")):
		"purchase_room_look":
			var look_id=str(action.get("look_id",""))
			var entry=room_look(look_id)
			if entry.is_empty(): return _failure(profile,"invalid_room_look")
			if not economy.rooms.has(entry.room): return _failure(profile,"room_locked")
			if result.completed.size()<int(entry.required_completed): return _failure(profile,"look_requirement")
			if economy.room_looks_owned.has(look_id): return _success(profile,result,event)
			if int(economy.wallet)<int(entry.price): return _failure(profile,"insufficient_funds")
			economy.wallet-=int(entry.price)
			economy.room_looks_owned.append(look_id)
			economy.room_looks_owned.sort()
			economy.room_looks_equipped[entry.room]=look_id
			event.coins=-int(entry.price)
			event.look_id=look_id
		"equip_room_look":
			var room_id=str(action.get("room_id",""))
			var look_id=str(action.get("look_id",""))
			if room(room_id).is_empty() or not economy.rooms.has(room_id): return _failure(profile,"room_locked")
			if not look_id.is_empty():
				var entry=room_look(look_id)
				if entry.is_empty() or entry.room!=room_id or not economy.room_looks_owned.has(look_id): return _failure(profile,"look_not_owned")
			economy.room_looks_equipped[room_id]=look_id
		"purchase":
			var item_id := str(action.get("item_id", ""))
			var entry := item(item_id)
			if entry.is_empty(): return _failure(profile, "invalid_item")
			if not _integer(action.get("target_tier")): return _failure(profile, "invalid_tier")
			var target := int(action.target_tier)
			var amount := price(item_id, target)
			if amount < 0: return _failure(profile, "invalid_tier")
			if not economy.rooms.has(str(entry.room)): return _failure(profile, "room_locked")
			var owned := int(economy.owned[item_id])
			if target <= owned: return _success(profile, result, event)
			if target != owned + 1: return _failure(profile, "tier_sequence")
			if int(economy.wallet) < amount: return _failure(profile, "insufficient_funds")
			event.first_upgrade = not bool(economy.seen.first_upgrade)
			if item_id in FactoryProduction.PARTS:
				FactoryProduction.apply(economy,FactoryProduction.quote(result,item_id))
			else:
				economy.wallet -= amount
				economy.owned[item_id] = target
			economy.equipped[item_id] = target
			event.coins = -amount
			event.item_id = item_id
			event.target_tier = target
			event.machine_bonus=machine_bonus(economy)
			economy.seen.first_upgrade = true
		"equip":
			var item_id := str(action.get("item_id", ""))
			var entry := item(item_id)
			if entry.is_empty(): return _failure(profile, "invalid_item")
			if not _integer(action.get("tier")): return _failure(profile, "invalid_tier")
			var tier := int(action.tier)
			if tier < 0 or tier > int(economy.owned[item_id]): return _failure(profile, "not_owned")
			if not economy.rooms.has(str(entry.room)): return _failure(profile, "room_locked")
			economy.equipped[item_id] = tier
		"exhibit":
			if not economy.rooms.has("showroom"): return _failure(profile, "room_locked")
			if not _integer(action.get("slot")) or int(action.slot) < 0 or int(action.slot) >= 3: return _failure(profile, "invalid_slot")
			if not action.get("product_id") is String: return _failure(profile, "invalid_product")
			var product_id := str(action.product_id)
			if not product_id.is_empty() and not economy.collection.has(product_id): return _failure(profile, "product_locked")
			var slot := int(action.slot)
			var previous := str(economy.exhibits[slot])
			var other: int = economy.exhibits.find(product_id) if not product_id.is_empty() else -1
			if other >= 0 and other != slot: economy.exhibits[other] = previous
			economy.exhibits[slot] = product_id
		"notice":
			var name := str(action.get("name", ""))
			if not economy.seen.has(name): return _failure(profile, "invalid_notice")
			economy.seen[name] = true
		_:
			return _failure(profile, "invalid_command")
	return _success(profile, result, event)

static func _valid_profile(profile: Dictionary, levels: Array) -> bool:
	return profile.get("economy") is Dictionary and profile.get("completed") is Array and validate(profile.economy, profile.completed, levels,FactoryPacks.accounted(profile,"coins"))

static func _success(before: Dictionary, after: Dictionary, event: Dictionary) -> Dictionary:
	return {"ok":true,"changed":before != after,"profile":after,"event":event,"error":""}

static func _failure(profile: Dictionary, error: String) -> Dictionary:
	return {"ok":false,"changed":false,"profile":profile.duplicate(true),"event":{},"error":error}

static func _level(level_id: int, levels: Array) -> Dictionary:
	if level_id>0 and level_id<=levels.size() and int(levels[level_id-1].id)==level_id: return levels[level_id-1]
	for level: Dictionary in levels:
		if int(level.id) == level_id: return level
	return {}

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))

static func _same_set(actual: Array, expected: Array) -> bool:
	if actual.size() != expected.size(): return false
	var seen: Array = []
	for value in actual:
		if seen.has(value) or not expected.has(value): return false
		seen.append(value)
	return true
