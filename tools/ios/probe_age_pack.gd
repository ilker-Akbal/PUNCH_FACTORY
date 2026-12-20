extends SceneTree
# External runner. Load only the game's exported PCK. No descriptor, sign-in,
# purchase, SDK or real player save belongs in this check.
var count=0
var failed=false

func _initialize():call_deferred("run")

func expect(ok):
	if not ok:
		failed=true
		push_error("Packed age gate failed at fixture "+str(count))

func run():
	var folder=OS.get_environment("PF_GATE_FIXTURE")
	if folder.is_empty() or not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var scene=load("res://scenes/main.tscn")
	var storage=load("res://scripts/services/save_store.gd")
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	expect(levels.size()==300)
	var groups=["child","teen","adult"]
	for language in ["tr","en"]:
		for prior in ["unset","unknown"]:
			for choice in range(3):
				var path=folder.path_join("fixture-"+str(count)+".json")
				var store=storage.new(path,false,false,false,true)
				var source=store.load_profile(levels)
				source.settings.language=language
				source.settings.text_size="large"
				source.settings.high_contrast=true
				source.settings.reduced_motion=true
				source.audience={"group":prior,"version":2 if prior=="unknown" else 1}
				expect(store.save_profile(source))
				var app=scene.instantiate()
				app.store=store
				root.add_child(app)
				await process_frame
				var before=app.profile.duplicate(true)
				var gate=app.mobile.privacy
				var buttons=app.page.find_children("*","FactoryButton",true,false)
				expect(app.current_screen=="age" and buttons.size()==3 and not app.mobile.sdk_started)
				if failed:
					app.queue_free()
					quit(1)
					return
				var labels=["Under 13","13–17","18 or over"] if language=="en" else ["13 yaş altı","13–17 yaş","18 yaş ve üstü"]
				for j in range(3):
					expect(buttons[j].caption==labels[j] and buttons[j].size==buttons[0].size and not buttons[j].primary and not buttons[j].disabled)
				gate.choose("unknown")
				app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				expect(app.current_screen=="age" and app.profile==before)
				gate.choose(groups[choice])
				before.audience.group=groups[choice]
				expect(app.current_screen=="home" and app.profile==before and not gate.consent)
				expect(not app.mobile.sdk_started and not gate.can_offer())
				app.sound.suspend(true)
				app.queue_free()
				await process_frame
				var reopened=scene.instantiate()
				reopened.store=storage.new(path,false,false,false,true)
				root.add_child(reopened)
				await process_frame
				expect(reopened.current_screen=="home" and reopened.profile==before)
				reopened.sound.suspend(true)
				reopened.queue_free()
				await process_frame
				count+=1
	await create_timer(0.5).timeout
	if not failed and count==12:
		print("PACKED AGE PASS 12/12")
		quit(0)
	else:quit(1)
