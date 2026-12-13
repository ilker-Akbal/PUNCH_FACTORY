extends Control

var levels: Array = []
var products: Array = []
var locale=FactoryLocale.new()
var store=SaveStore.new()
var profile: Dictionary
var session=FactorySession.new()
var sound: FactorySound
var canvas: Control
var page: Control
var game: FactoryGameScreen
var current_screen: String = "home"
var save_failed: bool = false
var save_warning: Panel
var save_warning_label: Label
var level_page: int = 0
var transactions
var completion_event: Dictionary = {}
var factory_room: String = "assembly"
var collection_selected: String = "robot"
var mode_controller

func _ready() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	products=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	profile=store.load_profile(levels)
	transactions=load("res://scripts/services/profile_transactions.gd").new(store,levels)
	mode_controller=load("res://scripts/services/mode_controller.gd").new(self)
	_apply_settings()
	sound=FactorySound.new()
	add_child(sound)
	sound.enabled=bool(profile.settings.sound)
	sound.haptics=bool(profile.settings.haptics)
	canvas=Control.new()
	canvas.size=Vector2(720,1280)
	add_child(canvas)
	save_warning=Panel.new()
	save_warning.position=Vector2(40,4)
	save_warning.size=Vector2(640,56)
	save_warning.z_index=100
	save_warning.mouse_filter=Control.MOUSE_FILTER_IGNORE
	save_warning.add_theme_stylebox_override("panel",FactoryPalette.box(Color("a23930"),12))
	save_warning_label=FactoryPalette.label(save_warning,t("save_error"),Rect2(12,0,616,56),19,Color.WHITE,true)
	save_warning.visible=false
	canvas.add_child(save_warning)
	resized.connect(_layout)
	session.committed.connect(_on_cut)
	session.changed.connect(_on_changed)
	_layout()
	if not store.last_recovery.is_empty() or store.last_load_source=="backup": _save()
	show_home()

func _process(_delta: float) -> void:
	if mode_controller!=null: mode_controller.tick()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),FactoryPalette.PAPER)
	for x in range(0,int(size.x)+1,36):
		for y in range(0,int(size.y)+1,36):
			draw_circle(Vector2(x,y),1.1,Color(0.3,0.45,0.4,0.08))

func _layout() -> void:
	if not is_instance_valid(canvas): return
	var safe=Rect2(Vector2.ZERO,size)
	if OS.get_name() in ["Android","iOS"]:
		var physical=DisplayServer.screen_get_size()
		var area=DisplayServer.get_display_safe_area()
		if physical.x>0 and physical.y>0 and area.size.x>0 and area.size.y>0:
			var ratio=size/Vector2(physical)
			safe=Rect2(Vector2(area.position)*ratio,Vector2(area.size)*ratio)
	var factor=minf(safe.size.x/720.0,safe.size.y/1280.0)
	canvas.scale=Vector2.ONE*factor
	canvas.position=safe.position+(safe.size-Vector2(720,1280)*factor)/2
	queue_redraw()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_WM_CLOSE_REQUEST:
		if mode_controller!=null and mode_controller.in_game(): mode_controller.pause()
		elif not profile.is_empty(): _save()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if mode_controller!=null and current_screen=="mode_pause": mode_controller.leave()
		elif current_screen=="game" and (not session.busy or session.mode=="rush"): show_pause()
		elif current_screen!="game": show_home()

func _apply_settings() -> void:
	locale.language=str(profile.settings.language)
	if is_instance_valid(save_warning_label): save_warning_label.text=t("save_error")
	if is_instance_valid(sound):
		sound.enabled=bool(profile.settings.sound)
		sound.haptics=bool(profile.settings.haptics)

func _new_page(name: String) -> void:
	current_screen=name
	if is_instance_valid(game):
		game.cancel_hint()
		game.input_enabled=false
		game.router.cancel()
	if is_instance_valid(page):
		canvas.remove_child(page)
		page.queue_free()
	page=Control.new()
	page.size=Vector2(720,1280)
	canvas.add_child(page)

func t(key: String,args: Array=[]) -> String:
	return locale.text(key,args)

func text_at(text: String,rect: Rect2,font_size: int=24,color: Color=FactoryPalette.INK,center: bool=false) -> Label:
	return FactoryPalette.label(page,text,rect,font_size,color,center)

func button(text: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(page,text,rect,action,primary)

func show_home() -> void:
	_new_page("home")
	FactoryMenus.home(self)
	if not save_failed and int(profile.economy.get("legacy_grant",0))>0 and not bool(profile.economy.seen.migration_notice):
		show_migration_notice()

func show_modes() -> void:
	mode_controller.hub()

func show_factory(room_id: String="assembly") -> void:
	factory_room=room_id
	_new_page("factory")
	var screen=load("res://scripts/ui/factory_screen.gd").new()
	screen.app=self
	screen.room_id=room_id
	page.add_child(screen)

func show_collection(slot: int=-1) -> void:
	_new_page("collection")
	var screen=load("res://scripts/ui/collection_screen.gd").new()
	screen.app=self
	screen.slot=slot
	screen.selected_id=collection_selected
	page.add_child(screen)

func economy_command(command: Dictionary) -> Dictionary:
	var result: Dictionary=transactions.command(profile,command)
	if result.ok:
		profile=result.profile
		_set_save_status(false)
	else:
		if str(result.error)=="save_failed": _set_save_status(true)
	return result

func show_migration_notice() -> void:
	var panel=Panel.new()
	panel.position=Vector2(44,454)
	panel.size=Vector2(632,322)
	panel.z_index=20
	panel.add_theme_stylebox_override("panel",FactoryPalette.box(Color.WHITE,24,FactoryPalette.ACCENT,3))
	page.add_child(panel)
	FactoryPalette.label(panel,t("legacy_reward_title"),Rect2(24,20,584,48),28,FactoryPalette.INK,true)
	FactoryPalette.label(panel,t("legacy_reward_body",[int(profile.economy.legacy_grant)]),Rect2(28,76,576,132),23,FactoryPalette.MUTED,true)
	FactoryButton.create(panel,t("understood"),Rect2(84,232,464,66),func():
		var result=economy_command({"type":"notice","name":"migration_notice"})
		if result.ok: panel.queue_free(),true)

func show_levels() -> void:
	level_page=clampi((int(profile.unlocked)-1)/30,0,(levels.size()-1)/30)
	show_level_page(level_page)

func show_level_page(index: int) -> void:
	level_page=clampi(index,0,(levels.size()-1)/30)
	_new_page("levels")
	FactoryMenus.levels(self)

func show_settings(source: String="home") -> void:
	_new_page("settings")
	FactoryMenus.settings(self,source)

func show_pause() -> void:
	if session.mode!="campaign":
		mode_controller.pause()
		return
	if session.busy: return
	_new_page("pause")
	FactoryMenus.pause(self)

func show_game() -> void:
	_new_page("game")
	game=FactoryGameScreen.new()
	game.session=session
	game.locale=locale
	game.sound=sound
	game.product_data=find_product(str(session.level.product))
	if session.mode!="campaign": mode_controller.configure_game(game)
	game.pause_requested.connect(show_pause)
	game.restart_requested.connect(restart_level)
	page.add_child(game)

func continue_game() -> void:
	mode_controller.clock.pause()
	if not profile.active.is_empty():
		var id=int(profile.active.level_id)
		session.setup(levels[id-1],profile.active)
		show_game()
	else: start_level(int(profile.unlocked))

func start_level(id: int) -> void:
	if id<1 or id>levels.size() or id>int(profile.unlocked): return
	mode_controller.clock.pause()
	var candidate=profile.duplicate(true)
	candidate.active=FactoryRules.new_state(levels[id-1])
	if not _commit_profile(candidate): return
	session.setup(levels[id-1],profile.active)
	completion_event={}
	show_game()

func restart_level() -> void:
	if session.mode!="campaign":
		mode_controller.restart()
		return
	if session.busy: return
	start_level(int(session.level.id))

func toggle_setting(key: String,source: String) -> void:
	var candidate=profile.duplicate(true)
	if key=="language": candidate.settings.language="en" if locale.language=="tr" else "tr"
	else: candidate.settings[key]=not candidate.settings[key]
	if not _commit_profile(candidate): return
	_apply_settings()
	show_settings(source)

func _set_save_status(failed: bool) -> void:
	save_failed=failed
	if is_instance_valid(save_warning): save_warning.visible=save_failed
	if save_failed:
		if is_instance_valid(game) and current_screen=="game": game.status_label.text=t("save_error")

func _save() -> bool:
	var success=store.save_profile(profile)
	_set_save_status(not success)
	return success

func _commit_profile(candidate: Dictionary) -> bool:
	var result: Dictionary=transactions.commit(profile,candidate)
	if result.ok: profile=result.profile
	_set_save_status(not bool(result.ok))
	return bool(result.ok)

func _on_changed() -> void:
	if is_instance_valid(game): game.cancel_hint()
	if session.mode!="campaign":
		mode_controller.changed()
		return
	var candidate=profile.duplicate(true)
	candidate.active=session.state.duplicate(true)
	if not _commit_profile(candidate):
		session.state=profile.active.duplicate(true)
		session.revision+=1

func _on_cut(before: Dictionary,after: Dictionary,recipe: String,anchor: Vector2i,rotation: int) -> void:
	if session.mode!="campaign":
		await mode_controller.cut(before,after,recipe,anchor,rotation)
		return
	var token=session.revision
	var committed=false
	if FactoryRules.is_complete(after):
		var result: Dictionary=transactions.complete(profile,int(session.level.id))
		committed=bool(result.ok)
		if committed:
			profile=result.profile
			completion_event=result.event
		_set_save_status(not committed)
	else:
		var candidate=profile.duplicate(true)
		candidate.active=after.duplicate(true)
		committed=_commit_profile(candidate)
	if not committed:
		# The logical cut is tentative until the whole profile is durable.
		session.state=before.duplicate(true)
		session.busy=false
		session.closed=false
		session.revision+=1
		game.refresh()
		game.status_label.text=t("save_error")
		return
	await game.animate_cut(before,after,recipe,anchor,rotation)
	session.release_animation(token)
	if session.closed:
		sound.play("complete")
		_new_page("result")
		FactoryMenus.result(self)
	else: game.refresh()

func find_product(id: String) -> Dictionary:
	for product: Dictionary in products:
		if str(product.id)==id: return product
	return products[0]

func make_product(id: String,position_value: Vector2,scale_value: float,filled: bool) -> FactoryProduct:
	var model=FactoryProduct.new()
	model.product=find_product(id)
	model.position=position_value
	model.display_scale=scale_value
	if filled:
		var richest: Dictionary={}
		for level: Dictionary in levels:
			if str(level.product)==id and (richest.is_empty() or level.solution.size()>richest.solution.size()): richest=level
		if not richest.is_empty():
			model.recipes=richest.recipes
			for recipe in richest.recipes: model.produced.append_array(recipe.slots)
	return model
