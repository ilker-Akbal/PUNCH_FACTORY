extends SceneTree
## Creates checksummed saves ONLY in build/fixtures for a dedicated test AVD.
## There are no runtime cheat flags and this never reads/writes user://progress.json.

const Rules = preload("res://scripts/core/rules.gd")
const Store = preload("res://scripts/services/save_store.gd")
const Solver = preload("res://scripts/core/solver.gd")
const FIXTURE_IDS := [1,8,11,21,26,30,31,46,47,61,81,96,99,116,141,150]

func _initialize() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var directory := ProjectSettings.globalize_path("res://build/fixtures")
	DirAccess.make_dir_recursive_absolute(directory)
	var manifest: Array = []
	var errors := 0
	for language in ["en","tr"]:
		for level_id in FIXTURE_IDS:
			var filename := "level%02d-%s.json" % [level_id,language]
			var store := Store.new(directory.path_join(filename))
			store.load_profile(levels)
			var profile := store.fresh_profile()
			for completed_id in range(1,level_id):
				profile = store.complete_level(profile,completed_id)
			profile.settings.language = language
			profile.active = Rules.new_state(levels[level_id-1])
			if not store.save_profile(profile):
				printerr("FIXTURE FAIL: ",filename," ",store.last_error)
				errors += 1
				continue
			var readback := Store.new(directory.path_join(filename)).load_profile(levels)
			if readback.active != profile.active or readback.completed != profile.completed or readback.settings != profile.settings:
				printerr("FIXTURE FAIL: ",filename," readback mismatch")
				errors += 1
				continue
			manifest.append({"file":filename,"level_id":level_id,"language":language,
				"completed":profile.completed,"solution":levels[level_id-1].solution,
				"trap_path":levels[level_id-1].get("trap_path",[]),"verified":true})
			print("FIXTURE PASS: ",filename)
		var fresh_filename := "fresh-%s.json" % language
		var fresh_store := Store.new(directory.path_join(fresh_filename))
		fresh_store.load_profile(levels)
		var fresh := fresh_store.fresh_profile()
		fresh.settings.language = language
		if fresh_store.save_profile(fresh):
			var readback := Store.new(directory.path_join(fresh_filename)).load_profile(levels)
			if readback == fresh:
				manifest.append({"file":fresh_filename,"language":language,"new_player":true,"verified":true})
				print("FIXTURE PASS: ",fresh_filename)
			else:
				errors += 1
		else:
			errors += 1
	# A repeatable legal cut distinguishes a real busy guard from a second input
	# that happens to be invalid because the first cut removed its only target.
	var repeat_level: Dictionary = levels[20]
	var repeat_initial := Rules.new_state(repeat_level)
	var repeat_move := {"recipe":"l21_r1","x":2,"y":3,"rotation":3}
	var repeat_after := Rules.cut(repeat_initial,repeat_level,"l21_r1",Vector2i(2,3),3)
	var repeat_twice := Rules.cut(repeat_after,repeat_level,"l21_r1",Vector2i(2,3),3)
	if repeat_after.history.size() != 1 or repeat_twice.history.size() != 2:
		printerr("FIXTURE FAIL: repetition case must permit both cuts without the session guard")
		errors += 1
	var interruption_path := ProjectSettings.globalize_path("res://build/test-results/repeat-interruption/progress.json")
	var interruption_store := Store.new(interruption_path)
	interruption_store.load_profile(levels)
	var interruption_profile := interruption_store.fresh_profile()
	for completed_id in range(1,21):
		interruption_profile = interruption_store.complete_level(interruption_profile,completed_id)
	interruption_profile.active = repeat_after
	if not interruption_store.save_profile(interruption_profile) or Store.new(interruption_path).load_profile(levels).active != repeat_after:
		printerr("FIXTURE FAIL: interrupted repeat-case logical state did not survive verified save/reopen")
		errors += 1
	var scenario_data := {"repeat_and_interruption":{
		"level_id":21,"move":repeat_move,"initial":repeat_initial,"expected_once":repeat_after,
		"incorrect_twice":repeat_twice,"still_legal_after_first":true,
		"save_reopen_verified":errors == 0,"game_anchor_tap":[310,700]}}
	var campaign_store := Store.new(ProjectSettings.globalize_path("res://build/test-results/campaign-completion/progress.json"))
	campaign_store.load_profile(levels)
	var final_profile := Store.new(directory.path_join("level150-en.json")).load_profile(levels)
	var final_state: Dictionary = final_profile.active
	for move: Dictionary in levels[149].solution:
		final_state = Rules.cut(final_state,levels[149],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	final_profile.active = final_state
	final_profile = campaign_store.complete_level(final_profile,150)
	var repeated_completion := campaign_store.complete_level(final_profile,150)
	var campaign_verified := Rules.is_complete(final_state) and final_profile == repeated_completion
	campaign_verified = campaign_verified and final_profile.completed == range(1,151) and int(final_profile.unlocked) == 150 and final_profile.active.is_empty()
	campaign_verified = campaign_verified and campaign_store.save_profile(final_profile)
	if campaign_verified:
		campaign_verified = Store.new(campaign_store.path).load_profile(levels) == final_profile
	if not campaign_verified:
		printerr("FIXTURE FAIL: final campaign completion must persist exactly150 unique completed levels")
		errors += 1
	scenario_data["campaign_completion"] = {"fixture":"level150-en.json","solution":levels[149].solution,
		"expected_profile":final_profile,"solution_complete":Rules.is_complete(final_state),
		"repeat_completion_and_reopen_verified":campaign_verified}
	for kind in ["midway","partial","completed30"]:
		var source := ProjectSettings.globalize_path("res://tests/fixtures/v0.1.0/"+kind+".json")
		var target := directory.path_join("legacy-"+kind+".json")
		if DirAccess.copy_absolute(source,target)!=OK:
			printerr("FIXTURE FAIL: could not preserve legacy fixture ",kind)
			errors+=1
		scenario_data["legacy_"+kind] = {"file":"legacy-"+kind+".json","schema":1,"version":"0.1.0"}
	var scenarios := FileAccess.open(directory.path_join("scenarios.json"),FileAccess.WRITE)
	scenarios.store_string(JSON.stringify(scenario_data,"\t"))
	var hint_oracles: Dictionary={}
	for id in [46,81,116]:
		var level: Dictionary=levels[id-1]
		var start := Rules.new_state(level)
		var oracle := _hint_oracle(start,level)
		if oracle.is_empty(): errors+=1
		else: hint_oracles["start%d"%id]=oracle
		if id==116:
			var move: Dictionary=level.solution[0]
			var after := Rules.cut(start,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
			oracle=_hint_oracle(after,level)
			if oracle.is_empty(): errors+=1
			else: hint_oracles["after116"]=oracle
	var oracle_file := FileAccess.open(directory.path_join("hint_oracles.json"),FileAccess.WRITE)
	oracle_file.store_string(JSON.stringify(hint_oracles,"\t"))
	print("HINT ORACLES: ",hint_oracles.size()," verified current-state paths and first-cut results")
	var file := FileAccess.open(directory.path_join("manifest.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"scope":"Dedicated test AVD only; generated by production SaveStore",
		"content_version":Store.CONTENT_VERSION,"fixtures":manifest,"errors":errors},"\t"))
	print("FIXTURE RESULT: ",manifest.size()," verified files; ",errors," errors")
	quit(0 if errors == 0 else 1)

func _hint_oracle(state: Dictionary,level: Dictionary) -> Dictionary:
	var answer: Dictionary=Solver.solve(state,level,{"node_budget":50000,"time_budget_ms":1500,"slice_ms":3})
	if answer.status!="SOLVED" or answer.path.is_empty() or not Solver.verify_path(state,level,answer.path):
		printerr("HINT ORACLE FAIL: level",level.id," ",answer.status)
		return {}
	var move: Dictionary=answer.path[0]
	var expected := Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	return {"level_id":int(level.id),"state":state,"move":move,"expected_after":expected}
