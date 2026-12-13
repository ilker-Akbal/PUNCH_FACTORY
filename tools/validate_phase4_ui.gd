extends SceneTree
## Real application/controller/session with isolated saves. Tweens are accelerated;
## the injected monotonic clock tests acceptance, never actual 90-second duration.
const Economy = preload("res://scripts/core/economy.gd")
const Modes = preload("res://scripts/core/mode_rules.gd")
const Generator = preload("res://scripts/core/order_generator.gd")

class FailingStore extends SaveStore:
	var fail_next := false
	func save_profile(value: Dictionary) -> bool:
		if fail_next:
			fail_next = false
			last_error = "injected_write_failure"
			return false
		return super.save_profile(value)

var checks: Array = []
var failures: Array = []
var tick := 1000
var day_seconds := 1796947190
var save_path: String

func _initialize() -> void:
	call_deferred("_run")

func _now() -> int:
	return tick

func _utc() -> int:
	return day_seconds

func _check(label: String, condition: bool) -> void:
	checks.append({"check":label,"pass":condition})
	print(("PASS: " if condition else "FAIL: ") + label)
	if not condition: failures.append(label)

func _cut(app: Control, move: Dictionary) -> void:
	var screen: FactoryGameScreen = app.game
	for index in range(screen.cards.size()):
		if str(screen.cards[index].recipe.id) == str(move.recipe): screen.selected_index = index
	screen.rotations[str(move.recipe)] = int(move.rotation)
	screen._request(Vector2i(int(move.x),int(move.y)))

func _settle(app: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while app.session.busy and Time.get_ticks_msec() < deadline: await process_frame
	if app.session.busy: _check("Animation/controller settles within bounded wait",false)
	await process_frame

func _order(app: Control, except_final: bool = false) -> void:
	var moves: Array = app.session.level.solution.duplicate(true)
	var from: int = app.session.state.history.size()
	var until := moves.size() - (1 if except_final else 0)
	for index in range(from,until):
		_cut(app,moves[index])
		await _settle(app)

func _new_app(storage: SaveStore):
	var app = load("res://scenes/main.tscn").instantiate()
	app.store = storage
	root.add_child(app)
	app.set_process(false)
	app.sound.configure({"sound":false,"haptics":false})
	app.sound.haptics = false
	app.mode_controller.now_provider = Callable(self,"_now")
	app.mode_controller.utc_provider = Callable(self,"_utc")
	return app

func _run() -> void:
	Engine.time_scale = 8.0
	save_path = OS.get_cache_dir().path_join("punch-phase4-ui-%d.json" % OS.get_process_id())
	var storage := FailingStore.new(save_path)
	var app = _new_app(storage)
	var controller = app.mode_controller
	var prepared: Dictionary = storage.fresh_profile()
	for id in range(1,31): prepared = Economy.completion(prepared,id,app.levels).profile
	prepared.settings.sound = false
	prepared.settings.haptics = false
	_check("Prepare isolated30campaign profile via actual production transactions",app._commit_profile(prepared))
	app.start_level(31)
	var campaign_active: Dictionary = app.profile.active.duplicate(true)
	controller.open("daily")
	controller.start()
	_check("Daily starts in real game with distinct mode/session and frozen original UTC day",app.current_screen == "game" and app.session.mode == "daily" and app.profile.modes.daily.day == "2026-12-10" and app.profile.active == campaign_active)
	var first_level: Dictionary = app.session.level.duplicate(true)
	var initial: Dictionary = app.profile.duplicate(true)
	var hint := {"status":"SOLVED","path":first_level.solution.duplicate(true)}
	storage.fail_next = true
	app.game._hint_result(hint,app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
	_check("Failed assistance save publishes neither shown hint nor persistent help",app.game.hinted_move.is_empty() and not app.profile.modes.daily.assisted and app.profile == initial and app.save_failed)
	app.game._hint_result({"status":"UNKNOWN","path":[]},app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
	_check("Unknown real hint callback leaves assistance unmarked",not app.profile.modes.daily.assisted)
	app.game._hint_result(hint,app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
	_check("Solved hint is displayed only after sticky help is durably committed",not app.game.hinted_move.is_empty() and app.profile.modes.daily.assisted and not app.save_failed)
	await _order(app)
	_check("Real daily animation switches to saved second order without interim coins",app.profile.modes.daily.order_index == 2 and app.session.level == app.profile.modes.daily.level and app.profile.economy.wallet == 3000)
	day_seconds += 20
	controller.pause()
	_check("Daily pause retains original dated series across injected UTC midnight",app.profile.modes.daily.status == "PAUSED" and app.profile.modes.daily.day == "2026-12-10" and controller.today() == "2026-12-11")
	controller.resume()
	await _order(app)
	await _order(app,true)
	var final_move: Dictionary = app.session.level.solution.back().duplicate(true)
	var before_final: Dictionary = app.profile.duplicate(true)
	storage.fail_next = true
	_cut(app,final_move)
	await _settle(app)
	_check("Failed final daily transaction rolls back puzzle, reward and completion before success UI",app.current_screen == "game" and app.profile == before_final and app.session.state == before_final.modes.daily.active and not app.session.closed and app.save_failed)
	_cut(app,final_move)
	await _settle(app)
	_check("Retry final daily cut shows exactly one original-date100coin result",app.current_screen == "mode_result" and app.profile.economy.wallet == 3100 and app.profile.modes.daily.status == "COMPLETE" and app.profile.economy.daily_rewarded_ids == ["daily:2026-12-10"] and int(controller.last_event.coins) == 100)
	var done: Dictionary = app.profile.duplicate(true)
	controller.show_result()
	_check("Reopening real mode result is presentation-only",app.profile == done)
	controller.open("endless")
	controller.start()
	var endless_first: Dictionary = app.session.level.duplicate(true)
	_cut(app,endless_first.solution[0])
	await _settle(app)
	app.game._undo()
	_check("Real Endless undo changes puzzle while preserving persistent assistance and economy",app.session.state.history.is_empty() and app.profile.modes.endless.order_assisted and app.profile.economy.wallet == 3100)
	controller.restart()
	_check("Real Endless restart retains frozen order and assisted flag",app.session.level == endless_first and app.profile.modes.endless.order_assisted)
	await _order(app)
	await _order(app)
	_check("Two actual Endless products track total2 and current clean1",app.profile.modes.endless.total_completed == 2 and app.profile.modes.endless.clean_streak == 1 and app.profile.modes.endless.best_clean == 1)
	controller.pause()
	var endless_saved: Dictionary = app.profile.modes.endless.duplicate(true)
	controller.leave()
	controller.open("endless")
	controller.resume()
	_check("Leaving and resuming Endless keeps its frozen nextorder and exact history",app.session.level == endless_saved.level and app.session.state == endless_saved.active and app.profile.modes.daily == done.modes.daily)
	controller.finish()
	_check("Endless finish publishes local max records and zero extra coins",app.current_screen == "mode_result" and app.profile.modes.records[Generator.RULES_VERSION].endless_total == 2 and app.profile.economy.wallet == 3100)
	controller.open("rush")
	controller.start()
	var rush_seed: String = app.profile.modes.rush.seed
	var rush_first: Dictionary = app.session.level.duplicate(true)
	_check("Rush starts real session at90000ms with independent score",app.session.mode == "rush" and controller.clock.remaining_ms == 90000 and app.profile.modes.rush.score == 0)
	tick += 1000
	controller.tick()
	var remaining_before_resume: int = controller.clock.checkpoint()
	controller.resume()
	_check("A duplicate queued resume cannot restore elapsed active time",controller.clock.checkpoint() == remaining_before_resume)
	app.game.router.pointer = 4
	app.game.router.dragging = true
	tick += 2345
	controller.pause()
	var remainder: int = app.profile.modes.rush.remaining_ms
	var cover_style: StyleBoxFlat = controller.cover.get_theme_stylebox("panel")
	_check("Rush pause accounts elapsedtime, covers whole board opaquely and cancels drag",app.current_screen == "mode_pause" and app.profile.modes.rush.status == "PAUSED" and remainder == 86655 and controller.cover.size == Vector2(720,1280) and cover_style.bg_color.a == 1.0 and controller.cover.mouse_filter == Control.MOUSE_FILTER_STOP and not app.game.input_enabled and app.game.router.pointer == -1 and not app.game.router.dragging)
	var paused_state: Dictionary = app.session.state.duplicate(true)
	var first_move: Dictionary = app.session.level.solution[0]
	_cut(app,first_move)
	_check("Session guard refuses paused board cuts",app.session.state == paused_state)
	tick += 50000
	controller.tick()
	_check("Background interval does not reduce clean paused remainder",controller.clock.checkpoint() == remainder)
	app.queue_free()
	await process_frame
	app = _new_app(FailingStore.new(save_path))
	storage = app.store
	controller = app.mode_controller
	controller.open("rush")
	controller.finish()
	_check("Fresh process can finish saved paused Rush from detail without unconfigured-clock time inflation",app.current_screen == "mode_result" and app.profile.modes.rush.status == "FINISHED" and app.profile.modes.rush.remaining_ms <= remainder)
	controller.start(true)
	_check("Rush retry recreates seed and first order with new clean90secondrun",app.profile.modes.rush.seed == rush_seed and app.session.level == rush_first and app.profile.modes.rush.remaining_ms == 90000 and not app.profile.modes.rush.assisted)
	await _order(app,true)
	tick += 89999
	final_move = app.session.level.solution.back().duplicate(true)
	_cut(app,final_move)
	_check("Completing Rush cut enters covered loading before nextorder commit",controller.loading and not app.game.input_enabled and is_instance_valid(controller.cover))
	# The loading yield is intentionally excluded. Advance to the deadline only
	# after the logical completion has committed and animation is running.
	while controller.loading: await process_frame
	_check("Predeadline final cut durably scores100 before visual animation finishes",app.profile.modes.rush.score == 100 and app.profile.modes.rush.order_index == 2 and app.session.busy)
	tick += 1
	controller.tick()
	await _settle(app)
	_check("Animation crossing deadline ends once with credited100 and unassisted record",app.current_screen == "mode_result" and app.profile.modes.rush.score == 100 and app.profile.modes.rush.status == "FINISHED" and app.profile.modes.records[Generator.RULES_VERSION].rush_unassisted == 100)
	done = app.profile.duplicate(true)
	controller.expire()
	controller.show_result()
	_check("Repeated actual expiration/result callbacks cannot duplicate score or record",app.profile == done)
	controller.start(true)
	tick += 90000
	var unchanged: Dictionary = app.session.state.duplicate(true)
	_cut(app,app.session.level.solution[0])
	await process_frame
	_check("Real Session cut guard rejects the exact zero deadline before mutating state",app.session.state == unchanged and app.profile.modes.rush.score == 0 and app.profile.modes.rush.status == "FINISHED")
	controller.start(true)
	await _order(app,true)
	_cut(app,app.session.level.solution.back())
	controller.pause()
	await _settle(app)
	_check("Background pause during content-loading frame commits product once then remains covered and paused",app.profile.modes.rush.score == 100 and app.profile.modes.rush.status == "PAUSED" and app.current_screen == "mode_pause" and not controller.clock.is_running() and is_instance_valid(controller.cover) and not app.game.input_enabled)
	controller.resume()
	var before_animation_time: int = controller.clock.checkpoint()
	_cut(app,app.session.level.solution[0])
	_check("Ordinary nonfinal Rush cut animates without entering excluded content-loading time",app.session.busy and not controller.loading and controller.clock.is_running())
	tick += 300
	controller.pause()
	await _settle(app)
	_check("Pause during normal cut animation charges elapsed time and stays fully covered",app.current_screen == "mode_pause" and app.profile.modes.rush.status == "PAUSED" and app.profile.modes.rush.remaining_ms == before_animation_time-300 and is_instance_valid(controller.cover) and not app.game.input_enabled)
	controller.resume()
	_cut(app,app.session.level.solution[1])
	storage.fail_next = true
	tick += controller.clock.checkpoint()
	controller.tick()
	await _settle(app)
	_check("Failed expiration save during animation keeps blocked cover and never publishes a success result",app.current_screen == "game" and app.profile.modes.rush.status == "ACTIVE" and controller.finishing and app.save_failed and is_instance_valid(controller.cover) and not app.game.input_enabled and controller.clock.checkpoint() == 0)
	var failed_score: int = app.profile.modes.rush.score
	# Same callback used by the real retry-save button.
	controller.finishing = false
	controller.expire()
	_check("Expiration save retry publishes one committed terminal score with zero remaining time",app.current_screen == "mode_result" and app.profile.modes.rush.status == "FINISHED" and app.profile.modes.rush.score == failed_score and app.profile.modes.rush.remaining_ms == 0 and not app.save_failed)
	_check("All real mode actions preserve campaign save, campaign count and currency isolation",app.profile.active == campaign_active and app.profile.completed.size() == 30 and app.profile.economy.wallet == 3100)
	app.queue_free()
	await process_frame
	Engine.time_scale = 1.0
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(save_path+suffix): DirAccess.remove_absolute(save_path+suffix)
	var report := {"result":"PASS" if failures.is_empty() else "FAIL", "checks":checks, "failures":failures,
		"scope":"Real app/controller/session/transactions with isolated files, injected time/IO failures and accelerated tweens; not native touch or real90second timing evidence"}
	var file := FileAccess.open("res://build/test-results/phase4-ui.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t",true))
	file.close()
	print("PHASE4 UI RESULT: ",checks.size()," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
