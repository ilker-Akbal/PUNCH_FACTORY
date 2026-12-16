class_name FactorySolver
extends RefCounted
## Incremental deterministic DFS. A hint is the first step of a replay-verified
## completion path from a private snapshot of the current board, never a queue.

const Rules = preload("res://scripts/core/rules.gd")
var _level: Dictionary = {}
var _initial: Dictionary = {}
var _frames: Array = []
var _visited: Dictionary = {}
var _context: String = ""
var _status := "UNKNOWN"
var _reason := "not_started"
var _path: Array = []
var _started_us := 0
var _finished_us := 0
var _active_us := 0
var _expanded := 0
var _node_budget := 50000
var _time_budget_ms := 1500.0
var _max_slice_ms := 0.0

static func context_key(level: Dictionary) -> String:
	# Includes all rule-bearing level content (and its version), so future changes
	# cannot reuse an answer merely because the visible top colors happen to match.
	return ("rules:0.2.0:" + JSON.stringify(level,"",true)).sha256_text()

static func _position_key(state: Dictionary) -> String:
	return JSON.stringify({"level_id":int(state.level_id),"board":Rules.normalize_board(state.board),
		"pins":Rules.normalize_pins(state.get("pins",[])),"remaining":state.remaining},"",true)

static func state_key(state: Dictionary, level: Dictionary) -> String:
	return (context_key(level) + _position_key(state)).sha256_text()

func begin(state: Dictionary, level: Dictionary, options: Dictionary = {}) -> void:
	_level = level.duplicate(true)
	_initial = Rules.normalize_state(state)
	_initial.history = []
	_context = context_key(_level)
	_frames = []
	_visited = {}
	_path = []
	_expanded = 0
	_node_budget = maxi(0,int(options.get("node_budget",50000)))
	_time_budget_ms = maxf(0,float(options.get("time_budget_ms",1500)))
	_started_us = Time.get_ticks_usec()
	_finished_us = 0
	_active_us = 0
	_max_slice_ms = 0
	_status = "SEARCHING"
	_reason = ""
	if Rules.is_complete(_initial):
		_finish("SOLVED",[],"already_complete")
		return
	_push(_initial,[])
	_active_us = Time.get_ticks_usec() - _started_us

func _push(state: Dictionary, path: Array) -> void:
	var key := _position_key(state)
	_visited[key] = true
	_frames.append({"state":state,"path":path,"moves":[],"next":0,"expanded":false})

func step(slice_ms: float = 3.0) -> Dictionary:
	if _status != "SEARCHING": return result()
	var slice_start := Time.get_ticks_usec()
	var slice_us := maxi(1,int(slice_ms * 1000))
	# A cooperative search yields to rendering. Keep the time between calls
	# in elapsed_ms, but charge only actual search slices to the work limit.
	while _status == "SEARCHING":
		var spent := Time.get_ticks_usec() - slice_start
		if float(_active_us + spent) / 1000.0 >= _time_budget_ms:
			_finish("UNKNOWN",[],"time_budget")
			break
		if spent >= slice_us: break
		if _frames.is_empty():
			_finish("UNSOLVABLE",[],"exhausted")
			break
		var frame: Dictionary = _frames.back()
		if not frame.expanded:
			if _expanded >= _node_budget:
				_finish("UNKNOWN",[],"node_budget")
				break
			_expanded += 1
			frame.expanded = true
			if Rules.is_complete(frame.state):
				if verify_path(_initial,_level,frame.path): _finish("SOLVED",frame.path,"verified")
				else: _finish("UNKNOWN",[],"verification_failed")
				break
			if _insufficient_material(frame.state):
				_frames.pop_back()
				continue
			frame.moves = Rules.valid_moves(frame.state,_level)
			continue
		if int(frame.next) >= frame.moves.size():
			_frames.pop_back()
			continue
		var move: Dictionary = frame.moves[frame.next]
		frame.next = int(frame.next) + 1
		var child := Rules.cut(frame.state,_level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		child.history = []
		var key := _position_key(child)
		if _visited.has(key): continue
		var path: Array = frame.path.duplicate(true)
		path.append(move.duplicate(true))
		_push(child,path)
	var slice_end := _finished_us if _finished_us > 0 else Time.get_ticks_usec()
	var duration := slice_end - slice_start
	_active_us += duration
	_max_slice_ms = maxf(_max_slice_ms,float(duration)/1000.0)
	return result()

func _insufficient_material(state: Dictionary) -> bool:
	# Necessary condition only: every future piece consumes its listed colors once.
	# Buried layers count as available, so this never rules out a reachable reveal.
	var available := [0,0,0,0,0]
	for row: Array in state.board:
		for cell in row:
			for color in Rules.layers(cell):
				if int(color) >= 1 and int(color) <= 4: available[int(color)] += 1
	var needed := [0,0,0,0,0]
	for recipe: Dictionary in _level.recipes:
		var remaining := int(state.remaining.get(str(recipe.id),0))
		for cell: Array in recipe.cells: needed[int(cell[2])] += remaining
	for color in range(1,5):
		if needed[color] > available[color]: return true
	return false

static func verify_path(state: Dictionary, level: Dictionary, path: Array) -> bool:
	var replay := Rules.normalize_state(state)
	for move: Dictionary in path:
		var anchor := Vector2i(int(move.x),int(move.y))
		if not Rules.can_cut(replay,level,str(move.recipe),anchor,int(move.rotation)): return false
		replay = Rules.cut(replay,level,str(move.recipe),anchor,int(move.rotation))
	return Rules.is_complete(replay)

func _finish(status: String, path: Array, reason: String) -> void:
	_status = status
	_path = path.duplicate(true)
	_reason = reason
	_finished_us = Time.get_ticks_usec()
	_frames.clear()

func cancel() -> void:
	_finish("UNKNOWN",[],"cancelled")

func result() -> Dictionary:
	var until := _finished_us if _finished_us > 0 else Time.get_ticks_usec()
	return {"status":_status,"path":_path.duplicate(true),"expanded":_expanded,
		"elapsed_ms":float(until - _started_us)/1000.0,"active_ms":float(_active_us)/1000.0,
		"max_slice_ms":_max_slice_ms,
		"reason":_reason,"state_key":(_context + _position_key(_initial)).sha256_text() if not _initial.is_empty() else ""}

static func solve(state: Dictionary, level: Dictionary, options: Dictionary = {}) -> Dictionary:
	var search = load("res://scripts/core/solver.gd").new()
	search.begin(state,level,options)
	var answer: Dictionary = search.result()
	while answer.status == "SEARCHING": answer = search.step(float(options.get("slice_ms",3)))
	return answer
