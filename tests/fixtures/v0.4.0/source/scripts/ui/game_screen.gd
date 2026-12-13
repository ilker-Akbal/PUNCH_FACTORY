class_name FactoryGameScreen
extends Control

signal pause_requested
signal restart_requested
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
var flight: Node2D
var input_enabled: bool = true
var mode_heading: String = ""
var mode_status: String = ""
var mode_label: Label
var hint_display_guard: Callable

func _ready() -> void:
	size=Vector2(720,1280)
	FactoryPalette.label(self,locale.text("level",[int(session.level.id)]) if mode_heading.is_empty() else mode_heading,Rect2(42,20,464,36),23,FactoryPalette.MUTED)
	FactoryPalette.label(self,locale.text(str(product_data.name_key)),Rect2(42,56,460,60),36)
	pause_button=FactoryButton.create(self,locale.text("pause"),Rect2(520,32,158,66),func(): pause_requested.emit())
	hint_search=HintController.new()
	add_child(hint_search)
	hint_search.result_ready.connect(_hint_result)
	mode_label=FactoryPalette.label(self,locale.text("assembly") if mode_status.is_empty() else mode_status,Rect2(48,130,420,30),18,FactoryPalette.MUTED)
	product_view=FactoryProduct.new()
	product_view.product=product_data
	product_view.recipes=session.level.recipes
	product_view.position=Vector2(213,165)
	product_view.display_scale=1.05
	add_child(product_view)
	count_label=FactoryPalette.label(self,"",Rect2(476,128,196,34),20,FactoryPalette.MUTED,true)
	status_label=FactoryPalette.label(self,"",Rect2(44,326,632,52),22,FactoryPalette.INK,true)
	FactoryPalette.label(self,locale.text("materials"),Rect2(114,382,492,24),16,FactoryPalette.MUTED)
	board_view=FactoryBoard.new()
	board_view.position=router.board_rect.position
	board_view.size=router.board_rect.size
	add_child(board_view)
	FactoryPalette.label(self,locale.text("recipes"),Rect2(44,946,260,28),18,FactoryPalette.MUTED)
	hint_button=FactoryButton.create(self,locale.text("hint"),Rect2(496,924,180,58),request_hint)
	var count=session.level.recipes.size()
	var width=(632.0-16*(count-1))/count
	for i in range(count):
		var card=FactoryRecipeCard.new()
		card.recipe=session.level.recipes[i]
		card.locale=locale
		card.position=Vector2(44+i*(width+16),983)
		card.size=Vector2(width,175)
		add_child(card)
		cards.append(card)
		router.card_rects.append(Rect2(card.position,card.size))
		rotations[str(card.recipe.id)]=0
	rotate_button=FactoryButton.create(self,locale.text("rotate"),Rect2(44,1190,180,68),rotate)
	undo_button=FactoryButton.create(self,locale.text("undo"),Rect2(240,1190,180,68),_undo)
	restart_button=FactoryButton.create(self,locale.text("restart"),Rect2(436,1190,240,68),func(): restart_requested.emit())
	router.selected.connect(select_card)
	router.preview.connect(_preview)
	router.requested.connect(_request)
	if int(session.level.id)>1: selected_index=0
	refresh()

func _draw() -> void:
	draw_style_box(FactoryPalette.box(Color.WHITE,24),Rect2(32,122,656,198))
	draw_line(Vector2(44,934),Vector2(676,934),FactoryPalette.LINE,2)

func _input(event: InputEvent) -> void:
	if not input_enabled or not visible or session.busy: return
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		var point=get_global_transform_with_canvas().affine_inverse()*event.position
		if router.feed(event,point): get_viewport().set_input_as_handled()

func refresh() -> void:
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
	elif FactoryRules.is_stuck(session.state,session.level):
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

func animate_cut(before: Dictionary, after: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> void:
	cancel_hint()
	router.cancel()
	_refresh_cards()
	_set_status()
	var recipe=FactoryRules.find_recipe(session.level,recipe_id)
	var cells=FactoryRules.rotated_cells(recipe,rotation)
	var trace=FactoryRules.transition(before,session.level,recipe_id,anchor,rotation)
	await board_view.animate_cut(before,after,cells,anchor,sound,trace)
	flight=Node2D.new()
	flight.position=board_view.position+Vector2(anchor)*82
	flight.draw.connect(func():
		for c in cells: FactoryPalette.block(flight,Rect2(Vector2(c[0],c[1])*82+Vector2(4,4),Vector2(74,74)),int(c[2])))
	add_child(flight)
	var target=product_view.position+product_view.slot_position(str(after.produced.back()))
	var slot=product_view.get_slot(str(after.produced.back()))
	var target_scale=float(slot.get("cell_size",product_data.get("cell_size",14)))*product_view.display_scale/82.0
	var angle=wrapf(float(int(slot.get("rotation",0))-rotation),-2,2)*PI/2
	var minimum=Vector2(INF,INF)
	for cell in cells:
		for corner in [Vector2.ZERO,Vector2(82,0),Vector2(0,82),Vector2(82,82)]:
			minimum=minimum.min((Vector2(cell[0],cell[1])*82+corner).rotated(angle))
	target-=minimum*target_scale
	var tween=create_tween().set_parallel(true)
	tween.tween_property(flight,"position",target,0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flight,"scale",Vector2.ONE*target_scale,0.26)
	tween.tween_property(flight,"rotation",angle,0.26)
	await tween.finished
	flight.queue_free()
	sound.play("assembly")
	product_view.produced=after.produced
	product_view.queue_redraw()

func request_hint() -> void:
	if session.busy or session.closed: return
	clear_hint_visual()
	hint_search.request(session.state,session.level,session.revision)
	_set_status()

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
	if hinted_move.is_empty(): return
	var recipe=FactoryRules.find_recipe(session.level,str(hinted_move.recipe))
	board_view.set_preview(FactoryRules.rotated_cells(recipe,int(hinted_move.rotation)),Vector2i(int(hinted_move.x),int(hinted_move.y)),true)
