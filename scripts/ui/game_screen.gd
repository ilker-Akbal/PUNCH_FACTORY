class_name FactoryGameScreen
extends Control

signal pause_requested
const CUT_CUES = ["press", "separate", "fall", "assembly"]
var app
var trial_button: FactoryButton
var trial_offer: Dictionary={}
var trial_result: Dictionary={}
var trial_actions: Control
var trial_tween: Tween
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
var equipment: Dictionary={}
var premium_query: Callable
var turn_press_us=0
var turn_release_us=0
var free_hint_intent=false
var tool_revision := -1
var tool_moves: Array = []

func _ready() -> void:
	size=Vector2(720,1280)
	FactoryPalette.label(self,locale.text("level",[int(session.level.id)]) if mode_heading.is_empty() else mode_heading,Rect2(36,6,334,54),24,FactoryPalette.MUTED)
	diamond_label=FactoryBalance.create(self,true,0,Rect2(376,24,184,76)).amount
	FactoryPalette.label(self,locale.text(str(product_data.name_key)),Rect2(36,56,334,63),27)
	pause_button=FactoryButton.create(self,locale.text("pause"),Rect2(576,6,112,112),func(): pause_requested.emit())
	pause_button.icon="pause"
	pause_button.accessibility_name=locale.text("pause")
	pause_button.caption_label.hide()
	hint_search=HintController.new()
	add_child(hint_search)
	hint_search.result_ready.connect(_hint_result)
	mode_label=FactoryPalette.label(self,locale.text("assembly") if mode_status.is_empty() else mode_status,Rect2(52,126,412,80),24,FactoryPalette.MUTED)
	product_view=FactoryProduct.new()
	product_view.product=product_data
	product_view.recipes=session.level.recipes
	product_view.position=Vector2(96,181)
	product_view.display_scale=0.81
	if not mode_heading.is_empty():
		product_view.position=Vector2(116,211)
		product_view.display_scale=.6
	add_child(product_view)
	count_label=FactoryPalette.label(self,"",Rect2(446,132,224,52),20,FactoryPalette.MUTED,true)
	status_label=FactoryPalette.label(self,"",Rect2(42,305,636,88),22,FactoryPalette.INK,true)
	board_view=FactoryBoard.new()
	board_view.position=router.board_rect.position
	board_view.size=router.board_rect.size
	add_child(board_view)
	hint_button=FactoryButton.create(self,locale.text("hint_cost"),Rect2(424,190,248,108),request_hint)
	var count=session.level.recipes.size()
	var width=(632.0-16*(count-1))/count
	for i in range(count):
		var card=FactoryRecipeCard.new()
		# JSON numbers load as floats, while saved orientations are ints.
		# Normalize the UI copy only; changing the recipe would change its fingerprint.
		card.recipe=session.level.recipes[i].duplicate(true)
		card.recipe.rotations=card.recipe.rotations.map(func(turn): return int(turn))
		card.locale=locale
		card.position=Vector2(44+i*(width+16),1002)
		card.size=Vector2(width,150)
		add_child(card)
		cards.append(card)
		router.card_rects.append(Rect2(card.position,card.size))
		var id=str(card.recipe.id)
		if not card.recipe.rotations.has(rotations.get(id,0)): rotations[id]=int(card.recipe.rotations[0])
		elif not rotations.has(id): rotations[id]=0
	var campaign=session.mode=="campaign" and (not app or TrackPilot.legacy(app.profile,"trial"))
	rotate_button=FactoryButton.create(self,locale.text("rotate"),Rect2(30,1160,190 if campaign else 310,110),rotate)
	if campaign:
		trial_button=FactoryButton.create(self,_trial_caption(),Rect2(230,1160,186,110),request_trial)
	undo_button=FactoryButton.create(self,locale.text("undo_cost"),Rect2(426 if campaign else 362,1160,264 if campaign else 322,110),_undo)
	router.selected.connect(select_card)
	router.preview.connect(_preview)
	router.requested.connect(_request)
	if int(session.level.id)>1 or session.mode!="campaign":
		var previous=0
		if not session.state.produced.is_empty():
			for i in cards.size():
				if cards[i].recipe.slots.has(session.state.produced.back()): previous=i
		selected_index=next_available(previous)
	refresh()

func _draw() -> void:
	draw_style_box(FactoryPalette.box(Color.WHITE,24),Rect2(32,122,656,180))

func _input(event: InputEvent) -> void:
	if OS.is_debug_build() and OS.has_feature("factory_pilot") and event is InputEventScreenTouch:
		if rotate_button.get_global_rect().has_point(event.position):
			if event.pressed: turn_press_us=Time.get_ticks_usec()
			else: turn_release_us=Time.get_ticks_usec()
	if not input_enabled or not visible or session.busy or not trial_result.is_empty(): return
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

# Called for restored state and after the caller has committed a cut.
# Availability is quantity, never a solver guess about the next move.
func next_available(index: int) -> int:
	for offset in cards.size():
		var i=posmod(index+offset,cards.size())
		if int(session.state.remaining[cards[i].recipe.id])>0: return i
	return -1

func advance_after_commit(recipe_id: String) -> void:
	for i in cards.size():
		if cards[i].recipe.id!=recipe_id: continue
		var next=next_available(i)
		if next<0: return
		selected_index=next
		if next!=i and not FactoryPalette.reduced_motion and not FactoryPalette.low_effects:
			var tween=create_tween()
			cards[next].pivot_offset=cards[next].size/2
			tween.tween_property(cards[next],"scale",Vector2.ONE*1.045,.12)
			tween.tween_property(cards[next],"scale",Vector2.ONE,.18)
		return

func show_tools() -> void:
	board_view.press_tier=clampi(int(equipment.get("press",0)),0,3)
	for card in cards:
		card.places=-1
		card.turns=[]
	if not session.busy and selected_index>=0 and (equipment.get("work_light",0)>0 or equipment.get("material_rack",0)>0):
		# Rotation changes presentation only. The set of legal placements for
		# ALL orientations is unchanged until a cut, undo or new session.
		if tool_revision!=session.revision:
			tool_moves=FactoryRules.valid_moves(session.state,session.level)
			tool_revision=session.revision
		var moves=tool_moves
		var die=cards[selected_index]
		for i in cards.size():
			var card=cards[i]
			var points={}
			for move in moves:
				if move.recipe!=card.recipe.id: continue
				var point=Vector2i(move.x,move.y)
				points[point]=true
			if i<equipment.get("material_rack",0) and card.remaining>0: card.places=points.size()
		var turns=die.recipe.rotations
		var count=mini(turns.size(),1+int(equipment.get("work_light",0))) if die.can_turn else 1
		for step in range(1,count):
			var rot=int(turns[(turns.find(die.orientation)+step)%turns.size()])
			var legal=false
			for move in moves:
				if move.recipe==die.recipe.id and move.rotation==rot: legal=true
			die.turns.append(legal)
	board_view.queue_redraw()

func _refresh_cards() -> void:
	for i in range(cards.size()):
		cards[i].remaining=int(session.state.remaining[str(cards[i].recipe.id)])
		cards[i].selected=selected_index==i
		cards[i].orientation=int(rotations[str(cards[i].recipe.id)])
		cards[i].queue_redraw()
	rotate_button.disabled=not _can_turn()
	undo_button.disabled=session.state.history.is_empty() or session.busy or session.closed
	show_tools()
	pause_button.disabled=session.busy and session.mode!="rush"
	hint_button.disabled=session.busy or session.closed or trial_active()
	undo_button.disabled=undo_button.disabled or trial_active()
	if is_instance_valid(trial_button):
		trial_button.disabled=session.busy or session.closed
		if app and not trial_active(): trial_button.visible=TrackPilot.legacy(app.profile,"trial")
	if app and session.mode=="campaign" and TrackPilot.isolated(app.profile):
		for kind in ["hint","undo"]:
			var b=hint_button if kind=="hint" else undo_button
			var text=locale.text(kind+"_cost")
			var cached=kind=="hint" and not FactoryAssists.paid_hint(app.profile,"campaign",app.levels).is_empty()
			if cached or TrackPilot.remaining(app.profile,kind)>0:
				text=locale.text(kind)+"\n"+locale.text("pilot_cached" if cached else "pilot_free")
				if not cached and CircuitBook.present(app.profile):
					text=locale.text(kind)+"\n"+("Free × " if locale.language=="en" else "Ücretsiz × ")+str(TrackPilot.remaining(app.profile,kind))
			b.caption=text
			b.caption_label.text=text
			b.caption_label.add_theme_font_size_override("font_size",roundi(24*FactoryPalette.text_scale))
		if not session.busy: app.call_deferred("dump_layout")

func _trial_caption() -> String:
	return locale.text("pilot_legacy_trial" if app and TrackPilot.isolated(app.profile) else "trial")

func _set_status() -> void:
	status_label.add_theme_color_override("font_color",FactoryPalette.INK)
	if session.busy: status_label.text=locale.text("cutting")
	elif trial_active(): status_label.text=locale.text("trial_pick" if trial_result.is_empty() else "trial_result")
	elif hint_search.busy: status_label.text=locale.text("hint_searching")
	elif not hint_feedback.is_empty(): status_label.text=locale.text(hint_feedback)
	elif bool(stuck_query.call()) if stuck_query.is_valid() else FactoryRules.is_stuck(session.state,session.level):
		status_label.text=locale.text("stuck")
		status_label.add_theme_color_override("font_color",Color("ad493a"))
	elif session.state.produced.is_empty() and not (app!=null and app.store.city and int(session.level.id) in [41,81]) and int(session.level.id) in [1,2,3,4,5,6,11,21,41,46,71,81,101,116,142]:
		status_label.text=locale.text("tutorial1_target" if int(session.level.id)==1 and selected_index>=0 else "tutorial%d"%int(session.level.id))
	else: status_label.text=locale.text("ready")

func select_card(index: int) -> void:
	if session.busy or index<0 or index>=cards.size(): return
	if int(cards[index].remaining)<=0:
		router.cancel()
		refresh()
		return
	selected_index=index
	cancel_hint()
	refresh()

func _can_turn() -> bool:
	if selected_index<0 or session.closed or not trial_result.is_empty(): return false
	if not cards[selected_index].can_turn or int(cards[selected_index].remaining)<1: return false
	# Only prepare a card already selected AFTER a successful campaign commit.
	# The session lock still rejects cuts, undo and paid helpers for 650 ms.
	if session.busy:
		return session.mode=="campaign" and not presentation.is_empty() and not presentation.get("lost",false)
	return true

func rotate() -> void:
	if not input_enabled or router.pointer!=-1 or not _can_turn(): return
	cancel_hint()
	var recipe: Dictionary=cards[selected_index].recipe
	var allowed: Array=recipe.rotations
	var current=0
	for i in range(allowed.size()):
		if int(allowed[i])==int(rotations[str(recipe.id)]): current=i
	rotations[str(recipe.id)]=int(allowed[(current+1)%allowed.size()])
	if turn_press_us>0 and turn_release_us>=turn_press_us:
		cards[selected_index].timing=[turn_press_us,turn_release_us,Time.get_ticks_usec()]
		turn_press_us=0
	board_view.clear_preview()
	_refresh_cards()
	_set_status()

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
	if trial_active():
		if trial_result.is_empty(): _preview_trial({"recipe":recipe.id,"x":anchor.x,"y":anchor.y,"rotation":rotations[recipe.id]})
		return
	if not session.request_cut(str(recipe.id),anchor,int(rotations[str(recipe.id)])):
		sound.play("invalid")
		status_label.text=locale.text("invalid")

func trial_active() -> bool:
	return not trial_offer.is_empty()

func request_trial() -> void:
	if not app or not input_enabled or session.mode!="campaign" or session.busy or session.closed: return
	if trial_active():
		end_trial()
		return
	cancel_hint()
	if FactoryProduction.trial_paid(app.profile):
		_arm_trial({"reuse":FactoryProduction.access(app.profile)})
		return
	var offer=FactoryProduction.quote(app.profile,"trial",true)
	if offer.is_empty(): return
	app.confirm_cost(locale.text("trial"),locale.text("trial_explain"),app.boost_cost("trial",offer),offer.cost,_arm_trial.bind(offer))

func _arm_trial(offer: Dictionary) -> void:
	if not is_inside_tree() or session.busy: return
	router.cancel()
	trial_offer=offer
	trial_button.caption=locale.text("drop_trial")
	trial_button.caption_label.text=trial_button.caption
	refresh()
	app.call_deferred("dump_layout")

func _preview_trial(move: Dictionary) -> void:
	if app.current_screen!="game" or session.state!=app.profile.active: return
	var result=app.transactions.trial(app.profile,trial_offer,move)
	if not result.ok:
		app._set_save_status(result.error=="save_failed")
		status_label.text=locale.text("save_error" if result.error=="save_failed" else "invalid")
		return
	app.profile=result.profile
	app._set_save_status(false)
	trial_offer={"reuse":FactoryProduction.access(app.profile)}
	trial_result=move
	var trace=result.event.trace
	board_view.clear_preview()
	board_view.tutorial_target=false
	board_view.board=trace.state.board
	if not FactoryPalette.reduced_motion and not trace.movements.is_empty():
		board_view.fall_items=trace.movements
		board_view.exposed=trace.exposed
		board_view.animating_fall=true
		board_view.fall_progress=0.0
		trial_tween=create_tween()
		trial_tween.tween_method(_fall,0.0,1.0,.48)
		trial_tween.tween_callback(_clear_fall)
	board_view.queue_redraw()
	for b in [rotate_button,trial_button,undo_button]: b.hide()
	trial_actions=Control.new()
	add_child(trial_actions)
	FactoryButton.create(trial_actions,locale.text("try_again"),Rect2(30,1160,240,110),func(): end_trial(true))
	FactoryButton.create(trial_actions,locale.text("drop_trial"),Rect2(282,1160,216,110),end_trial)
	FactoryButton.create(trial_actions,locale.text("cut_now"),Rect2(510,1160,180,110),commit_trial,true)
	_set_status()
	app.call_deferred("dump_layout")

func _fall(progress: float) -> void:
	board_view.fall_progress=progress
	board_view.queue_redraw()

func _clear_fall() -> void:
	board_view.animating_fall=false
	board_view.fall_items=[]
	board_view.exposed=[]
	board_view.queue_redraw()

func end_trial(again: bool=false) -> void:
	if not trial_active(): return
	if trial_tween: trial_tween.kill()
	_clear_fall()
	router.cancel()
	if is_instance_valid(trial_actions):
		trial_actions.hide()
		trial_actions.queue_free()
		trial_actions=null
	trial_result={}
	if not again:
		trial_offer={}
		trial_button.caption=_trial_caption()
		trial_button.caption_label.text=trial_button.caption
	for b in [rotate_button,trial_button,undo_button]: b.show()
	refresh()
	if is_inside_tree(): app.call_deferred("dump_layout")

func commit_trial() -> void:
	if not input_enabled or session.busy or trial_result.is_empty() or not is_inside_tree(): return
	var m=trial_result
	if session.state!=app.profile.active or trial_offer.get("reuse")!=FactoryProduction.access(app.profile): return
	if cards[selected_index].recipe.id!=m.recipe or rotations[m.recipe]!=m.rotation: return
	end_trial()
	_request(Vector2i(m.x,m.y))

func _undo() -> void:
	if not input_enabled or session.busy or trial_active(): return
	cancel_hint()
	if session.undo():
		router.cancel()
		refresh()

func cancel_interaction() -> void:
	end_trial()
	cancel_hint()
	router.cancel()
	if is_instance_valid(board_view): board_view.clear_preview()
	finish_presentation(false)

func animate_cut(before: Dictionary, after: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> void:
	cancel_interaction()
	advance_after_commit(recipe_id)
	board_view.pastel=premium_query.is_valid() and bool(premium_query.call())
	_refresh_cards()
	_set_status()
	var recipe=FactoryRules.find_recipe(session.level,recipe_id)
	var cells=FactoryRules.rotated_cells(recipe,rotation)
	var trace=FactoryRules.transition(before,session.level,recipe_id,anchor,rotation)
	var now=session.now_ms()
	var elapsed=clampi(FactorySession.ACTION_LOCK_MS-(session.lock_until_ms-now),0,FactorySession.ACTION_LOCK_MS)
	presentation={"after":after,"trace":trace,"start":now-elapsed,"stage":-1}
	presentation.lost=bool(stuck_query.call()) if stuck_query.is_valid() else FactoryRules.is_stuck(after,session.level)
	rotate_button.disabled=not _can_turn()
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
		for c in cells:
			var tile=Rect2(Vector2(c[0],c[1])*step+Vector2(4,4),Vector2.ONE*(step-8))
			flight.draw_style_box(FactoryPalette.box(Color.WHITE,12,FactoryPalette.INK,2),tile.grow(4))
			FactoryPalette.block(flight,tile,int(c[2])))
	add_child(flight)
	var target=product_view.position+product_view.slot_position(str(after.produced.back()))
	var slot=product_view.get_slot(str(after.produced.back()))
	var target_scale=float(slot.get("cell_size",product_data.get("cell_size",14)))*product_view.display_scale/step
	var angle=wrapf(float(int(slot.get("rotation",0))-rotation),-2,2)*PI/2
	var minimum=Vector2(INF,INF)
	var center=Vector2.ZERO
	for cell in cells:
		center+=(Vector2(cell[0],cell[1])+Vector2.ONE*.5)*step
		for corner in [Vector2.ZERO,Vector2(step,0),Vector2(0,step),Vector2(step,step)]:
			minimum=minimum.min((Vector2(cell[0],cell[1])*step+corner).rotated(angle))
	center/=float(cells.size())
	presentation.pivot=center
	presentation.origin=flight.position+center
	presentation.target=target+(center.rotated(angle)-minimum)*target_scale
	presentation.slot_id=str(after.produced.back())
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
	# Separation at 160 ms used to hide the piece until the fall ended at
	# 390 ms. Carry the actual cut continuously, rotating around its centre.
	var carrying=stage==2 or stage==3
	flight.visible=carrying and not FactoryPalette.reduced_motion
	if carrying and changed:
		product_view.landing_slot=presentation.slot_id
		if FactoryPalette.reduced_motion: product_view.produced=presentation.after.produced
		product_view.queue_redraw()
	if flight.visible:
		var v=smoothstep(0.0,1.0,clampf((elapsed-160)/440.0,0.0,1.0))
		var scale_factor=lerpf(1.0,float(presentation.target_scale),v)
		flight.scale=Vector2.ONE*scale_factor
		flight.rotation=float(presentation.angle)*v
		var center: Vector2=presentation.origin.lerp(presentation.target,v)
		var pivot: Vector2=presentation.pivot
		flight.position=center-pivot.rotated(flight.rotation)*scale_factor
	# During flight the board is static; reduced motion changes only on stages.
	if changed or (not FactoryPalette.reduced_motion and stage in [0,2]): board_view.queue_redraw()
	if stage==4: finish_presentation(true)

func finish_presentation(completed: bool=false) -> void:
	if not presentation.is_empty() and is_instance_valid(board_view):
		if completed: _advance_presentation(CUT_CUES.size())
		board_view.board=presentation.after.board
		product_view.produced=presentation.after.produced
		product_view.landing_slot=""
		product_view.queue_redraw()
		board_view.show_press=false
		board_view.pastel=false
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
	if trial_active() or not input_enabled or session.busy or session.closed: return
	router.cancel()
	clear_hint_visual()
	if hint_lookup.is_valid():
		var paid: Dictionary=hint_lookup.call()
		if not paid.is_empty():
			_hint_result({"status":"SOLVED","path":[paid]},session.revision,FactorySolver.state_key(session.state,session.level))
			return
	free_hint_intent=app!=null and session.mode=="campaign" and TrackPilot.remaining(app.profile,"hint")>0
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
			router.cancel()
			if hint_delivery.is_valid():
				if free_hint_intent: result.free_only=true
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
