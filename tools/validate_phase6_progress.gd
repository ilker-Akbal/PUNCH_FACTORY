extends SceneTree
const Economy=preload("res://scripts/core/economy.gd")
const Store=preload("res://scripts/services/save_store.gd")
const Transactions=preload("res://scripts/services/profile_transactions.gd")
const Rules=preload("res://scripts/core/rules.gd")
class FailingStore extends Store:
	var fail_write=false
	var fail_replace=false
	func _write_document(target: String,profile: Dictionary) -> bool:
		if fail_write and target.ends_with(".tmp"): return false
		return super._write_document(target,profile)
	func _replace_primary(temporary: String) -> Error:
		return ERR_CANT_CREATE if fail_replace else super._replace_primary(temporary)
var levels: Array=[]
var failures: Array=[]
var checks=0
var milestones: Array=[]
var directory=""
var paths: Array=[]

func expect(label: String,ok: bool) -> void:
	checks+=1
	if not ok: failures.append(label);printerr("FAIL: ",label)

func path(name: String) -> String:
	var value=directory.path_join(name+".json")
	paths.append(value)
	return value

func _initialize() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory=OS.get_environment("TEMP").path_join("punch-phase6-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(directory)
	var old=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.5.0/source/data/factory_catalog.json"))
	var catalog=Economy.catalog()
	expect("Old rooms, prices and items unchanged",catalog.rooms==old.rooms and catalog.items==old.items)
	var cost=0
	for look in catalog.room_looks: cost+=int(look.price)
	expect("Three optional looks cost4500; old13500 plus new4500 equals18000",catalog.room_looks.size()==3 and cost==4500)
	_migration()
	_simulation()
	_conditions_and_transactions()
	for target in paths:
		for suffix in ["",".bak",".tmp",".bak.tmp"]:
			if FileAccess.file_exists(target+suffix): DirAccess.remove_absolute(target+suffix)
	DirAccess.remove_absolute(directory)
	FileAccess.open("res://build/test-results/phase6-progress.json",FileAccess.WRITE).store_string(JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"milestones":milestones,"schema":Store.SCHEMA_VERSION,"scope":"Production reward/purchase commands, actual old captures and transactional disk failures; no player economy evaluation."},"\t"))
	print("PHASE6 PROGRESS: ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)

func fresh(count: int=0) -> Dictionary:
	var store=Store.new(path("fresh%d-%d"%[count,paths.size()]))
	var result=store.load_profile(levels)
	for id in range(1,count+1): result=Economy.completion(result,id,levels).profile
	return result

func buy_old(profile: Dictionary) -> Dictionary:
	var result=profile.duplicate(true)
	for room in Economy.catalog().rooms:
		var opened=Economy.command(result,{"type":"unlock_room","room_id":room.id},levels)
		if not opened.ok: break
		result=opened.profile
		for item_id in room.items:
			for tier in range(int(result.economy.owned[item_id])+1,4):
				var purchase=Economy.command(result,{"type":"purchase","item_id":item_id,"target_tier":tier},levels)
				if not purchase.ok: return result
				result=purchase.profile
	return result

func _migration() -> void:
	for name in ["completed0","completed7","completed30","completed150","all-modes150"]:
		var source="res://tests/fixtures/v0.5.0/profiles/"+name+".json"
		var target=path(name)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(source),target)
		var store=Store.new(target)
		var old=store._read_document(target)
		var current=store.load_profile(levels)
		expect("0.5 migration retains every old economy field "+name,current.economy==Economy.with_room_look_defaults(old.economy))
		expect("0.5 matching history or clean content restart, settings/modes/records retained "+name,((current.active==old.active and current.active_signature==old.active_signature) or (not old.active.is_empty() and current.assists.get("restarted_id")==old.active.level_id and current.active==Rules.new_state(levels[old.active.level_id-1]))) and current.settings==old.settings and current.modes==old.modes and current.completed==old.completed)
		expect("0.5 current schema and unlock "+name,current.schema_version==Store.SCHEMA_VERSION and current.content_version=="0.6.0" and current.unlocked==mini(200,current.completed.size()+1))
		expect("0.5 no free appearances or update grant "+name,current.economy.room_looks_owned.is_empty() and current.economy.wallet==old.economy.wallet)
		expect("Repeated migration stable "+name,store.save_profile(current) and Store.new(target).load_profile(levels)==current)
		if name=="completed150":
			expect("150 full-old-catalog stays1500 and opens151",current.economy.wallet==1500 and current.unlocked==151)
			for id in range(151,201):
				current=Economy.completion(current,id,levels).profile
				var replay=Economy.completion(current,id,levels)
				expect("New reward once %d"%id,replay.ok and replay.event.coins==0 and replay.profile==current)
			for look in Economy.catalog().room_looks: current=Economy.command(current,{"type":"purchase_room_look","look_id":look.id},levels).profile
			expect("Old150 plus50 clears and all looks leaves2000",current.economy.wallet==2000 and current.economy.room_looks_owned.size()==3)
			expect("Spent migrated balance does not refill",store.save_profile(current) and Store.new(target).load_profile(levels)==current)

func _simulation() -> void:
	var profile=fresh()
	var looks=Economy.catalog().room_looks
	var next_look=0
	var earned=0
	for id in range(1,201):
		var completion=Economy.completion(profile,id,levels)
		expect("First reward100 %d"%id,completion.ok and completion.event.coins==100)
		earned+=int(completion.event.coins)
		profile=buy_old(completion.profile)
		if id>=135 and next_look<looks.size():
			var bought=Economy.command(profile,{"type":"purchase_room_look","look_id":looks[next_look].id},levels)
			if bought.ok: profile=bought.profile;next_look+=1
		if id in [135,150,165,180,200]:
			milestones.append({"completed":id,"earned":earned,"wallet":profile.economy.wallet,"looks":profile.economy.room_looks_owned.duplicate()})
			expect("Route balance%d"%id,profile.economy.wallet==(2000 if id==200 else 0))
		if id==150: expect("150 opens151",profile.unlocked==151 and not Economy.campaign_complete(profile.completed,levels))
		if id==199: expect("199 opens200",profile.unlocked==200)
	expect("20000 income and18000 actual spend",earned==20000 and profile.economy.wallet==2000 and next_look==3 and Economy.validate(profile.economy,profile.completed,levels))
	expect("Campaign complete uses all IDs; never201",Economy.campaign_complete(profile.completed,levels) and not Economy.campaign_complete([200],levels) and profile.unlocked==200)
	var unchanged=profile.economy.duplicate(true)
	for id in range(1,201): profile=Economy.completion(profile,id,levels).profile
	expect("All200 replays earn zero",profile.economy==unchanged)
	for day in range(1,31):
		var date="2026-11-%02d"%day
		profile=Economy.daily_completion(profile,date,levels).profile
		var replay=Economy.daily_completion(profile,date,levels)
		expect("Repeated day stays once%d"%day,replay.ok and replay.event.coins==0 and replay.profile==profile)
		if day in [7,30]:
			milestones.append({"daily_days":day,"earned":20000+day*100,"wallet":profile.economy.wallet})
			expect("Actual unique daily income%d"%day,profile.economy.wallet==2000+day*100)

func rejected(profile: Dictionary,action: Dictionary,error: String,label: String) -> void:
	var result=Economy.command(profile,action,levels)
	expect(label,not result.ok and result.error==error and result.profile==profile)

func _conditions_and_transactions() -> void:
	for look in Economy.catalog().room_looks:
		var action={"type":"purchase_room_look","look_id":look.id}
		var below=fresh(int(look.required_completed)-1)
		below=Economy.command(below,{"type":"unlock_room","room_id":look.room},levels).profile
		rejected(below,action,"look_requirement","Unique campaign threshold "+look.id)
		var eligible=fresh(int(look.required_completed))
		if look.room!="assembly": rejected(eligible,action,"room_locked","Owned room prerequisite "+look.id)
		eligible=Economy.command(eligible,{"type":"unlock_room","room_id":look.room},levels).profile
		var bought=Economy.command(eligible,action,levels)
		expect("Alternative purchase route allowed "+look.id,bought.ok and bought.profile.economy.wallet==eligible.economy.wallet-1500 and bought.profile.economy.room_looks_equipped[look.room]==look.id)
		var duplicate=Economy.command(bought.profile,action,levels)
		expect("Double activation idempotent "+look.id,duplicate.ok and not duplicate.changed and duplicate.profile==bought.profile)
		var cleared=Economy.command(bought.profile,{"type":"equip_room_look","room_id":look.room,"look_id":""},levels)
		var restored=Economy.command(cleared.profile,{"type":"equip_room_look","room_id":look.room,"look_id":look.id},levels)
		expect("Free default and owned switching "+look.id,cleared.ok and restored.ok and restored.profile==bought.profile)
	var poor=buy_old(fresh(135))
	rejected(poor,{"type":"purchase_room_look","look_id":"copper_workshop"},"insufficient_funds","Eligible progress does not bypass empty wallet")
	rejected(poor,{"type":"equip_room_look","room_id":"assembly","look_id":"copper_workshop"},"look_not_owned","Unowned look cannot equip")
	var target=path("transaction")
	var store=FailingStore.new(target)
	store.load_profile(levels)
	var profile=fresh(150)
	var initial=Rules.new_state(levels[150])
	var move=levels[150].solution[0]
	profile.active=Rules.cut(initial,levels[150],move.recipe,Vector2i(move.x,move.y),move.rotation)
	expect("Save purchase fixture",store.save_profile(profile))
	profile=store.last_saved_profile.duplicate(true)
	var tx=Transactions.new(store,levels)
	var action={"type":"purchase_room_look","look_id":"copper_workshop"}
	for failure in ["write","replace"]:
		store.fail_write=failure=="write"
		store.fail_replace=failure=="replace"
		var result=tx.command(profile,action)
		expect("No published/durable purchase on "+failure,not result.ok and result.profile==profile and Store.new(target).load_profile(levels)==profile)
	store.fail_write=false;store.fail_replace=false
	profile=tx.command(profile,action).profile
	var before=profile.duplicate(true)
	profile=tx.command(profile,action).profile
	expect("Retry and reopen retain single charge",profile==before and Store.new(target).load_profile(levels)==before)
	profile.active=Rules.undo(profile.active)
	expect("Puzzle undo keeps appearance purchase",profile.active==initial and profile.economy==before.economy and store.save_profile(profile))
	var malformed=profile.economy.duplicate(true)
	malformed.room_looks_owned.append("copper_workshop")
	expect("Duplicate ownership rejected",not Economy.validate(malformed,profile.completed,levels))
	malformed=profile.economy.duplicate(true);malformed.erase("room_looks_owned")
	expect("Partial missing appearance fields rejected",not Economy.validate(malformed,profile.completed,levels))
	malformed=profile.economy.duplicate(true);malformed.erase("room_looks_owned");malformed.erase("room_looks_equipped")
	expect("Removing paid appearance fields cannot refill wallet",not Economy.validate(malformed,profile.completed,levels))
