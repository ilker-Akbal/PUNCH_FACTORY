extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var store=SaveStore.new("user://phase5-cpu-probe/progress.json")
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	store.load_profile(levels)
	var envelope=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.4.0/reference.json"))
	var profile=store._sanitize_profile(JSON.parse_string(envelope.payload))
	var measurements=[]
	for i in range(12):
		var started=Time.get_ticks_usec()
		if not store.save_profile(profile):
			print("CPU_PROBE_ERROR:",store.last_error)
			quit(1)
			return
		measurements.append((Time.get_ticks_usec()-started)/1000.0)
	print("PERSISTENCE_CPU_MS:",JSON.stringify(measurements))
	quit()
