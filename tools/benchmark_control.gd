extends Node
## Isolated static surface control: measures emulator pacing without game animation.
var app
var begun=0
var previous=0
var samples: Array=[]
var calls: Array=[]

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
	if not app._commit_profile(profile):
		push_error("Control profile commit failed")
		get_tree().quit(2)
		return
	app._apply_settings()
	app._new_page("control")
	FactoryPalette.label(app.page,"Static render control",Rect2(80,220,560,80),28)
	begun=Time.get_ticks_usec()
	print("PF_BENCH_START:control")
	set_process(true)

func _process(_delta: float) -> void:
	var now=Time.get_ticks_usec()
	var elapsed=now-begun
	if elapsed>=10000000 and previous>0:
		samples.append((now-previous)/1000.0)
		var count=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		if count>0: calls.append(count)
	previous=now if elapsed>=10000000 else 0
	if elapsed<40000000: return
	set_process(false)
	var sorted=samples.duplicate(); sorted.sort()
	var total=0.0
	var over33=0
	var over50=0
	for value in samples:
		total+=value
		if value>33.3: over33+=1
		if value>50: over50+=1
	calls.sort()
	var report={"scenario":"control","version":ProjectSettings.get_setting("application/config/version"),"actual_profile_settings":app.profile.settings,
		"engine_debug_build":OS.is_debug_build(),"engine":Engine.get_version_info().string,"renderer":"gl_compatibility","export":"release",
		"measurement":"Static surface control; monotonic engine process-start frame intervals, not GPU/presentation time",
		"warmup_seconds":10,"sampling_seconds":total/1000.0,"frames":samples.size(),"average_fps":samples.size()*1000.0/total,
		"median_ms":sorted[sorted.size()/2],"p95_ms":sorted[ceili(sorted.size()*.95)-1],"p99_ms":sorted[ceili(sorted.size()*.99)-1],
		"over_33_3ms":over33,"over_50ms":over50,"screen_pixels":[DisplayServer.screen_get_size().x,DisplayServer.screen_get_size().y],"dpi":DisplayServer.screen_get_dpi(),
		"vsync":DisplayServer.window_get_vsync_mode(),"fps_cap":Engine.max_fps,"accepted_cuts":0,
		"draw_calls":{"available":not calls.is_empty(),"median":calls[calls.size()/2] if not calls.is_empty() else null},"cpu_execution_ms":null,"gpu_ms":null,"presentation_ms":null}
	var encoded=JSON.stringify(report)
	for offset in range(0,encoded.length(),600): print("PF_METRIC_PART:0:",offset,":",encoded.substr(offset,600))
	print("PF_METRIC_END:0:",encoded.length())
	for offset in range(0,samples.size(),50): print("PF_SAMPLES:",JSON.stringify({"scenario":"control","offset":offset,"ms":samples.slice(offset,offset+50)}))
	print("PF_BENCH_DONE")
