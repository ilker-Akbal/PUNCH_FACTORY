class_name FactoryAssistController
extends RefCounted
var app
var busy=false
var last_undo_ms=-1000
var now_provider: Callable
var loss_timer: Label
var loss_key=""

func _init(owner) -> void:
	app=owner

func prepare() -> bool:
	var candidate=app.profile.duplicate(true)
	FactoryAssists.sync(candidate,app.levels)
	return candidate==app.profile or app._commit_profile(candidate)

func context() -> Dictionary:
	return app.profile.assists.attempts.get(app.session.mode,{})

func failed() -> bool:
	return bool(context().get("failed",false))

func balance() -> String:
	return app.t("diamonds_balance",[int(app.profile.assists.wallet)])

func allowed(action: String) -> bool:
	if busy or app.session.busy or app.session.closed or app.current_screen not in ["game","loss"]: return false
	if app.mobile!=null and app.mobile.overlay: return false
	if app.session.mode!="campaign": return app.mode_controller.guard(action)
	return not app.profile.active.is_empty()

func command(kind: String) -> Dictionary:
	var ctx=context()
	if ctx.is_empty(): return {}
	var key=FactorySolver.state_key(app.session.state,app.session.level)
	var data={"type":kind,"mode":app.session.mode,"attempt":ctx.id,"serial":ctx.serial,"state_key":key,
		"operation":ctx.id+(":hint:"+key if kind=="hint" else ":undo:"+str(ctx.serial))}
	if app.session.mode=="rush": data.remaining_ms=app.mode_controller.accepted_ms
	return data

func error_message(error: String) -> void:
	app._set_save_status(error=="save_failed")
	if app.current_screen=="loss": show_loss(error)
	elif is_instance_valid(app.game):
		app.game.hint_feedback="save_error" if error=="save_failed" else error
		app.game.refresh()

func undo() -> bool:
	var now=int(now_provider.call()) if now_provider.is_valid() else Time.get_ticks_msec()
	if now-last_undo_ms<350 or not allowed("undo"): return false
	last_undo_ms=now
	var request=command("undo")
	busy=true
	var result: Dictionary=app.transactions.assist(app.profile,request)
	busy=false
	if not result.ok:
		error_message(str(result.error))
		return false
	app.profile=result.profile
	app.session.state=FactoryAssists.state(app.profile,app.session.mode).duplicate(true)
	app.session.revision+=1
	app._set_save_status(false)
	if app.session.mode!="campaign" and is_instance_valid(app.game): app.game.mode_label.text=app.mode_controller.hud()
	if is_instance_valid(app.game): app.game.cancel_interaction()
	if app.current_screen=="loss": app.show_game()
	elif is_instance_valid(app.game): app.game.refresh()
	return true

func cached_hint() -> Dictionary:
	if not allowed("hint"): return {}
	return FactoryAssists.paid_hint(app.profile,app.session.mode,app.levels)

func deliver_hint(answer: Dictionary,revision: int,key: String) -> Dictionary:
	if app.current_screen!="game" or not allowed("hint") or revision!=app.session.revision or key!=FactorySolver.state_key(app.session.state,app.session.level):
		return {"ok":false,"error":"stale_helper"}
	var request=command("hint")
	request.status=answer.get("status","")
	request.path=answer.get("path",[])
	busy=true
	var result: Dictionary=app.transactions.assist(app.profile,request)
	busy=false
	if result.ok:
		app.profile=result.profile
		app._set_save_status(false)
		if app.session.mode!="campaign" and is_instance_valid(app.game): app.game.mode_label.text=app.mode_controller.hud()
	else: error_message(str(result.error))
	return result

func show_loss(error: String="") -> void:
	var key=JSON.stringify([context(),app.profile.assists.wallet],"",true)
	if app.current_screen=="loss" and error.is_empty() and key==loss_key: return
	loss_key=key
	app._new_page("loss")
	app.text_at(app.t("loss_title"),Rect2(44,42,632,144),46,FactoryPalette.INK,true)
	app.text_at(app.t("loss_reason"),Rect2(60,192,600,138),27,FactoryPalette.MUTED,true)
	var total=0
	for recipe in app.session.level.recipes: total+=int(recipe.quantity)
	app.text_at(app.t("loss_target",[app.t(str(app.product_data_key())),app.session.state.produced.size(),total]),Rect2(60,340,600,112),28,FactoryPalette.INK,true)
	app.text_at(balance(),Rect2(44,470,632,64),32,FactoryPalette.INK,true)
	loss_timer=app.text_at(app.mode_controller.hud() if app.session.mode=="rush" else "",Rect2(44,544,632,76),26,FactoryPalette.INK,true)
	var reason=error
	if reason.is_empty():
		if app.session.state.history.is_empty(): reason="nothing_to_undo"
		elif int(app.profile.assists.wallet)<1: reason="not_enough_diamonds"
	app.text_at(app.t(reason) if not reason.is_empty() else app.t("loss_undo_note"),Rect2(52,632,616,125),24,FactoryPalette.MUTED,true)
	var undo_button=app.button(app.t("loss_undo"),Rect2(60,771,600,108),undo,true)
	undo_button.disabled=app.session.state.history.is_empty() or int(app.profile.assists.wallet)<1
	app.button(app.t("restart_free"),Rect2(60,896,600,108),app.restart_level)
	app.button(app.t("levels" if app.session.mode=="campaign" else "mode_back"),Rect2(60,1021,600,108),leave)
	if app.session.mode=="rush": app.button(app.t("pause"),Rect2(60,1146,600,108),app.show_pause)

func leave() -> void:
	if app.session.mode=="campaign": app.show_levels()
	else: app.mode_controller.leave()

func tick_loss() -> void:
	if app.current_screen=="loss" and app.session.mode=="rush" and is_instance_valid(loss_timer): loss_timer.text=app.mode_controller.hud()
