class_name FactoryAssistController
extends RefCounted
var app
var busy=false
var last_undo_ms=-1000
var now_provider: Callable
var loss_timer: Label
var loss_key=""
var search: FactoryRescueSearch
var offer: Dictionary={}
var rescue_button: FactoryButton
var rescue_note: Label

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

func account_source(kind:String,key:String)->String:
	if not app.mobile or not app.mobile.privacy:return ""
	return app.mobile.privacy.helper_source(kind,key)

func online_helper(request:Dictionary,source:String,callback:Callable):
	var kind=request.type
	var action={"helper":kind,"fund":source,"binding":request.operation.sha256_text()}
	var price=app.t(kind+"_cost") if source=="diamonds" else app.t(kind)+" × 1"
	app.mobile.privacy.confirm_online(request.operation,action,app.t(kind),price,callback)

func undo() -> bool:
	var now=int(now_provider.call()) if now_provider.is_valid() else Time.get_ticks_msec()
	if now-last_undo_ms<350 or not allowed("undo"): return false
	last_undo_ms=now
	var request=command("undo")
	if request.is_empty() or app.session.state.history.is_empty():return false
	var source=account_source("undo",request.operation)
	if source!="":
		online_helper(request,source,_apply_undo.bind(request))
		return false
	if app.mobile and app.mobile.privacy and app.mobile.privacy.ad_helper("undo"):return false
	return _apply_undo("",request)

func _apply_undo(online:String,request:Dictionary)->bool:
	if online!="" and (not allowed("undo") or request!=command("undo")):return false
	busy=true
	var result: Dictionary=app.transactions.assist(app.profile,request,online)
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
	request.free_only=answer.get("free_only",false)
	request.status=answer.get("status","")
	request.path=answer.get("path",[])
	if request.is_empty() or not request.has("operation"):return {"ok":false,"error":"stale_helper"}
	var online=answer.get("confirmed_cost","")
	var source=account_source("hint",request.operation)
	if online=="" and source!="" and not request.free_only and cached_hint().is_empty() and request.status=="SOLVED" and FactoryAssists.proof_valid(app.session.state,app.session.level,request.path):
		var owner=app.game
		var deliver=func(id):
			if is_instance_valid(owner) and owner==app.game:
				var confirmed=answer.duplicate(true)
				confirmed.confirmed_cost=id
				owner._hint_result(confirmed,revision,key)
		online_helper(request,source,deliver)
		return {"ok":false,"error":"pending"}
	if source=="" and online=="" and cached_hint().is_empty() and app.mobile and app.mobile.privacy and app.mobile.privacy.ad_helper("hint"):
		return {"ok":false,"error":"pending"}
	if online!="" and app.profile.commerce.get("outbox",{}).get("id")!=online:return {"ok":false,"error":"stale_helper"}
	busy=true
	var result: Dictionary=app.transactions.assist(app.profile,request,online)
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
	cancel_search()
	loss_key=key
	app._new_page("loss")
	app.text_at(app.t("loss_title"),Rect2(44,16,632,104),40,FactoryPalette.INK,true)
	app.text_at(app.t("loss_reason"),Rect2(60,128,600,120),25,FactoryPalette.MUTED,true)
	var total=0
	for recipe in app.session.level.recipes: total+=int(recipe.quantity)
	app.text_at(app.t("loss_target",[app.t(str(app.product_data_key())),app.session.state.produced.size(),total]),Rect2(60,250,600,110),26,FactoryPalette.INK,true)
	app.text_at(balance(),Rect2(44,368,632,64),30,FactoryPalette.INK,true)
	loss_timer=app.text_at(app.mode_controller.hud() if app.session.mode=="rush" else "",Rect2(44,438,632,76),26,FactoryPalette.INK,true)
	var pilot=app.session.mode=="campaign" and TrackPilot.isolated(app.profile)
	var free=pilot and TrackPilot.remaining(app.profile,"undo")>0
	var online=account_source("undo",command("undo").get("operation",""))!=""
	var reason=error
	if reason.is_empty():
		if app.session.state.history.is_empty(): reason="nothing_to_undo"
		elif not online and not free and int(app.profile.assists.wallet)<1: reason="not_enough_diamonds"
	app.text_at(app.t(reason) if not reason.is_empty() else app.t("loss_undo_note"),Rect2(52,520,616,110),23,FactoryPalette.MUTED,true)
	var caption=app.t("undo")+" · "+app.t("pilot_free") if free else app.t("loss_undo")
	if free and CircuitBook.present(app.profile):
		caption=app.t("undo")+" · "+("Free × " if app.locale.language=="en" else "Ücretsiz × ")+str(TrackPilot.remaining(app.profile,"undo"))
	var undo_button=app.button(caption,Rect2(60,768 if pilot else 640,600,108),undo,not pilot)
	undo_button.disabled=app.session.state.history.is_empty() or (not online and not free and int(app.profile.assists.wallet)<1)
	var restart_y=640 if pilot else (1010 if app.session.mode=="campaign" else 786)
	app.button(app.t("restart_free"),Rect2(60,restart_y,600,108),app.restart_level,pilot)
	app.button(app.t("levels" if app.session.mode=="campaign" else "mode_back"),Rect2(60,1138 if app.session.mode=="campaign" else 922,600,108),leave)
	if app.session.mode=="rush": app.button(app.t("pause"),Rect2(60,1146,600,108),app.show_pause)

	if app.session.mode=="campaign" and TrackPilot.legacy(app.profile,"rescue"):
		rescue_note=app.text_at("",Rect2(40,882 if pilot else 756,640,112),23,FactoryPalette.INK,true)
		search=FactoryRescueSearch.new(app.profile,app.session.level)

func cancel_search() -> void:
	if search: search.cancel()
	search=null
	offer={}

func _rescue_ready() -> void:
	offer=FactoryProduction.quote(app.profile,"rescue",true)
	if offer.is_empty(): return
	rescue_note.text=app.t("rescue_result",[search.steps,search.cursor.produced.size()])
	var price=app.boost_cost("rescue",offer)
	var shortfall=offer.cost-app.profile.economy.wallet
	if shortfall>0: price+=" · "+app.t("short_b4",[shortfall])
	var pilot=TrackPilot.isolated(app.profile)
	rescue_button=app.button(app.t("pilot_legacy_rescue" if pilot else "rescue")+" · "+price,Rect2(60,1000 if pilot else 876,600,112),_ask_rescue,not pilot)
	rescue_button.disabled=shortfall>0
	app.call_deferred("dump_layout")

func _ask_rescue() -> void:
	if search and search.status=="READY" and allowed("rescue"):
		app.confirm_cost(app.t("rescue"),rescue_note.text,app.boost_cost("rescue",offer),offer.cost,_apply_rescue.bind(offer))

func _apply_rescue(intent: Dictionary) -> void:
	if not allowed("rescue") or app.current_screen!="loss" or app.profile.active!=app.session.state: return
	busy=true
	var result=app.transactions.rescue(app.profile,intent,search)
	busy=false
	if not result.ok:
		error_message(result.error)
		return
	app.profile=result.profile
	app._set_save_status(false)
	cancel_search()
	app.continue_game()

func leave() -> void:
	if app.session.mode=="campaign": app.show_levels()
	else: app.mode_controller.leave()

func tick_loss() -> void:
	if search:
		if app.current_screen!="loss" or search.source!=FactoryProduction.access(app.profile):
			cancel_search()
		elif search.status=="SEARCHING" and search.step()=="READY":
			_rescue_ready()
	if app.current_screen=="loss" and app.session.mode=="rush" and is_instance_valid(loss_timer): loss_timer.text=app.mode_controller.hud()
