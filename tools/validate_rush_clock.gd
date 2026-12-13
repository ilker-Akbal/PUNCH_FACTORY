extends SceneTree
## Injected monotonic time: no host clock changes, UI automation or player save.
const Clock = preload("res://scripts/services/rush_clock.gd")
var tick := 1000
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _now() -> int:
	return tick

func _run() -> void:
	var clock := Clock.new()
	clock.configure(90000, Callable(self, "_now"))
	tick += 30000
	_expect(clock.checkpoint() == 90000 and not clock.can_cut(), "Configured countdown is inactive and blocks cuts")
	clock.start()
	tick += 137
	_expect(clock.checkpoint() == 89863, "Active monotonic elapsed milliseconds are charged exactly")
	# Thinking, drags, invalid inputs, hint work and animations deliberately have
	# no special clock API: ordinary elapsed active time is charged throughout.
	tick += 1500
	_expect(clock.checkpoint() == 88363, "Hint-search/normal-animation interval remains active time")
	clock.pause()
	tick += 86400000
	_expect(clock.checkpoint() == 88363 and not clock.can_cut(), "Long background pause consumes no time and rejects cuts")
	clock.resume()
	tick += 363
	_expect(clock.checkpoint() == 88000, "Resume continues saved remainder without resetting duration")
	clock.resume()
	tick += 500
	_expect(clock.checkpoint() == 87500, "Repeated resume cannot reset an active clock anchor")
	clock.begin_loading()
	tick += 2500
	_expect(clock.checkpoint() == 87500 and not clock.can_cut(), "Covered content loading excludes its interval and rejects cuts")
	clock.begin_loading()
	tick += 1000
	clock.end_loading()
	tick += 700
	_expect(clock.checkpoint() == 87500 and clock.is_loading(), "Nested loading stays suspended until final end")
	clock.end_loading()
	tick += 500
	_expect(clock.checkpoint() == 87000 and clock.can_cut(), "Finishing loading resumes only the remaining active budget")
	clock.begin_loading()
	clock.pause()
	tick += 5000
	clock.end_loading()
	tick += 5000
	_expect(clock.checkpoint() == 87000 and not clock.is_running(), "Background pause during loading cannot accidentally restart timing")
	clock.resume()
	tick += 86999
	_expect(clock.can_cut() and clock.remaining_ms == 1, "Final cut acceptance is strictly before the deadline")
	tick += 1
	_expect(clock.checkpoint() == 0 and not clock.can_cut(), "At exact zero further logical cuts are rejected")
	tick += 60000
	_expect(clock.checkpoint() == 0 and clock.resume() == 0, "Expiration saturates at zero under low FPS and repeated events")
	clock.configure(40000, Callable(self, "_now"))
	clock.start()
	tick += 4000
	clock.pause()
	var portable := clock.remaining_ms
	var reopened := Clock.new()
	tick = 20 # A new process has an unrelated monotonic origin.
	reopened.configure(portable, Callable(self, "_now"))
	tick += 100000
	_expect(reopened.checkpoint() == 36000, "Only remainder is portable; a new process origin is irrelevant while paused")
	reopened.resume()
	tick += 250
	_expect(reopened.checkpoint() == 35750, "Clean paused reload resumes exactly the persisted remaining time")
	var before := reopened.remaining_ms
	tick -= 5000
	_expect(reopened.checkpoint() == before, "A regressed injected source never grants additional time")
	tick += 5100
	_expect(reopened.checkpoint() == before - 100, "Accounting resumes after a regressed source catches up")
	clock.configure(-100, Callable(self, "_now"))
	_expect(clock.start() == 0, "Negative loaded remainder is bounded at zero")
	clock.configure(1000000, Callable(self, "_now"))
	_expect(clock.start() == 90000, "Configured run cannot exceed the 90-second cap")
	var report := {"result":"PASS" if failures.is_empty() else "FAIL", "checks":checks, "failures":failures,
		"scope":"Production RushClock with injected monotonic time; not a real-time/device or human-play measurement"}
	DirAccess.make_dir_recursive_absolute("res://build/test-results")
	var file := FileAccess.open("res://build/test-results/rush-clock.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t",true))
	file.close()
	print("RUSH CLOCK RESULT: ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
