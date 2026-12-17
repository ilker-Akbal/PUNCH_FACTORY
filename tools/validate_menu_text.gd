extends SceneTree
var failures: Array=[]
var pages=0
var buttons=0

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(OS.get_cache_dir().path_join("punch-menu-text-%d.json"%OS.get_process_id()))
	root.add_child(app)
	app.sound.configure({"sound":false,"haptics":false})
	for fixture_path in ["res://tests/fixtures/v0.4.0/reference.json","res://tests/fixtures/v0.4.0/profiles/ready30-en.json"]:
		var envelope=JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
		var base=app.store._sanitize_profile(JSON.parse_string(envelope.payload))
		base.assists.factory_intro_seen=true
		base.assists.notice_seen=true
		for language in ["tr","en"]:
			for large in [false,true]:
				app.profile=base.duplicate(true)
				app.profile.settings.merge({"language":language,"text_size":"large" if large else "normal","sound":false,"haptics":false},true)
				app._apply_settings()
				app.session.setup(app.levels[115])
				var screens=[app.show_home,app.show_levels,func():app.show_settings("home"),app.show_pause,
					app.show_factory,func():app.show_customize("assembly"),func():app.show_customize("showroom"),func():app.show_customize("shipping"),
					func():app.show_collection(),app.show_modes,func():app.mode_controller.open("daily"),
					func():app.mode_controller.open("endless"),func():app.mode_controller.open("rush")]
				for screen in screens:
					screen.call()
					await process_frame
					await process_frame
					pages+=1
					var controls=[]
					FactoryLayout.collect(app.page,controls)
					for control in controls:
						if control.has("caption"):
							buttons+=1
							if not control.caption_fits: failures.append({"screen":app.current_screen,"language":language,"large":large,"caption":control.caption})
	app.queue_free()
	await process_frame
	var file=FileAccess.open("res://build/test-results/menu-text.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"pages":pages,"buttons":buttons,"failures":failures},"\t"))
	print("PASS: All %d menu pages / %d button captions fit their own controls"%[pages,buttons] if failures.is_empty() else "FAIL: "+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
