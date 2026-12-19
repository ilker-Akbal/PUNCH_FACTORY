extends SceneTree
var checks: Array=[]
var failures: Array=[]
var tick=0

func _initialize() -> void: call_deferred("run")
func check(label: String,ok: bool) -> void:
	checks.append({"check":label,"pass":ok})
	print(("PASS: " if ok else "FAIL: ")+label)
	if not ok: failures.append(label)

func run() -> void:
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var fixture=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.4.0/reference.json"))
	var raw: Dictionary=JSON.parse_string(fixture.payload)
	var path=OS.get_cache_dir().path_join("punch-presentation-%d.json"%OS.get_process_id())
	var store=SaveStore.new(path)
	store._write_document(path,raw)
	var profile=store.load_profile(levels)
	var level=levels[int(profile.active.level_id)-1]
	var first=level.solution[0]
	profile.active=FactoryRules.cut(profile.active,level,first.recipe,Vector2i(first.x,first.y),first.rotation)
	FactoryAssists.sync(profile,levels)
	check("Migration adds presentation defaults without changing muted/haptics-off preference",profile.schema_version==SaveStore.SCHEMA_VERSION and not profile.settings.sound and not profile.settings.haptics and profile.settings.text_size=="normal")
	var preserved=profile.duplicate(true)
	profile.settings.merge({"text_size":"large","high_contrast":true,"reduced_motion":true,"effects":"low","music_volume":0.0,"sfx_volume":0.5},true)
	check("New settings save through real checksummed transaction",store.save_profile(profile))
	if not store.last_error.is_empty():
		print("PRESENTATION_SAVE_ERROR:",store.last_error)
		quit(1)
		return
	var reloaded=SaveStore.new(path).load_profile(levels)
	check("Settings persist across reopen",reloaded.settings==profile.settings)
	var without_settings=reloaded.duplicate(true)
	without_settings.settings=preserved.settings
	check("Spent balance, rewards, all modes/history/records/help and campaign survive settings",without_settings==preserved)
	# Validate caches cannot bless modified records or an in-place history mutation.
	var corrupt=reloaded.duplicate(true)
	corrupt.active.history[0].board[5][5]=[4,4]
	check("Validation cache rejects a changed history after accepting original",not store.save_profile(corrupt))
	check("Cache does not publish a rejected snapshot",SaveStore.new(path).load_profile(levels)==reloaded)
	var profiles=[{}, {"reduced_motion":true}, {"effects":"low"}, {"text_size":"large","high_contrast":true,"reduced_motion":true,"effects":"low"}]
	var traces=[]
	for preferences in profiles:
		FactoryPalette.configure(preferences)
		var session=FactorySession.new()
		session.now_provider=func(): return tick
		session.setup(levels[115])
		var accepted=[]
		var next=0
		for ms in [0,100,649,650,651,1299,1300,1950]:
			tick=ms
			session.release_animation(session.revision)
			var m: Dictionary=levels[115].solution[mini(next,levels[115].solution.size()-1)]
			var result=session.request_cut(m.recipe,Vector2i(m.x,m.y),m.rotation)
			accepted.append(result)
			if result: next+=1
			# A cosmetic finish/setting change never releases before deadline.
			session.release_animation(session.revision)
			if result: check("650ms lock remains after cosmetic completion at %d / %s"%[ms,str(preferences)],session.busy)
		traces.append({"accepted":accepted,"state":session.state})
	check("Normal, reduced, low and large/high use identical timed accepted cuts and state",traces[0]==traces[1] and traces[0]==traces[2] and traces[0]==traces[3])
	var rush_results=[]
	for preferences in profiles:
		FactoryPalette.configure(preferences)
		var p=preserved.duplicate(true)
		p=FactoryModes.command(p,{"type":"start","mode":"rush","seed":"presentation-equivalence","run_id":"presentation-equivalence","replace":true},levels).profile
		var r: Dictionary=p.modes.rush
		var moves: Array=r.level.solution
		for i in range(moves.size()):
			var m: Dictionary=moves[i]
			p=FactoryModes.command(p,{"type":"cut","mode":"rush","run_id":r.run_id,"order_index":1,"recipe":m.recipe,"x":m.x,"y":m.y,"rotation":m.rotation,"remaining_ms":1 if i==moves.size()-1 else 90000-i*650},levels).profile
		var at_one=p.duplicate(true)
		r=p.modes.rush
		var m: Dictionary=r.level.solution[0]
		var late=FactoryModes.command(p,{"type":"cut","mode":"rush","run_id":r.run_id,"order_index":r.order_index,"recipe":m.recipe,"x":m.x,"y":m.y,"rotation":m.rotation,"remaining_ms":0},levels)
		check("Positive last-ms product is scored; zero-ms cut refused / "+str(preferences),at_one.modes.rush.score>0 and not late.ok and late.profile==at_one)
		rush_results.append(at_one)
	check("Rush score, remaining time, seed/index and assistance equal across presentation profiles",rush_results[0]==rush_results[1] and rush_results[0]==rush_results[2] and rush_results[0]==rush_results[3])
	# Actual application, transformed touch geometry and deferred settings while busy.
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(path)
	root.add_child(app)
	app.sound.configure({"sound":false,"haptics":false})
	app.start_level(116)
	var game: FactoryGameScreen=app.game
	var before=app.session.state.duplicate(true)
	var m: Dictionary=app.session.level.solution[0]
	for i in range(game.cards.size()):
		if game.cards[i].recipe.id==m.recipe: game.select_card(i)
	var touch=InputEventScreenTouch.new()
	touch.index=7
	touch.pressed=true
	game.router.feed(touch,game.cards[game.selected_index].position+Vector2(40,50))
	var drag=InputEventScreenDrag.new()
	drag.index=7
	game.router.feed(drag,game.router.board_rect.get_center())
	app.set_anchors_preset(Control.PRESET_TOP_LEFT)
	app.size=Vector2(900,1280)
	app._layout()
	touch.pressed=false
	game.router.feed(touch,game.router.board_rect.get_center())
	check("Layout change cancels live drag, hint and late release without cutting",app.session.state==before and game.router.pointer==-1 and game.board_view.preview_cells.is_empty())
	for corner in [Vector2i(0,0),Vector2i(5,0),Vector2i(0,5),Vector2i(5,5),Vector2i(2,5)]:
		var local=game.router.board_rect.position+(Vector2(corner)+Vector2(.5,.5))*FactoryBoard.CELL
		var transformed=game.get_global_transform_with_canvas()*local
		var back=game.get_global_transform_with_canvas().affine_inverse()*transformed
		check("Transformed corner/bottom touch reaches "+str(corner),game.router._cell(back)==corner)
	app.session.now_provider=func(): return tick
	tick=10000
	game.rotations[m.recipe]=int(m.rotation)
	game._request(Vector2i(m.x,m.y))
	game.finish_presentation()
	var state_after=app.session.state.duplicate(true)
	app._apply_settings()
	app.session.release_animation(app.session.revision)
	check("Real settings application and skipped animation retain active lock",app.session.busy and app.session.state==state_after)
	tick+=650
	await process_frame
	await process_frame
	check("Real controller releases at common deadline",not app.session.busy)
	app.show_pause()
	app.show_settings("pause")
	await process_frame
	var saved=app.profile.duplicate(true)
	app.toggle_setting("language","pause")
	app.toggle_setting("text_size","pause")
	var changed=app.profile.duplicate(true)
	changed.settings=saved.settings
	check("Rebuilt settings do not reset puzzle, history or global progression",changed==saved)
	check("Session signals connected once after UI rebuilds",app.session.committed.get_connections().size()==1 and app.session.changed.get_connections().size()==1)
	# Dispatch real viewport events through the fixed factory controls.
	root.size=Vector2i(720,1280)
	app.size=Vector2(720,1280)
	# The previous resize exercise used PRESET_TOP_LEFT. Headless windows
	# can retain its old horizontal offset after switching to portrait.
	app.position=Vector2.ZERO
	app._layout()
	for origin in ["blank","button","room"]:
		app.show_customize("assembly")
		await process_frame
		await process_frame
		var factory: FactoryFactoryScreen=app.page.get_child(0)
		check("Fixed checkout has no page scroll",factory.get_node_or_null("AdaptiveScroll")==null)
		var start=Vector2(680,900)
		var activations=[0]
		if origin=="button":
			factory._tab("skins")
			var child=factory.appearance_buttons[0]
			child.activated.connect(func(): activations[0]+=1)
			start=child.get_global_transform_with_canvas()*(child.size*.5)
		elif origin=="room":
			factory.view.object_selected.connect(func(_id): activations[0]+=1)
			start=factory.view.get_global_transform_with_canvas()*Vector2(100,210)
		var unchanged=app.profile.duplicate(true)
		await scroll_swipe(start,start-Vector2(0,220))
		check("Swiping across %s cannot purchase or select on fixed page"%origin,activations[0]==0 and app.profile==unchanged)
	app.show_levels()
	await process_frame
	var selector=app.page.get_child(0)
	selector.scroll_to_level(1)
	await process_frame
	var grid_bounds=selector.scroll.get_global_rect()
	check("Both swipe endpoints are on the level list",grid_bounds.has_point(Vector2(312,916)) and grid_bounds.has_point(Vector2(312,516)))
	await scroll_swipe(Vector2(312,916),Vector2(312,516))
	check("Only level grid scrolls without selecting",app.current_screen=="levels" and selector.scroll.scroll_vertical>10)
	app.queue_free()
	await process_frame
	var output=FileAccess.open("res://build/test-results/presentation.json",FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks":checks,"failures":failures,"timing_ms":650},"\t"))
	quit(0 if failures.is_empty() else 1)

func scroll_swipe(from: Vector2,to: Vector2) -> void:
	var down=InputEventScreenTouch.new()
	down.index=0
	down.pressed=true
	down.position=from
	root.push_input(down,true)
	await process_frame
	var last=from
	for step in range(1,7):
		var point=from.lerp(to,step/6.0)
		var move=InputEventScreenDrag.new()
		move.index=0
		move.position=point
		move.relative=point-last
		root.push_input(move,true)
		last=point
		await process_frame
	var up=InputEventScreenTouch.new()
	up.index=0
	up.position=to
	root.push_input(up,true)
	await process_frame
