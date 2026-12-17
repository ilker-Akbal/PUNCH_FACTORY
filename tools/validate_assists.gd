extends SceneTree
const Store=preload("res://scripts/services/save_store.gd")
const Tx=preload("res://scripts/services/profile_transactions.gd")
const A=preload("res://scripts/core/assists.gd")
const E=preload("res://scripts/core/economy.gd")
const M=preload("res://scripts/core/mode_rules.gd")
class FaultStore extends Store:
	var fail=false
	func _replace_primary(temporary: String) -> Error:
		return ERR_CANT_CREATE if fail else super._replace_primary(temporary)
var levels: Array
var checks=0
var failures=[]
var store: FaultStore
var tx
var directory=""
func _initialize() -> void: call_deferred("run")
func expect(value: bool,label: String) -> void:
	checks+=1
	if not value: failures.append(label);printerr("FAIL: ",label)
func request(p: Dictionary,kind: String,mode: String="campaign",path: Array=[]) -> Dictionary:
	var ctx=p.assists.attempts[mode]
	var key=FactorySolver.state_key(A.state(p,mode),A.level(p,mode,levels))
	return {"type":kind,"mode":mode,"attempt":ctx.id,"serial":ctx.serial,"state_key":key,"operation":ctx.id+(":hint:"+key if kind=="hint" else ":undo:"+str(ctx.serial)),"status":"SOLVED","path":path,"remaining_ms":1000}
func active(p: Dictionary,id: int=5) -> Dictionary:
	var c=p.duplicate(true);c.active=FactoryRules.new_state(levels[id-1]);A.sync(c,levels,"campaign")
	return tx.commit(p,c).profile
func cut(p: Dictionary,move: Dictionary) -> Dictionary:
	var c=p.duplicate(true);c.active=FactoryRules.cut(c.active,levels[int(c.active.level_id)-1],move.recipe,Vector2i(move.x,move.y),move.rotation)
	return tx.commit(p,c).profile
func run() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory=OS.get_environment("TEMP").path_join("pf-rc2-assists-%d"%OS.get_process_id());DirAccess.make_dir_recursive_absolute(directory)
	store=FaultStore.new(directory.path_join("profile.json"));store.load_profile(levels);tx=Tx.new(store,levels)
	for count in [0,7,30,150,200]:
		var legacy=store.fresh_profile()
		for id in range(1,count+1): legacy=E.completion(legacy,id,levels).profile
		as_schema5(legacy)
		var path=directory.path_join("old%d.json"%count);store._write_document(path,legacy)
		var copy_store=Store.new(path);var migrated=copy_store.load_profile(levels)
		expect(migrated.assists.wallet==8+2*(count/5),"Migration exact amount "+str(count))
		E.migrate_factory(legacy.economy)
		expect(migrated.economy==legacy.economy and migrated.commerce==legacy.commerce and migrated.modes==legacy.modes,"Migration preserves prior rights "+str(count))
		expect(copy_store.save_profile(migrated) and Store.new(path).load_profile(levels)==migrated,"Migration commits once "+str(count))
	var sparse=store.fresh_profile()
	for id in [1,5,11,150,200]: sparse=E.completion(sparse,id,levels).profile
	as_schema5(sparse)
	store._write_document(directory.path_join("sparse.json"),sparse)
	expect(Store.new(directory.path_join("sparse.json")).load_profile(levels).assists.wallet==14,"Sparse actual IDs, not highest level")
	var p=store.fresh_profile()
	for id in range(1,201): p=E.completion(p,id,levels).profile
	expect(p.assists.wallet==88 and p.economy.wallet==20000,"Campaign total88 and unchanged20000 Coins")
	expect(E.completion(p,200,levels).profile==p,"Repeated milestone gives no second reward")
	p=active(store.fresh_profile());var base=p.duplicate(true)
	var no_history=tx.assist(p,request(p,"undo"))
	expect(not no_history.ok and no_history.profile==p,"No history charges nothing")
	var hint=request(p,"hint","campaign",levels[4].solution)
	for status in ["UNKNOWN","UNSOLVABLE","CANCELLED","ERROR"]:
		var bad=hint.duplicate(true);bad.status=status
		expect(not tx.assist(p,bad).ok and tx.assist(p,bad).profile==p,"No charge on "+status)
	store.fail=true
	var denied=tx.assist(p,hint)
	expect(not denied.ok and denied.profile==p and Store.new(store.path).load_profile(levels).assists.wallet==8,"Hint rename failure leaves no charge or receipt")
	store.fail=false
	var bought=tx.assist(p,hint);p=bought.profile
	expect(bought.ok and p.assists.wallet==6 and bought.event.move==levels[4].solution[0],"Real two-Diamond hint receipt before display")
	var reopened=Store.new(store.path).load_profile(levels)
	expect(A.paid_hint(reopened,"campaign",levels)==store._normalize_numbers(levels[4].solution[0]),"Crash after save before display: receipt restores hint")
	var duplicate=tx.assist(reopened,hint)
	expect(duplicate.ok and duplicate.profile==reopened and duplicate.event.move==store._normalize_numbers(levels[4].solution[0]),"Same paid hint reopens free")
	p=cut(p,levels[4].solution[0]);var before=p.duplicate(true);var undo=request(p,"undo")
	store.fail=true;denied=tx.assist(p,undo)
	expect(not denied.ok and denied.profile==before and Store.new(store.path).load_profile(levels)==before,"Undo save failure has neither charge nor partial board rollback")
	store.fail=false
	var undone=tx.assist(p,undo);p=undone.profile
	expect(undone.ok and p.assists.wallet==5 and p.active==base.active,"Undo costs1 and restores exactly preceding cut")
	expect(tx.assist(p,undo).profile==p,"Duplicate undo delivery does not spend again")
	expect(tx.assist(p,hint).ok and tx.assist(p,hint).profile==p,"Returning to paid board in same attempt is free")
	p=active(p)
	expect(p.assists.wallet==5 and A.paid_hint(p,"campaign",levels).is_empty(),"Free restart does not refund spends or reuse old-attempt hint")
	# Spend real production prices to test2/1/0; never lower costs in tests.
	for n in range(2):
		p=tx.assist(p,request(p,"hint","campaign",levels[4].solution)).profile
		p=active(p)
	expect(p.assists.wallet==1,"Two real hints leave one Diamond")
	expect(not tx.assist(p,request(p,"hint","campaign",levels[4].solution)).ok,"One Diamond cannot buy2-cost hint")
	p=cut(p,levels[4].solution[0]);p=tx.assist(p,request(p,"undo")).profile
	expect(p.assists.wallet==0,"Last Diamond pays one undo")
	p=cut(p,levels[4].solution[0]);denied=tx.assist(p,request(p,"undo"))
	expect(not denied.ok and denied.profile==p,"Zero balance cannot undo")
	expect(Store.new(store.path).load_profile(levels).assists.wallet==0,"Zero wallet persists without gift refill")
	var forged=p.duplicate(true);forged.assists.wallet=8
	expect(not store.save_profile(forged),"Unaccounted wallet refill rejected")
	for mode in ["daily","endless","rush"]: modes(mode)
	var file=FileAccess.open("res://build/test-results/assists.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"result":"PASS" if failures.is_empty() else "FAIL","costs":{"undo":A.UNDO_COST,"hint":A.HINT_COST}},"\t"));file.close()
	print("ASSISTS: ",checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
func modes(mode: String) -> void:
	var p=store.fresh_profile()
	for id in range(1,31): p=E.completion(p,id,levels).profile
	p=tx.mode(p,{"type":"start","mode":mode,"run_id":"helpers-"+mode,"seed":"helpers-seed","day":"2032-12-31"}).profile
	var run=p.modes[mode];var move=run.level.solution[0]
	var cmd=move.duplicate(true);cmd.merge({"type":"cut","mode":mode,"run_id":run.run_id,"order_index":run.order_index,"remaining_ms":1000},true)
	p=tx.mode(p,cmd).profile
	var before=p.duplicate(true);var helper=request(p,"undo",mode)
	var result=tx.assist(p,helper);p=result.profile
	expect(result.ok and p.assists.wallet==before.assists.wallet-1 and p.modes[mode].assisted,"Mode priced undo and assistance "+mode)
	if mode=="rush": expect(p.modes.rush.remaining_ms==1000,"Rush undo adds no time")
	var closed=helper.duplicate(true);closed.remaining_ms=0;closed.operation="late-result"
	if mode=="rush": expect(not tx.assist(p,closed).ok,"Expired Rush cannot spend to continue")
	cmd={"type":"restart","mode":mode,"run_id":run.run_id,"order_index":run.order_index,"remaining_ms":900}
	var restarted=tx.mode(p,cmd)
	expect(restarted.ok and restarted.profile.assists.wallet==p.assists.wallet and restarted.profile.modes[mode].total_completed==0,"Free same-order restart without production count "+mode)
	if mode=="daily":
		p=restarted.profile
		for order in range(3):
			for step in p.modes.daily.level.solution:
				cmd=step.duplicate(true);cmd.merge({"type":"cut","mode":"daily","run_id":p.modes.daily.run_id,"order_index":p.modes.daily.order_index},true)
				p=tx.mode(p,cmd).profile
		expect(p.economy.wallet==3100 and p.assists.wallet==20,"Daily +100 Coins and +1 Diamond together after prior undo cost")
		expect(E.daily_completion(p,"2032-12-31",levels).profile==p,"Daily fixed date repeat gives no reward")
		var old=p.duplicate(true);as_schema5(old)
		store._write_document(directory.path_join("old-daily.json"),old)
		var migrated=Store.new(directory.path_join("old-daily.json")).load_profile(levels)
		expect(migrated.assists.wallet==20 and E.daily_completion(migrated,"2032-12-31",levels).profile==migrated,"Old daily receives no retroactive or replay Diamond")

func as_schema5(p: Dictionary) -> void:
	p.schema_version=5
	p.content_version="0.6.0"
	p.unlocked=mini(200,p.unlocked)
	p.erase("assists")
	p.economy.erase("production")
	p.economy.rooms=["assembly"]
