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
	expect("Frozen old rooms and identical item prices",Economy.historical().rooms==old.rooms and catalog.items==old.items)
	var cost=0
	for look in catalog.room_looks: cost+=int(look.price)
	expect("Three optional looks cost4500; 12600 plus 4500 equals 17100",catalog.room_looks.size()==3 and cost==4500)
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
		expect("Free rooms",result.economy.rooms.has(room.id))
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
		var expected=Economy.with_room_look_defaults(old.economy)
		Economy.migrate_factory(expected)
		expect("0.5 migration retains every old economy field "+name,current.economy==expected)
		expect("0.5 matching history or clean content restart, settings/modes/records retained "+name,((current.active==old.active and current.active_signature==old.active_signature) or (not old.active.is_empty() and current.assists.get("restarted_id")==old.active.level_id and current.active==Rules.new_state(levels[old.active.level_id-1]))) and current.settings==old.settings and current.modes==old.modes and current.completed==old.completed)
		expect("0.5 current schema and unlock "+name,current.schema_version==Store.SCHEMA_VERSION and current.content_version==Store.CONTENT_VERSION and current.unlocked==mini(300,current.completed.size()+1))
		expect("0.5 no free appearances or update grant "+name,current.economy.room_looks_owned.is_empty() and current.economy.wallet==old.economy.wallet+expected.production.room_refund+expected.production.migration_bonus)
		expect("Repeated migration stable "+name,store.save_profile(current) and Store.new(target).load_profile(levels)==current)
		if name=="completed150":
			expect("150 full-old-catalog returns fees and earns seven bonuses and opens151",current.economy.wallet==3600 and current.unlocked==151)
			for id in range(151,301):
				current=Economy.completion(current,id,levels).profile
				var replay=Economy.completion(current,id,levels)
				expect("New reward once %d"%id,replay.ok and replay.event.coins==0 and replay.profile==current)
			for look in Economy.catalog().room_looks: current=Economy.command(current,{"type":"purchase_room_look","look_id":look.id},levels).profile
			expect("Old150 plus150 clears and all looks leaves14700",current.economy.wallet==14700 and current.economy.room_looks_owned.size()==3)
			expect("Spent migrated balance does not refill",store.save_profile(current) and Store.new(target).load_profile(levels)==current)

func _simulation() -> void:
	var profile=fresh()
	var looks=Economy.catalog().room_looks
	var next_look=0
	var earned=0
	for id in range(1,301):
		var completion=Economy.completion(profile,id,levels)
		expect("First reward100 %d"%id,completion.ok and completion.event.coins==100)
		earned+=int(completion.event.coins)
		profile=buy_old(completion.profile)
		if id>=135 and next_look<looks.size():
			var bought=Economy.command(profile,{"type":"purchase_room_look","look_id":looks[next_look].id},levels)
			if bought.ok: profile=bought.profile;next_look+=1
		if id in [135,150,165,180,200,300]:
			milestones.append({"completed":id,"earned":earned,"wallet":profile.economy.wallet,"looks":profile.economy.room_looks_owned.duplicate()})
			expect("Route balance%d"%id,profile.economy.wallet=={135:300,150:600,165:2100,180:2400,200:4700,300:14700}[id])
		if id==150: expect("150 opens151",profile.unlocked==151 and not Economy.campaign_complete(profile.completed,levels))
		if id==199: expect("199 opens200",profile.unlocked==200)
	expect("30000 income and17100 actual spend",earned==30000 and profile.economy.wallet==14700 and next_look==3 and Economy.validate(profile.economy,profile.completed,levels))
	expect("Campaign complete uses all IDs; never301",Economy.campaign_complete(profile.completed,levels) and not Economy.campaign_complete([300],levels) and profile.unlocked==300)
	var unchanged=profile.economy.duplicate(true)
	for id in range(1,301): profile=Economy.completion(profile,id,levels).profile
	expect("All300 replays earn zero",profile.economy==unchanged)
	for day in range(1,31):
		var date="2026-11-%02d"%day
		profile=Economy.daily_completion(profile,date,levels).profile
		var replay=Economy.daily_completion(profile,date,levels)
		expect("Repeated day stays once%d"%day,replay.ok and replay.event.coins==0 and replay.profile==profile)
		if day in [7,30]:
			milestones.append({"daily_days":day,"earned":30000+day*100,"wallet":profile.economy.wallet})
			expect("Actual unique daily income%d"%day,profile.economy.wallet==14700+day*100)

func rejected(profile: Dictionary,action: Dictionary,error: String,label: String) -> void:
	var result=Economy.command(profile,action,levels)
	expect(label,not result.ok and result.error==error and result.profile==profile)

func _conditions_and_transactions() -> void:
	for look in Economy.catalog().room_looks:
		var action={"type":"purchase_room_look","look_id":look.id}
		var below=fresh(int(look.required_completed)-1)
		rejected(below,action,"look_requirement","Unique campaign threshold "+look.id)
		var eligible=fresh(int(look.required_completed))
		expect("No paid room prerequisite",eligible.economy.rooms.has(look.room))
		var bought=Economy.command(eligible,action,levels)
		expect("Alternative purchase route allowed "+look.id,bought.ok and bought.profile.economy.wallet==eligible.economy.wallet-1500 and bought.profile.economy.room_looks_equipped[look.room]==look.id)
		var duplicate=Economy.command(bought.profile,action,levels)
		expect("Double activation idempotent "+look.id,duplicate.ok and not duplicate.changed and duplicate.profile==bought.profile)
		var cleared=Economy.command(bought.profile,{"type":"equip_room_look","room_id":look.room,"look_id":""},levels)
		var restored=Economy.command(cleared.profile,{"type":"equip_room_look","room_id":look.room,"look_id":look.id},levels)
		expect("Free default and owned switching "+look.id,cleared.ok and restored.ok and restored.profile==bought.profile)
	var poor=buy_old(fresh(100))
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
