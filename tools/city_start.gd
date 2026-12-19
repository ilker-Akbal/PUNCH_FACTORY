extends SceneTree
## External local shortcut for the exported PCK. Never included in the game.
func _initialize():
	call_deferred("open_sample")

func open_sample():
	var preset=OS.get_environment("PF_LOCAL_CITY")
	var dir=OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	var path=ProjectSettings.globalize_path(CityDiscovery.SAVE).simplify_path()
	if not CityDiscovery.enabled() or preset not in ["1200","30000","41","81"] or not dir.ends_with("/build/b51/samples/"+preset+"/roaming") or path!=dir+"/Godot/app_userdata/PUNCH FACTORY Oyuncak Sehri/city-51/profile.json" or not FileAccess.file_exists(path):
		quit(2)
		return
	var app=load("res://scenes/main.tscn").instantiate()
	root.add_child(app)
	current_scene=app
	await process_frame
	if app.store.last_load_source=="new" or app.mobile.native!=null:
		quit(3)
		return
	if preset in ["41","81"]:app.continue_game()
	else:app.show_factory()
	if not DisplayServer.get_name()=="headless":return
	for i in 5:await process_frame
	var p=app.profile
	var actual=[p.completed.size(),p.economy.wallet,p.assists.wallet,app.current_screen]
	var expected={"1200":[15,1200,14,"factory"],"30000":[300,30000,128,"factory"],"41":[40,4000,24,"practice"],"81":[80,8000,40,"practice"]}[preset]
	var ok=actual==expected and app.store.load_profile(app.levels)==p
	if preset in ["41","81"]:
		var practice=app.page.get_node_or_null("Practice")
		ok=ok and is_instance_valid(practice) and practice.kind==("mixed_die" if preset=="41" else "two_layers")
	else:
		var hub=app.page.get_node_or_null("CircuitHub")
		ok=ok and is_instance_valid(hub) and hub.index==0 and hub.art.tier==(1 if preset=="1200" else 0)
		if preset=="1200":
			var stock=CircuitBook.rewards(p.economy)
			ok=ok and [stock.hint,stock.undo,stock.undo_wait]==[0,1,2]
	print("City PCK ",preset," ",actual," passed ",ok)
	app.sound.suspend(true)
	await create_timer(.26).timeout
	app.queue_free()
	for i in 5: await process_frame
	quit(0 if ok else 1)
