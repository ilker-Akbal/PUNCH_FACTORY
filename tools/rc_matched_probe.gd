extends Node
## Measurement-only autoload. Production rules, saves, animation and SDKs are unchanged.
const Trace=preload("res://phase6_perf_trace.gd")
var app
var base_profile: Dictionary
var kind=""
var begun=0
var previous=0
var samples: Array=[]
var starts: Array=[]
var calls: Array=[]
var inputs: Array=[]
var issues: Array=[]
var initial: Dictionary={}
var slot=0
var pending_hint=-1
var paid=false
var buttons: Dictionary={}

func _ready() -> void:
	set_process(false)
	call_deferred("prepare")

func prepare() -> void:
	app=get_tree().current_scene
	if app==null:
		await get_tree().process_frame
		prepare()
		return
	var envelope=JSON.parse_string(FileAccess.get_file_as_string("res://benchmark_profile.json"))
	var raw=JSON.parse_string(envelope.payload)
	assert(int(raw.schema_version)==SaveStore.SCHEMA_VERSION)
	base_profile=app.store._sanitize_profile(raw)
	paid=base_profile.has("assists")
	if not app._commit_profile(base_profile.duplicate(true)):
		push_error("PFM fixture commit failed")
		get_tree().quit(2)
		return
	app._apply_settings()
	app._new_page("measurement_menu")
	for i in range(3):
		var name=["control","common","helpers"][i]
		var button=app.button(name,Rect2(100,300+i*190,520,120),start_case.bind(name))
		button.disabled=name=="helpers" and not paid
		buttons[name]=button
	await get_tree().process_frame
	await get_tree().process_frame
	var positions={}
	for name in buttons:
		var button=buttons[name]
		var point=button.get_viewport().get_screen_transform()*button.get_global_transform_with_canvas()*(button.size/2)
		positions[name]=[point.x,point.y]
	print("PFM_READY:",JSON.stringify({"buttons":positions,"version":ProjectSettings.get_setting("application/config/version"),"schema":base_profile.schema_version}))

func sdk_state() -> Dictionary:
	return {"present":app.mobile.native!=null,"store":app.mobile.store_status,"ad":app.mobile.ad_status,"overlay":app.mobile.overlay,"privacy_required":app.mobile.privacy_required,"environment":app.mobile.config.get("environment","")}

func wallet() -> int:
	return int(app.profile.assists.wallet) if paid else -1

func state_key() -> String:
	return FactorySolver.state_key(app.session.state,app.session.level)

func start_case(selected: String) -> void:
	if not kind.is_empty(): return
	kind=selected
	assert(kind!="helpers" or paid)
	if not app._commit_profile(base_profile.duplicate(true)):
		push_error("PFM case fixture commit failed")
		get_tree().quit(2)
		return
	app._apply_settings()
	if kind=="control":
		app._new_page("control")
		FactoryPalette.label(app.page,"Static render control",Rect2(80,220,560,80),28)
	else: app.start_level(116)
	await get_tree().process_frame
	await get_tree().process_frame
	initial={"profile_sha256":JSON.stringify(app.profile,"",true).sha256_text(),"schema":app.profile.schema_version,"wallet":wallet(),"settings":app.profile.settings.duplicate(true),"sdk":sdk_state()}
	if kind!="control":
		initial.state=app.session.state.duplicate(true)
		initial.state_key=state_key()
		initial.level_signature=FactorySolver.context_key(app.session.level)
		initial.solution=app.session.level.solution.duplicate(true)
		assert(app.session.state.history.is_empty())
		assert(app.session.level.solution.size()==7)
	begun=Time.get_ticks_usec()
	Trace.reset(begun)
	print("PFM_START:",JSON.stringify({"kind":kind,"begun_ticks_us":begun,"unix_s":Time.get_unix_time_from_system()}))
	set_process(true)

func _process(_delta: float) -> void:
	var now=Time.get_ticks_usec()
	var elapsed=now-begun
	if elapsed>=10000000 and previous>0:
		samples.append((now-previous)/1000.0)
		starts.append(previous-begun)
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	previous=now if elapsed>=10000000 else 0
	if elapsed>=10000000 and app.mobile.overlay and not issues.has("native_overlay"): issues.append("native_overlay")
	if pending_hint>=0 and is_instance_valid(app.game) and not app.game.hinted_move.is_empty():
		var item=inputs[pending_hint]
		item.delivered_us=elapsed
		item.wallet_after=wallet()
		item.hint_move=app.game.hinted_move.duplicate(true)
		item.accepted=wallet()==int(item.wallet_before)-2 and not app.save_failed
		pending_hint=-1
	if elapsed>=40000000:
		set_process(false)
		Trace.active=false
		await report_case()
		return
	if kind=="control": return
	var count=24 if kind=="common" else 16
	var planned=11000000+slot*(1200000 if kind=="common" else 1600000)
	if slot>=count or elapsed<planned: return
	if pending_hint>=0:
		issues.append("hint_not_delivered_before_next_action")
		pending_hint=-1
	var item={"slot":slot,"scheduled_us":planned,"sent_us":elapsed,"accepted":false,"wallet_before":wallet(),"state_before":state_key(),"history_before":app.session.state.history.size()}
	var index=slot%8 if kind=="common" else slot%4
	if (kind=="common" and index==7) or (kind=="helpers" and index==3):
		item.action="restart_free"
		app.restart_level()
		item.accepted=app.current_screen=="game" and app.session.state.history.is_empty() and state_key()==initial.state_key and wallet()==item.wallet_before and not app.save_failed
	elif kind=="helpers" and index==0:
		item.action="paid_hint"
		if app.current_screen=="game" and not app.session.busy:
			app.game.request_hint()
			pending_hint=inputs.size()
	elif kind=="helpers" and index==2:
		item.action="paid_undo"
		item.accepted=app.assists.undo() and wallet()==int(item.wallet_before)-1 and state_key()==initial.state_key and not app.save_failed
	else:
		item.action="cut"
		var move=app.session.level.solution[index if kind=="common" else 0]
		item.move=move.duplicate(true)
		if app.current_screen=="game" and not app.session.busy:
			var game=app.game
			for i in range(game.cards.size()):
				if game.cards[i].recipe.id==move.recipe: game.select_card(i)
			game.rotations[move.recipe]=int(move.rotation)
			var revision=app.session.revision
			game._request(Vector2i(move.x,move.y))
			item.accepted=app.session.revision!=revision and app.session.state.history.size()==int(item.history_before)+1 and not app.save_failed
	item.wall_us=Time.get_ticks_usec()-now
	item.state_after=state_key()
	item.wallet_after=wallet()
	inputs.append(item)
	slot+=1

func emit_blob(name: String,value: Variant) -> void:
	var encoded=JSON.stringify(value)
	for offset in range(0,encoded.length(),600):
		print("PFM_PART:",name,":",offset,":",encoded.substr(offset,600))
		await get_tree().create_timer(.025).timeout
	print("PFM_END:",name,":",encoded.length())

func report_case() -> void:
	var sorted=samples.duplicate();sorted.sort()
	var total=0.0
	for value in samples: total+=value
	for item in inputs:
		if not item.accepted: issues.append("rejected_slot_"+str(item.slot))
	if kind!="control" and inputs.size()!=(24 if kind=="common" else 16): issues.append("missing_inputs")
	if kind=="helpers" and wallet()!=int(initial.wallet)-12: issues.append("wrong_total_price")
	calls.sort()
	var metrics={"scenario":kind,"version":ProjectSettings.get_setting("application/config/version"),"engine":Engine.get_version_info().string,"engine_debug_build":OS.is_debug_build(),
		"pixels":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],"density_dpi":DisplayServer.screen_get_dpi(),"refresh_hz":DisplayServer.screen_get_refresh_rate(),"vsync_mode":DisplayServer.window_get_vsync_mode(),"engine_max_fps":Engine.max_fps,
		"renderer":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"settings":app.profile.settings,"sdk_end":sdk_state(),"initial":initial,
		"warmup_seconds":10,"sampling_seconds":total/1000.0,"frames":samples.size(),"average_fps":samples.size()*1000.0/total,"median_ms":sorted[sorted.size()/2],"p95_ms":sorted[ceili(sorted.size()*.95)-1],"p99_ms":sorted[ceili(sorted.size()*.99)-1],"draw_calls_median":calls[calls.size()/2],
		"final_wallet":wallet(),"final_profile_sha256":JSON.stringify(app.profile,"",true).sha256_text(),"valid":issues.is_empty(),"issues":issues,"trace_truncated":Trace.truncated,
		"measurement":"Monotonic process-start frame intervals, not GPU/presentation time. Input is injected into production UI methods, not native input latency. Nested spans are elapsed wall time and must not be summed.",
		"control_scope":"Main scene with grid/static label, sound mixer/music, mode tick, RC2 loss tick and real mobile SDK services; not an empty application. Only measurement autoload added; no factory prewarm."}
	await emit_blob("metrics",metrics)
	await emit_blob("inputs",inputs)
	await emit_blob("events",Trace.events)
	await emit_blob("frame_starts_us",starts)
	await emit_blob("intervals_ms",samples)
	print("PFM_DONE")
