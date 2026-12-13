extends SceneTree
const Store=preload("res://scripts/services/save_store.gd")
const Rules=preload("res://scripts/core/rules.gd")

func _initialize() -> void:
	if Store.CONTENT_VERSION!="0.6.0":
		printerr("Run only against the actual0.6.0 source");quit(1);return
	var target="res://tests/fixtures/v0.6.0/profiles/upgrade-active116.json"
	if FileAccess.file_exists(target):
		printerr("Refusing to replace frozen legacy profile");quit(1);return
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var store=Store.new(target)
	store.load_profile(levels)
	var profile=store._read_document("res://tests/fixtures/v0.6.0/profiles/performance.json")
	profile.active=Rules.new_state(levels[115])
	for step in levels[115].solution.slice(0,2):
		profile.active=Rules.cut(profile.active,levels[115],step.recipe,Vector2i(step.x,step.y),step.rotation)
	profile.settings.merge({"language":"tr","sound":false,"haptics":false,"music_volume":0.35,"sfx_volume":0.65,"text_size":"large","high_contrast":true,"reduced_motion":true,"effects":"low"},true)
	if not store.save_profile(profile):
		printerr(store.last_error);quit(1);return
	var manifest={"version":"0.6.0","schema":Store.SCHEMA_VERSION,"profile_sha256":FileAccess.get_sha256(target),"wallet":profile.economy.wallet,"completed":profile.completed.size(),"history":profile.active.history.size(),"room_looks":profile.economy.room_looks_owned,"source":"Actual0.6.0 SaveStore and FactoryRules; no candidate migration code"}
	FileAccess.open("res://tests/fixtures/v0.6.0/profiles/upgrade-manifest.json",FileAccess.WRITE).store_string(JSON.stringify(manifest,"\t"))
	print("Frozen0.6 profile with all three earned looks, spent wallet, modes and active undo history")
	quit()
