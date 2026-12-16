extends SceneTree
const Store=preload("res://scripts/services/save_store.gd")
const Tx=preload("res://scripts/services/profile_transactions.gd")
const C=preload("res://scripts/core/commerce.gd")
const E=preload("res://scripts/core/economy.gd")
const M=preload("res://scripts/core/mode_rules.gd")
class FaultStore extends Store:
	var fail=false
	var reads=0
	func _replace_primary(temporary: String) -> Error:
		return ERR_CANT_CREATE if fail else super._replace_primary(temporary)
	func _read_document(source: String) -> Dictionary:
		reads+=1
		return super._read_document(source)
var failures=[]
var checks=0
var levels: Array
var metrics={}
var test_dir=""
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures.append(label);printerr("FAIL ",label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	test_dir=OS.get_environment("TEMP").path_join("pf-commerce-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(test_dir)
	var path=test_dir.path_join("profile.json")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/v0.6.0/profiles/upgrade-active116.json"),path)
	var store=FaultStore.new(path)
	expect(not C.validate({"commerce":C.fresh()}),"Malformed economy is rejected without bypassing backup recovery")
	var old=store._read_document(path)
	var p=store.load_profile(levels)
	var expected=old.economy.duplicate(true);expected.rewarded_daily_bonus_ids=[]
	expect(p.schema_version==Store.SCHEMA_VERSION and p.economy==expected and p.commerce==C.fresh(),"0.6 economy intact; no premium or bonus backfill")
	expect(p.active==FactoryRules.new_state(levels[115]) and p.assists.get("restarted_id")==116 and p.settings==old.settings and p.modes==old.modes and p.completed==old.completed,"0.6 refreshed board 116, all looks, modes/settings retained")
	expect(store.save_profile(p),"Migrated profile commits")
	store.reads=0
	expect(store.save_profile(p) and store.reads==3,"Healthy save performs three full read/verify stages")
	var tx=Tx.new(store,levels)
	var r={"platform":"android","id":"verified-test-transaction-01","product":C.product_id(),"bundle":"com.ilkerakbal.punchfactory","proof":"fixture-provider-verification-not-real-store","revoked":false}
	store.fail=true
	var failed=tx.commerce(p,C.receipt(p,r))
	expect(not failed.ok and failed.profile==p and not C.owns(Store.new(path).load_profile(levels)),"Failed durable receipt cannot publish ownership")
	store.fail=false
	p=tx.commerce(p,C.receipt(p,r)).profile
	expect(C.owns(p) and Store.new(path).load_profile(levels)==p,"Verified provider receipt persists before caller may finish")
	expect(tx.commerce(p,C.receipt(p,r)).profile==p,"Repeated receipt is idempotent")
	for room in C.LOOKS:
		p=tx.commerce(p,C.equip(p,room,true)).profile
		expect(C.effective_look(p,room)==C.LOOKS[room],"Premium applies freely "+room)
	var wallet=p.economy.wallet
	r.revoked=true
	p=tx.commerce(p,C.receipt(p,r)).profile
	expect(not C.owns(p) and p.economy.wallet==wallet and p.economy==expected,"Verified revocation restores earned appearance without economy loss")
	r.revoked=false
	expect(not C.owns(tx.commerce(p,C.receipt(p,r)).profile),"Revocation tombstone rejects stale receipt")
	var locked=store.fresh_profile()
	locked=C.receipt(locked,r).profile
	expect(not C.equip(locked,"showroom",true).ok,"Paid pack cannot unlock a room")
	var day="2030-01-02"
	p=daily(p,day)
	var base=p.duplicate(true)
	p=tx.commerce(p,C.request_ad(p,day,"operation-frozen-utc-date-01")).profile
	expect(p.economy.wallet==base.economy.wallet and Store.new(path).load_profile(levels).economy.wallet==base.economy.wallet,"Requested ad/reopen never grants")
	expect(not C.earned_ad(p,"wrong-operation-id").ok,"Unmatched callback rejected")
	store.fail=true
	failed=tx.commerce(p,C.earned_ad(p,"operation-frozen-utc-date-01"))
	expect(not failed.ok and failed.profile==p and Store.new(path).load_profile(levels).economy.wallet==base.economy.wallet,"Failed bonus save grants nothing")
	store.fail=false
	p=tx.commerce(p,C.earned_ad(p,"operation-frozen-utc-date-01")).profile
	expect(p.economy.wallet==base.economy.wallet+50 and p.commerce.ad_rewards.has("rewarded_daily_bonus:"+day),"Earned callback uses captured date, durable +50")
	expect(C.earned_ad(p,"operation-frozen-utc-date-01").profile==p and not C.request_ad(p,day,"another-operation-0002").ok,"Duplicate callback and second show cannot pay twice")
	var forged=p.duplicate(true);forged.commerce.ad_rewards.clear()
	expect(not store.save_profile(forged),"Wallet and durable ad ledger cross-validated")
	var f=FileAccess.open(path,FileAccess.WRITE);f.store_string("corrupt");f.close()
	expect(Store.new(path).load_profile(levels).schema_version==Store.SCHEMA_VERSION,"Corrupt primary recovers verified backup")
	economy_simulation()
	var report={"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,"economy":metrics,"provider":"isolated automatic domain/failure tests; NOT real Billing/StoreKit sandbox or SDK ad callbacks"}
	var out=FileAccess.open("res://build/test-results/commerce.json",FileAccess.WRITE);out.store_string(JSON.stringify(report,"\t"));out.close()
	print("COMMERCE: ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
func daily(p: Dictionary,day: String) -> Dictionary:
	var started=M.command(p,{"type":"start","mode":"daily","run_id":"daily-"+day,"seed":"real-domain","day":day,"replace":true},levels)
	expect(started.ok,"Daily start "+day)
	var next=started.profile
	for order in range(3):
		var run=next.modes.daily
		for move in run.level.solution:
			var cmd=move.duplicate(true)
			cmd.merge({"type":"cut","mode":"daily","run_id":next.modes.daily.run_id,"order_index":next.modes.daily.order_index},true)
			var result=M.command(next,cmd,levels)
			expect(result.ok,"Daily rule cut "+day)
			next=result.profile
	return next
func economy_simulation() -> void:
	var store=Store.new(test_dir.path_join("economy.json"));store.load_profile(levels)
	var p=store.fresh_profile()
	for id in range(1,201): p=E.completion(p,id,levels).profile
	for room in E.catalog().rooms:
		if room.id!="assembly": p=E.command(p,{"type":"unlock_room","room_id":room.id},levels).profile
	for item in E.catalog().items:
		for tier in range(1,4): p=E.command(p,{"type":"purchase","item_id":item.id,"target_tier":tier},levels).profile
	for look in E.catalog().room_looks: p=E.command(p,{"type":"purchase_room_look","look_id":look.id},levels).profile
	expect(p.economy.wallet==2000,"Full200 income20000, catalog18000")
	metrics.campaign={"income":20000,"spent":18000,"balance":p.economy.wallet}
	var ads=p.duplicate(true)
	for number in range(1,31):
		var day="2026-11-%02d"%number
		p=daily(p,day)
		ads=daily(ads,day)
		ads=C.request_ad(ads,day,"simulation-reward-%02d"%number).profile
		ads=C.earned_ad(ads,"simulation-reward-%02d"%number).profile
		if number in [7,30]:
			metrics[str(number)]={"base_income":p.economy.wallet+18000,"base_balance":p.economy.wallet,"bonus_income":ads.economy.wallet+18000,"bonus_balance":ads.economy.wallet}
			expect(p.economy.wallet==2000+number*100 and ads.economy.wallet==2000+number*150,"Daily economy %d"%number)
	expect(E.validate(ads.economy,ads.completed,levels) and C.validate(ads) and store.save_profile(ads),"Thirty real daily series and bonuses validate and persist")
