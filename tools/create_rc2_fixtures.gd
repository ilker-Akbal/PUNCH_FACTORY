extends SceneTree
var levels: Array
var store
var tx
var p: Dictionary
var checks=0
func _initialize() -> void: call_deferred("run")
func save(name: String) -> void:
	assert(store.save_profile(p),store.last_error)
	p=store.last_saved_profile.duplicate(true)
	assert(store._write_document("res://build/test-fixtures/rc2/"+name+".json",p))
	checks+=1
func start(id: int) -> void:
	var c=p.duplicate(true);c.active=FactoryRules.new_state(levels[id-1]);FactoryAssists.sync(c,levels,"campaign")
	var result=tx.commit(p,c);assert(result.ok);p=result.profile
func cut(move: Dictionary) -> void:
	var c=p.duplicate(true);c.active=FactoryRules.cut(c.active,levels[int(c.active.level_id)-1],move.recipe,Vector2i(int(move.x),int(move.y)),int(move.rotation))
	var result=tx.commit(p,c);assert(result.ok);p=result.profile
func undo() -> void:
	var ctx=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,levels[int(p.active.level_id)-1])
	var result=tx.assist(p,{"type":"undo","mode":"campaign","attempt":ctx.id,"serial":ctx.serial,"state_key":key,"operation":ctx.id+":undo:"+str(ctx.serial)})
	assert(result.ok);p=result.profile
func run() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-fixtures/rc2"))
	store=SaveStore.new(OS.get_environment("TEMP").path_join("pf-rc2-fixtures-%d.json"%OS.get_process_id()));store.load_profile(levels);tx=ProfileTransactions.new(store,levels)
	p=store.fresh_profile();save("new")
	for id in range(1,5): p=FactoryEconomy.completion(p,id,levels).profile
	start(5);save("milestone")
	p=store.fresh_profile()
	for id in range(1,31): p=FactoryEconomy.completion(p,id,levels).profile
	start(6)
	while p.assists.wallet>0:
		cut(levels[5].trap_path[0]);undo()
		if p.assists.wallet in [2,1]: save("balance"+str(p.assists.wallet))
	save("balance0")
	for move in levels[5].trap_path: cut(move)
	assert(p.assists.wallet==0 and p.assists.attempts.campaign.failed)
	save("zero-loss")
	for name in ["earned","premium","daily-complete","performance"]:
		p=SaveStore.new("res://tests/fixtures/v1.0.0-rc1/profiles/"+name+".json").load_profile(levels)
		p.assists.notice_seen=true;p.assists.factory_intro_seen=true
		FactoryAssists.sync(p,levels)
		save(name)
	print("RC2 isolated fixtures: ",checks,"; all written by actual SaveStore, helper prices unchanged")
	quit()
