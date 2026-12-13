extends SceneTree
## One-time capture, only runnable against the unmodified 0.1.0 implementation.
## Stored artifacts are regression oracles, not a second rule implementation.
const Rules = preload("res://scripts/core/rules.gd")
const Store = preload("res://scripts/services/save_store.gd")

func _initialize() -> void:
	if Store.SCHEMA_VERSION != 1 or Store.CONTENT_VERSION != "0.1.0":
		printerr("Refusing to replace legacy fixtures with a newer implementation")
		quit(1)
		return
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.1.0/levels.json"))
	var directory := ProjectSettings.globalize_path("res://tests/fixtures/v0.1.0")
	var traces: Array = []
	for level: Dictionary in levels:
		var state := Rules.new_state(level)
		var states: Array = [state.duplicate(true)]
		var moves_at_states: Array = [Rules.valid_moves(state,level)]
		for move: Dictionary in level.solution:
			if not Rules.can_cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation)):
				printerr("Legacy capture illegal solution at level",level.id)
				quit(1)
				return
			state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
			states.append(state.duplicate(true))
			moves_at_states.append(Rules.valid_moves(state,level))
		if not Rules.is_complete(state):
			quit(1)
			return
		traces.append({"level_id":int(level.id),"solution":level.solution,"states":states,"valid_moves":moves_at_states})
	var file := FileAccess.open(directory.path_join("solution_traces.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"schema_version":1,"content_version":"0.1.0","traces":traces},"\t"))
	file.close()
	for kind in ["midway","partial","completed30"]:
		var target := directory.path_join(kind+".json")
		var store := Store.new(target)
		store.load_profile(levels)
		var profile := store.fresh_profile()
		profile.settings={"language":"tr","sound":false,"haptics":true}
		var completed_count := 10 if kind=="midway" else (7 if kind=="partial" else 30)
		for id in range(1,completed_count+1): profile=store.complete_level(profile,id)
		if kind=="midway":
			profile.active=Rules.new_state(levels[10])
			var move: Dictionary=levels[10].solution[0]
			profile.active=Rules.cut(profile.active,levels[10],str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		if not store.save_profile(profile):
			printerr("Legacy capture save failed:",store.last_error)
			quit(1)
			return
		var readback := Store.new(target).load_profile(levels)
		if readback.active != profile.active or readback.completed != profile.completed or readback.settings != profile.settings:
			printerr("Legacy capture roundtrip mismatch")
			quit(1)
			return
		print("CAPTURED 0.1.0 ",kind," completed=",readback.completed.size()," history=",readback.active.get("history",[]).size())
		DirAccess.remove_absolute(target+".bak")
	print("LEGACY CAPTURE: 30 complete traces, initial/legal-move oracles, 3 actual old-format records")
	quit(0)
