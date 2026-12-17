class_name FactoryRescueSearch
extends RefCounted
## The solver must exhaust each nearer position. UNKNOWN is terminal.
var status="UNAVAILABLE"
var steps=0
var cursor: Dictionary={}
var source: Dictionary={}
var level: Dictionary
var solver=FactorySolver.new()
var limits: Dictionary
var path: Array=[]

func _init(p: Dictionary, data: Dictionary, options: Dictionary={}) -> void:
	level=data
	limits=options
	source=FactoryProduction.access(p)
	if source.is_empty() or source.level!=data.id or not FactoryRules.is_stuck(p.active,data): return
	cursor=p.active.duplicate(true)
	_previous()

func _previous() -> void:
	if cursor.history.is_empty():
		status="RESTART"
		return
	cursor=FactoryRules.undo(cursor)
	steps+=1
	status="SEARCHING"
	solver.begin(cursor,level,limits)

func step() -> String:
	if status!="SEARCHING": return status
	var answer=solver.step(2.0)
	match answer.status:
		"SEARCHING": pass
		"UNSOLVABLE": _previous()
		"SOLVED":
			if not FactoryAssists.proof_valid(cursor,level,answer.path): status="UNKNOWN"
			elif steps<2: status="UNDO"
			elif cursor.produced.is_empty(): status="RESTART"
			else:
				path=answer.path
				status="READY"
		_: status="UNKNOWN"
	return status

func destination(p: Dictionary,data: Dictionary) -> Dictionary:
	if status!="READY" or source!=FactoryProduction.access(p) or data!=level: return {}
	if not FactoryRules.is_stuck(p.active,data) or steps<2 or steps>=p.active.history.size(): return {}
	var target=p.active
	for i in steps: target=FactoryRules.undo(target)
	if target!=cursor or target.produced.is_empty() or not FactoryAssists.proof_valid(target,data,path): return {}
	return target

func cancel() -> void:
	solver.cancel()
	status="CANCELLED"
