class_name HintController
extends Node
## Presentation-independent, cancellable frame-sliced current-state search.

signal result_ready(result: Dictionary, revision: int, state_key: String)
var busy := false
var _solver: FactorySolver
var _revision := -1
var _key := ""
var _generation := 0
var _slice_ms := 3.0

func _ready() -> void:
	set_process(false)

func request(state: Dictionary, level: Dictionary, revision: int, options: Dictionary = {}) -> void:
	cancel()
	var configured := {
		"node_budget":int(ProjectSettings.get_setting("puzzle/hints/node_budget",50000)),
		"time_budget_ms":float(ProjectSettings.get_setting("puzzle/hints/time_budget_ms",1500))}
	configured.merge(options,true)
	_slice_ms = maxf(0.05,float(options.get("slice_ms",ProjectSettings.get_setting("puzzle/hints/slice_ms",3))))
	_revision = revision
	_key = FactorySolver.state_key(state,level)
	_solver = FactorySolver.new()
	_solver.begin(state,level,configured)
	busy = true
	set_process(true)

func cancel() -> void:
	_generation += 1
	if _solver != null: _solver.cancel()
	_solver = null
	busy = false
	set_process(false)

func _process(_delta: float) -> void:
	if not busy or _solver == null: return
	var token := _generation
	var answer := _solver.step(_slice_ms)
	if answer.status == "SEARCHING": return
	if token != _generation: return
	busy = false
	set_process(false)
	result_ready.emit(answer,_revision,_key)

func _exit_tree() -> void:
	cancel()
