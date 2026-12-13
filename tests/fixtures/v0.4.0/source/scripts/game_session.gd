class_name FactorySession
extends RefCounted

signal committed(before: Dictionary, after: Dictionary, recipe: String, anchor: Vector2i, rotation: int)
signal changed
var level: Dictionary
var state: Dictionary
var busy: bool = false
var closed: bool = false
var revision: int = 0
var mode: String = "campaign"
var action_guard: Callable

func setup(level_data: Dictionary, saved: Dictionary = {}, mode_id: String = "campaign") -> void:
	level = level_data
	mode = mode_id
	action_guard = Callable()
	state = saved.duplicate(true) if not saved.is_empty() else FactoryRules.new_state(level)
	busy = false
	closed = false
	revision += 1

func request_cut(recipe: String, anchor: Vector2i, rotation: int) -> bool:
	if busy or closed or not FactoryRules.can_cut(state, level, recipe, anchor, rotation): return false
	if action_guard.is_valid() and not bool(action_guard.call("cut")): return false
	busy = true
	var previous = state
	state = FactoryRules.cut(state, level, recipe, anchor, rotation)
	revision += 1
	if FactoryRules.is_complete(state): closed = true
	committed.emit(previous, state, recipe, anchor, rotation)
	return true

func release_animation(token: int) -> void:
	if token == revision: busy = false

func undo() -> bool:
	if busy or closed or state.history.is_empty(): return false
	if action_guard.is_valid() and not bool(action_guard.call("undo")): return false
	state = FactoryRules.undo(state)
	revision += 1
	changed.emit()
	return true

func restart() -> void:
	if busy: return
	state = FactoryRules.new_state(level)
	closed = false
	revision += 1
	changed.emit()
