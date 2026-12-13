extends SceneTree
## Integration: real screens/session/save events, with an isolated temporary save.

var failures: Array=[]
var checks: Array=[]

func _initialize() -> void:
	call_deferred("run")

func check(label: String,passed: bool) -> void:
	checks.append({"check":label,"pass":passed})
	print(("PASS: " if passed else "FAIL: ")+label)
	if not passed: failures.append(label)

func run() -> void:
	var path=OS.get_cache_dir().path_join("punch-hint-ui-%d.json"%OS.get_process_id())
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(path)
	root.add_child(app)
	app.sound.configure({"sound":false,"haptics":false})
	app.sound.haptics=false
	app.profile.unlocked=150
	app.start_level(46)
	var game: FactoryGameScreen=app.game
	var state=app.session.state.duplicate(true)
	game.request_hint()
	check("Hint search leaves cut/restart controls active and state unchanged",game.hint_search.busy and not game.restart_button.disabled and app.session.state==state)
	var old_revision=app.session.revision
	var old_key=FactorySolver.state_key(state,app.session.level)
	var move: Dictionary=app.session.level.solution[0]
	for i in range(game.cards.size()):
		if str(game.cards[i].recipe.id)==str(move.recipe): game.selected_index=i
	game.rotations[str(move.recipe)]=int(move.rotation)
	game._request(Vector2i(int(move.x),int(move.y)))
	game._hint_result({"status":"SOLVED","path":[move]},old_revision,old_key)
	check("Cut cancels search and an old result cannot highlight or cut again",not game.hint_search.busy and game.hinted_move.is_empty() and app.session.state.history.size()==1)
	while app.session.busy: await process_frame
	await process_frame
	game.request_hint()
	game._undo()
	check("Undo during search restores the transaction and cancels its result",not game.hint_search.busy and app.session.state==state and game.hinted_move.is_empty())
	app.start_level(99)
	app.game.request_hint()
	var old_controller=app.game.hint_search
	app.restart_level()
	check("Restart while searching replaces the attempt and cancels old controller",not old_controller.busy and app.game.hinted_move.is_empty() and app.session.state.history.is_empty())
	app.game.request_hint()
	old_controller=app.game.hint_search
	app.show_levels()
	check("Changing screen cancels search; level150 remains addressable",not old_controller.busy and app.level_page==4)
	app.start_level(81)
	game=app.game
	game._hint_result({"status":"SOLVED","path":[move]},old_revision,old_key)
	check("Loaded different level rejects stale revision and state identity",game.hinted_move.is_empty())
	var before=app.session.state.duplicate(true)
	game.request_hint()
	var deadline=Time.get_ticks_msec()+4000
	while game.hint_search.busy and Time.get_ticks_msec()<deadline: await process_frame
	check("Hint shows recipe direction and location without executing the cut",not game.hinted_move.is_empty() and game.selected_index>=0 and not game.board_view.preview_cells.is_empty() and app.session.state==before)
	check("No integration save errors",not app.save_failed)
	app.queue_free()
	await process_frame
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var file=FileAccess.open("res://build/test-results/hint-ui.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"scope":"Isolated headless real UI/session integration; not visual or physical touch evidence"},"\t"))
	file.close()
	call_deferred("quit",0 if failures.is_empty() else 1)
