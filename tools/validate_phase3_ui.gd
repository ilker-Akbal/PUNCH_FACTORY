extends SceneTree
## Real application/session/transactions with an isolated file and deliberate IO failure.

class FailingStore extends SaveStore:
	var fail_next: bool = false
	func save_profile(value: Dictionary) -> bool:
		if fail_next:
			fail_next=false
			last_error="injected_write_failure"
			return false
		return super.save_profile(value)

var checks: Array=[]
var failures: Array=[]

func _initialize() -> void:
	call_deferred("run")

func check(label: String,passed: bool) -> void:
	checks.append({"check":label,"pass":passed})
	print(("PASS: " if passed else "FAIL: ")+label)
	if not passed: failures.append(label)

func cut(app: Control,move: Dictionary) -> void:
	var screen: FactoryGameScreen=app.game
	for i in range(screen.cards.size()):
		if str(screen.cards[i].recipe.id)==str(move.recipe): screen.selected_index=i
	screen.rotations[str(move.recipe)]=int(move.rotation)
	screen._request(Vector2i(int(move.x),int(move.y)))

func settle(app) -> void:
	var deadline=Time.get_ticks_msec()+4000
	while app.session.busy and Time.get_ticks_msec()<deadline: await process_frame
	check("Monotonic logical action settles within bounded wait",not app.session.busy)
	await process_frame

func run() -> void:
	var path=OS.get_cache_dir().path_join("punch-phase3-ui-%d.json"%OS.get_process_id())
	var app=load("res://scenes/main.tscn").instantiate()
	var storage=FailingStore.new(path)
	app.store=storage
	root.add_child(app)
	app.sound.configure({"sound":false,"haptics":false})
	app.sound.haptics=false
	var language=app.locale.language
	app.locale.language="tr"
	var wrapped=FactoryPalette.label(app.page,app.t("legacy_reward_body",[15000]),Rect2(0,0,576,132),23)
	await process_frame
	check("Turkish migration message preserves Unicode and requested wrapped width",wrapped.text.contains("Tamamladığın") and not wrapped.text.contains("?") and wrapped.size.x<=576 and wrapped.size.y<=132)
	wrapped.queue_free()
	app.locale.language=language
	check("New real UI starts with zero coins and no products",int(app.profile.economy.wallet)==0 and app.profile.economy.collection.is_empty())
	app.start_level(1)
	var move: Dictionary=app.levels[0].solution[0]
	storage.fail_next=true
	cut(app,move)
	check("Failed final-cut save rolls back puzzle and reward without showing success",app.current_screen=="game" and not app.session.closed and app.session.state.history.is_empty() and app.profile.completed.is_empty() and int(app.profile.economy.wallet)==0 and app.save_failed)
	cut(app,move)
	await settle(app)
	check("Retry completes once and shows the committed100coin result",app.current_screen=="result" and int(app.profile.economy.wallet)==100 and int(app.completion_event.coins)==100 and app.profile.economy.collection==["robot"] and not app.save_failed)
	var reward_snapshot=app.profile.duplicate(true)
	app._new_page("result")
	FactoryMenus.result(app)
	check("Reopening result presentation does not grant coins",app.profile==reward_snapshot)
	app.restart_level()
	cut(app,move)
	await settle(app)
	check("Real replay produces zero reward and no duplicate collection card",int(app.profile.economy.wallet)==100 and int(app.completion_event.coins)==0 and app.profile.economy.collection==["robot"])
	var prepared=storage.fresh_profile()
	for id in range(1,21): prepared=storage.complete_level(prepared,id)
	check("Prepare isolated20order profile via production completion",app._commit_profile(prepared))
	app.start_level(21)
	move=app.levels[20].solution[0]
	cut(app,move)
	await settle(app)
	var active=app.profile.active.duplicate(true)
	app.show_factory()
	var bought=app.economy_command({"type":"purchase","item_id":"press","target_tier":1})
	app.show_collection()
	app.show_home()
	app.continue_game()
	check("Factory and collection navigation preserves active board recipes mounts history",bought.ok and app.profile.active==active and app.session.state==active)
	app.game._undo()
	check("Undo old cut cannot rewind factory purchase or coins",app.session.state.history.is_empty() and int(app.profile.economy.wallet)==1900 and int(app.profile.economy.owned.press)==1)
	var before=app.profile.duplicate(true)
	storage.fail_next=true
	var rejected=app.economy_command({"type":"purchase","item_id":"press","target_tier":2})
	check("Real UI purchase IO failure publishes no balance or ownership change",not rejected.ok and app.profile==before and app.save_failed)
	var retried=app.economy_command({"type":"purchase","item_id":"press","target_tier":2})
	var duplicate=app.economy_command({"type":"purchase","item_id":"press","target_tier":2})
	check("Same target retry with amplecoins charges only once",retried.ok and duplicate.ok and int(app.profile.economy.wallet)==1700 and int(app.profile.economy.owned.press)==2)
	app.economy_command({"type":"equip","item_id":"press","tier":1})
	check("Equipping older look preserves highest ownership and balance",int(app.profile.economy.equipped.press)==1 and int(app.profile.economy.owned.press)==2 and int(app.profile.economy.wallet)==1700)
	var reopened=SaveStore.new(path).load_profile(app.levels)
	check("Reopened profile keeps active puzzle and purchased appearance",reopened.active==app.profile.active and reopened.economy==app.profile.economy)
	app.queue_free()
	await process_frame
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	var report={"checks":checks,"failures":failures,"scope":"Real main/session/transactions with isolated save; IO failure is injected; not native touch or visual evidence"}
	var file=FileAccess.open("res://build/test-results/phase3-ui.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	call_deferred("quit",0 if failures.is_empty() else 1)
