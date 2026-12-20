class_name FactoryModes
extends RefCounted
## Pure mode transactions. A caller publishes this entire candidate only after save.

const Rules = preload("res://scripts/core/rules.gd")
const Generator = preload("res://scripts/core/order_generator.gd")
const Economy = preload("res://scripts/core/economy.gd")
const MODES := ["daily", "endless", "rush"]
const STATUSES := ["ACTIVE", "PAUSED", "COMPLETE", "FINISHED", "INTERRUPTED"]
const RUSH_DURATION_MS := 90000
const HISTORY_LIMIT := 6

static func fresh() -> Dictionary:
	return {"daily":{}, "endless":{}, "rush":{}, "records":{}}

static func unlocked(profile: Dictionary) -> bool:
	var unique: Dictionary = {}
	var campaign_limit=int(Economy.catalog().campaign_level_count)
	for value in profile.get("completed", []):
		if _integer(value) and int(value) >= 1 and int(value) <= campaign_limit: unique[int(value)] = true
	return unique.size() >= 30

static func utc_day(unix_seconds: int) -> String:
	var date := Time.get_datetime_dict_from_unix_time(unix_seconds)
	return "%04d-%02d-%02d" % [date.year, date.month, date.day]

static func valid_day(day: String) -> bool:
	return Economy.valid_day(day)

static func command(profile: Dictionary, data: Dictionary, campaign: Array = []) -> Dictionary:
	var mode := str(data.get("mode", ""))
	if mode not in MODES: return _reject(profile, "invalid_mode")
	if not unlocked(profile): return _reject(profile, "mode_locked")
	var candidate := profile.duplicate(true)
	if not candidate.get("modes") is Dictionary: candidate.modes = fresh()
	var kind := str(data.get("type", ""))
	if kind == "start": return _start(profile, candidate, mode, data)
	var run: Dictionary = candidate.modes.get(mode, {})
	if run.is_empty(): return _reject(profile, "no_run")
	if str(data.get("run_id", "")) != str(run.run_id) or not _integer(data.get("order_index")) or int(data.order_index) != int(run.order_index):
		return _reject(profile, "stale_command")
	if str(run.status) in ["COMPLETE", "FINISHED", "INTERRUPTED"]:
		if kind in ["finish", "expire", "interrupt"]: return _result(profile, candidate, {})
		return _reject(profile, "run_closed")
	var event := {"order_completed":false, "run_completed":false, "coins":0, "score_added":0}
	if mode == "rush" and data.has("remaining_ms"):
		if not _integer(data.remaining_ms) or int(data.remaining_ms) < 0 or int(data.remaining_ms) > int(run.remaining_ms):
			return _reject(profile, "invalid_remaining_time")
		run.remaining_ms = int(data.remaining_ms)
	if kind == "resume":
		if run.status == "PAUSED": run.status = "ACTIVE"
	elif kind == "pause":
		run.status = "PAUSED"
	elif kind == "restart_paused":
		if run.status != "PAUSED": return _reject(profile, "run_active")
		if mode=="rush" and int(run.remaining_ms)<=0: return _reject(profile,"timer_expired")
		run.active=Rules.new_state(run.level)
		if mode=="daily" and run.has("daily_moves"):run.daily_moves[int(run.order_index)-1].clear()
		_assist(run)
	elif kind == "checkpoint":
		pass
	elif kind in ["finish", "expire", "interrupt"]:
		if mode == "daily": return _reject(profile, "daily_must_complete")
		if kind == "expire" and (mode != "rush" or int(run.remaining_ms) != 0): return _reject(profile, "timer_not_expired")
		if kind == "interrupt" and mode != "rush": return _reject(profile, "invalid_command")
		run.status = "INTERRUPTED" if kind == "interrupt" else "FINISHED"
		if kind == "interrupt": run.remaining_ms = 0
		event.run_completed = true
	elif kind in ["cut", "undo", "hint", "restart"]:
		if run.status != "ACTIVE": return _reject(profile, "run_paused")
		if mode == "rush" and int(run.remaining_ms) <= 0: return _reject(profile, "timer_expired")
		if kind == "cut":
			# A positive sampled remaining_ms is the acceptance boundary. Animation
			# and later rendering cannot revoke a logically completed product.
			if mode == "rush" and not data.has("remaining_ms"): return _reject(profile, "missing_acceptance_time")
			if not _integer(data.get("x")) or not _integer(data.get("y")) or not _integer(data.get("rotation")):
				return _reject(profile, "invalid_move")
			var anchor := Vector2i(int(data.x), int(data.y))
			var recipe := str(data.get("recipe", ""))
			if not Rules.can_cut(run.active, run.level, recipe, anchor, int(data.rotation)): return _reject(profile, "invalid_move")
			run.active = Rules.cut(run.active, run.level, recipe, anchor, int(data.rotation))
			if mode=="daily" and run.has("daily_moves"):
				run.daily_moves[int(run.order_index)-1].append({"recipe":recipe,"x":anchor.x,"y":anchor.y,"rotation":int(data.rotation)})
			if Rules.is_complete(run.active):
				if not _complete_order(run, event): return _reject(profile, "generation_failed")
				if run.status == "COMPLETE":
					candidate.modes[mode] = run
					var reward: Dictionary = Economy.daily_completion(candidate, str(run.day), campaign)
					if not reward.ok: return _reject(profile, str(reward.error))
					candidate = reward.profile
					run = candidate.modes[mode]
					event.merge(reward.event, true)
		elif kind == "undo":
			if run.active.history.is_empty(): return _reject(profile, "nothing_to_undo")
			run.active = Rules.undo(run.active)
			if mode=="daily" and run.has("daily_moves"):run.daily_moves[int(run.order_index)-1].pop_back()
			_assist(run)
		elif kind == "hint":
			if str(data.get("status", "")) == "SOLVED": _assist(run)
		elif kind == "restart":
			run.active = Rules.new_state(run.level)
			if mode=="daily" and run.has("daily_moves"):run.daily_moves[int(run.order_index)-1].clear()
			_assist(run)
	else:
		return _reject(profile, "invalid_command")
	candidate.modes[mode] = run
	_record(candidate.modes, run)
	return _result(profile, candidate, event)

static func _start(original: Dictionary, candidate: Dictionary, mode: String, data: Dictionary) -> Dictionary:
	var run_id := str(data.get("run_id", ""))
	var seed := str(data.get("seed", ""))
	if not _token(run_id,128) or not _token(seed,256): return _reject(original, "invalid_run_identity")
	var previous: Dictionary = candidate.modes.get(mode, {})
	if not previous.is_empty():
		if previous.run_id == run_id: return _reject(original, "duplicate_run_id")
		if previous.status in ["ACTIVE", "PAUSED"] and data.get("replace", false) != true:
			return _reject(original, "active_run_exists")
		# Replacing a Rush run closes its existing durable score first.
		if mode == "rush" and previous.status in ["ACTIVE", "PAUSED"]:
			previous.status = "FINISHED"
			_record(candidate.modes, previous)
	var orders: Array = []
	var day := str(data.get("day", ""))
	var level: Dictionary
	if mode == "daily":
		if not valid_day(day): return _reject(original, "invalid_day")
		orders = Generator.daily_series(day, str(data.get("content_version", Generator.CONTENT_VERSION)))
		if orders.size() != 3: return _reject(original, "generation_failed")
		level = orders[0].duplicate(true)
		seed = str(level.generation_seed)
	else:
		level = Generator.generate(mode, seed, 1, [], {"content_version":str(data.get("content_version", Generator.CONTENT_VERSION))})
	if level.is_empty(): return _reject(original, "generation_failed")
	var run := {"mode":mode, "run_id":run_id, "seed":seed, "order_index":1,
		"content_version":str(level.content_version), "generator_version":str(level.generator_version),
		"rules_version":str(level.rules_version), "level":level, "active":Rules.new_state(level),
		"status":"ACTIVE", "assisted":false, "order_assisted":false,
		"total_completed":0, "clean_streak":0, "best_clean":0,
		"template_history":[str(level.template_id)]}
	if mode == "daily":
		run.day = day
		run.orders = orders
		# These are the accepted actions, never a client assertion of eligibility.
		# Runs from older versions keep their unconditional offline reward.
		run.daily_moves=[[],[],[]]
	if mode == "rush":
		run.remaining_ms = RUSH_DURATION_MS
		run.score = 0
		run.credited_order_ids = []
	candidate.modes[mode] = run
	_record(candidate.modes, run)
	return _result(original, candidate, {"started":true, "coins":0, "score_added":0})

static func _complete_order(run: Dictionary, event: Dictionary) -> bool:
	run.total_completed = int(run.total_completed) + 1
	run.clean_streak = 0 if run.order_assisted else int(run.clean_streak) + 1
	run.best_clean = maxi(int(run.best_clean), int(run.clean_streak))
	event.order_completed = true
	if run.mode == "rush":
		var credit := "%s:%d" % [run.run_id, run.order_index]
		if not run.credited_order_ids.has(credit):
			run.credited_order_ids.append(credit)
			run.score = int(run.score) + 100
			event.score_added = 100
	if run.mode == "daily" and int(run.order_index) == 3:
		run.status = "COMPLETE"
		event.run_completed = true
		return true
	run.order_index = int(run.order_index) + 1
	var level: Dictionary
	if run.mode == "daily": level = run.orders[int(run.order_index)-1].duplicate(true)
	else: level = Generator.generate(str(run.mode), str(run.seed), int(run.order_index), run.template_history, {"content_version":str(run.content_version)})
	if level.is_empty(): return false
	run.level = level
	run.active = Rules.new_state(level)
	run.order_assisted = false
	run.template_history.append(str(level.template_id))
	while run.template_history.size() > HISTORY_LIMIT: run.template_history.pop_front()
	return true

static func _assist(run: Dictionary) -> void:
	run.assisted = true
	run.order_assisted = true

static func _record(modes: Dictionary, run: Dictionary) -> void:
	var version := str(run.rules_version)
	if not modes.records.has(version): modes.records[version] = {"endless_total":0, "endless_clean":0, "rush_best":0, "rush_unassisted":0}
	var record: Dictionary = modes.records[version]
	if run.mode == "endless":
		record.endless_total = maxi(int(record.endless_total), int(run.total_completed))
		record.endless_clean = maxi(int(record.endless_clean), int(run.best_clean))
	elif run.mode == "rush":
		record.rush_best = maxi(int(record.rush_best), int(run.score))
		if run.status in ["FINISHED", "INTERRUPTED"] and not run.assisted:
			record.rush_unassisted = maxi(int(record.rush_unassisted), int(run.score))

static func interrupt_active(profile: Dictionary) -> Dictionary:
	var candidate := profile.duplicate(true)
	var run: Dictionary = candidate.get("modes", {}).get("rush", {})
	if not run.is_empty() and run.status == "ACTIVE":
		run.status = "INTERRUPTED"
		run.remaining_ms = 0
		_record(candidate.modes, run)
	return candidate

static func validate(value: Variant, active_validator: Callable) -> Dictionary:
	if not value is Dictionary or value.size() != 4: return _invalid("invalid_modes")
	for mode in MODES:
		if not value.get(mode) is Dictionary: return _invalid("invalid_run")
		if not value[mode].is_empty() and not _valid_run(value[mode], mode, active_validator): return _invalid("invalid_" + mode)
	if not value.get("records") is Dictionary: return _invalid("invalid_records")
	for version in value.records:
		if not version is String or not _token(version,128): return _invalid("invalid_record_version")
		var record: Variant = value.records[version]
		if not record is Dictionary or record.size() != 4: return _invalid("invalid_record")
		for key in ["endless_total", "endless_clean", "rush_best", "rush_unassisted"]:
			if not _natural(record.get(key)): return _invalid("invalid_record_value")
		if int(record.endless_clean) > int(record.endless_total) or int(record.rush_unassisted) > int(record.rush_best) or int(record.rush_best) % 100 != 0 or int(record.rush_unassisted) % 100 != 0:
			return _invalid("invalid_record_bounds")
	for mode in MODES:
		var run: Dictionary = value[mode]
		if run.is_empty(): continue
		if not value.records.has(str(run.rules_version)): return _invalid("missing_record")
		var record: Dictionary = value.records[str(run.rules_version)]
		if mode == "endless" and (int(record.endless_total) < int(run.total_completed) or int(record.endless_clean) < int(run.best_clean)): return _invalid("record_below_run")
		if mode == "rush" and int(record.rush_best) < int(run.score): return _invalid("record_below_run")
	return {"ok":true, "error":"", "modes":value.duplicate(true)}

static func _valid_run(run: Dictionary, mode: String, active_validator: Callable) -> bool:
	if run.get("mode") != mode or run.get("status") not in STATUSES: return false
	for key in ["run_id", "seed", "content_version", "generator_version", "rules_version"]:
		if not run.get(key) is String or not _token(run[key],256): return false
	for key in ["order_index", "total_completed", "clean_streak", "best_clean"]:
		if not _natural(run.get(key)): return false
	if int(run.order_index) < 1 or int(run.clean_streak) > int(run.best_clean) or int(run.best_clean) > int(run.total_completed): return false
	if not run.get("assisted") is bool or not run.get("order_assisted") is bool or (run.order_assisted and not run.assisted): return false
	if not Generator.validate_level(run.get("level")): return false
	var level: Dictionary = run.level
	for key in ["content_version", "generator_version", "rules_version", "mode", "order_index"]:
		if level.get(key) != run.get(key): return false
	if level.get("generation_seed") != run.seed or mode not in level.allowed_modes: return false
	if mode == "rush" and (not level.rush_eligible or level.difficulty_group not in ["easy", "medium"]): return false
	if mode == "endless":
		if int(run.order_index) <= 5 and level.difficulty_group != "easy": return false
		if int(run.order_index) > 5 and int(run.order_index) <= 15 and level.difficulty_group != "medium": return false
	if not run.get("active") is Dictionary or not active_validator.is_valid() or not bool(active_validator.call(run.active,level)): return false
	if not run.get("template_history") is Array or run.template_history.is_empty() or run.template_history.size() > HISTORY_LIMIT: return false
	for template in run.template_history:
		if not template is String or not _token(template,128): return false
	if run.template_history.back() != level.template_id: return false
	var complete := Rules.is_complete(run.active)
	if mode == "daily":
		if run.status not in ["ACTIVE", "PAUSED", "COMPLETE"] or not run.get("day") is String or not valid_day(run.day): return false
		if run.seed != run.day: return false
		if run.has("daily_moves"):
			if not run.daily_moves is Array or run.daily_moves.size()!=3:return false
			for moves in run.daily_moves:
				if not moves is Array or moves.size()>Generator.MAX_CUTS:return false
				for move in moves:
					if not move is Dictionary or move.size()!=4 or not FactoryAssists.valid_move_shape(move):return false
		if not run.get("orders") is Array or run.orders.size() != 3 or int(run.order_index) > 3: return false
		var templates: Array = []
		for index in range(3):
			if not Generator.validate_level(run.orders[index]): return false
			var order: Dictionary = run.orders[index]
			if order.get("mode") != "daily" or not _integer(order.get("order_index")) or int(order.order_index) != index + 1: return false
			if order.get("generation_seed") != run.day or "daily" not in order.allowed_modes or order.difficulty_group != ["easy", "medium", "advanced"][index]: return false
			if templates.has(order.template_id): return false
			templates.append(order.template_id)
			for key in ["content_version", "generator_version", "rules_version"]:
				if order.get(key) != run.get(key): return false
		if run.level != run.orders[int(run.order_index)-1]: return false
		if run.status == "COMPLETE": return complete and int(run.total_completed) == 3 and int(run.order_index) == 3
		return not complete and int(run.total_completed) == int(run.order_index)-1
	if run.status == "COMPLETE" or complete or int(run.total_completed) != int(run.order_index)-1: return false
	if mode == "endless": return run.status != "INTERRUPTED"
	if not _natural(run.get("remaining_ms")) or int(run.remaining_ms) > RUSH_DURATION_MS or not _natural(run.get("score")): return false
	if int(run.score) != int(run.total_completed)*100 or not run.get("credited_order_ids") is Array or run.credited_order_ids.size() != int(run.total_completed): return false
	for index in range(run.credited_order_ids.size()):
		if run.credited_order_ids[index] != "%s:%d" % [run.run_id,index+1]: return false
	return run.status != "INTERRUPTED" or int(run.remaining_ms) == 0

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))

static func _natural(value: Variant) -> bool:
	return _integer(value) and int(value) >= 0 and float(value) <= 9007199254740991.0

static func _token(value: String, limit: int) -> bool:
	return not value.strip_edges().is_empty() and value.length() <= limit

static func _invalid(error: String) -> Dictionary:
	return {"ok":false, "error":error, "modes":{}}

static func _reject(profile: Dictionary, error: String) -> Dictionary:
	return {"ok":false, "changed":false, "profile":profile.duplicate(true), "event":{}, "error":error}

static func _result(original: Dictionary, candidate: Dictionary, event: Dictionary) -> Dictionary:
	return {"ok":true, "changed":candidate != original, "profile":candidate, "event":event, "error":""}
