class_name FactoryGameScreen
extends Control

signal pause_requested
signal restart_requested
const CUT_CUES = ["press", "separate", "fall", "assembly"]
var session: FactorySession
var locale: FactoryLocale
var sound: FactorySound
var product_data: Dictionary
var board_view: FactoryBoard
var product_view: FactoryProduct
var cards: Array = []
var router = PlacementInput.new()
var selected_index: int = -1
var rotations: Dictionary = {}
var status_label: Label
var count_label: Label
var rotate_button: FactoryButton
var undo_button: FactoryButton
var restart_button: FactoryButton
var pause_button: FactoryButton
var hint_button: FactoryButton
var hint_search: HintController
var hinted_move: Dictionary = {}
var hint_feedback: String = ""
var presentation: Dictionary = {}
var flight: Node2D
var input_enabled: bool = true
var mode_heading: String = ""
var mode_status: String = ""
var mode_label: Label
var hint_display_guard: Callable
var hint_delivery: Callable
var hint_lookup: Callable
var stuck_query: Callable
var balance_query: Callable
var diamond_label: Label

func _ready() -> void:
	size=Vector2(720,1280)
	FactoryPalette.label(self,locale.text("level",[int(session.level.id)]) if mode_heading.is_empty() else mode_heading,Rect2(42,16,172,42),21,FactoryPalette.MUTED)
	diamond_label=FactoryPalette.label(self,"",Rect2(222,16,250,42),20,FactoryPalette.INK,true)
	FactoryPalette.label(self,locale.text(str(product_data.name_key)),Rect2(42,60,420,56),32)
	pause_button=FactoryButton.create(self,locale.text("pause"),Rect2(480,18,196,96),func(): pause_requested.emit())
	hint_search=HintController.new()
	add_child(hint_search)
	hint_search.result_ready.connect(_hint_result)
	mode_label=FactoryPalette.label(self,locale.text("assembly") if mode_status.is_empty() else mode_status,Rect2(48,130,420,64),24,FactoryPalette.MUTED)
	product_view=FactoryProduct.new()
	product_view.product=product_data
	product_view.recipes=session.level.recipes
	product_view.position=Vector2(184,174)
	product_view.display_scale=0.88
	if not mode_heading.is_empty():
		product_view.position=Vector2(170,200)
		product_view.display_scale=.6
	add_child(product_view)
	count_label=FactoryPalette.label(self,"",Rect2(476,128,196,34),20,FactoryPalette.MUTED,true)
	status_label=FactoryPalette.label(self,"",Rect2(42,310,636,88),22,FactoryPalette.INK,true)
	board_view=FactoryBoard.new()
	board_view.position=router.board_rect.position
	board_view.size=router.board_rect.size
	add_child(board_view)
	hint_button=FactoryButton.create(self,locale.text("hint_cost"),Rect2(444,208,232,96),request_hint)
	var count=session.level.recipes.size()
	var width=(632.0-16*(count-1))/count
	for i in range(count):
		var card=FactoryRecipeCard.new()
		card.recipe=session.level.recipes[i]
		card.locale=locale
		card.position=Vector2(44+i*(width+16),1002)
		card.size=Vector2(width,162)
		add_child(card)
		cards.append(card)
		router.card_rects.append(Rect2(card.position,card.size))
		rotations[str(card.recipe.id)]=0
	rotate_button=FactoryButton.create(self,locale.text("rotate"),Rect2(44,1176,160,96),rotate)
	undo_button=FactoryButton.create(self,locale.text("undo_cost"),Rect2(220,1176,228,96),_undo)
	restart_button=FactoryButton.create(self,locale.text("restart_free_short"),Rect2(464,1176,212,96),func(): restart_requested.emit())
	router.selected.connect(select_card)
	router.preview.connect(_preview)
	router.requested.connect(_request)
	if int(session.level.id)>1: selected_index=0
	refresh()

func _draw() -> void:
	draw_style_box(FactoryPalette.box(Color.WHITE,24),Rect2(32,122,656,180))

func _input(event: InputEvent) -> void:
	if not input_enabled or not visible or session.busy: return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		var point=get_global_transform_with_canvas().affine_inverse()*event.position
		if router.feed(event,point): get_viewport().set_input_as_handled()

func refresh() -> void:
	if balance_query.is_valid(): diamond_label.text=str(balance_query.call())
	board_view.board=session.state.board
	board_view.pins=session.state.get("pins",[])
	board_view.tutorial_target=int(session.level.id)==1 and selected_index>=0
	board_view.queue_redraw()
	product_view.produced=session.state.produced
	product_view.queue_redraw()
	var total=0
	for r in session.level.recipes: total+=int(r.quantity)
	count_label.text=locale.text("parts",[session.state.produced.size(),total])
	_refresh_cards()
	_set_status()

func _refresh_cards() -> void:
	for i in range(cards.size()):
		cards[i].remaining=int(session.state.remaining[str(cards[i].recipe.id)])
		cards[i].selected=selected_index==i
		cards[i].orientation=int(rotations[str(cards[i].recipe.id)])
		cards[i].queue_redraw()
	rotate_button.disabled=selected_index<0 or session.busy or cards[selected_index].recipe.rotations.size()<2
	undo_button.disabled=session.state.history.is_empty() or session.busy or session.closed
	restart_button.disabled=session.busy
	pause_button.disabled=session.busy and session.mode!="rush"
	hint_button.disabled=session.busy or session.closed

func _set_status() -> void:
	status_label.add_theme_color_override("font_color",FactoryPalette.INK)
	if session.busy: status_label.text=locale.text("cutting")
	elif hint_search.busy: status_label.text=locale.text("hint_searching")
	elif not hint_feedback.is_empty(): status_label.text=locale.text(hint_feedback)
	elif bool(stuck_query.call()) if stuck_query.is_valid() else FactoryRules.is_stuck(session.state,session.level):
		status_label.text=locale.text("stuck")
		status_label.add_theme_color_override("font_color",Color("ad493a"))
	elif session.state.produced.is_empty() and int(session.level.id) in [1,2,3,4,5,6,11,21,46,81,116]:
		status_label.text=locale.text("tutorial1_target" if int(session.level.id)==1 and selected_index>=0 else "tutorial%d"%int(session.level.id))
	else: status_label.text=locale.text("ready")

func select_card(index: int) -> void:
	if session.busy: return
	if int(cards[index].remaining)<=0:
		selected_index=-1
		router.cancel()
		refresh()
		return
	selected_index=index
	clear_hint_visual()
	refresh()

func rotate() -> void:
	if session.busy or selected_index<0: return
	clear_hint_visual()
	var recipe: Dictionary=cards[selected_index].recipe
	var allowed: Array=recipe.rotations
	var current=0
	for i in range(allowed.size()):
		if int(allowed[i])==int(rotations[str(recipe.id)]): current=i
	rotations[str(recipe.id)]=int(allowed[(current+1)%allowed.size()])
	board_view.clear_preview()
	_refresh_cards()

func _preview(anchor: Vector2i, show: bool) -> void:
	if selected_index<0 or session.busy or not show:
		if not hinted_move.is_empty() and not session.busy:
			_show_hint_preview()
		else: board_view.clear_preview()
		if not session.busy: _set_status()
		return
	var recipe: Dictionary=cards[selected_index].recipe
	var rotation=int(rotations[str(recipe.id)])
	var valid=FactoryRules.can_cut(session.state,session.level,str(recipe.id),anchor,rotation)
	board_view.set_preview(FactoryRules.rotated_cells(recipe,rotation),anchor,valid)
	status_label.text=locale.text("valid_preview" if valid else "invalid_preview")
	if not valid:
		for cell in FactoryRules.rotated_cells(recipe,rotation):
			if FactoryRules.has_pin(session.state,anchor+Vector2i(int(cell[0]),int(cell[1]))): status_label.text=locale.text("pin_collision")

func _request(anchor: Vector2i) -> void:
	if selected_index<0 or session.busy: return
	cancel_hint()
	var recipe: Dictionary=cards[selected_index].recipe
	if not session.request_cut(str(recipe.id),anchor,int(rotations[str(recipe.id)])):
		sound.play("invalid")
		status_label.text=locale.text("invalid")

func _undo() -> void:
	cancel_hint()
	if session.undo():
		router.cancel()
		refresh()

func cancel_interaction() -> void:
	cancel_hint()
	router.cancel()
	if is_instance_valid(board_view): board_view.clear_preview()
	finish_presentation(false)

func animate_cut(before: Dictionary, after: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> void:
	cancel_interaction()
	_refresh_cards()
	_set_status()
	var recipe=FactoryRules.find_recipe(session.level,recipe_id)
	var cells=FactoryRules.rotated_cells(recipe,rotation)
	var trace=FactoryRules.transition(before,session.level,recipe_id,anchor,rotation)
	var now=session.now_ms()
	var elapsed=clampi(FactorySession.ACTION_LOCK_MS-(session.lock_until_ms-now),0,FactorySession.ACTION_LOCK_MS)
	presentation={"after":after,"trace":trace,"start":now-elapsed,"stage":-1}
	board_view.board=before.board
	board_view.pins=before.get("pins",[])
	board_view.press_cells=cells
	board_view.press_anchor=anchor
	board_view.tutorial_target=false
	product_view.produced=before.produced
	var step=FactoryBoard.CELL
	flight=Node2D.new()
	flight.position=board_view.position+Vector2(anchor)*step
	flight.visible=false
	flight.draw.connect(func():
		for c in cells: FactoryPalette.block(flight,Rect2(Vector2(c[0],c[1])*step+Vector2(4,4),Vector2.ONE*(step-8)),int(c[2])))
	add_child(flight)
	var target=product_view.position+product_view.slot_position(str(after.produced.back()))
	var slot=product_view.get_slot(str(after.produced.back()))
	var target_scale=float(slot.get("cell_size",product_data.get("cell_size",14)))*product_view.display_scale/step
	var angle=wrapf(float(int(slot.get("rotation",0))-rotation),-2,2)*PI/2
	var minimum=Vector2(INF,INF)
	for cell in cells:
		for corner in [Vector2.ZERO,Vector2(step,0),Vector2(0,step),Vector2(step,step)]:
			minimum=minimum.min((Vector2(cell[0],cell[1])*step+corner).rotated(angle))
	presentation.origin=flight.position
	presentation.target=target-minimum*target_scale
	presentation.target_scale=target_scale
	presentation.angle=angle
	set_process(true)
	_process(0)

func _advance_presentation(stage: int) -> bool:
	# A frame can cross several boundaries. Stage zero has no cue.
	var previous = int(presentation.stage)
	if stage <= previous: return false
	presentation.stage = stage
	for index in range(maxi(0, previous), stage):
		sound.play(CUT_CUES[index])
	return true

func _process(_delta: float) -> void:
	if presentation.is_empty(): set_process(false); return
	var elapsed=session.now_ms()-int(presentation.start)
	var stage=0 if elapsed<100 else (1 if elapsed<160 else (2 if elapsed<390 else (3 if elapsed<650 else 4)))
	var changed=_advance_presentation(stage)
	board_view.show_press=stage<2
	board_view.press_progress=1.0 if FactoryPalette.reduced_motion else minf(1,elapsed/100.0)
	board_view.animating_fall=stage==2
	board_view.fall_items=presentation.trace.movements if stage==2 else []
	board_view.exposed=presentation.trace.exposed if stage==2 and not FactoryPalette.low_effects else []
	board_view.fall_progress=1.0 if FactoryPalette.reduced_motion else clampf((elapsed-160)/230.0,0,1)
	if stage>=3: board_view.board=presentation.after.board
	flight.visible=stage==3 and not FactoryPalette.reduced_motion
	if stage==3:
		var v=clampf((elapsed-390)/260.0,0,1)
		flight.position=presentation.origin.lerp(presentation.target,1-pow(1-v,2))
		flight.scale=Vector2.ONE*lerpf(1,float(presentation.target_scale),v)
		flight.rotation=float(presentation.angle)*v
		if FactoryPalette.reduced_motion and changed:
			product_view.produced=presentation.after.produced
			product_view.queue_redraw()
	# During flight the board is static; reduced motion changes only on stages.
	if changed or (not FactoryPalette.reduced_motion and stage in [0,2]): board_view.queue_redraw()
	if stage==4: finish_presentation(true)

func finish_presentation(completed: bool=false) -> void:
	if not presentation.is_empty() and is_instance_valid(board_view):
		if completed: _advance_presentation(CUT_CUES.size())
		board_view.board=presentation.after.board
		product_view.produced=presentation.after.produced
		product_view.queue_redraw()
		board_view.show_press=false
		board_view.animating_fall=false
		board_view.fall_items=[]
		board_view.exposed=[]
		board_view.queue_redraw()
	presentation={}
	if is_instance_valid(flight): flight.queue_free()
	flight=null
	set_process(false)

func _exit_tree() -> void:
	cancel_interaction()

func request_hint() -> void:
	if session.busy or session.closed: return
	clear_hint_visual()
	if hint_lookup.is_valid():
		var paid: Dictionary=hint_lookup.call()
		if not paid.is_empty():
			_hint_result({"status":"SOLVED","path":[paid]},session.revision,FactorySolver.state_key(session.state,session.level))
			return
	hint_search.request(session.state,session.level,session.revision)
	_set_status()

func restore_paid_hint() -> void:
	if not input_enabled or not hint_lookup.is_valid(): return
	var paid: Dictionary=hint_lookup.call()
	if not paid.is_empty(): request_hint()

func cancel_hint() -> void:
	if is_instance_valid(hint_search): hint_search.cancel()
	clear_hint_visual()

func clear_hint_visual() -> void:
	hinted_move={}
	hint_feedback=""
	if is_instance_valid(board_view): board_view.clear_preview()

func _hint_result(result: Dictionary, revision: int, state_key: String) -> void:
	if not input_enabled or session.busy or session.closed: return
	if revision!=session.revision or state_key!=FactorySolver.state_key(session.state,session.level): return
	match str(result.status):
		"SOLVED":
			if result.path.is_empty(): return
			if hint_delivery.is_valid():
				var delivered: Dictionary=hint_delivery.call(result,revision,state_key)
				if not delivered.ok: return
				hinted_move=delivered.event.get("move",{})
				if hinted_move.is_empty(): return
				if balance_query.is_valid(): diamond_label.text=str(balance_query.call())
			else:
				if hint_display_guard.is_valid() and not bool(hint_display_guard.call()): return
				hinted_move=result.path[0]
			for i in range(cards.size()):
				if str(cards[i].recipe.id)==str(hinted_move.recipe): selected_index=i
			rotations[str(hinted_move.recipe)]=int(hinted_move.rotation)
			hint_feedback="hint_ready"
			_refresh_cards()
			_show_hint_preview()
		"UNSOLVABLE": hint_feedback="hint_unsolvable"
		"UNKNOWN": hint_feedback="hint_unknown"
	_set_status()

func _show_hint_preview() -> void:
	board_view.hint_mark=true
	if hinted_move.is_empty(): return
	var recipe=FactoryRules.find_recipe(session.level,str(hinted_move.recipe))
	board_view.set_preview(FactoryRules.rotated_cells(recipe,int(hinted_move.rotation)),Vector2i(int(hinted_move.x),int(hinted_move.y)),true)
