extends SceneTree
## Real application transactions with isolated saves and injected monotonic time.
class FaultStore extends SaveStore:
	var fail=false
	func _replace_primary(path: String) -> Error: return ERR_CANT_CREATE if fail else super._replace_primary(path)
var checks=[]
var failures=[]
var tick=1000
var path=""
var app
var trap_budget=0
func _initialize() -> void: call_deferred("run")
func check(label: String,ok: bool) -> void:
	checks.append({"check":label,"pass":ok})
	if not ok: failures.append(label);printerr("FAIL: ",label)
func new_app() -> void:
	app=load("res://scenes/main.tscn").instantiate()
	app.store=FaultStore.new(path)
	root.add_child(app)
	app.set_process(false)
	app.session.now_provider=func(): return tick
	app.assists.now_provider=func(): return tick
	app.mode_controller.now_provider=func(): return tick
	app.mode_controller.utc_provider=func(): return 1797033600
	app.sound.configure({"sound":false,"haptics":false})
func cut(move: Dictionary) -> void:
	var screen=app.game
	for i in range(screen.cards.size()):
		if screen.cards[i].recipe.id==move.recipe: screen.selected_index=i
	screen.rotations[move.recipe]=int(move.rotation)
	screen._request(Vector2i(int(move.x),int(move.y)))
	await process_frame
	tick+=650
	for i in range(4): await process_frame
func fixture(name: String) -> void:
	app.store._write_document("res://build/test-fixtures/rc2/"+name+".json",app.profile)
func run() -> void:
	path=OS.get_environment("TEMP").path_join("pf-rc2-ui-%d.json"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-fixtures/rc2"))
	new_app()
	app.start_level(1)
	await cut(app.levels[0].solution[0])
	check("Winning final cut opens result, never loss, with unchanged100Coins",app.current_screen=="result" and app.profile.economy.wallet==100 and app.profile.assists.wallet==8)
	var before=app.profile.duplicate(true)
	app._new_page("result");FactoryMenus.result(app)
	check("Result reopening cannot duplicate either reward",app.profile==before)
	app.show_factory()
	check("First visit offers press immediately",app.current_screen=="factory" and not app.page.get_child(0).purchase_button.disabled)
	app.show_factory_guide()
	check("Guide shows real price without purchase",app.current_screen=="factory_guide" and app.profile==before and FactoryGuide.target(app.profile).cost==100)
	FactoryGuide.acknowledge(app,FactoryGuide.target(app.profile))
	check("Explicit guide skip/view keeps economy and persists introduction",app.current_screen=="factory" and app.profile.economy==before.economy and app.profile.assists.factory_intro_seen)
	app.economy_command({"type":"purchase","item_id":"press","target_tier":1})
	app.economy_command({"type":"equip","item_id":"press","tier":0})
	check("Progress uses owned tier, not equipped old appearance",FactoryGuide.tiers(app.profile)==1 and app.profile.economy.equipped.press==0 and app.profile.economy.collection.size()==1)
	before=app.profile.duplicate(true);app.show_factory_guide()
	check("Guide can reopen without rewards or purchases",app.current_screen=="factory_guide" and app.profile==before)
	var prepared=app.store.fresh_profile()
	for id in range(1,31): prepared=FactoryEconomy.completion(prepared,id,app.levels).profile
	app._commit_profile(prepared)
	fixture("ready30")
	app.start_level(6)
	before=app.profile.duplicate(true)
	app.game.selected_index=0;app.game._request(Vector2i(-1,-1))
	check("Invalid cut is neither loss nor charge",app.current_screen=="game" and app.profile==before)
	app.game._hint_result({"status":"UNKNOWN","path":[]},app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
	check("UNKNOWN result gives neither loss, charge nor help flag",app.current_screen=="game" and app.profile==before)
	await cut(app.levels[5].trap_path[0]);fixture("ready-loss")
	var preceding=app.session.state.duplicate(true)
	await cut(app.levels[5].trap_path[1])
	check("Actual accepted trap cut opens persisted loss and removes board input",app.current_screen=="loss" and app.assists.failed() and (not is_instance_valid(app.game) or not app.game.input_enabled))
	fixture("loss")
	var page_id=app.page.get_instance_id();app.assists.show_loss();app.assists.show_loss()
	check("Repeated loss notification creates one page",app.page.get_instance_id()==page_id)
	before=app.profile.duplicate(true);app.store.fail=true
	app.assists.undo()
	check("Loss undo write failure has no board rollback or wallet spend",app.profile==before and app.current_screen=="loss" and app.save_failed)
	app.store.fail=false;tick+=400
	check("Loss undo restores exact preceding accepted cut for1Diamond",app.assists.undo() and app.current_screen=="game" and app.session.state==preceding and app.profile.assists.wallet==before.assists.wallet-1)
	before=app.profile.duplicate(true)
	check("Rapid second undo cannot charge or shorten history again",not app.session.undo() and app.profile==before and not app.session.state.history.is_empty())
	await cut(app.levels[5].trap_path[1])
	before=app.profile.duplicate(true)
	app.queue_free();await process_frame;new_app();app.continue_game()
	check("Reopening loss retains failed board, history and spent wallet",app.current_screen=="loss" and app.profile.active==before.active and app.profile.assists.wallet==before.assists.wallet)
	app.restart_level()
	check("Loss restart is free, same order and fresh history",app.current_screen=="game" and app.profile.active.level_id==6 and app.profile.active.history.is_empty() and app.profile.assists.wallet==before.assists.wallet)
	app.start_level(5)
	before=app.profile.duplicate(true)
	app.game.request_hint();app.game.cancel_hint()
	for i in range(3): await process_frame
	check("Cancelled search spends nothing and adds no help flag",app.profile==before and app.game.hinted_move.is_empty())
	var revision=app.session.revision;var key=FactorySolver.state_key(app.session.state,app.session.level)
	await cut(app.levels[4].solution[0])
	before=app.profile.duplicate(true)
	app.game._hint_result({"status":"SOLVED","path":app.levels[4].solution},revision,key)
	check("Stale result after board change is free",app.profile==before and app.game.hinted_move.is_empty())
	app.restart_level();before=app.profile.duplicate(true)
	app.game.request_hint()
	for i in range(100):
		await process_frame
		if not app.game.hint_search.busy: break
	check("Real sliced solver charges2 only with replayable displayed hint",not app.game.hinted_move.is_empty() and app.profile.assists.wallet==before.assists.wallet-2 and app.assists.context().assisted)
	fixture("paid-hint");before=app.profile.duplicate(true)
	app.queue_free();await process_frame;new_app();app.continue_game()
	for i in range(3): await process_frame
	check("Paid receipt automatically restores visible hint after process recreation",not app.game.hinted_move.is_empty() and app.profile==before)
	app.game.request_hint()
	check("Reopening same paid board does not charge twice",app.profile==before)
	# All modes use actual priced helper transactions. Find a bounded legal trap offline.
	for mode in ["daily","rush"]:
		app.mode_controller.open(mode)
		var trap=[]
		for attempt in range(24):
			var result=app.transactions.mode(app.profile,{"type":"start","mode":mode,"run_id":"ui-trap-"+str(attempt),"seed":"ui-trap-"+str(attempt),"day":"2026-12-12","replace":true})
			app.profile=result.profile
			trap_budget=3000
			trap=trap_path(app.profile.modes[mode].active,app.profile.modes[mode].level,0)
			if not trap.is_empty(): break
		if mode=="rush": app.mode_controller.clock.configure(90000,app.mode_controller.now_provider)
		app.mode_controller.load_game()
		if mode=="rush": app.mode_controller.clock.start()
		check("Generated mode has a real bounded dead-end witness "+mode,not trap.is_empty())
		for move in trap: await cut(move)
		check("Mode trap opens loss without production count "+mode,app.current_screen=="loss" and app.profile.modes[mode].total_completed==0)
		before=app.profile.duplicate(true)
		if mode=="rush":
			var remainder=app.mode_controller.clock.checkpoint();tick+=1000;app.mode_controller.tick();app.assists.tick_loss()
			check("Rush loss alone keeps active clock and visible remainder",app.current_screen=="loss" and app.mode_controller.clock.checkpoint()==remainder-1000 and not app.assists.loss_timer.text.is_empty())
		app.show_pause()
		check("Loss pause covers board and persists PAUSED "+mode,app.current_screen=="mode_pause" and app.profile.modes[mode].status=="PAUSED" and app.mode_controller.cover.size==Vector2(720,1280))
		app.mode_controller.resume()
		check("Resume restores same failed order "+mode,app.current_screen=="loss" and app.profile.modes[mode].active==before.modes[mode].active)
		if mode=="rush":
			var wallet=app.profile.assists.wallet;tick+=app.mode_controller.clock.checkpoint();app.mode_controller.tick()
			app.assists.deliver_hint({"status":"SOLVED","path":app.session.level.solution},app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
			check("Rush loss deadline creates one result and late hint cannot spend",app.current_screen=="mode_result" and app.profile.modes.rush.status=="FINISHED" and app.profile.assists.wallet==wallet)
			before=app.profile.duplicate(true);app.mode_controller.expire()
			check("Repeated loss expiry is idempotent",app.profile==before)
		else:
			app.restart_level()
			check("Daily free restart preserves frozen date/order and wallet",app.current_screen=="game" and app.profile.modes.daily.day==before.modes.daily.day and app.profile.modes.daily.order_index==before.modes.daily.order_index and app.profile.assists.wallet==before.assists.wallet)
			app.mode_controller.leave()
	app.queue_free();await process_frame
	FileAccess.open("res://build/test-results/assist-ui.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"scope":"Actual UI/session/storage, isolated profiles, injected clock. No native visual or real90second claim."},"\t"))
	print("ASSIST UI: ",checks.size()," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
func trap_path(state: Dictionary,level: Dictionary,depth: int) -> Array:
	trap_budget-=1
	if trap_budget<0 or depth>8 or FactoryRules.is_complete(state): return []
	var moves=FactoryRules.valid_moves(state,level)
	for move in moves:
		var next=FactoryRules.cut(state,level,move.recipe,Vector2i(int(move.x),int(move.y)),int(move.rotation))
		if FactoryRules.is_stuck(next,level): return [move]
		var tail=trap_path(next,level,depth+1)
		if not tail.is_empty(): return [move]+tail
	return []
