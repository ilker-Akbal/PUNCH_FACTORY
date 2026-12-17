extends SceneTree
## Actual captured schema-3 envelopes and atomic mode/economy transactions.
## Every mutable file is isolated from user:// and historical fixture sources.
const Store = preload("res://scripts/services/save_store.gd")
const Transactions = preload("res://scripts/services/profile_transactions.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Rules = preload("res://scripts/core/rules.gd")
const Modes = preload("res://scripts/core/mode_rules.gd")

class FailingStore extends Store:
	var fail_write := false
	var fail_replace := false
	func _write_document(target: String, profile: Dictionary) -> bool:
		if fail_write and target.ends_with(".tmp"): return false
		return super._write_document(target, profile)
	func _replace_primary(temporary: String) -> Error:
		return ERR_CANT_CREATE if fail_replace else super._replace_primary(temporary)

var levels: Array = []
var failures: Array[String] = []
var checks := 0
var directory := ""
var paths: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	levels = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory = OS.get_cache_dir().path_join("punch_factory_phase4_persistence_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(directory)
	_captured_migration()
	_daily_economy()
	_mode_transactions()
	for path in paths:
		for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	DirAccess.remove_absolute(directory)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var output := FileAccess.open("res://build/test-results/phase4-persistence.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks":checks, "failures":failures, "result":"PASS" if failures.is_empty() else "FAIL", "schema":Store.SCHEMA_VERSION, "scope":"Frozen actual schema3 migration, production economy and Store, isolated fault-injected durable mode commits"}, "\t"))
	output.close()
	print("PHASE4_PERSISTENCE: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _path(name: String) -> String:
	var target := directory.path_join(name + ".json")
	paths.append(target)
	return target

func _captured_migration() -> void:
	var frozen=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.3.0/levels.json"))
	var validator=load("res://tools/validate_content.gd")
	_expect(validator.identities(levels,150)==validator.identities(frozen,150),"All 150 campaign ids and products match frozen 0.3.0")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.3.0/manifest.json"))
	for capture: Dictionary in manifest.captures:
		var source := "res://tests/fixtures/v0.3.0/" + str(capture.file)
		var target := _path(str(capture.file).trim_suffix(".json"))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(source), target)
		var store := Store.new(target)
		var old := store._read_document(target)
		var profile := store.load_profile(levels)
		var old_economy: Dictionary = profile.economy.duplicate(true)
		var recovered=int(old_economy.production.room_refund)+int(old_economy.production.migration_bonus)
		old_economy.wallet-=recovered
		old_economy.rooms=old.economy.rooms.duplicate()
		old_economy.erase("deliveries")
		old_economy.erase("production")
		old_economy.erase("daily_rewarded_ids")
		old_economy.erase("rewarded_daily_bonus_ids")
		old_economy.erase("room_looks_owned")
		old_economy.erase("room_looks_equipped")
		_expect(FileAccess.get_sha256(source) == str(capture.sha256) and int(old.schema_version) == 3 and profile.schema_version == Store.SCHEMA_VERSION and profile.content_version == Store.CONTENT_VERSION, "Actual schema3 capture hash and migration: " + str(capture.file))
		_expect(old_economy == old.economy and profile.completed == old.completed and (profile.active == old.active or (not old.active.is_empty() and profile.active==Rules.new_state(levels[old.active.level_id-1]))) and profile.settings == PresentationSettings.normalize(old.settings), "Schema3 preserves spend, entitlements, appearance, exhibits, campaign ID and settings: " + str(capture.file))
		_expect(profile.modes == Modes.fresh() and profile.economy.daily_rewarded_ids.is_empty() and Modes.unlocked(profile) == (profile.completed.size() >= 30), "Migration creates empty modes and derives real 29/30 access: " + str(capture.file))
		_expect(store.save_profile(profile) and Store.new(target).load_profile(levels) == profile, "Migrated profile commits and reopens without another campaign grant: " + str(capture.file))
		if str(capture.file) == "spent-midway116.json":
			_expect(profile.economy.wallet == 4300+recovered and profile.active.history.is_empty() and profile.assists.restarted_id==116 and profile.economy.exhibits.size() == 3 and not profile.economy.exhibits.has("") and profile.economy.owned.press == 2 and profile.economy.equipped.press == 1, "Real spent layered campaign fixture preserves old appearance, three exhibits and restarts updated board")
	# Original 0.1 and 0.2 artifacts still enter the one-time historical grant path.
	for version in ["0.1.0", "0.2.0"]:
		var target := _path("legacy-" + version)
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/v" + version + "/completed30.json"), target)
		var store := Store.new(target)
		var profile := store.load_profile(levels)
		_expect(profile.economy.wallet == 3000 and profile.economy.legacy_grant == 3000 and profile.economy.daily_rewarded_ids.is_empty() and store.save_profile(profile) and Store.new(target).load_profile(levels) == profile, "Actual " + version + " chain grants campaign income once and keeps new ledger empty")

func _daily_economy() -> void:
	var store := Store.new(_path("daily-economy"))
	store.load_profile(levels)
	var profile := store.fresh_profile()
	for id in range(1, 151): profile = Economy.completion(profile, id, levels).profile
	_expect(profile.economy.wallet == 15000 and profile.completed.size() == 150, "Production campaign rewards total exactly 15000")
	for room: Dictionary in Economy.catalog().rooms:
		for item: Dictionary in Economy.catalog().items:
			if str(item.room) != str(room.id): continue
			for tier in range(1, 4): profile = Economy.command(profile, {"type":"purchase", "item_id":str(item.id), "target_tier":tier}, levels).profile
	var completed: Array = profile.completed.duplicate(true)
	var products: Array = profile.economy.collection.duplicate(true)
	var rewarded: Array = profile.economy.rewarded_ids.duplicate(true)
	_expect(profile.economy.wallet == 3600, "Permanent tiers spend 12600 plus 1200 in bonuses leaving 3600")
	for day in range(1, 31):
		profile = Economy.daily_completion(profile, "2026-11-%02d" % day, levels).profile
		if day == 7: _expect(profile.economy.wallet == 4300, "Seven unique daily rewards leave 4300 after catalog")
	_expect(profile.economy.wallet == 6600 and profile.economy.daily_rewarded_ids.size() == 30 and profile.completed == completed and profile.economy.collection == products and profile.economy.rewarded_ids == rewarded, "Thirty daily rewards leave 6600 without campaign/product progress")
	var duplicate := Economy.daily_completion(profile, "2026-11-01", levels)
	_expect(duplicate.ok and not duplicate.changed and duplicate.event.coins == 0 and duplicate.profile == profile, "Returning to a rewarded date gives zero and preserves immutable ledger")
	var other_version := profile.duplicate(true)
	other_version.content_version = "future-content-fixture"
	var repeated_version := Economy.daily_completion(other_version, "2026-11-01", levels)
	_expect(repeated_version.ok and not repeated_version.changed and repeated_version.profile.economy.wallet == 6600, "Content version does not form a second daily reward identity")
	var invalid_dates := true
	for day in ["2026-02-29", "2026-11-31", "2026-00-01", "2026-1-01", "abcd-11-01", "0000-01-01"]:
		invalid_dates = invalid_dates and not Economy.daily_completion(profile, day, levels).ok
	_expect(invalid_dates and Economy.valid_day("2028-02-29"), "Reward dates use validated UTC calendar keys including leap years")
	_expect(store.save_profile(profile), "Daily wallet and entire ledger commit together")
	var before := store.last_saved_profile.duplicate(true)
	var tx := Transactions.new(store, levels)
	var next := Economy.daily_completion(before, "2026-12-01", levels)
	var committed := tx.commit(before, next.profile)
	_expect(committed.ok and committed.profile.economy.wallet == 6700, "Next daily snapshot durably adds one ledger entry and one reward")
	var damaged := store._read_document(store.path)
	damaged.economy.daily_rewarded_ids.erase("daily:2026-12-01")
	store._write_document(store.path, damaged)
	var recovery := Store.new(store.path)
	var restored := recovery.load_profile(levels)
	_expect(recovery.last_load_source == "backup" and restored == before and restored.economy.wallet == 6600 and restored.economy.daily_rewarded_ids.size() == 30, "Corrupt daily ledger recovers one whole backup without mixing a newer wallet")
	var duplicate_ledger := before.duplicate(true)
	duplicate_ledger.economy.daily_rewarded_ids.append("daily:2026-11-01")
	duplicate_ledger.economy.wallet += 100
	_expect(not store.save_profile(duplicate_ledger) and Store.new(store.path).load_profile(levels) == before, "Duplicate daily identities cannot inflate wallet even when arithmetic matches")

func _mode_transactions() -> void:
	var target := _path("mode-transactions")
	var store := FailingStore.new(target)
	store.load_profile(levels)
	var profile := store.fresh_profile()
	for id in range(1, 30): profile = Economy.completion(profile, id, levels).profile
	var tx := Transactions.new(store, levels)
	var start := {"type":"start", "mode":"daily", "run_id":"daily-first", "seed":"daily", "day":"2026-12-09"}
	var locked := tx.mode(profile, start)
	_expect(not locked.ok and locked.profile == profile, "Real transaction entry remains locked at 29 campaign completions")
	profile = Economy.completion(profile, 30, levels).profile
	profile.active = Rules.new_state(levels[115])
	var move: Dictionary = levels[115].solution[0]
	profile.active = Rules.cut(profile.active, levels[115], str(move.recipe), Vector2i(int(move.x), int(move.y)), int(move.rotation))
	_expect(store.save_profile(profile), "Prepare campaign midpoint independently before mode entry")
	profile = store.last_saved_profile.duplicate(true)
	var campaign: Dictionary = profile.active.duplicate(true)
	var before_start := profile.duplicate(true)
	store.fail_replace = true
	var start_failed := tx.mode(profile, start)
	_expect(not start_failed.ok and start_failed.profile == before_start and Store.new(target).load_profile(levels) == before_start, "Failed first mode commit publishes no run or overwritten campaign")
	store.fail_replace = false
	var started := tx.mode(profile, start)
	profile = started.profile
	_expect(started.ok and profile.active == campaign and profile.modes.daily.order_index == 1 and profile.economy.wallet == 3000, "Mode start at 30 is free and retains independent campaign history")
	profile = _solve_order(tx, profile, "daily")
	profile = _solve_order(tx, profile, "daily")
	_expect(profile.modes.daily.order_index == 3 and profile.economy.wallet == 3000 and profile.economy.daily_rewarded_ids.is_empty(), "First two daily orders advance with zero income")
	profile = _solve_order(tx, profile, "daily", true)
	var resumed := Store.new(target).load_profile(levels)
	_expect(resumed == profile and resumed.modes.daily.day == "2026-12-09" and resumed.modes.daily.orders == profile.modes.daily.orders and resumed.modes.daily.active.history == profile.modes.daily.active.history, "Reopen retains start-day, three initial orders and current history across midnight")
	var last := _cut_data(profile, "daily", profile.modes.daily.level.solution.back())
	for fail_stage in ["write", "replace"]:
		store.fail_write = fail_stage == "write"
		store.fail_replace = fail_stage == "replace"
		var failed := tx.mode(profile, last)
		_expect(not failed.ok and failed.event.is_empty() and failed.profile == profile and Store.new(target).load_profile(levels) == profile, "Daily final-cut " + fail_stage + " failure preserves unfinished board, wallet and reward identity together")
	store.fail_write = false
	store.fail_replace = false
	var completed := tx.mode(profile, last)
	profile = completed.profile
	var repeated := tx.mode(profile, last)
	_expect(completed.ok and completed.event.coins == 100 and profile.modes.daily.status == "COMPLETE" and profile.economy.wallet == 3100 and profile.economy.daily_rewarded_ids == ["daily:2026-12-09"] and repeated.profile == profile and Store.new(target).load_profile(levels) == profile, "Retry and duplicate final cut give old-day reward once in one durable completed snapshot")
	var incomplete_reward := profile.duplicate(true)
	incomplete_reward.economy.daily_rewarded_ids.clear()
	incomplete_reward.economy.wallet -= 100
	_expect(not store.save_profile(incomplete_reward), "A completed daily run without its reward ledger is rejected as one incoherent profile")
	start.run_id = "daily-repeat"
	profile = tx.mode(profile, start).profile
	for index in range(3): profile = _solve_order(tx, profile, "daily")
	_expect(profile.economy.wallet == 3100 and profile.economy.daily_rewarded_ids == ["daily:2026-12-09"] and profile.completed == range(1, 31) and profile.economy.collection == before_start.economy.collection, "Completing the same daily again gives zero without campaign or collection progress")
	profile = tx.mode(profile, {"type":"start", "mode":"endless", "run_id":"endless-first", "seed":"persistence-endless"}).profile
	var initial_endless: Dictionary = profile.modes.endless.active.duplicate(true)
	profile = tx.mode(profile, _cut_data(profile, "endless", profile.modes.endless.level.solution[0])).profile
	profile = tx.command(profile, {"type":"purchase", "item_id":"press", "target_tier":1}).profile
	var spent: Dictionary = profile.economy.duplicate(true)
	profile = tx.mode(profile, _action(profile, "endless", "undo")).profile
	_expect(profile.modes.endless.active == initial_endless and profile.modes.endless.assisted and profile.economy == spent and profile.active == campaign, "Mode undo keeps sticky assistance, factory spend, daily ledger and separate campaign history")
	profile = _solve_order(tx, profile, "endless", true)
	last = _cut_data(profile, "endless", profile.modes.endless.level.solution.back())
	store.fail_replace = true
	var transition_failed := tx.mode(profile, last)
	_expect(not transition_failed.ok and transition_failed.profile == profile and Store.new(target).load_profile(levels) == profile, "Failed endless transition cannot publish a count without its next order")
	store.fail_replace = false
	profile = tx.mode(profile, last).profile
	var stale := tx.mode(profile, last)
	_expect(profile.modes.endless.total_completed == 1 and profile.modes.endless.order_index == 2 and profile.modes.endless.clean_streak == 0 and profile.modes.endless.active.history.is_empty() and stale.profile == profile and Store.new(target).load_profile(levels) == profile, "Endless transition counts once, persists next order and prevents undo into a completed order")
	var other_modes: Dictionary = profile.modes.duplicate(true)
	profile = tx.mode(profile, {"type":"start", "mode":"rush", "run_id":"rush-first", "seed":"persistence-rush"}).profile
	var pause := _action(profile, "rush", "pause")
	pause.remaining_ms = 73456
	profile = tx.mode(profile, pause).profile
	_expect(Store.new(target).load_profile(levels) == profile and profile.modes.rush.status == "PAUSED" and profile.modes.rush.remaining_ms == 73456, "Clean Rush PAUSED snapshot resumes with exact saved remaining time")
	var rewind := _action(profile, "rush", "resume")
	rewind.remaining_ms = 90000
	_expect(not tx.mode(profile, rewind).ok, "Resume cannot increase a persisted Rush remainder")
	profile = tx.mode(profile, _action(profile, "rush", "resume")).profile
	profile = _solve_order(tx, profile, "rush")
	var durable := store._read_document(target)
	_expect(durable.modes.rush.status == "ACTIVE" and durable.modes.rush.score == 100 and durable.economy == spent and durable.modes.daily == other_modes.daily and durable.modes.endless == other_modes.endless and durable.active == campaign, "Rush score commits without coins or overwriting other attempts")
	var interrupted_store := Store.new(target)
	var interrupted := interrupted_store.load_profile(levels)
	var version := str(interrupted.modes.rush.rules_version)
	_expect(interrupted_store.last_recovery == "rush_interrupted" and interrupted.modes.rush.status == "INTERRUPTED" and interrupted.modes.rush.remaining_ms == 0 and interrupted.modes.rush.score == 100 and interrupted.modes.records[version].rush_best == 100 and interrupted.modes.records[version].rush_unassisted == 100, "Unclean ACTIVE reopen closes stale time while preserving durable score and maximum local records")
	_expect(interrupted_store.save_profile(interrupted) and Store.new(target).load_profile(levels) == interrupted and not tx.mode(interrupted, _action(interrupted, "rush", "resume")).ok, "Interrupted Rush is durable and cannot resume an old checkpoint")
	var corrupted := interrupted.duplicate(true)
	corrupted.modes.rush.credited_order_ids.append("rush-first:1")
	_expect(not interrupted_store.save_profile(corrupted), "Duplicated run/order score credit cannot become a valid save")

func _solve_order(tx: ProfileTransactions, profile: Dictionary, mode: String, stop_before_last: bool = false) -> Dictionary:
	var result := profile.duplicate(true)
	var run: Dictionary = result.modes[mode]
	var moves: Array = run.level.solution
	var end := moves.size() - 1 if stop_before_last else moves.size()
	for index in range(run.active.history.size(), end):
		var accepted := tx.mode(result, _cut_data(result, mode, moves[index]))
		if not accepted.ok:
			_expect(false, "Production mode solution commit failed: " + mode + " " + str(accepted.error) + " " + str(accepted.get("save_error", "")))
			return result
		result = accepted.profile
	return result

func _cut_data(profile: Dictionary, mode: String, move: Dictionary) -> Dictionary:
	var action := _action(profile, mode, "cut")
	action.merge({"recipe":move.recipe, "x":int(move.x), "y":int(move.y), "rotation":int(move.rotation)})
	return action

func _action(profile: Dictionary, mode: String, type: String) -> Dictionary:
	var run: Dictionary = profile.modes[mode]
	var action := {"type":type, "mode":mode, "run_id":str(run.run_id), "order_index":int(run.order_index)}
	if mode == "rush": action.remaining_ms = int(run.remaining_ms)
	return action

func _expect(condition: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if condition else "FAIL: ") + label)
	if not condition: failures.append(label)
