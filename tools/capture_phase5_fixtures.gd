extends SceneTree
## Execute before Phase 6 economy/content edits; preserve genuine 0.5-format saves.
func _initialize() -> void:
	var folder="res://tests/fixtures/v0.5.0/profiles/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	if levels.size()!=150 or SaveStore.CONTENT_VERSION!="0.4.0":
		printerr("Capture must run against actual 0.5.0 persistence and 150 levels")
		quit(1)
		return
	for count in [0,7,30,150]:
		var path=folder+"completed%d.json"%count
		if FileAccess.file_exists(path):
			printerr("Refusing to overwrite preserved save ",path);quit(1);return
		var store=SaveStore.new(path)
		var profile=store.load_profile(levels)
		profile.settings=PresentationSettings.normalize({"language":"tr","sound":false,"haptics":false,"text_size":"large","high_contrast":true,"effects":"low","reduced_motion":true,"music_volume":0.25,"sfx_volume":0.5})
		for id in range(1,count+1): profile=FactoryEconomy.completion(profile,id,levels).profile
		if count==150:
			for room in FactoryEconomy.catalog().rooms:
				profile=FactoryEconomy.command(profile,{"type":"unlock_room","room_id":room.id},levels).profile
				for item_id in room.items:
					for tier in range(1,4): profile=FactoryEconomy.command(profile,{"type":"purchase","item_id":item_id,"target_tier":tier},levels).profile
		var active=FactoryRules.new_state(levels[mini(count,149)])
		var move=levels[mini(count,149)].solution[0]
		if levels[mini(count,149)].solution.size()>1:
			active=FactoryRules.cut(active,levels[mini(count,149)],move.recipe,Vector2i(move.x,move.y),int(move.rotation))
		profile.active=active
		if not store.save_profile(profile): printerr("Capture failed ",store.last_error);quit(1);return
	var path=folder+"all-modes150.json"
	if FileAccess.file_exists(path): printerr("Preserved all-mode save exists");quit(1);return
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/v0.4.0/reference.json"),ProjectSettings.globalize_path(path))
	var store=SaveStore.new(path)
	var profile=store.load_profile(levels)
	profile.settings=PresentationSettings.normalize(profile.settings)
	if not store.save_profile(profile): printerr("All-mode capture failed");quit(1);return
	print("Captured five actual 0.5.0 profiles; 150-clear full-catalog wallet remains 1500.")
	quit(0)
