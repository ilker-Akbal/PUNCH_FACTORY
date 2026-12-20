class_name FactoryModeController
extends RefCounted

const Modes = preload("res://scripts/core/mode_rules.gd")
const Clock = preload("res://scripts/services/rush_clock.gd")
const Menus = preload("res://scripts/ui/mode_menus.gd")
var app
var clock = Clock.new()
var now_provider: Callable
var utc_provider: Callable
var selected: String = "daily"
var accepted_ms: int = 0
var loading: bool = false
var pause_pending: bool = false
var finishing: bool = false
var cover: Panel
var last_event: Dictionary = {}
var hud_tenth := -1
var hud_score := -1
var hud_assisted := false
var warning_second: int = -1

func _init(owner) -> void:
	app=owner

func today() -> String:
	var seconds=int(utc_provider.call()) if utc_provider.is_valid() else int(Time.get_unix_time_from_system())
	return Modes.utc_day(seconds)

func countdown() -> String:
	var seconds=int(utc_provider.call()) if utc_provider.is_valid() else int(Time.get_unix_time_from_system())
	var left=86400-posmod(seconds,86400)
	return "%02d:%02d:%02d" % [left/3600,(left%3600)/60,left%60]

func run_data() -> Dictionary:
	return app.profile.modes.get(selected,{})

func in_game() -> bool:
	return app.session.mode!="campaign" and app.current_screen in ["game","loss","mode_pause","mode_loading"]

func dispatch(kind: String, extras: Dictionary={}) -> Dictionary:
	var run=run_data()
	if run.is_empty(): return {"ok":false,"error":"no_run"}
	var command={"type":kind,"mode":selected,"run_id":run.run_id,"order_index":run.order_index}
	command.merge(extras,true)
	if kind=="cut" and is_instance_valid(app.game): command.rotations=app.game.rotations.duplicate()
	var result: Dictionary=app.transactions.mode(app.profile,command)
	if result.ok:
		app.profile=result.profile
		app._set_save_status(false)
		if app.current_screen=="game" and is_instance_valid(app.game) and is_instance_valid(app.game.mode_label):
			app.game.mode_label.text=hud()
	else:
		if result.error=="save_failed": app._set_save_status(true)
	return result

func hub() -> void:
	clock.pause()
	app._new_page("modes")
	Menus.hub(app,self)

func open(mode: String) -> void:
	if not Modes.unlocked(app.profile): return
	selected=mode
	app._new_page("mode_detail")
	Menus.detail(app,self)

func start(retry: bool=false, replace: bool=false) -> void:
	if not Modes.unlocked(app.profile): return
	var previous=run_data()
	var identity=Crypto.new().generate_random_bytes(16).hex_encode()
	var seed=str(previous.seed) if retry and not previous.is_empty() else identity
	var command={"type":"start","mode":selected,"run_id":identity,"seed":seed,"day":today(),"replace":replace}
	if retry and not previous.is_empty(): command.content_version=str(previous.content_version)
	var result: Dictionary=app.transactions.mode(app.profile,command)
	if not result.ok:
		if result.error=="save_failed": app._set_save_status(true)
		return
	app.profile=result.profile
	app._set_save_status(false)
	last_event={}
	warning_second=-1
	app.sound.play("mode_start")
	finishing=false
	if selected=="rush": clock.configure(int(run_data().remaining_ms),now_provider)
	load_game()
	if selected=="rush": clock.start()

func resume() -> void:
	if loading or app.current_screen in ["game","loss"]: return
	while app.session.busy: await app.get_tree().process_frame
	if app.current_screen in ["game","loss"]: return
	var run=run_data()
	if run.is_empty() or run.status not in ["ACTIVE","PAUSED"]: return
	if run.status=="PAUSED" and not dispatch("resume").ok: return
	if selected=="rush": clock.configure(int(run_data().remaining_ms),now_provider)
	finishing=false
	load_game()
	if selected=="rush": clock.resume()

func load_game() -> void:
	var run=run_data()
	app.session.setup(run.level,run.active,selected)
	app.session.action_guard=guard
	app.show_game()

func configure_game(game: FactoryGameScreen) -> void:
	var run=run_data()
	game.mode_heading=app.t("helper_order_short",[app.t("mode_short_"+selected),int(run.order_index)])
	game.mode_status=hud()
	game.hint_display_guard=show_hint

func hud() -> String:
	var run=run_data()
	if run.is_empty(): return ""
	if selected=="rush":
		return app.t("rush_hud",["%.1f"%(clock.checkpoint()/1000.0),int(run.score),app.t("mode_helped" if run.assisted else "mode_clean")])
	if selected=="endless": return app.t("endless_hud",[int(run.total_completed),int(run.clean_streak),app.t("mode_helped" if run.order_assisted else "mode_clean")])
	return app.t("daily_hud")

func tick() -> void:
	if not in_game() or selected!="rush" or loading: return
	if app.current_screen in ["game","loss"]:
		var remaining=clock.checkpoint()
		var run=run_data()
		var tenth=int(remaining)/100
		if tenth!=hud_tenth or int(run.score)!=hud_score or run.assisted!=hud_assisted:
			hud_tenth=tenth
			hud_score=int(run.score)
			hud_assisted=run.assisted
			if is_instance_valid(app.game) and is_instance_valid(app.game.mode_label): app.game.mode_label.text=hud()
		var second=ceili(remaining/1000.0)
		if second>0 and second<=10 and second!=warning_second:
			warning_second=second
			app.sound.play("warning")
		if remaining<=0 and not finishing: expire()

func guard(_action: String) -> bool:
	if app.current_screen not in ["game","loss"] or loading or finishing or run_data().get("status","")!="ACTIVE": return false
	if app.current_screen=="loss" and _action not in ["undo","restart"]: return false
	if selected!="rush": return true
	accepted_ms=clock.checkpoint()
	if accepted_ms>0 and clock.is_running(): return true
	call_deferred("expire")
	return false

func show_hint() -> bool:
	if not guard("hint"): return false
	var extras={"status":"SOLVED"}
	if selected=="rush": extras.remaining_ms=accepted_ms
	return bool(dispatch("hint",extras).ok)

func changed() -> void:
	var extras={}
	if selected=="rush": extras.remaining_ms=accepted_ms
	var result=dispatch("undo",extras)
	app.session.state=run_data().active.duplicate(true)
	if not result.ok: app.session.revision+=1

func restart_paused() -> void:
	if app.current_screen!="mode_pause" or loading or finishing: return
	while app.session.busy: await app.get_tree().process_frame
	if app.current_screen!="mode_pause" or run_data().get("status")!="PAUSED": return
	if dispatch("restart_paused").ok: resume()

func restart() -> void:
	if app.session.busy or not guard("restart"): return
	var extras={}
	if selected=="rush": extras.remaining_ms=accepted_ms
	if dispatch("restart",extras).ok: load_game()

func cut(before: Dictionary, after: Dictionary, recipe: String, anchor: Vector2i, rotation: int) -> void:
	var token=int(app.session.revision)
	var old_game=app.game
	var extras={"recipe":recipe,"x":anchor.x,"y":anchor.y,"rotation":rotation}
	if selected=="rush": extras.remaining_ms=accepted_ms
	# The generator performs bounded witness replay only. Its loading interval
	# is opaque and input-blocked; the following press/fall/assembly is timed.
	if FactoryRules.is_complete(after):
		loading=true
		old_game.input_enabled=false
		make_cover(app.t("mode_loading"))
		if selected=="rush": clock.begin_loading()
		await app.get_tree().process_frame
	var result=dispatch("cut",extras)
	if loading:
		if selected=="rush": clock.end_loading()
		loading=false
		remove_cover()
		old_game.input_enabled=true
	if not result.ok:
		app.session.state=before.duplicate(true)
		app.session.busy=false
		app.session.closed=false
		app.session.revision+=1
		old_game.refresh()
		old_game.status_label.text=app.t("save_error")
		if pause_pending: pause_pending=false; pause()
		return
	last_event=result.event
	if pause_pending:
		pause_pending=false
		pause()
	old_game.animate_cut(before,after,recipe,anchor,rotation)
	await app.wait_action(token)
	app.session.release_animation(token)
	if is_instance_valid(old_game): old_game.finish_presentation(true)
	if app.current_screen=="mode_pause": return
	if run_data().status in ["COMPLETE","FINISHED","INTERRUPTED"]:
		show_result()
	elif finishing:
		return
	elif bool(result.event.get("order_completed",false)):
		app.sound.play("complete")
		load_game()
	elif app.assists.failed(): app.assists.show_loss()
	else: old_game.refresh()

func make_cover(caption: String) -> void:
	remove_cover()
	cover=Panel.new()
	cover.size=Vector2(720,1280)
	cover.z_index=30
	cover.mouse_filter=Control.MOUSE_FILTER_STOP
	cover.add_theme_stylebox_override("panel",FactoryPalette.box(FactoryPalette.PAPER,0))
	app.page.add_child(cover)
	FactoryPalette.label(cover,caption,Rect2(44,184,632,120),40,FactoryPalette.INK,true)
	if is_instance_valid(app.game):
		app.game.input_enabled=false
		app.game.cancel_hint()
		app.game.router.cancel()

func remove_cover() -> void:
	if is_instance_valid(cover):
		cover.get_parent().remove_child(cover)
		cover.queue_free()
	cover=null

func pause() -> void:
	if not in_game(): return
	if loading:
		pause_pending=true
		if selected=="rush": clock.pause()
		return
	if run_data().status not in ["ACTIVE","PAUSED"]:
		if not app.session.busy: show_result()
		return
	var extras={}
	if selected=="rush": extras.remaining_ms=clock.pause()
	make_cover(app.t("mode_paused"))
	app.current_screen="mode_pause"
	for child in app.page.get_children():
		if child is CanvasItem and child!=cover: child.hide()
	app.sound.suspend(true)
	var saved=dispatch("pause",extras)
	if not saved.ok:
		FactoryButton.create(cover,app.t("mode_save_retry"),Rect2(84,610,552,88),pause,true)
		return
	Menus.pause(app,self,cover)
	app.dump_layout()

func leave(destination: String="modes") -> void:
	while app.session.busy: await app.get_tree().process_frame
	if run_data().status=="ACTIVE":
		pause()
		if run_data().status=="ACTIVE": return
	clock.pause()
	if destination=="home": app.show_home()
	else: hub()

func finish() -> void:
	if loading: return
	while app.session.busy: await app.get_tree().process_frame
	var extras={}
	if selected=="rush": extras.remaining_ms=clock.pause() if in_game() else int(run_data().remaining_ms)
	if dispatch("finish",extras).ok: show_result()

func expire() -> void:
	if selected!="rush" or finishing or loading or run_data().is_empty(): return
	if run_data().status!="ACTIVE": return
	finishing=true
	clock.pause()
	var result=dispatch("expire",{"remaining_ms":0})
	if not result.ok:
		make_cover(app.t("save_error"))
		FactoryButton.create(cover,app.t("mode_save_retry"),Rect2(84,610,552,88),func(): finishing=false; expire(),true)
		return
	if app.session.busy:
		make_cover(app.t("mode_finished"))
	else: show_result()

func show_result() -> void:
	clock.pause()
	app._new_page("mode_result")
	app.sound.play("mode_result")
	Menus.result(app,self)

func abandon_daily() -> void:
	app._new_page("mode_confirm")
	app.text_at(app.t("daily_abandon",[str(run_data().day)]),Rect2(60,320,600,180),30,FactoryPalette.INK,true)
	app.button(app.t("confirm"),Rect2(84,610,552,88),func(): start(false,true),true)
	app.button(app.t("cancel"),Rect2(84,722,552,78),func(): open("daily"))
