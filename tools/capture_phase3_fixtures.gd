extends SceneTree
## Immutable historical capture; refuses to run after the production migration.
const Store = preload("res://scripts/services/save_store.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Rules = preload("res://scripts/core/rules.gd")
var failed := false

func _initialize() -> void:
	if Store.SCHEMA_VERSION != 3 or Store.CONTENT_VERSION != "0.3.0":
		printerr("Refusing to overwrite actual 0.3.0 fixtures with a newer Store")
		quit(1)
		return
	var directory := ProjectSettings.globalize_path("res://tests/fixtures/v0.3.0")
	DirAccess.make_dir_recursive_absolute(directory)
	for source in ["data/levels.json", "data/factory_catalog.json", "scripts/services/save_store.gd", "scripts/core/economy.gd", "scripts/services/profile_transactions.gd"]:
		var name: String = str(source).get_file()
		if name.ends_with(".gd"): name = name.trim_suffix(".gd") + "_source.txt"
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://" + source), directory.path_join(name))
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var captures: Array = []
	for kind in ["completed0", "completed29", "completed30", "spent-midway116", "full-catalog150"]:
		var count := 115 if kind == "spent-midway116" else (150 if kind == "full-catalog150" else int(kind.trim_prefix("completed")))
		var target := directory.path_join(kind + ".json")
		var store := Store.new(target)
		store.load_profile(levels)
		var profile := store.fresh_profile()
		profile.settings = {"language":"tr", "sound":false, "haptics":false}
		for id in range(1, count + 1): profile = store.complete_level(profile, id)
		if kind in ["spent-midway116", "full-catalog150"]:
			for room: Dictionary in Economy.catalog().rooms:
				profile = _command(profile, {"type":"unlock_room", "room_id":str(room.id)}, levels)
				for item: Dictionary in Economy.catalog().items:
					if str(item.room) != str(room.id): continue
					var tier_count := 3 if kind == "full-catalog150" else 2
					for tier in range(1, tier_count + 1): profile = _command(profile, {"type":"purchase", "item_id":str(item.id), "target_tier":tier}, levels)
					if kind == "spent-midway116": profile = _command(profile, {"type":"equip", "item_id":str(item.id), "tier":1}, levels)
			for slot in range(3): profile = _command(profile, {"type":"exhibit", "slot":slot, "product_id":profile.economy.collection[slot]}, levels)
		if kind == "spent-midway116":
			profile.active = Rules.new_state(levels[115])
			for move: Dictionary in levels[115].solution.slice(0, 2):
				profile.active = Rules.cut(profile.active, levels[115], str(move.recipe), Vector2i(int(move.x), int(move.y)), int(move.rotation))
		if not store.save_profile(profile):
			printerr("Historical capture save failed: ", store.last_error)
			failed = true
			continue
		var actual := Store.new(target).load_profile(levels)
		if actual != store.last_saved_profile or not Economy.validate(actual.economy, actual.completed, levels): failed = true
		if kind == "full-catalog150" and int(actual.economy.wallet) != 1500: failed = true
		captures.append({"file":kind + ".json", "completed":actual.completed.size(), "wallet":actual.economy.wallet, "history":actual.active.get("history", []).size(), "sha256":FileAccess.get_sha256(target)})
		for suffix in [".bak", ".tmp", ".bak.tmp"]:
			if FileAccess.file_exists(target + suffix): DirAccess.remove_absolute(target + suffix)
		print("CAPTURED 0.3.0 ", kind, " wallet=", actual.economy.wallet, " history=", actual.active.get("history", []).size())
	var file := FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":"0.3.0", "schema":3, "engine":Engine.get_version_info().string, "captures":captures, "levels_sha256":FileAccess.get_sha256(directory.path_join("levels.json")), "store_sha256":FileAccess.get_sha256(directory.path_join("save_store_source.txt")), "economy_sha256":FileAccess.get_sha256(directory.path_join("economy_source.txt")), "verified":not failed}, "\t"))
	file.close()
	quit(1 if failed else 0)

func _command(profile: Dictionary, action: Dictionary, levels: Array) -> Dictionary:
	var result := Economy.command(profile, action, levels)
	if not result.ok:
		failed = true
		printerr("Historical command failed: ", result.error, " ", action)
	return result.profile
