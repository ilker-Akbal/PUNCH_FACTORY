extends SceneTree
## Targeted behavioural tests, uses an isolated game view, no save path.
var failures: Array[String] = []
var checks := 0
var ms := 0
var levels: Array
var products: Dictionary = {}
var game: FactoryGameScreen
var session: FactorySession
var strings: FactoryLocale
class Quiet extends FactorySound:
	func play(_cue: String) -> void: pass

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func touch(pressed: bool, finger: int=1) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.pressed=pressed
	ev.index=finger
	ev.position=Vector2(24,27)
	return ev

func move_touch() -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index=1
	return ev

func placement() -> void:
	var router := PlacementInput.new()
	router.card_rects=[Rect2(40,1002,220,146)]
	var previews := []
	var cuts := []
	router.preview.connect(func(p,show): previews.append([p,show]))
	router.requested.connect(func(p): cuts.append(p))
	var base: Vector2 = router.board_rect.position
	var p: Vector2 = base+Vector2(2*96+95,3*96+45)
	router.feed(touch(true),p)
	router.feed(move_touch(),p+Vector2(1,2))
	check(previews.back()==[Vector2i(2,3),true],"tiny board motion keeps the intended outline")
	router.feed(touch(false),p+Vector2(2,2))
	check(cuts==[Vector2i(2,3)],"a two-pixel release cannot cut the adjacent cell")
	cuts.clear()
	p=base+Vector2(144,336)
	router.feed(touch(true),p)
	router.feed(move_touch(),p+Vector2(20,0))
	check(previews.back()==[Vector2i(1,3),true],"board drag has no sudden one-row jump")
	router.feed(touch(false),p+Vector2(20,0))
	check(cuts==[Vector2i(1,3)],"board-origin drop equals the visible cell")
	cuts.clear()
	var card := Vector2(115,1060)
	p=base+Vector2(191,336+92)
	router.feed(touch(true),card)
	router.feed(move_touch(),p)
	check(previews.back()==[Vector2i(1,3),true],"card drag still clears the fingertip")
	router.feed(touch(false),p+Vector2(2,0))
	check(cuts==[Vector2i(1,3)],"finger jitter at release cannot change the shown card anchor")
	cuts.clear()
	router.feed(touch(true),card)
	router.feed(move_touch(),p)
	router.feed(touch(false),p+Vector2(200,0))
	check(cuts.is_empty(),"large unpreviewed jump cancels instead of cutting")
	cuts.clear()
	router.feed(touch(true),card)
	router.feed(move_touch(),p)
	router.feed(move_touch(),base-Vector2(42,40))
	router.feed(touch(false),p)
	check(cuts.is_empty(),"leaving the grid clears the last preview")
	for y in 6:
		for x in 6:
			cuts.clear()
			p=base+Vector2(x+.5,y+.5)*96
			router.feed(touch(true),p)
			router.feed(touch(false),p)
			check(cuts==[Vector2i(x,y)],"exact tap %d,%d"%[x,y])

func mount(id: int) -> void:
	ms=0
	var level: Dictionary=levels[id-1]
	session=FactorySession.new()
	session.now_provider=func(): return ms
	session.setup(level)
	game=FactoryGameScreen.new()
	game.session=session
	game.product_data=products[level.product]
	game.locale=strings
	game.sound=Quiet.new()
	root.add_child(game)

func close_game() -> void:
	game.sound.free()
	game.free()

func button_cancel() -> void:
	mount(36)
	var b=game.rotate_button
	b._on_gui_input(touch(true,3))
	b.disabled=true
	b._on_gui_input(touch(false,3))
	b.disabled=false
	check(not b.held and b.touch_id==-1,"disable during touch releases the captured finger")
	b._on_gui_input(touch(true,5))
	b._on_gui_input(touch(false,5))
	check(game.cards[0].orientation==1,"first real tap after cancellation is not swallowed")
	b._on_gui_input(touch(true,4))
	b.hide()
	b.show()
	b._on_gui_input(touch(false,4))
	check(not b.held and b.touch_id==-1 and game.cards[0].orientation==1,"hiding releases without a turn")
	b._on_gui_input(touch(true,7))
	var lost=touch(false,7)
	lost.canceled=true
	b._on_gui_input(lost)
	check(not b.held and b.touch_id==-1 and game.cards[0].orientation==1,"cancelled touch cannot rotate")
	b._on_gui_input(touch(true,8))
	b.notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not b.held and b.touch_id==-1,"focus loss clears held button")
	close_game()

func rotations() -> void:
	for spec in [[13,2],[16,0],[18,2],[19,0]]:
		mount(spec[0])
		game.select_card(spec[1])
		check(game.rotate_button.disabled,"plain square should not invite a no-op in level "+str(spec[0]))
		close_game()
	mount(116)
	game.select_card(0)
	check(not game.rotate_button.disabled,"a square with an asymmetric colour pattern must still rotate")
	for step in [1,2,3,0]:
		game.rotate_button._on_gui_input(touch(true))
		game.rotate_button._on_gui_input(touch(false))
		check(game.cards[0].orientation==step,"one orientation change per release")
	game.router.feed(touch(true),Vector2(222,545))
	game.rotate()
	check(game.router.pointer==1 and game.cards[0].orientation==0,"second finger cannot cancel or turn a held die")
	game.router.cancel()
	game.input_enabled=false
	game.rotate()
	check(game.cards[0].orientation==0,"no rotation behind a modal")
	close_game()

func animate(reduced: bool) -> void:
	FactoryPalette.configure({"reduced_motion":reduced})
	mount(36)
	game.rotate()
	var move: Dictionary=session.level.solution[0]
	var origin=Vector2i(move.x,move.y)
	var before=session.state
	check(session.request_cut(move.recipe,origin,move.rotation),"first cut accepted")
	var snapshot=session.state.duplicate(true)
	var rev=session.revision
	game.animate_cut(before,session.state,move.recipe,origin,move.rotation)
	check(not game.flight.visible,"nothing flies before separation")
	ms=180
	game._process(0)
	check(game.flight.visible==not reduced,"piece stays visible after separation unless reduced motion")
	game.rotate_button._on_gui_input(touch(true))
	game.rotate_button._on_gui_input(touch(false))
	check(game.cards[0].orientation==0,"ready the next orientation inside the cut lock")
	check(not session.request_cut("l036_r2",Vector2i(1,4),0),"no second cut during preparation")
	check(game.undo_button.disabled and game.hint_button.disabled and game.trial_button.disabled,"all helper controls stay locked")
	game._undo()
	game.request_hint()
	check(not game.hint_search.busy and not game.trial_active(),"helper calls cannot enter a locked turn")
	check(session.state==snapshot and session.revision==rev,"preparation leaves board, history and transaction unchanged")
	ms=389
	game._process(0)
	check(game.flight.visible==not reduced,"no gap at the end of falling")
	ms=649
	game._process(0)
	session.release_animation(rev)
	check(session.busy,"cut is still locked at 649 ms")
	check(game.flight.visible==not reduced,"piece arrives at the actual slot")
	if not reduced:
		# Compare landed centres to the same slot calculation as FactoryProduct.
		var slot: Dictionary=game.product_view.get_slot(session.state.produced.back())
		var step: float=game.product_view.display_scale*game.product_data.cell_size
		var target=game.product_view.position+game.product_view.slot_position(slot.id)
		var points: Array=[]
		for c in FactoryRules.rotated_cells(FactoryRules.find_recipe(session.level,move.recipe),slot.rotation):
			points.append(target+(Vector2(c[0],c[1])+Vector2.ONE*.5)*step)
		for c in FactoryRules.rotated_cells(FactoryRules.find_recipe(session.level,move.recipe),move.rotation):
			var pt=game.flight.transform*((Vector2(c[0],c[1])+Vector2.ONE*.5)*FactoryBoard.CELL)
			check(points.any(func(q): return q.distance_to(pt)<1.0),"landing is aligned to actual product cells")
	ms=650
	game._process(0)
	session.release_animation(rev)
	game.refresh()
	check(not session.busy and game.flight==null,"650 ms releases and clears the flight")
	check(game.cards[0].orientation==0 and game.product_view.produced==session.state.produced,"orientation survives refresh and assembly is up to date")
	close_game()

func viewport_turns() -> void:
	root.size=Vector2i(720,1280)
	mount(36)
	await process_frame
	var button=game.rotate_button
	var center=button.get_global_transform_with_canvas()*(button.size*.5)
	for turn in [1,0,1]:
		for pressed in [true,false]:
			var ev=touch(pressed,0)
			ev.position=center
			root.push_input(ev,true)
		check(game.cards[0].orientation==turn,"real viewport receives rapid turn releases")
	var pos=game.router.board_rect.position+Vector2(2.5,1.5)*FactoryBoard.CELL
	session.committed.connect(game.animate_cut)
	for pressed in [true,false]:
		var ev=touch(pressed,0)
		ev.position=pos
		root.push_input(ev,true)
	check(session.busy and session.state.produced==["boom_left"],"touch reaches the intended assembly slot")
	ms=200
	for pressed in [true,false]:
		var ev=touch(pressed,0)
		ev.position=center
		root.push_input(ev,true)
	check(session.busy and game.cards[0].orientation==0,"viewport turn prepares the next die while board stays locked")
	close_game()
	await process_frame

func guards() -> void:
	mount(36)
	game.equipment={"work_light":3,"material_rack":3}
	game.refresh()
	var tools=game.tool_moves
	game.rotate()
	check(is_same(tools,game.tool_moves),"reuse legal moves while turning")
	check(game.cards[0].turns.size()==1,"orientation indicator survives cached moves")
	var m=session.level.solution[0]
	var a=Vector2i(m.x,m.y)
	var before=session.state
	session.mode="rush"
	check(session.request_cut(m.recipe,a,m.rotation),"rush accepts ordinary cut")
	game.animate_cut(before,session.state,m.recipe,a,m.rotation)
	check(game.rotate_button.disabled,"no preparation during locked Rush")
	ms=650
	session.release_animation(session.revision)
	game.finish_presentation(true)
	game.refresh()
	check(not is_same(tools,game.tool_moves) and game.tool_moves==FactoryRules.valid_moves(session.state,session.level),"recompute tools for changed board")
	close_game()
	mount(36)
	for step in session.level.trap_path:
		before=session.state
		a=Vector2i(step.x,step.y)
		check(session.request_cut(step.recipe,a,step.rotation),"trap path is real")
		game.animate_cut(before,session.state,step.recipe,a,step.rotation)
		if FactoryRules.is_stuck(session.state,session.level):
			check(game.rotate_button.disabled,"no preparation in a dead end")
		ms+=650
		session.release_animation(session.revision)
		game.finish_presentation(true)
		game.refresh()
	check(FactoryRules.is_stuck(session.state,session.level),"dead end reached")
	close_game()

func campaign() -> void:
	var cuts=0
	FactoryPalette.configure({"effects":"low"})
	for l in levels:
		mount(int(l.id))
		for step in l.solution:
			var a=Vector2i(step.x,step.y)
			var before=session.state
			if not session.request_cut(step.recipe,a,step.rotation):
				check(false,"invalid witness in "+str(l.id))
				break
			game.animate_cut(before,session.state,step.recipe,a,step.rotation)
			ms+=600
			game._process(0)
			var slot=game.product_view.get_slot(session.state.produced.back())
			var cell_size: float=game.product_view.display_scale*slot.get("cell_size",game.product_data.get("cell_size",14))
			var target=game.product_view.position+game.product_view.slot_position(slot.id)
			var recipe=FactoryRules.find_recipe(session.level,step.recipe)
			var start=FactoryRules.rotated_cells(recipe,step.rotation)
			var end=FactoryRules.rotated_cells(recipe,slot.get("rotation",0))
			var aligned=game.flight.visible and game.product_view.landing_slot==slot.id
			for i in range(start.size()):
				var p=game.flight.transform*((Vector2(start[i][0],start[i][1])+Vector2.ONE*.5)*FactoryBoard.CELL)
				var q=target+(Vector2(end[i][0],end[i][1])+Vector2.ONE*.5)*cell_size
				if p.distance_to(q)>.1 or start[i][2]!=end[i][2]: aligned=false
			check(aligned,"wrong landing in "+str(l.id)+" / "+str(slot.id))
			ms+=50
			game._process(0)
			session.release_animation(session.revision)
			game.refresh()
			cuts+=1
		check(session.closed and FactoryRules.is_complete(session.state),"unfinished level "+str(l.id))
		close_game()
		if int(l.id)%12==0: await process_frame
	print("CAMPAIGN: ",levels.size()," levels, ",cuts," committed pieces")

func run() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	strings=FactoryLocale.new()
	for p in JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")): products[p.id]=p
	placement()
	button_cancel()
	rotations()
	animate(false)
	animate(true)
	print("FOCUSED INPUT: ",checks," checks, ",failures.size()," failures")
	await viewport_turns()
	guards()
	await campaign()
	await process_frame
	for issue in failures: print("FAIL ",issue)
	print("B5 INPUT: ", checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
