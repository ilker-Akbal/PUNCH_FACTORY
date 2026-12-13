extends SceneTree
## Native task-only profiles, generated through production rules. Never user://.
const Store = preload("res://scripts/services/save_store.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Modes = preload("res://scripts/core/mode_rules.gd")
const Rules = preload("res://scripts/core/rules.gd")
var levels: Array = []
var failures: Array[String] = []
var fixtures: Array = []
var directory := ""
var day := ""

func _initialize() -> void:
	levels = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory = ProjectSettings.globalize_path("res://build/test-fixtures/phase4")
	day = Modes.utc_day(int(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(directory)
	for language in ["en", "tr"]:
		for kind in ["locked29", "ready30", "spent-migrated", "daily-active", "endless-active", "rush-paused100", "rush-active100", "all-modes"]:
			_make(kind, language)
	var output := FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	output.store_string(JSON.stringify({"version":Store.CONTENT_VERSION, "schema":Store.SCHEMA_VERSION, "engine":Engine.get_version_info().string, "utc_day":day, "scope":"Isolated native fixtures from production campaign completion, daily/endless/Rush commands and actual 0.3.0 migration; all solution witnesses included", "fixtures":fixtures, "failures":failures}, "\t"))
	output.close()
	for failure in failures: printerr(failure)
	print("PHASE4_FIXTURES: %d fixtures, %d failures, UTC day %s" % [fixtures.size(), failures.size(), day])
	quit(0 if failures.is_empty() else 1)

func _make(kind: String, language: String) -> void:
	var filename := kind + "-" + language + ".json"
	var target := directory.path_join(filename)
	var store := Store.new(target)
	store.load_profile(levels)
	var profile := store.fresh_profile()
	if kind == "spent-migrated":
		var source := ProjectSettings.globalize_path("res://tests/fixtures/v0.3.0/spent-midway116.json")
		if DirAccess.copy_absolute(source, target) != OK:
			failures.append("Could not copy actual schema3 spent fixture")
			return
		profile = store.load_profile(levels)
	else:
		var count := 29 if kind == "locked29" else 30
		for id in range(1, count + 1): profile = Economy.completion(profile, id, levels).profile
		var campaign: Dictionary = levels[count]
		profile.active = Rules.new_state(campaign)
		var move: Dictionary = campaign.solution[0]
		profile.active = Rules.cut(profile.active, campaign, str(move.recipe), Vector2i(int(move.x), int(move.y)), int(move.rotation))
		if Rules.is_complete(profile.active): profile.active = Rules.new_state(campaign)
	profile.settings = {"language":language, "sound":true, "haptics":true}
	if kind in ["daily-active", "all-modes"]:
		profile = _command(profile, {"type":"start", "mode":"daily", "run_id":"native-daily-" + language, "seed":"native-daily", "day":day}, filename)
		profile = _cut(profile, "daily", profile.modes.daily.level.solution[0], filename)
	if kind in ["endless-active", "all-modes"]:
		profile = _command(profile, {"type":"start", "mode":"endless", "run_id":"native-endless-" + language, "seed":"native-phase4-endless"}, filename)
		profile = _cut(profile, "endless", profile.modes.endless.level.solution[0], filename)
	if kind in ["rush-paused100", "rush-active100", "all-modes"]:
		profile = _command(profile, {"type":"start", "mode":"rush", "run_id":"native-rush-" + language, "seed":"native-phase4-rush"}, filename)
		var moves: Array = profile.modes.rush.level.solution.duplicate(true)
		for move: Dictionary in moves: profile = _cut(profile, "rush", move, filename)
		var action := _action(profile, "rush", "checkpoint" if kind == "rush-active100" else "pause")
		action.remaining_ms = 60000
		profile = _command(profile, action, filename)
	if not store.save_profile(profile):
		failures.append(filename + " save failed: " + store.last_error)
		return
	var durable := store._read_document(target)
	var actual := Store.new(target).load_profile(levels)
	var expected := Modes.interrupt_active(store.last_saved_profile)
	if durable != store.last_saved_profile or actual != expected:
		failures.append(filename + " exact readback/interruption mismatch")
		return
	var mode_data := {}
	for mode in Modes.MODES:
		var run: Dictionary = durable.modes[mode]
		if run.is_empty(): continue
		mode_data[mode] = {"run_id":run.run_id, "seed":run.seed, "order_index":run.order_index, "status":run.status, "active":run.active, "level":run.level, "day":run.get("day", ""), "orders":run.get("orders", []), "remaining_ms":run.get("remaining_ms", -1), "score":run.get("score", 0)}
	fixtures.append({"file":filename, "sha256":FileAccess.get_sha256(target), "language":language, "completed":durable.completed.size(), "wallet":durable.economy.wallet, "campaign_level":durable.active.get("level_id", 0), "campaign_history":durable.active.get("history", []).size(), "economy":durable.economy, "modes":mode_data, "expected_rush_status_on_load":actual.modes.rush.get("status", ""), "verified":true})
	for suffix in [".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(target + suffix): DirAccess.remove_absolute(target + suffix)
	print("PHASE4 FIXTURE PASS: ", filename, " wallet=", durable.economy.wallet, " campaign_history=", durable.active.get("history", []).size())

func _command(profile: Dictionary, action: Dictionary, name: String) -> Dictionary:
	var result := Modes.command(profile, action, levels)
	if not result.ok: failures.append(name + " mode command failed: " + str(result.error))
	return result.profile

func _cut(profile: Dictionary, mode: String, move: Dictionary, name: String) -> Dictionary:
	var action := _action(profile, mode, "cut")
	action.merge({"recipe":move.recipe, "x":int(move.x), "y":int(move.y), "rotation":int(move.rotation)})
	return _command(profile, action, name)

func _action(profile: Dictionary, mode: String, type: String) -> Dictionary:
	var run: Dictionary = profile.modes[mode]
	var result := {"type":type, "mode":mode, "run_id":run.run_id, "order_index":run.order_index}
	if mode == "rush": result.remaining_ms = int(run.remaining_ms)
	return result
