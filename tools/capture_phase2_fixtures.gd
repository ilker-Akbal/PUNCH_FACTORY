extends SceneTree
## Historical capture: run only before replacing the real 0.2.0 Store.
const Rules = preload("res://scripts/core/rules.gd")
const Store = preload("res://scripts/services/save_store.gd")

func _initialize() -> void:
	if Store.SCHEMA_VERSION != 2 or Store.CONTENT_VERSION != "0.2.0":
		printerr("Refusing to overwrite real0.2.0 fixtures with a newer implementation")
		quit(1)
		return
	var directory := ProjectSettings.globalize_path("res://tests/fixtures/v0.2.0")
	DirAccess.make_dir_recursive_absolute(directory)
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://data/levels.json"),directory.path_join("levels.json"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://scripts/services/save_store.gd"),directory.path_join("save_store_source.txt"))
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var captures: Array=[]
	for kind in ["completed0","completed7","completed30","completed150","midway116"]:
		var count := 115 if kind=="midway116" else int(kind.trim_prefix("completed"))
		var target:=directory.path_join(kind+".json")
		var store:=Store.new(target)
		store.load_profile(levels)
		var profile:=store.fresh_profile()
		profile.settings={"language":"tr","sound":false,"haptics":false}
		for id in range(1,count+1): profile=store.complete_level(profile,id)
		if kind=="midway116":
			profile.active=Rules.new_state(levels[115])
			for move: Dictionary in levels[115].solution.slice(0,2):
				profile.active=Rules.cut(profile.active,levels[115],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		if not store.save_profile(profile):
			printerr("Capture failed: ",store.last_error)
			quit(1)
			return
		var loaded:=Store.new(target).load_profile(levels)
		if loaded.active!=profile.active or loaded.completed!=profile.completed or loaded.settings!=profile.settings:
			printerr("Capture readback mismatch")
			quit(1)
			return
		captures.append({"file":kind+".json","completed":loaded.completed.size(),"history":loaded.active.get("history",[]).size(),"sha256":FileAccess.get_sha256(target)})
		DirAccess.remove_absolute(target+".bak")
		print("CAPTURED0.2.0 ",kind," completed=",loaded.completed.size()," history=",loaded.active.get("history",[]).size())
	var file:=FileAccess.open(directory.path_join("manifest.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"schema":2,"version":"0.2.0","captures":captures,"levels_sha256":FileAccess.get_sha256(directory.path_join("levels.json"))},"\t"))
	file.close()
	quit(0)
