extends Node
## One measurement APK changes only the effects setting between matched cases.
const Trace=preload("res://tools/phase6_perf_trace.gd")
var app
var base_profile: Dictionary
var cases: Array=[]
var case_index=-1
var begun=0
var previous=0
var samples: Array=[]
var input_log: Array=[]
var sample_starts: Array=[]
var calls: Array=[]
var slot_index=0
var accepted=0
var case_config: Dictionary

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
	base_profile=app.store._sanitize_profile(JSON.parse_string(envelope.payload))
	cases=[{"name":"control-before","kind":"control","effects":"standard"},
		{"name":"factory-standard","kind":"factory","effects":"standard"},
		{"name":"factory-low","kind":"factory","effects":"low"},
		{"name":"control-after","kind":"control","effects":"standard"}]
	if ProjectSettings.get_setting("benchmark/study","targeted")=="final":
		cases.insert(1,{"name":"puzzle","kind":"puzzle","effects":"standard"})
		cases.insert(4,{"name":"factory-room-looks","kind":"factory","effects":"standard","room_looks":true})
		cases.insert(5,{"name":"rush","kind":"rush","effects":"standard"})
	start_case()

func start_case() -> void:
	case_index+=1
	if case_index>=cases.size():
		print("PF6_DONE")
		set_process(false)
		app.show_home()
		return
	case_config=cases[case_index]
	var candidate=base_profile.duplicate(true)
	candidate.settings.effects=case_config.effects
	# Only the appearance experiment changes equipped room looks; ownership and
	# wallet are identical in every case and supplied by a valid earned profile.
	if candidate.economy.has("room_looks_equipped"):
		for room_id in candidate.economy.room_looks_equipped:
			candidate.economy.room_looks_equipped[room_id]=""
		if case_config.get("room_looks",false):
			for look in FactoryEconomy.catalog().room_looks:
				candidate.economy.room_looks_equipped[look.room]=look.id
	if not app._commit_profile(candidate):
		push_error("PF6 initial profile commit failed")
		get_tree().quit(2)
		return
	app._apply_settings()
	if case_config.kind=="control":
		app._new_page("control")
		FactoryPalette.label(app.page,"Static render control",Rect2(80,220,560,80),28)
	elif case_config.kind=="factory": app.show_customize("assembly")
	elif case_config.kind=="puzzle": app.start_level(116)
	else:
		var outcome=app.transactions.mode(app.profile,{"type":"start","mode":"rush","run_id":"phase6-fixed-run","seed":"phase5-fixed-sequence","replace":true})
		if not outcome.ok:
			push_error("PF6 Rush setup failed")
			get_tree().quit(2)
			return
		app.profile=outcome.profile
		app.mode_controller.selected="rush"
		app.mode_controller.clock.configure(90000)
		app.mode_controller.finishing=false
		app.mode_controller.load_game()
		app.mode_controller.clock.start()
	samples=[];sample_starts=[];input_log=[];calls=[]
	slot_index=0;accepted=0;previous=0
	begun=Time.get_ticks_usec()
	Trace.reset(begun)
	print("PF6_START:",case_config.name)
	set_process(true)

func _process(_delta: float) -> void:
	var now=Time.get_ticks_usec()
	var elapsed=now-begun
	if elapsed>=10000000 and previous>0:
		samples.append((now-previous)/1000.0)
		sample_starts.append(previous-begun)
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	previous=now if elapsed>=10000000 else 0
	if elapsed>=40000000:
		set_process(false)
		Trace.active=false
		if case_config.kind=="rush": app.mode_controller.pause()
		await report_case()
		await get_tree().create_timer(1.0).timeout
		start_case()
		return
	var planned=800000+slot_index*1100000
	if elapsed<planned or case_config.kind=="control": return
	var sent={"scheduled_us":planned,"sent_us":elapsed,"slot":slot_index,"accepted":false,"action":""}
	slot_index+=1
	if case_config.kind=="factory":
		var room_id=["assembly","showroom","shipping"][int(sent.slot)%3]
		sent.action="show_customize";sent.room=room_id
		app.show_customize(room_id)
		sent.accepted=app.current_screen=="customize" and app.factory_room==room_id
	elif app.session.busy:
		sent.action="cut_attempt";sent.reason="busy"
	elif app.current_screen!="game":
		sent.action="restart_puzzle"
		if case_config.kind=="puzzle": app.start_level(116);sent.accepted=true
	else:
		var level: Dictionary=app.session.level
		var index=app.session.state.history.size()
		if index<level.solution.size():
			var move: Dictionary=level.solution[index]
			var game=app.game
			sent.move=move.duplicate(true)
			sent.level_signature=FactorySolver.context_key(level)
			sent.history_index=index
			sent.order_index=app.profile.modes.rush.get("order_index",0) if case_config.kind=="rush" else 0
			for i in range(game.cards.size()):
				if game.cards[i].recipe.id==move.recipe: game.select_card(i)
			game.rotations[move.recipe]=int(move.rotation)
			var revision=app.session.revision
			if int(sent.slot)%5==0:
				sent.action="hint"
				game.request_hint()
				sent.accepted=true
			elif int(sent.slot)%3==0:
				sent.action="drag_cut"
				var point: Vector2=game.cards[game.selected_index].position+game.cards[game.selected_index].size/2
				var target: Vector2=game.router.board_rect.position+Vector2(float(move.x)+.5,float(move.y)+.5)*(game.router.board_rect.size/6)
				var press=InputEventMouseButton.new()
				press.button_index=MOUSE_BUTTON_LEFT;press.pressed=true
				game.router.feed(press,point)
				game.router.feed(InputEventMouseMotion.new(),target)
				press.pressed=false;game.router.feed(press,target)
			else:
				sent.action="tap_cut"
				game._request(Vector2i(move.x,move.y))
			if sent.action in ["drag_cut","tap_cut"]:
				sent.accepted=app.session.revision!=revision
				if sent.accepted: accepted+=1
	input_log.append(sent)

func emit_blob(kind: String,value: Variant) -> void:
	var encoded=JSON.stringify(value)
	for offset in range(0,encoded.length(),600):
		print("PF6_PART:",case_index,":",kind,":",offset,":",encoded.substr(offset,600))
		# Android dropped the tail of a large synchronous log burst in a retained
		# run. Pace transport only AFTER sampling and tracing have stopped.
		await get_tree().create_timer(0.025).timeout
	print("PF6_END:",case_index,":",kind,":",encoded.length())

func report_case() -> void:
	var sorted=samples.duplicate();sorted.sort()
	var total=0.0
	var over33=0;var over50=0
	for value in samples:
		total+=value
		if value>33.3: over33+=1
		if value>50: over50+=1
	calls.sort()
	var mode=DisplayServer.window_get_vsync_mode()
	var vsync_names={0:"disabled",1:"enabled",2:"adaptive",3:"mailbox"}
	var metrics={"scenario":case_config.name,"kind":case_config.kind,"effects":case_config.effects,
		"settings":app.profile.settings,"room_looks":app.profile.economy.get("room_looks_equipped",{}),
		"version":ProjectSettings.get_setting("application/config/version"),"engine":Engine.get_version_info().string,
		"renderer":ProjectSettings.get_setting("rendering/renderer/rendering_method"),"engine_debug_build":OS.is_debug_build(),
		"vsync":{"value":mode,"meaning":vsync_names.get(mode,"unknown")},
		"fps_limit":{"value":Engine.max_fps,"meaning":"unlimited engine cap; display VSync still applies" if Engine.max_fps==0 else "frames per second"},
		"pixels":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],"density_dpi":DisplayServer.screen_get_dpi(),
		"warmup_seconds":10,"sampling_seconds":total/1000.0,"frames":samples.size(),"average_fps":samples.size()*1000.0/total,
		"median_ms":sorted[sorted.size()/2],"p95_ms":sorted[ceili(sorted.size()*.95)-1],"p99_ms":sorted[ceili(sorted.size()*.99)-1],
		"over_33_3ms":over33,"over_50ms":over50,"accepted_cuts":accepted,"sent_inputs":input_log.size(),
		"draw_calls_median":calls[calls.size()/2],"trace_truncated":Trace.truncated,
		"post_window_log_pacing_ms":25,
		"cpu_execution_ms":null,"gpu_ms":null,"presentation_ms":null,
		"measurement":"monotonic engine process-start frame intervals; traced calls are elapsed wall time, not CPU execution or GPU time"}
	await emit_blob("metrics",metrics)
	await emit_blob("inputs",input_log)
	await emit_blob("events",Trace.events)
	await emit_blob("frame_starts_us",sample_starts)
	await emit_blob("intervals_ms",samples)
