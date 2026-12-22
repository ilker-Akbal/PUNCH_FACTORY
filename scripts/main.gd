extends Control

var levels: Array = []
var products: Array = []
var locale=FactoryLocale.new()
var store=SaveStore.new("user://progress.json",false,false,false,true)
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
var settings_source="home"
var mobile
var assists
var next_build_after=0
var skip_until_reopen={}
var last_back_request_ms: int = -1000

func _ready() -> void:
	texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	products=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	if CityDiscovery.enabled():
		store=SaveStore.new(CityDiscovery.SAVE,true,true,true)
	elif CircuitBook.enabled():
		store=SaveStore.new(CircuitBook.SAVE,true,true)
	elif TrackPilot.enabled():
		store=SaveStore.new(TrackPilot.SAVE,true)
	elif OS.get_name()=="iOS" and OS.has_feature("ios_sandbox_iap") and store.release_city:
		store=store.sandbox_copy()
	profile=store.load_profile(levels)
	transactions=load("res://scripts/services/profile_transactions.gd").new(store,levels)
	mode_controller=load("res://scripts/services/mode_controller.gd").new(self)
	assists=FactoryAssistController.new(self)
	_apply_settings()
	sound=FactorySound.new()
	add_child(sound)
	sound.configure(profile.settings)
	mobile=load("res://scripts/services/mobile_services.gd").new()
	mobile.app=self
	add_child(mobile)
	get_tree().quit_on_go_back=false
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
	if mobile.distribution_pending:
		_new_page("opening")
		text_at("PUNCH FACTORY",Rect2(24,460,672,118),46)
		get_tree().create_timer(14).timeout.connect(retry_opening)
		return
	finish_opening()

func retry_opening():
	if not mobile.distribution_pending:return
	_new_page("opening")
	text_at(t("shop_environment_failed"),Rect2(54,408,612,240),30)
	button(mobile.privacy.tr2("Tekrar dene","Try again"),Rect2(70,700,580,116),func():
		mobile.native.action(JSON.stringify({"action":"resolve_store","data":{}})))

func finish_opening():
	if not store.last_recovery.is_empty() or store.last_load_source=="backup": _save()
	show_home()

func _process(_delta: float) -> void:
	if mode_controller!=null: mode_controller.tick()
	if assists!=null: assists.tick_loss()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),FactoryPalette.PAPER)
	draw_texture_rect(FactoryPalette.workshop_grid(),Rect2(Vector2(-18,-18),size+Vector2(36,36)),true)

func _layout() -> void:
	if not is_instance_valid(canvas): return
	var safe=Rect2(Vector2.ZERO,size)
	if OS.get_name() in ["Android","iOS"]:
		var physical=DisplayServer.screen_get_size()
		var area=DisplayServer.get_display_safe_area()
		if physical.x>0 and physical.y>0 and area.size.x>0 and area.size.y>0:
			var ratio=size/Vector2(physical)
			safe=Rect2(Vector2(area.position)*ratio,Vector2(area.size)*ratio)
	_fit_canvas(safe)
	if is_instance_valid(game): game.cancel_interaction()
	queue_redraw()
	call_deferred("dump_layout")

func _fit_canvas(safe: Rect2) -> void:
	if mobile and mobile.privacy and mobile.privacy.banner_height>0:
		safe.size.y-=mobile.privacy.banner_height
	var factor=minf(safe.size.x/720.0,safe.size.y/1280.0)
	if OS.get_name() in ["Android","iOS"]:
		var physical=DisplayServer.screen_get_size()
		var density=maxf(1,DisplayServer.screen_get_dpi()/160.0)
		factor=minf(factor,600.0*density*(size.x/maxf(1,physical.x))/720.0)
	canvas.scale=Vector2.ONE*factor
	canvas.position=safe.position+(safe.size-Vector2(720,1280)*factor)/2

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_WM_CLOSE_REQUEST:
		if is_instance_valid(sound): sound.suspend(true)
		if is_instance_valid(page): dismiss_cost()
		if is_instance_valid(game): game.cancel_interaction(); game.finish_presentation()
		if mode_controller!=null and mode_controller.in_game(): mode_controller.pause()
		elif not profile.is_empty() and (mobile==null or not mobile.distribution_pending): _save()
	if what==NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(sound):
		sound.suspend(current_screen in ["pause","mode_pause","settings"] or (mobile!=null and mobile.overlay))
		if mobile!=null: mobile.resume()
	if is_instance_valid(mobile) and store.release_city:
		if what==NOTIFICATION_APPLICATION_PAUSED:mobile.privacy.background()
		elif what==NOTIFICATION_APPLICATION_RESUMED:mobile.privacy.foreground()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if current_screen=="age":return
		if mobile!=null and (mobile.overlay or mobile.distribution_pending): return
		if current_screen in ["delete","delete_confirm"]:
			if mobile.privacy.busy=="":mobile.privacy.account()
			return
		if current_screen=="delete_done":show_home();return
		if current_screen in ["account","link","report","choices","support","looks","merge"]:show_settings(settings_source);return
		if current_screen=="earn":show_shop();return
		# Some Android back dispatch paths deliver a second request for one key
		# gesture. Keep that gesture from pausing and then leaving the pause page.
		var now=Time.get_ticks_msec()
		if OS.is_debug_build(): print("PF_BACK:",JSON.stringify({"screen":current_screen,"gap_ms":now-last_back_request_ms}))
		if now-last_back_request_ms<250: return
		last_back_request_ms=now
		if current_screen=="practice" and page.has_node("Practice"):
			page.get_node("Practice").leave()
			return
		if current_screen=="levels" and page.has_node("LockedInfo"):
			page.get_node("LockedInfo").cancel()
			return
		if page.has_node("Checkout"): dismiss_cost()
		elif current_screen=="factory" and page.get_child_count()>0 and page.get_child(0).has_method("cancel_quote") and page.get_child(0).cancel_quote(): return
		elif current_screen=="customize": show_factory()
		elif current_screen=="licenses": show_settings(settings_source)
		elif current_screen=="game" and game.trial_active(): game.end_trial()
		elif mode_controller!=null and current_screen=="mode_pause": mode_controller.leave()
		elif current_screen=="game" and (not session.busy or session.mode=="rush"): show_pause()
		elif current_screen=="loss": assists.leave()
		elif current_screen=="settings": return_settings()
		elif current_screen!="game": show_home()

func _apply_settings() -> void:
	locale.language=str(profile.settings.language)
	FactoryPalette.configure(profile.settings)
	if is_instance_valid(save_warning_label): save_warning_label.text=t("save_error")
	if is_instance_valid(sound):
		sound.configure(profile.settings)

func _new_page(name: String) -> void:
	if name!="loss" and assists!=null: assists.cancel_search()
	current_screen=name
	if is_instance_valid(mobile) and store.release_city:mobile.privacy.page_change(name)
	if is_instance_valid(game):
		game.cancel_hint()
		game.input_enabled=false
		game.router.cancel()
	if is_instance_valid(page):
		canvas.remove_child(page)
		page.queue_free()
	page=Control.new()
	page.size=Vector2(720,1280)
	if page.get_parent()!=canvas: canvas.add_child(page)
	page.show()
	if is_instance_valid(sound): sound.suspend(name in ["pause","mode_pause","settings"])
	call_deferred("finish_page",page)

func finish_page(target) -> void:
	if not is_instance_valid(target) or target!=page: return
	if current_screen in ["helper_notice","settings"]:
		FactoryLayout.adapt(target)
	dump_layout()

func dump_layout() -> void:
	FactoryLayout.dump(self)

func t(key: String,args: Array=[]) -> String:
	return locale.text(key,args)

func text_at(text: String,rect: Rect2,font_size: int=24,color: Color=FactoryPalette.INK,center: bool=false) -> Label:
	return FactoryPalette.label(page,text,rect,font_size,color,center)

func button(text: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(page,text,rect,action,primary)

func show_home() -> void:
	if store.release_city and mobile.privacy.needs_age_group():
		mobile.privacy.age_screen()
		return
	_new_page("home")
	FactoryMenus.home(self)
	if int(profile.assists.get("restarted_id",0))>0:
		_new_page("recipe_notice")
		text_at(t("updated_title",[profile.assists.restarted_id]),Rect2(50,270,620,120),40,FactoryPalette.INK,true)
		text_at(t("updated_body"),Rect2(54,435,612,270),28,FactoryPalette.MUTED,true)
		button(t("understood"),Rect2(64,830,592,112),func():
			var candidate=profile.duplicate(true)
			candidate.assists.erase("restarted_id")
			if _commit_profile(candidate): show_home(),true)
		return
	if not save_failed and not profile.assists.notice_seen:
		show_helper_notice()
		return
	if not save_failed and int(profile.economy.get("legacy_grant",0))>0 and not bool(profile.economy.seen.migration_notice):
		show_migration_notice()

func show_modes() -> void:
	mode_controller.hub()

func show_shop() -> void:
	if store.release_city and profile.audience.group!="adult":
		mobile.privacy.parent_notice()
		return
	_new_page("shop")
	var screen=load("res://scripts/ui/shop_screen.gd").new()
	screen.app=self
	page.add_child(screen)

func show_factory() -> void:
	_new_page("factory")
	if CircuitBook.present(profile):
		var circuits=load("res://scripts/ui/city_hub.gd" if store.city else "res://scripts/ui/circuit_hub.gd").new()
		circuits.name="CircuitHub"
		circuits.app=self
		page.add_child(circuits)
		return
	if TrackPilot.active(profile):
		var track=load("res://scripts/ui/track_screen.gd").new()
		track.app=self
		page.add_child(track)
		return
	var hub=load("res://scripts/ui/factory_hub.gd").new()
	hub.app=self
	page.add_child(hub)

func show_customize(room_id: String="assembly") -> void:
	if CircuitBook.present(profile): return
	factory_room=room_id
	_new_page("customize")
	var screen=load("res://scripts/ui/factory_screen.gd").new()
	screen.app=self
	screen.room_id=room_id
	page.add_child(screen)

func confirm_cost(title: String,description: String,payment: String,cost: int,action: Callable) -> void:
	if page.has_node("Checkout"): return
	if current_screen=="game":
		game.router.cancel()
		game.input_enabled=false
	var shade=ColorRect.new()
	shade.name="Checkout"
	shade.color=Color("102635cd")
	shade.size=canvas.size
	shade.z_index=25
	page.add_child(shade)
	var base=FactoryMenus.panel(shade,Rect2(30,314,660,632),Color("fffaf0"))
	FactoryPalette.label(base,title,Rect2(20,28,620,90),34,FactoryPalette.INK,true)
	FactoryPalette.label(base,description,Rect2(32,130,596,180),26,FactoryPalette.MUTED,true)
	var missing=cost-int(profile.economy.wallet)
	if missing>0: payment+=" · "+t("short_b4",[missing])
	FactoryPalette.label(base,payment,Rect2(22,326,616,118),28,FactoryPalette.INK,true)
	FactoryButton.create(base,t("drop_trial"),Rect2(24,480,292,116),dismiss_cost)
	var accept=FactoryButton.create(base,t("confirm_b4"),Rect2(338,480,298,116),func():
		if not is_instance_valid(shade) or shade.get_parent()!=page or not shade.visible: return
		dismiss_cost()
		action.call(),true)
	accept.disabled=missing>0
	call_deferred("dump_layout")

func dismiss_cost() -> void:
	var overlay=page.get_node_or_null("Checkout")
	if overlay==null: return
	overlay.hide()
	page.remove_child(overlay)
	overlay.queue_free()
	if current_screen=="game" and is_instance_valid(game): game.input_enabled=true
	call_deferred("dump_layout")

func boost_cost(kind: String,offer: Dictionary) -> String:
	if offer.cost>0: return t("pay_now",[offer.cost])
	return t("use_stock",[FactoryProduction.stock(profile.economy,kind)])

func show_helper_notice() -> void:
	_new_page("helper_notice")
	text_at(t("helpers_changed_title"),Rect2(44,150,632,150),40,FactoryPalette.INK,true)
	text_at(t("helpers_changed_body",[int(profile.assists.migration_amount)]),Rect2(52,340,616,420),28,FactoryPalette.INK,true)
	text_at(t("diamonds_balance",[int(profile.assists.wallet)]),Rect2(44,810,632,80),34,FactoryPalette.INK,true)
	button(t("understood"),Rect2(60,940,600,112),func():
		var candidate=profile.duplicate(true)
		candidate.assists.notice_seen=true
		if _commit_profile(candidate): show_home(),true)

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
		if is_instance_valid(sound) and command.get("type","") in ["purchase","purchase_room_look"]: sound.play("upgrade")
		_set_save_status(false)
	else:
		if str(result.error)=="save_failed": _set_save_status(true)
	return result

func show_migration_notice() -> void:
	var panel=Panel.new()
	panel.position=Vector2(44,454)
	panel.size=Vector2(632,356)
	panel.z_index=20
	panel.add_theme_stylebox_override("panel",FactoryPalette.box(Color.WHITE,24,FactoryPalette.ACCENT,3))
	page.add_child(panel)
	FactoryPalette.label(panel,t("legacy_reward_title"),Rect2(24,20,584,48),28,FactoryPalette.INK,true)
	FactoryPalette.label(panel,t("legacy_reward_body",[int(profile.economy.legacy_grant)]),Rect2(28,76,576,132),23,FactoryPalette.MUTED,true)
	FactoryButton.create(panel,t("understood"),Rect2(84,226,464,108),func():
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
	while session.busy: await get_tree().process_frame
	settings_source=source
	_new_page("settings")
	FactoryMenus.settings(self,source)

func return_settings() -> void:
	if settings_source=="shop": show_shop()
	elif settings_source=="mode_pause":
		# Rebuild a covered page without resuming or regenerating the saved order.
		_new_page("mode_pause")
		mode_controller.make_cover(t("mode_paused"))
		load("res://scripts/ui/mode_menus.gd").pause(self,mode_controller,mode_controller.cover)
	elif settings_source=="pause": show_pause()
	else: show_home()

func show_pause() -> void:
	if session.mode!="campaign":
		mode_controller.pause()
		return
	if session.busy: return
	_new_page("pause")
	FactoryMenus.pause(self)

func _offer_training() -> bool:
	if not store.city or session.mode!="campaign" or session.busy or not session.state.get("produced",[]).is_empty(): return false
	if profile.completed.has(int(session.level.id)) or CityDiscovery.skills(session.level).is_empty(): return false
	var seen=profile.get("lessons",{}).duplicate()
	seen.merge(skip_until_reopen,true)
	if seen.size()>=2: return false
	seen.merge(CityDiscovery.mastered(levels,profile.completed),true)
	var pending=CityDiscovery.pending(session.level,seen,session.mode,true)
	if pending.is_empty(): return false
	_new_page("practice")
	var exercise=preload("res://scripts/ui/city_lesson.gd").new()
	exercise.name="Practice"
	exercise.kind=pending.front()
	exercise.en=locale.language=="en"
	exercise.updated.connect(func(): call_deferred("dump_layout"))
	exercise.closed.connect(_practice_closed.bind(exercise),CONNECT_ONE_SHOT)
	page.add_child(exercise)
	return true

func _practice_closed(kind:String,_success:bool,source):
	if current_screen!="practice" or not is_instance_valid(source) or source.get_parent()!=page: return
	var candidate=profile.duplicate(true)
	candidate.lessons[kind]=true
	var failed=not _commit_profile(candidate)
	if failed: skip_until_reopen[kind]=true
	show_game()
	if failed: _set_save_status(true)

func show_game() -> void:
	if not assists.prepare(): return
	session.undo_handler=assists.undo
	if assists.failed():
		assists.show_loss()
		return
	if _offer_training(): return
	_new_page("game")
	game=FactoryGameScreen.new()
	game.app=self
	game.session=session
	game.locale=locale
	game.sound=sound
	game.product_data=find_product(str(session.level.product))
	if session.mode!="campaign": mode_controller.configure_game(game)
	game.hint_delivery=assists.deliver_hint
	game.hint_lookup=assists.cached_hint
	game.stuck_query=assists.failed
	game.balance_query=func(): return FactoryBalance.visible_amount(self,true)
	game.rotations=assists.context().get("rotations",{}).duplicate()
	game.equipment=profile.economy.equipped.duplicate() if session.mode=="campaign" else {}
	game.premium_query=func(): return FactoryCommerce.effective_look(profile,"assembly")=="pastel_workshop"
	game.pause_requested.connect(show_pause)
	page.add_child(game)
	game.call_deferred("restore_paid_hint")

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
	FactoryAssists.sync(candidate,levels,"campaign")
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
	elif key=="text_size": candidate.settings[key]="large" if candidate.settings[key]=="normal" else "normal"
	elif key=="effects": candidate.settings[key]="low" if candidate.settings[key]=="standard" else "standard"
	elif key in ["music_volume","sfx_volume"]: candidate.settings[key]=fmod(roundf(float(candidate.settings[key])*4+1),5)/4.0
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
		candidate.assists.attempts.campaign.rotations=game.rotations.duplicate()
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
	game.animate_cut(before,after,recipe,anchor,rotation)
	await wait_action(token)
	session.release_animation(token)
	if is_instance_valid(game): game.finish_presentation(true)
	if session.closed:
		sound.play("complete")
		_new_page("result")
		FactoryMenus.result(self)
	elif assists.failed(): assists.show_loss()
	else:
		game.refresh()
		if OS.is_debug_build(): call_deferred("dump_layout")

func product_data_key() -> String:
	return str(find_product(str(session.level.product)).name_key)

func wait_action(token: int) -> void:
	while not session.action_ready(token): await get_tree().process_frame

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
