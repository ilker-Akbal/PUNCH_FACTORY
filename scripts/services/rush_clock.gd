class_name RushClock
extends RefCounted
## Process-local monotonic active-time accounting. Only remaining_ms is persisted.

const DURATION_MS := 90000
var remaining_ms := DURATION_MS
var running := false
var _now: Callable
var _last_tick := 0
var _loading_depth := 0

func configure(milliseconds: int = DURATION_MS, provider: Callable = Callable()) -> void:
	remaining_ms = clampi(milliseconds, 0, DURATION_MS)
	_now = provider if provider.is_valid() else Callable(Time, "get_ticks_msec")
	running = false
	_loading_depth = 0
	_last_tick = int(_now.call())

func start() -> int:
	return resume()

func resume() -> int:
	if not _now.is_valid(): configure(remaining_ms)
	if not running:
		_last_tick = int(_now.call())
		running = remaining_ms > 0
	return checkpoint()

func checkpoint() -> int:
	if not _now.is_valid(): configure(remaining_ms)
	if running and _loading_depth == 0:
		var tick := int(_now.call())
		var elapsed := maxi(0, tick - _last_tick)
		remaining_ms = maxi(0, remaining_ms - elapsed)
		_last_tick = maxi(_last_tick, tick)
		if remaining_ms == 0: running = false
	return remaining_ms

func pause() -> int:
	checkpoint()
	running = false
	return remaining_ms

func begin_loading() -> int:
	checkpoint()
	_loading_depth += 1
	return remaining_ms

func end_loading() -> int:
	if _loading_depth > 0:
		_loading_depth -= 1
		if _loading_depth == 0: _last_tick = int(_now.call())
	return remaining_ms

func can_cut() -> bool:
	return running and _loading_depth == 0 and checkpoint() > 0

func is_running() -> bool:
	return running

func is_loading() -> bool:
	return _loading_depth > 0

func get_remaining_ms() -> int:
	return checkpoint()
