extends SceneTree
## Runs exclusively in a process-specific temporary directory, never in player data.

const Store = preload("res://scripts/services/save_store.gd")
const Rules = preload("res://scripts/core/rules.gd")
var failures: Array[String] = []
var checks := 0
var test_path := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var temporary_root := OS.get_environment("TEMP")
	if temporary_root.is_empty():
		temporary_root = OS.get_environment("TMPDIR")
	if temporary_root.is_empty():
		temporary_root = "/tmp"
	test_path = temporary_root.path_join("punch_factory_save_validation_%d" % OS.get_process_id()).path_join("progress.json")
	var level := _fixture()
	var levels: Array = [level]
	var store := Store.new(test_path)
	var profile: Dictionary = store.load_profile(levels)
	_expect(store.last_load_source == "new" and profile.unlocked == 1, "Fresh isolated profile")
	profile.settings = {"language": "tr", "sound": false, "haptics": false}
	profile.active = Rules.new_state(level)
	_expect(store.save_profile(profile), "First verified commit and backup")
	if not failures.is_empty():
		printerr("Save error: " + store.last_error)
		_cleanup()
		quit(1)
		return
	var initial: Dictionary = profile.active.duplicate(true)
	profile.active = Rules.cut(profile.active, level, "red", Vector2i(0, 4), 0)
	var once: Dictionary = profile.active.duplicate(true)
	_expect(store.save_profile(profile), "Cut saved before presentation")
	var reopened: Dictionary = Store.new(test_path).load_profile(levels)
	_expect(reopened.active == once and reopened.settings == PresentationSettings.normalize(profile.settings),
		"Reopen preserves board, inventory, assembly, history and preferences")
	_expect(Rules.undo(reopened.active) == initial, "Undo after process reopen restores all state")
	profile.active = Rules.cut(profile.active, level, "red", Vector2i(0, 5), 0)
	var twice: Dictionary = profile.active.duplicate(true)
	_expect(store.save_profile(profile), "Second cut commits with healthy previous backup")
	_write_text(test_path, "{corrupt interrupted primary")
	var recovery_store := Store.new(test_path)
	var recovered: Dictionary = recovery_store.load_profile(levels)
	_expect(recovery_store.last_load_source == "backup" and recovered.active == once,
		"Corrupt primary recovers previous verified backup")
	_expect(recovery_store.save_profile(recovered), "Recovered data replaces corrupt primary safely")
	_expect(Store.new(test_path).load_profile(levels).active == once, "Recovery survives another reopen")
	_write_text(test_path + ".tmp", "incomplete uncommitted cut")
	_expect(Store.new(test_path).load_profile(levels).active == once,
		"Interrupted temporary write cannot override committed primary")
	# A valid JSON envelope with changed bytes also fails its checksum.
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(test_path))
	envelope.payload += " "
	_write_text(test_path, JSON.stringify(envelope))
	var checksum_store := Store.new(test_path)
	checksum_store.load_profile(levels)
	_expect(checksum_store.last_load_source == "backup", "Checksum rejects syntactically valid corruption")
	_expect(store.save_profile(profile), "Restore valid logical state after corruption")
	var invalid: Dictionary = profile.duplicate(true)
	invalid.active.produced.append("red_left")
	_expect(not store.save_profile(invalid), "Partial or duplicated assembly commit rejected")
	_expect(Store.new(test_path).load_profile(levels).active == twice, "Rejected commit leaves primary intact")
	# Content migration keeps progress/settings and restarts only the active attempt.
	var old: Dictionary = store._read_document(test_path)
	old = store.complete_level(old,1)
	old.active = twice.duplicate(true)
	old.active_signature = store._level_signature(level)
	old.content_version = "old_content"
	_write_raw(old)
	var migration_store := Store.new(test_path)
	var migrated: Dictionary = migration_store.load_profile(levels)
	_expect(migration_store.last_recovery == "" and migrated.active == twice,
		"Campaign version change preserves an unchanged per-level fingerprint and active history")
	_expect(migrated.completed == [1] and migrated.unlocked == 2 and migrated.settings == PresentationSettings.normalize(profile.settings),
		"Content migration preserves completed levels and settings")
	_expect(store.save_profile(profile), "Restore before content signature test")
	var changed: Dictionary = level.duplicate(true)
	changed.board[5][5] = 4
	var changed_levels: Array = [changed]
	var changed_store := Store.new(test_path)
	var changed_profile: Dictionary = changed_store.load_profile(changed_levels)
	_expect(changed_store.last_recovery == "active_level_restarted"
		and changed_profile.active == Rules.new_state(changed),
		"Board/recipe fingerprint detects content changes without a version bump")
	# Semantically invalid history is rejected even with a legitimate checksum.
	var tampered: Dictionary = store._read_document(test_path)
	tampered.active.history[0].board[5][5] = 4
	_write_raw(tampered)
	var semantic_store := Store.new(test_path)
	var semantic_profile: Dictionary = semantic_store.load_profile(levels)
	_expect(semantic_store.last_recovery == "active_level_restarted" and semantic_profile.active == initial,
		"Production-rule replay rejects inconsistent undo history")
	# Completion and unlock travel in one document; replay cannot duplicate progress.
	profile.active = Rules.cut(twice, level, "blue", Vector2i(2, 5), 0)
	_expect(Rules.is_complete(profile.active), "Fixture reaches real recipe completion")
	var complete: Dictionary = store.complete_level(profile, 1)
	complete = store.complete_level(complete, 1)
	_expect(store.save_profile(complete), "Completion and unlock committed atomically")
	var completed_reload: Dictionary = Store.new(test_path).load_profile(levels)
	_expect(completed_reload.completed == [1] and completed_reload.unlocked == 2
		and completed_reload.active.is_empty(), "Repeated completion/reopen has one completion and no undo attempt")
	# The compatibility path also reconciles a complete active state once.
	_expect(store.save_profile(profile), "Save full logical completion for recovery compatibility")
	var reconciled: Dictionary = Store.new(test_path).load_profile(levels)
	_expect(reconciled.completed == [1] and reconciled.unlocked == 2 and reconciled.active.is_empty(),
		"Interrupted older completion reconciles once on load")
	_validate_campaign_roundtrips()
	_validate_legacy_migration()
	_validate_mechanics_fixture()
	_validate_layered_pinned_roundtrip()
	_cleanup()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var result_file := FileAccess.open("res://build/test-results/save.json",FileAccess.WRITE)
	result_file.store_string(JSON.stringify({"checks":checks,"failures":failures,"schema":Store.SCHEMA_VERSION,
		"content_version":Store.CONTENT_VERSION,"scope":"Temporary test directory; real player save untouched"},"\t"))
	print("SAVE_VALIDATION: %d checks, %d failures; isolated temporary path, player save untouched" % [checks, failures.size()])
	for failure in failures:
		printerr("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)

func _validate_campaign_roundtrips() -> void:
	if not FileAccess.file_exists("res://data/levels.json"):
		_expect(false, "Campaign data is available for save integration")
		return
	var campaign: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var store := Store.new(test_path)
	store.load_profile(campaign)
	var successful := 0
	for level in campaign:
		var profile: Dictionary = store.fresh_profile()
		profile.active = Rules.new_state(level)
		var halfway := maxi(1, int(level.solution.size()) / 2)
		var legal_sequence := true
		for index in range(halfway):
			var move: Dictionary = level.solution[index]
			if not Rules.can_cut(profile.active, level, str(move.recipe), Vector2i(int(move.x), int(move.y)), int(move.rotation)):
				legal_sequence = false
				break
			profile.active = Rules.cut(profile.active, level, str(move.recipe),
				Vector2i(int(move.x), int(move.y)), int(move.rotation))
		if not legal_sequence or profile.active.history.size() != halfway:
			printerr("Campaign validation did not execute the expected legal cuts for level %d" % int(level.id))
			continue
		if not store.save_profile(profile):
			printerr("Campaign save failed for level %d: %s" % [int(level.id), store.last_error])
			continue
		var reopened: Dictionary = Store.new(test_path).load_profile(campaign)
		if Rules.is_complete(profile.active):
			# The one-cut tutorial has no middle state. Reopening must close it once.
			if reopened.active.is_empty() and reopened.completed == [int(level.id)]:
				successful += 1
			continue
		var expected: Dictionary = store._normalize_numbers(profile.active)
		if reopened.active == expected and Rules.undo(reopened.active) == store._normalize_numbers(Rules.undo(profile.active)):
			successful += 1
	_expect(campaign.size() == 300 and successful == 300,
		"All 300 campaign saves preserve midpoint/history or reconcile completed short tutorials")

func _validate_legacy_migration() -> void:
	var campaign: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var directory="res://tests/fixtures/v0.1.0/"
	for kind in ["midway","partial","completed30"]:
		var source=directory+kind+".json"
		_write_text(test_path,FileAccess.get_file_as_string(source))
		var old_store=Store.new(test_path)
		var original=old_store._read_document(test_path)
		var migration=Store.new(test_path)
		var actual=migration.load_profile(campaign)
		_expect(actual.schema_version==Store.SCHEMA_VERSION and actual.content_version==Store.CONTENT_VERSION
			and actual.completed==original.completed and actual.settings==PresentationSettings.normalize(original.settings),
			"Actual 0.1.0 %s migrates versions, progress and preferences"%kind)
		_expect(actual.economy.wallet==original.completed.size()*100 and actual.economy.rewarded_ids==actual.completed
			and actual.economy.collection==["car","robot","rocket"],
			"Actual 0.1.0 %s grants only earned coins and products once"%kind)
		if kind=="midway":
			var expected=Rules.normalize_state(original.active)
			_expect(actual.active==expected and actual.unlocked==11 and actual.active.history.size()==1,
				"Unchanged legacy active level and complete undo history survive migration")
			_expect(Rules.undo(actual.active)==Rules.new_state(campaign[10]),
				"Migrated legacy undo restores original level11 start, not tutorial")
		elif kind=="partial":
			_expect(actual.active.is_empty() and actual.unlocked==8 and actual.completed.has(1),
				"Partial legacy campaign retains tutorial completion and current unlock")
		else:
			_expect(actual.active.is_empty() and actual.unlocked==31 and actual.completed.size()==30,
				"A completed 0.1.0 campaign unlocks31 instead of ending new campaign")
		_expect(migration.save_profile(actual),"Migrated %s commits as verified current schema"%kind)
		var reopened=Store.new(test_path).load_profile(campaign)
		_expect(reopened==actual,"Migrated %s remains stable on second reopen"%kind)
	# An old save with valid checksum but changed content keeps the campaign.
	_write_text(test_path,FileAccess.get_file_as_string(directory+"midway.json"))
	var changed=campaign.duplicate(true)
	changed[10].board[5][5]=4
	var incompatible=Store.new(test_path).load_profile(changed)
	_expect(incompatible.active==Rules.new_state(changed[10]) and incompatible.completed==range(1,11)
		and incompatible.settings.language=="tr" and not incompatible.settings.sound,
		"Incompatible legacy active content resets only that attempt")
	_write_text(test_path,FileAccess.get_file_as_string(directory+"midway.json"))
	var corrupt_store=Store.new(test_path)
	var tampered=corrupt_store._read_document(test_path)
	tampered.active.board[3][2]=1.5
	_write_raw(tampered)
	var safe=Store.new(test_path).load_profile(campaign)
	_expect(safe.active==Rules.new_state(campaign[10]) and safe.completed==range(1,11),
		"Malformed old cell cannot be silently rounded into a different migrated attempt")
	_write_text(test_path+".bak",FileAccess.get_file_as_string(directory+"midway.json"))
	_write_text(test_path,"interrupted old primary")
	var backup_migration=Store.new(test_path)
	var migrated_backup=backup_migration.load_profile(campaign)
	var old_backup=backup_migration._read_document(test_path+".bak")
	_expect(backup_migration.last_load_source=="backup" and migrated_backup.active==Rules.normalize_state(old_backup.active)
		and backup_migration.save_profile(migrated_backup)
		and Store.new(test_path).load_profile(campaign)==migrated_backup,
		"An intact0.1.0 backup migrates and repairs a corrupt primary without losing undo")

func _validate_layered_pinned_roundtrip() -> void:
	var campaign: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	if campaign.size()<150:
		_expect(false,"New campaign is present for layered and pinned persistence")
		return
	for id in [46,81,116,150]:
		var level: Dictionary=campaign[id-1]
		var store=Store.new(test_path)
		store.load_profile(campaign)
		var profile=store.fresh_profile()
		for completed_id in range(1,id): profile=store.complete_level(profile,completed_id)
		var initial=Rules.new_state(level)
		var move: Dictionary=level.solution[0]
		profile.active=Rules.cut(initial,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		var committed=profile.active.duplicate(true)
		var valid=store.save_profile(profile)
		var restored=Store.new(test_path).load_profile(campaign)
		_expect(valid and restored.active==committed and Rules.undo(restored.active)==initial,
			"Mechanics level%d persists layer order, pins, recipe, assembly and undo atomically"%id)
		var invalid=profile.duplicate(true)
		if not invalid.active.pins.is_empty(): invalid.active.pins.pop_back()
		else: invalid.active.board[0][0]=[1,2,3]
		_expect(not store.save_profile(invalid) and Store.new(test_path).load_profile(campaign).active==committed,
			"Mechanics level%d rejects altered pins or extra layers without overwriting healthy save"%id)
	# Both platform interruption recovery and repeated completion use this same state.
	var final_store=Store.new(test_path)
	final_store.load_profile(campaign)
	var final=final_store.fresh_profile()
	for id in range(1,300): final=final_store.complete_level(final,id)
	final.active=Rules.new_state(campaign[299])
	for move: Dictionary in campaign[299].solution:
		final.active=Rules.cut(final.active,campaign[299],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	final=final_store.complete_level(final,300)
	var repeated=final_store.complete_level(final,300)
	_expect(final==repeated and final.completed==range(1,301) and final.unlocked==300
		and final_store.save_profile(final) and Store.new(test_path).load_profile(campaign)==final,
		"Final300 completion, repeated event and reopen preserve exactly300 unique completions")

func _validate_mechanics_fixture() -> void:
	var level := {"id":1,"product":"robot","content_version":"0.2.0","pins":[[0,3],[1,3]],
		"board":[[0,0,0,0,0,0],[0,0,0,0,0,0],[[1,2],[1,3],0,0,0,0],
			[0,0,0,0,0,0],[0,0,0,0,0,0],[2,2,0,0,0,0]],
		"recipes":[{"id":"cover","shape":"domino","cells":[[0,0,1],[1,0,1]],"quantity":1,"rotations":[0],"slots":["head"]},
			{"id":"under","shape":"domino","cells":[[0,0,2],[1,0,3]],"quantity":1,"rotations":[0],"slots":["torso"]},
			{"id":"lower","shape":"domino","cells":[[0,0,2],[1,0,2]],"quantity":1,"rotations":[0],"slots":["foot_left"]}]}
	var levels: Array=[level]
	var store=Store.new(test_path)
	store.load_profile(levels)
	var profile=store.fresh_profile()
	var initial=Rules.new_state(level)
	profile.active=Rules.cut(initial,level,"cover",Vector2i(0,2),0)
	var once=profile.active.duplicate(true)
	_expect(once.board[2][0]==[2] and once.board[2][1]==[3] and once.pins==[[0,3],[1,3]]
		and store.save_profile(profile) and Store.new(test_path).load_profile(levels).active==once,
		"A revealed two-color layer above fixed pins survives interruption-safe save/reopen")
	profile.active=Rules.cut(profile.active,level,"under",Vector2i(0,2),0)
	var twice=profile.active.duplicate(true)
	_expect(store.save_profile(profile) and Store.new(test_path).load_profile(levels).active==twice
		and Rules.undo(Rules.undo(twice))==initial,
		"Two-layer cut history restores both coverings and exact pinned compartments")
	var tampered=profile.duplicate(true)
	tampered.active.history[1].board[2][0]=[4]
	_expect(not store.save_profile(tampered) and Store.new(test_path).load_profile(levels).active==twice,
		"A changed hidden/revealed color in history cannot replace the healthy transaction")

func _fixture() -> Dictionary:
	return {"id": 1, "product": "robot", "content_version": "0.1.0",
		"board": [[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0],
			[0,0,0,0,0,0],[1,1,0,0,0,0],[1,1,2,2,0,0]],
		"recipes": [
			{"id": "red", "shape": "domino", "cells": [[0,0,1],[1,0,1]],
				"quantity": 2, "rotations": [0], "slots": ["red_left", "red_right"]},
			{"id": "blue", "shape": "domino", "cells": [[0,0,2],[1,0,2]],
				"quantity": 1, "rotations": [0], "slots": ["blue_body"]}
		]}

func _expect(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		failures.append(label)
		printerr("FAIL: " + label)

func _write_text(target: String, content: String) -> void:
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_string(content)
	file.close()

func _write_raw(profile: Dictionary) -> void:
	var payload := JSON.stringify(profile, "", true)
	_write_text(test_path, JSON.stringify({"payload": payload, "sha256": payload.sha256_text()}))

func _cleanup() -> void:
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	DirAccess.remove_absolute(test_path.get_base_dir())
