extends SceneTree
## Real Store + economy transactions, isolated from the player's user:// data.
const Store = preload("res://scripts/services/save_store.gd")
const Transactions = preload("res://scripts/services/profile_transactions.gd")
const Rules = preload("res://scripts/core/rules.gd")
const Economy = preload("res://scripts/core/economy.gd")

class FailingStore extends Store:
	var fail_write := false
	var fail_replace := false
	func _write_document(target: String,profile: Dictionary) -> bool:
		if fail_write and target.ends_with(".tmp"): return false
		return super._write_document(target,profile)
	func _replace_primary(temporary: String) -> Error:
		if fail_replace: return ERR_CANT_CREATE
		return super._replace_primary(temporary)

var levels: Array=[]
var failures: Array[String]=[]
var checks:=0
var directory:=""
var test_paths: Array[String]=[]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory=OS.get_environment("TEMP").path_join("punch_factory_transactions_%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(directory)
	var frozen=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.2.0/levels.json"))
	var validator=load("res://tools/validate_content.gd")
	_expect(validator.identities(levels,150)==validator.identities(frozen,150),"Stable first 150 ids and products")
	_legacy_migration()
	_failed_first_commit()
	_purchase_and_completion_failures()
	_undo_and_exhibits()
	for path in test_paths:
		for suffix in ["",".bak",".tmp",".bak.tmp"]:
			if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	DirAccess.remove_absolute(directory)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var output:=FileAccess.open("res://build/test-results/transactions.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks":checks,"failures":failures,"result":"PASS" if failures.is_empty() else "FAIL","schema":Store.SCHEMA_VERSION,"scope":"Actual production economy/Store, captured old envelopes, isolated temporary directories; injected write/rename failures, no player data"},"\t"))
	output.close()
	print("TRANSACTION_VALIDATION: %d checks, %d failures"%[checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

func _path(name: String) -> String:
	var result:=directory.path_join(name+".json")
	test_paths.append(result)
	return result

func _legacy_migration() -> void:
	for count in [0,7,30,150]:
		var path:=_path("legacy%d"%count)
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/v0.2.0/completed%d.json"%count),path)
		var store:=Store.new(path)
		var profile:=store.load_profile(levels)
		var expected_products:=0 if count==0 else (3 if count in [7,30] else 9)
		_expect(profile.economy.wallet==count*100 and profile.completed.size()==count and profile.economy.rewarded_ids==profile.completed and profile.economy.collection.size()==expected_products,"Real0.2.0 %d completions migrate exactly their earned coins and products"%count)
		_expect(profile.settings==PresentationSettings.normalize({"language":"tr","sound":false,"haptics":false}) and profile.unlocked==mini(200,count+1),"Migration%d preserves preferences and campaign unlock"%count)
		_expect(profile.schema_version==Store.SCHEMA_VERSION and profile.content_version==Store.CONTENT_VERSION and profile.economy.legacy_grant==count*100 and profile.economy.daily_rewarded_ids.is_empty() and store.save_profile(profile),"Migration%d persists one coherent historical grant in the current schema"%count)
		_expect(Store.new(path).load_profile(levels)==profile,"Migration%d repeat reopen does not award again"%count)
	var mid_path:=_path("mid116")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/v0.2.0/midway116.json"),mid_path)
	var mid_store:=Store.new(mid_path)
	var old:=mid_store._read_document(mid_path)
	var migrated:=mid_store.load_profile(levels)
	_expect(migrated.active==Rules.new_state(levels[115]) and migrated.assists.restarted_id==116 and migrated.economy.wallet==11500,"Changed midpoint restarts only level 116 and explains why")
	_expect(migrated.completed==old.completed and migrated.settings==PresentationSettings.normalize(old.settings),"Preserve legacy progress and settings")
	var unchanged=mid_store.load_profile(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.2.0/levels.json")))
	_expect(unchanged.active==old.active and Rules.undo(unchanged.active)==Rules.undo(old.active),"Matching legacy content preserves the original history")
	# Invalid/duplicate historical IDs must not mint coins or unlock all products.
	var ids_path:=_path("legacy_invalid_ids")
	var raw_store:=Store.new(ids_path)
	var raw:=raw_store._read_document(ProjectSettings.globalize_path("res://tests/fixtures/v0.2.0/completed7.json"))
	raw.completed.append_array([7,0,151,-1,2.5,"8"])
	raw_store._write_document(ids_path,raw)
	var safe:=raw_store.load_profile(levels)
	_expect(safe.completed==range(1,8) and safe.economy.wallet==700 and safe.economy.collection==["car","robot","rocket"],"Legacy invalid and duplicate IDs cannot increase entitlement")
	var tx:=Transactions.new(raw_store,levels)
	var bought:=tx.command(safe,{"type":"purchase","item_id":"press","target_tier":1})
	_expect(bought.ok and bought.profile.economy.wallet==600,"A migrated entitlement can be spent through the real transaction service")
	var spent:=Store.new(ids_path).load_profile(levels)
	_expect(spent.economy.wallet==600 and spent.economy.owned.press==1 and spent.economy.legacy_grant==700,"Reopen preserves spent coins and ownership without restoring initial entitlement")
	var notice:=tx.command(spent,{"type":"notice","name":"migration_notice"})
	var noticed:=Store.new(ids_path).load_profile(levels)
	_expect(notice.ok and noticed.economy.seen.migration_notice and noticed.economy.wallet==600,"Aggregate migration notice acknowledgement persists without another grant")

func _failed_first_commit() -> void:
	var path:=_path("first_failure")
	var store:=FailingStore.new(path)
	var original:=store.load_profile(levels)
	var tx:=Transactions.new(store,levels)
	store.fail_replace=true
	var failed:=tx.complete(original,1)
	var reopened:=Store.new(path).load_profile(levels)
	_expect(not failed.ok and failed.profile==original and failed.event.is_empty(),"Failed first commit does not publish completion or reward feedback")
	_expect(reopened.completed.is_empty() and reopened.economy.wallet==0 and not FileAccess.file_exists(path+".bak"),"Interrupted first commit cannot expose uncommitted reward through a backup")
	store.fail_replace=false
	var retried:=tx.complete(original,1)
	var repeated:=tx.complete(retried.profile,1)
	_expect(retried.ok and retried.event.coins==100 and retried.event.new_product=="robot" and repeated.ok and repeated.event.coins==0 and repeated.profile.economy.wallet==100,"Retry commits first reward and product exactly once; replay gives0")

func _funded(store: SaveStore,count: int) -> Dictionary:
	store.load_profile(levels)
	var profile:=store.fresh_profile()
	for id in range(1,count+1): profile=store.complete_level(profile,id)
	_expect(store.save_profile(profile),"Prepare funded isolated profile through production completions")
	return profile

func _purchase_and_completion_failures() -> void:
	var path:=_path("purchase_failure")
	var store:=FailingStore.new(path)
	var profile:=_funded(store,30)
	var tx:=Transactions.new(store,levels)
	var purchase:={"type":"purchase","item_id":"press","target_tier":1}
	store.fail_write=true
	var failed:=tx.command(profile,purchase)
	_expect(not failed.ok and failed.profile==profile and Store.new(path).load_profile(levels).economy==profile.economy,"Write failure leaves both in-memory and durable wallet/ownership unchanged")
	store.fail_write=false
	var first:=tx.command(profile,purchase)
	profile=first.profile
	var duplicate:=tx.command(profile,purchase)
	_expect(first.ok and duplicate.ok and not duplicate.changed and duplicate.profile.economy.wallet==2900 and duplicate.profile.economy.owned.press==1,"Same explicit target charged once with enough balance for several tiers")
	profile=tx.command(profile,{"type":"purchase","item_id":"press","target_tier":2}).profile
	store.fail_replace=true
	var rejected:=tx.command(profile,{"type":"purchase","item_id":"material_rack","target_tier":1})
	_expect(not rejected.ok and Store.new(path).load_profile(levels).economy==profile.economy,"Failure at atomic replacement cannot split deduction from ownership")
	store.fail_replace=false
	profile=tx.command(profile,{"type":"purchase","item_id":"material_rack","target_tier":1}).profile
	var active:=Rules.new_state(levels[30])
	for move: Dictionary in levels[30].solution.slice(0,-1):
		active=Rules.cut(active,levels[30],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	var with_attempt:=profile.duplicate(true)
	with_attempt.active=active
	profile=tx.commit(profile,with_attempt).profile
	store.fail_replace=true
	var failed_finish:=tx.complete(profile,31)
	var before_retry:=Store.new(path).load_profile(levels)
	_expect(not failed_finish.ok and before_retry.active==active and before_retry.economy==profile.economy and not before_retry.completed.has(31),"Failed completion preserves active history and publishes no reward/unlock/product")
	store.fail_replace=false
	var finish:=tx.complete(profile,31)
	profile=finish.profile
	_expect(finish.ok and finish.event.coins==100 and finish.event.new_product=="train" and profile.completed.has(31) and profile.unlocked==32 and profile.active.is_empty(),"Completion retry atomically stores reward ID, wallet, collection, unlock and closed attempt")
	var canonical_before:=Store.new(path).load_profile(levels)
	profile=tx.command(profile,{"type":"purchase","item_id":"press","target_tier":3}).profile
	var damaged:=Store.new(path)._read_document(path)
	damaged.economy.wallet+=100
	store._write_document(path,damaged)
	var recovering:=Store.new(path)
	var recovered:=recovering.load_profile(levels)
	_expect(recovering.last_load_source=="backup" and recovered==canonical_before,"Semantic corruption recovers one entire backup, never mixed wallet/ownership/rewards/collection")
	_expect(recovering.save_profile(recovered) and Store.new(path).load_profile(levels)==recovered,"Recovered coherent snapshot survives repair and another reopen")
	var missing:=recovered.duplicate(true)
	missing.erase("economy")
	store._write_document(path,missing)
	var no_refill:=Store.new(path).load_profile(levels)
	_expect(no_refill.economy==recovered.economy,"Missing current economy cannot trigger legacy backfill or erase spending")

func _undo_and_exhibits() -> void:
	var path:=_path("undo_exhibits")
	var store:=Store.new(path)
	var profile:=_funded(store,30)
	var tx:=Transactions.new(store,levels)
	var initial:=Rules.new_state(levels[115])
	var move: Dictionary=levels[115].solution[0]
	var attempted:=profile.duplicate(true)
	attempted.active=Rules.cut(initial,levels[115],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	profile=tx.commit(profile,attempted).profile
	profile=tx.command(profile,{"type":"purchase","item_id":"press","target_tier":1}).profile
	var purchased_economy: Dictionary=profile.economy.duplicate(true)
	var undo:=profile.duplicate(true)
	undo.active=Rules.undo(undo.active)
	profile=tx.commit(profile,undo).profile
	var reopened:=Store.new(path).load_profile(levels)
	_expect(reopened.active==initial and reopened.economy==purchased_economy and reopened.economy.owned.press==1,"Old puzzle undo after factory purchase restores only puzzle state; spend and ownership persist")
	profile=tx.command(profile,{"type":"unlock_room","room_id":"showroom"}).profile
	for slot in range(3): profile=tx.command(profile,{"type":"exhibit","slot":slot,"product_id":["robot","car","rocket"][slot]}).profile
	var balance:=int(profile.economy.wallet)
	profile=tx.command(profile,{"type":"exhibit","slot":1,"product_id":"robot"}).profile
	_expect(profile.economy.exhibits==["car","robot","rocket"] and profile.economy.wallet==balance,"Displaying a product already in another slot swaps without duplicates or payment")
	profile=tx.command(profile,{"type":"exhibit","slot":2,"product_id":""}).profile
	_expect(profile.economy.collection.has("rocket") and Store.new(path).load_profile(levels).economy.exhibits==["car","robot",""],"Removing a display preserves collection and placement survives reopen")
	var locked:=tx.command(profile,{"type":"exhibit","slot":0,"product_id":"train"})
	_expect(not locked.ok and locked.profile==profile and Store.new(path).load_profile(levels).economy==profile.economy,"Locked product placement changes neither disk nor live collection")
	profile=tx.command(profile,{"type":"purchase","item_id":"showcase","target_tier":1}).profile
	var after_purchase:=int(profile.economy.wallet)
	profile=tx.command(profile,{"type":"equip","item_id":"showcase","tier":0}).profile
	var style:=Store.new(path).load_profile(levels)
	_expect(style.economy.owned.showcase==1 and style.economy.equipped.showcase==0 and style.economy.wallet==after_purchase,"Free previous appearance choice persists separately from highest ownership")

func _expect(condition: bool,label: String) -> void:
	checks+=1
	print(("PASS: " if condition else "FAIL: ")+label)
	if not condition: failures.append(label)
