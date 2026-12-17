extends Node
## Injected only into isolated measurement exports, never player packages.
var app
var names=["puzzle","factory","rush"]
var case_index=-1
var begun=0
var previous=0
var next_action=0
var samples: Array=[]
var action_index=0
var accepted=0
var draw_calls: Array=[]
var low_effects=false
var action_costs: Array=[]
var process_monitor: Array=[]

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
	var profile=app.store._sanitize_profile(JSON.parse_string(envelope.payload))
	# Release exports remove assert expressions; setup must have no assert-only side effects.
	if not app._commit_profile(profile):
		push_error("Benchmark profile commit failed")
		get_tree().quit(2)
		return
	app._apply_settings()
	app.sound.enabled=false
	app.sound.haptics=false
	low_effects=ProjectSettings.get_setting("benchmark/low_effects",false)
	if low_effects:
		app.profile.settings["effects"]="low"
		app._apply_settings()
		app.show_home()
	start_case()
	set_process(true)

func start_case() -> void:
	case_index+=1
	if case_index>=names.size():
		print("PF_BENCH_DONE")
		set_process(false)
		app.show_home()
		return
	samples=[]
	draw_calls=[]
	action_index=0
	accepted=0
	action_costs=[]
	process_monitor=[]
	var scenario: String=names[case_index]
	if scenario=="puzzle": app.start_level(116)
	elif scenario=="factory": app.show_customize("assembly")
	else:
		app.mode_controller.selected="rush"
		var outcome=app.transactions.mode(app.profile,{"type":"start","mode":"rush","run_id":"bench-"+str(Time.get_ticks_usec()),"seed":"phase5-fixed-sequence","replace":true})
		assert(outcome.ok)
		app.profile=outcome.profile
		app.mode_controller.clock.configure(90000)
		app.mode_controller.finishing=false
		app.mode_controller.load_game()
		app.mode_controller.clock.start()
	begun=Time.get_ticks_usec()
	previous=0
	next_action=begun+800000
	print("PF_BENCH_START:",scenario)

func _process(_delta: float) -> void:
	if case_index>=names.size(): return
	var now=Time.get_ticks_usec()
	var elapsed=now-begun
	if elapsed>=10000000 and previous>0:
		samples.append((now-previous)/1000.0)
		var calls=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		if calls>0: draw_calls.append(calls)
		var engine_process=Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
		if engine_process>0: process_monitor.append(engine_process)
	previous=now if elapsed>=10000000 else 0
	if elapsed>=40000000:
		report_case()
		if names[case_index]=="rush": app.mode_controller.pause()
		set_process(false)
		await get_tree().create_timer(1.0).timeout
		start_case()
		if case_index<names.size(): set_process(true)
		return
	if now<next_action: return
	next_action=now+1100000
	var scenario: String=names[case_index]
	if scenario=="factory":
		var start_action=Time.get_ticks_usec()
		app.show_customize(["assembly","showroom","shipping"][action_index%3])
		action_costs.append((Time.get_ticks_usec()-start_action)/1000.0)
		action_index+=1
		return
	if app.session.busy: return
	if app.current_screen!="game":
		if scenario=="puzzle": app.start_level(116)
		return
	var level: Dictionary=app.session.level
	var index=app.session.state.history.size()
	if index>=level.solution.size(): return
	var m: Dictionary=level.solution[index]
	var start_action=Time.get_ticks_usec()
	var game=app.game
	for i in range(game.cards.size()):
		if game.cards[i].recipe.id==m.recipe: game.select_card(i)
	game.rotations[m.recipe]=int(m.rotation)
	if action_index%5==0:
		game.request_hint()
	elif action_index%3==0:
		var card_point: Vector2=game.cards[game.selected_index].position+game.cards[game.selected_index].size/2
		var target: Vector2=game.router.board_rect.position+Vector2(float(m.x)+.5,float(m.y)+.5)*(game.router.board_rect.size/6)
		# Feed the actual adapter a continuous mouse drag, sharing rendered geometry.
		var press=InputEventMouseButton.new()
		press.button_index=MOUSE_BUTTON_LEFT
		press.pressed=true
		game.router.feed(press,card_point)
		game.router.feed(InputEventMouseMotion.new(),target)
		var rev=app.session.revision
		press.pressed=false
		game.router.feed(press,target)
		if app.session.revision!=rev: accepted+=1
	else:
		var rev=app.session.revision
		game._request(Vector2i(m.x,m.y))
		if app.session.revision!=rev: accepted+=1
	action_index+=1
	action_costs.append((Time.get_ticks_usec()-start_action)/1000.0)

func report_case() -> void:
	var sorted=samples.duplicate()
	sorted.sort()
	var total=0.0
	var slow33=0
	var slow50=0
	for ms in samples:
		total+=float(ms)
		if float(ms)>33.3: slow33+=1
		if float(ms)>50: slow50+=1
	var report={"scenario":names[case_index],"version":ProjectSettings.get_setting("application/config/version"),"low_effects":low_effects,
		"actual_profile_settings":app.profile.settings,"engine_debug_build":OS.is_debug_build(),"main_thread_input_wall_ms":action_costs,
		"godot_process_monitor_ms":summary(process_monitor),"draw_calls":summary(draw_calls),
		"engine":Engine.get_version_info().string,"renderer":ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"export":"release","measurement":"engine process-start monotonic frame intervals; not CPU execution, GPU time or presentation time",
		"warmup_seconds":10,"sampling_seconds":total/1000.0,"frames":samples.size(),"average_fps":samples.size()*1000.0/total,
		"median_ms":sorted[sorted.size()/2],"p95_ms":sorted[mini(sorted.size()-1,ceili(sorted.size()*.95)-1)],
		"p99_ms":sorted[mini(sorted.size()-1,ceili(sorted.size()*.99)-1)],"over_33_3ms":slow33,"over_50ms":slow50,
		"screen_pixels":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],"dpi":DisplayServer.screen_get_dpi(),
		"vsync":DisplayServer.window_get_vsync_mode(),"fps_cap":Engine.max_fps,"accepted_cuts":accepted,
		"draw_calls_available":not draw_calls.is_empty(),"cpu_execution_ms":null,"gpu_ms":null,"presentation_ms":null}
	# Godot Android log lines are truncated near 1024 bytes. Emit bounded parts
	# after the sampling window, and let the collector reassemble exact JSON.
	var encoded=JSON.stringify(report)
	for offset in range(0,encoded.length(),600):
		print("PF_METRIC_PART:",case_index,":",offset,":",encoded.substr(offset,600))
	print("PF_METRIC_END:",case_index,":",encoded.length())
	for offset in range(0,samples.size(),50): print("PF_SAMPLES:",JSON.stringify({"scenario":names[case_index],"offset":offset,"ms":samples.slice(offset,offset+50)}))

func summary(values: Array) -> Dictionary:
	if values.is_empty(): return {"available":false,"median":null,"p95":null}
	var sorted=values.duplicate()
	sorted.sort()
	return {"available":true,"median":sorted[sorted.size()/2],"p95":sorted[mini(sorted.size()-1,ceili(sorted.size()*.95)-1)]}
