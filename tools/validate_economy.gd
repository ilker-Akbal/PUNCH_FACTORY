extends SceneTree
## Domain arithmetic and entitlement validation; no user save or UI automation.

const Economy = preload("res://scripts/core/economy.gd")
const Rules = preload("res://scripts/core/rules.gd")
var levels: Array = []
var failures: Array[String] = []
var checks := 0
var milestones: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	levels = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	_catalog()
	_rewards_and_migration()
	_purchases()
	_exhibits()
	_validation()
	_simulate()
	var report := {"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,
		"milestones":milestones,"reward_total":15000,"upgrade_total":12600,"room_total":900,
		"catalog_total":13500,"final_balance":1500,
		"scope":"Production FactoryEconomy transformations and catalog; arithmetic, not human fun/difficulty/balance evidence"}
	DirAccess.make_dir_recursive_absolute("res://build/test-results")
	var output := FileAccess.open("res://build/test-results/economy.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(report,"\t",true))
	output.close()
	print("ECONOMY RESULT: ",checks," checks; ",failures.size()," failures; milestones ",milestones)
	quit(0 if failures.is_empty() else 1)

func _catalog() -> void:
	var data := Economy.catalog()
	var upgrades := 0
	var room_fees := 0
	var tiers := 0
	for entry: Dictionary in data.items:
		for index in range(entry.prices.size()):
			upgrades += Economy.price(str(entry.id),index+1)
			tiers += 1
	for entry: Dictionary in data.rooms: room_fees += Economy.room_cost(str(entry.id))
	_expect(data.rooms.size()==3 and data.items.size()==9 and tiers==27,"Catalog has three rooms and nine distinct three-tier objects")
	_expect(upgrades==12600 and room_fees==900 and upgrades+room_fees==13500,"Single catalog prices total12600 upgrades +900 rooms")
	_expect(int(data.first_completion_reward)==100 and int(data.campaign_level_count)==200,"Single reward source grants100 for200 campaign IDs")
	_expect(int(Economy.room("showroom").required_completed)==20 and int(Economy.room("shipping").required_completed)==60,"Actual room requirements are20 and60, independent of spending route")
	data.items[0].prices[0]=999
	_expect(Economy.price("press",1)==100,"Returned catalog cannot mutate authoritative prices")

func _rewards_and_migration() -> void:
	var fresh := _profile()
	_expect(fresh.economy.wallet==0 and fresh.economy.rooms==["assembly"] and fresh.economy.collection.is_empty(),"New profile starts at zero with only free assembly room")
	var first := Economy.completion(fresh,1,levels)
	_expect(first.ok and first.profile.economy.wallet==100 and first.event.coins==100 and first.event.first_reward and first.event.new_product==str(levels[0].product),"First clear atomically grants100 and first product")
	_expect(fresh==_profile(),"Completion leaves caller profile immutable")
	var repeat := Economy.completion(first.profile,1,levels)
	_expect(repeat.ok and not repeat.changed and repeat.event.coins==0 and not repeat.event.first_reward and repeat.event.new_product.is_empty(),"Replayed stable level ID grants no duplicate reward or collection entry")
	var same_product_level := 0
	for level: Dictionary in levels:
		if int(level.id)!=1 and str(level.product)==str(levels[0].product):
			same_product_level=int(level.id)
			break
	var second := Economy.completion(first.profile,same_product_level,levels)
	_expect(second.ok and second.profile.economy.wallet==200 and second.profile.economy.collection.size()==1 and second.event.new_product.is_empty(),"Another level using same product grants only its100 campaign coins")
	var reordered: Array = levels.duplicate(true)
	reordered.reverse()
	for level: Dictionary in reordered: level["name"]="Different displayed title"
	var same_id := Economy.completion(first.profile,1,reordered)
	_expect(same_id.ok and same_id.event.coins==0 and same_id.profile.economy.wallet==100,"Reward identity ignores list position and displayed name")
	var invalid := Economy.completion(fresh,999,levels)
	_expect(not invalid.ok and not invalid.changed and invalid.profile==fresh,"Unknown permanent level ID cannot earn coins")
	for count in [0,7,30,150]:
		var migrated := _profile(count)
		_expect(migrated.economy.wallet==count*100 and migrated.economy.legacy_grant==count*100 and migrated.economy.collection==Economy.products_for(migrated.completed,levels),"Legacy entitlement derives only from %d valid unique completed levels"%count)
	var dirty := Economy.migrate([1,1,2,0,-1,201,1.5,"3",true],levels)
	_expect(dirty.wallet==200 and dirty.rewarded_ids==[1,2] and dirty.collection==Economy.products_for([1,2],levels),"Legacy duplicate/invalid IDs do not inflate entitlement")
	_expect(_profile(150).economy.collection.size()==9 and _profile(7).economy.collection.size()<9,"Partial migration does not unlock all nine products")

func _purchases() -> void:
	var fresh := _profile()
	var purchase := {"type":"purchase","item_id":"press","target_tier":1}
	_expect_rejected(fresh,purchase,"insufficient_funds","Insufficient funds leave complete profile unchanged")
	var rich := _profile(150)
	_expect_rejected(rich,{"type":"purchase","item_id":"press","target_tier":2},"tier_sequence","Rich wallet cannot skip ownership tier")
	_expect_rejected(rich,{"type":"purchase","item_id":"press","target_tier":0},"invalid_tier","Tier zero is never a paid target")
	_expect_rejected(rich,{"type":"purchase","item_id":"press","target_tier":1.5},"invalid_tier","Fractional paid tier rejected")
	_expect_rejected(rich,{"type":"purchase","item_id":"unknown","target_tier":1},"invalid_item","Unknown catalog object rejected")
	_expect_rejected(rich,{"type":"purchase","item_id":"showcase","target_tier":1},"room_locked","Ownership requires its room even with ample money")
	var once := Economy.command(rich,purchase,levels)
	var twice := Economy.command(once.profile,purchase,levels)
	_expect(once.ok and once.event.coins==-Economy.price("press",1) and once.event.first_upgrade and once.profile.economy.wallet==14900,"Purchase uses displayed catalog price and activates new appearance")
	_expect(twice.ok and not twice.changed and twice.profile==once.profile and twice.profile.economy.wallet>=Economy.price("press",2),"Same explicit target double purchase is idempotent despite enough money for later tiers")
	var tier2 := Economy.command(once.profile,{"type":"purchase","item_id":"press","target_tier":2},levels)
	var old := Economy.command(tier2.profile,{"type":"equip","item_id":"press","tier":1},levels)
	_expect(old.ok and old.profile.economy.owned.press==2 and old.profile.economy.equipped.press==1 and old.profile.economy.wallet==14700,"Free old appearance retains highest ownership and spent balance")
	_expect_rejected(old.profile,{"type":"equip","item_id":"press","tier":3},"not_owned","Unowned appearance is unavailable")
	var empty := Economy.command(old.profile,{"type":"equip","item_id":"press","tier":0},levels)
	_expect(empty.ok and empty.profile.economy.equipped.press==0 and empty.profile.economy.owned.press==2,"Uninstalled look is free and does not remove purchased ownership")
	_expect_rejected(_profile(19),{"type":"unlock_room","room_id":"showroom"},"room_requirement","Showroom remains locked at19 despite sufficient wallet")
	var room20 := Economy.command(_profile(20),{"type":"unlock_room","room_id":"showroom"},levels)
	_expect(room20.ok and room20.profile.economy.wallet==1700,"Showroom can open at20 using a different spending order")
	var room_again := Economy.command(room20.profile,{"type":"unlock_room","room_id":"showroom"},levels)
	_expect(room_again.ok and not room_again.changed and room_again.profile==room20.profile,"Repeated room unlock never charges twice")
	_expect_rejected(_profile(59),{"type":"unlock_room","room_id":"shipping"},"room_requirement","Shipping remains locked at59 despite sufficient wallet")
	var room60 := Economy.command(_profile(60),{"type":"unlock_room","room_id":"shipping"},levels)
	_expect(room60.ok and room60.profile.economy.wallet==5400 and not room60.profile.economy.rooms.has("showroom"),"Shipping can open at60 without forced previous-room spending")
	var spent := _buy_room_items(_profile(20),"assembly")
	_expect_rejected(spent,{"type":"unlock_room","room_id":"showroom"},"insufficient_funds","Meeting room progress requirement does not bypass separate opening fee")
	var level: Dictionary = levels[10]
	var state := Rules.new_state(level)
	var move: Dictionary = level.solution[0]
	state = Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	rich.active = state.duplicate(true)
	var bought := Economy.command(rich,purchase,levels)
	_expect(bought.ok and bought.profile.active==rich.active and bought.profile.economy.wallet==14900,"Factory command leaves existing puzzle and undo history unchanged")
	bought.profile.active=Rules.undo(bought.profile.active)
	_expect(bought.profile.economy.wallet==14900 and bought.profile.economy.owned.press==1 and bought.profile.active==Rules.new_state(level),"Puzzle undo restores board without rewinding a factory purchase")

func _exhibits() -> void:
	var rich := _profile(150)
	_expect_rejected(rich,{"type":"exhibit","slot":0,"product_id":"robot"},"room_locked","Exhibits require showroom ownership")
	rich=Economy.command(rich,{"type":"unlock_room","room_id":"showroom"},levels).profile
	var before: Dictionary = rich.economy.duplicate(true)
	rich=Economy.command(rich,{"type":"exhibit","slot":0,"product_id":"robot"},levels).profile
	rich=Economy.command(rich,{"type":"exhibit","slot":1,"product_id":"car"},levels).profile
	rich=Economy.command(rich,{"type":"exhibit","slot":1,"product_id":"robot"},levels).profile
	_expect(rich.economy.exhibits==["car","robot",""] and rich.economy.wallet==before.wallet,"Selecting an already displayed product swaps occupied slots for free")
	rich=Economy.command(rich,{"type":"exhibit","slot":2,"product_id":"robot"},levels).profile
	_expect(rich.economy.exhibits==["car","","robot"],"Moving product to empty slot cannot create duplicates")
	rich=Economy.command(rich,{"type":"exhibit","slot":0,"product_id":""},levels).profile
	_expect(rich.economy.exhibits==["","","robot"] and rich.economy.collection==before.collection,"Removing an exhibit preserves collection ownership")
	_expect_rejected(rich,{"type":"exhibit","slot":3,"product_id":"robot"},"invalid_slot","Only three fixed exhibit slots exist")
	var partial: Dictionary = Economy.command(_profile(20),{"type":"unlock_room","room_id":"showroom"},levels).profile
	_expect_rejected(partial,{"type":"exhibit","slot":0,"product_id":"crane"},"product_locked","Locked collection product cannot be displayed")

func _validation() -> void:
	var valid := _profile(150)
	_expect(Economy.validate(valid.economy,valid.completed,levels),"Coherent complete profile validates")
	var corrupted: Dictionary = valid.economy.duplicate(true)
	corrupted.wallet+=1
	_expect(not Economy.validate(corrupted,valid.completed,levels),"Inconsistent wallet is rejected rather than silently topped up")
	corrupted=valid.economy.duplicate(true)
	corrupted.owned.press=1
	_expect(not Economy.validate(corrupted,valid.completed,levels),"Ownership and wallet must describe the same paid snapshot")
	corrupted=valid.economy.duplicate(true)
	corrupted.rewarded_ids[0]=true
	_expect(not Economy.validate(corrupted,valid.completed,levels),"Boolean is not a valid rewarded level ID")
	corrupted=valid.economy.duplicate(true)
	corrupted.collection.append("robot")
	_expect(not Economy.validate(corrupted,valid.completed,levels),"Duplicate collection entries rejected")
	corrupted=valid.economy.duplicate(true)
	corrupted.legacy_grant=15100
	_expect(not Economy.validate(corrupted,valid.completed,levels),"Legacy notice entitlement cannot exceed earned rewards")
	var open: Dictionary = Economy.command(valid,{"type":"unlock_room","room_id":"showroom"},levels).profile
	open.economy.exhibits=["robot","robot",""]
	_expect(not Economy.validate(open.economy,open.completed,levels),"Duplicated exhibit layout invalidates snapshot")

func _simulate() -> void:
	var profile := _profile()
	var room_order := ["assembly","showroom","shipping"]
	var room_index := 0
	var repeat_income := 0
	for level_id in range(1,151):
		var complete := Economy.completion(profile,level_id,levels)
		if not complete.ok:
			_expect(false,"Simulation completion%d failed"%level_id)
			return
		profile=complete.profile
		var replay := Economy.completion(profile,level_id,levels)
		repeat_income+=int(replay.event.get("coins",-100000))
		while room_index < room_order.size():
			var room_id: String=room_order[room_index]
			if not profile.economy.rooms.has(room_id):
				var opening := Economy.command(profile,{"type":"unlock_room","room_id":room_id},levels)
				if not opening.ok: break
				profile=opening.profile
			var pending := ""
			for item_id in Economy.room(room_id).items:
				if int(profile.economy.owned[item_id])<3:
					pending=str(item_id)
					break
			if pending.is_empty():
				room_index+=1
				continue
			var bought := Economy.command(profile,{"type":"purchase","item_id":pending,"target_tier":int(profile.economy.owned[pending])+1},levels)
			if not bought.ok: break
			profile=bought.profile
		if level_id in [1,18,21,57,63,135,150]:
			var owned_count := 0
			for value in profile.economy.owned.values(): owned_count+=int(value)
			milestones.append({"completed":level_id,"earned":level_id*100,"wallet":int(profile.economy.wallet),"rooms":profile.economy.rooms.duplicate(),"purchased_tiers":owned_count})
			match level_id:
				1: _expect(owned_count==1 and profile.economy.wallet==0,"Route milestone1: first100 funds first upgrade")
				18: _expect(owned_count==9 and profile.economy.wallet==0,"Route milestone18: assembly fully upgraded for1800")
				21: _expect(owned_count==9 and profile.economy.rooms.has("showroom") and profile.economy.wallet==0,"Route milestone21: assembly complete and showroom opened")
				57: _expect(owned_count==18 and profile.economy.wallet==0,"Route milestone57: first two rooms fully upgraded")
				63: _expect(owned_count==18 and profile.economy.rooms.has("shipping") and profile.economy.wallet==0,"Route milestone63: first two rooms complete and shipping opened")
				135: _expect(owned_count==27 and profile.economy.wallet==0,"Route milestone135: entire13500 catalog purchased")
				150: _expect(owned_count==27 and profile.economy.wallet==1500,"Route milestone150: entirecatalog and1500 remaining")
	_expect(repeat_income==0,"Replaying each of150 levels generates zero simulation income")
	_expect(Economy.validate(profile.economy,profile.completed,levels) and profile.economy.collection.size()==9,"Full simulation ends with coherent wallet entitlements and allnine products")

func _profile(count: int=0) -> Dictionary:
	var completed: Array=[]
	for id in range(1,count+1): completed.append(id)
	return {"completed":completed,"unlocked":mini(count+1,200),"active":{},"active_signature":"",
		"settings":{"language":"en","sound":false,"haptics":false},
		"economy":Economy.fresh() if count==0 else Economy.migrate(completed,levels)}

func _buy_room_items(profile: Dictionary,room_id: String) -> Dictionary:
	var result: Dictionary=profile.duplicate(true)
	for item_id in Economy.room(room_id).items:
		for tier in range(1,4):
			var bought:=Economy.command(result,{"type":"purchase","item_id":item_id,"target_tier":tier},levels)
			if not bought.ok:
				_expect(false,"Test setup purchase failed")
				return result
			result=bought.profile
	return result

func _expect_rejected(profile: Dictionary,action: Dictionary,error: String,label: String) -> void:
	var before: Dictionary=profile.duplicate(true)
	var result:=Economy.command(profile,action,levels)
	_expect(not result.ok and not result.changed and result.error==error and result.profile==before and profile==before,label)

func _expect(condition: bool,label: String) -> void:
	checks+=1
	if condition: print("PASS ",label)
	else:
		failures.append(label)
		printerr("FAIL ",label)
