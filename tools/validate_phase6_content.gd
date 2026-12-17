extends SceneTree
const Rules=preload("res://scripts/core/rules.gd")
const Solver=preload("res://scripts/core/solver.gd")
var failures: Array=[]
var records: Array=[]
var examples: Array=[]
var legal_unsolvable: Array=[]

func expect(label: String,value: bool) -> void:
	if not value: failures.append(label);printerr("FAIL: ",label)

func apply(state: Dictionary,level: Dictionary,move: Dictionary) -> Dictionary:
	return Rules.cut(state,level,move.recipe,Vector2i(move.x,move.y),int(move.rotation))

func search(state: Dictionary,level: Dictionary,time_ms: int=1500) -> Dictionary:
	return Solver.solve(state,level,{"node_budget":50000,"time_budget_ms":time_ms,"slice_ms":3})

func _initialize() -> void:
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var old: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.5.0/source/data/levels.json"))
	var validator=load("res://tools/validate_content.gd")
	expect("First 150 level and product identities unchanged",validator.identities(levels,150)==validator.identities(old,150))
	expect("Exact campaign count",levels.size()==300)
	var selected: Dictionary={}
	for level in levels:
		var state=Rules.new_state(level)
		var row={"id":int(level.id),"mechanics":level.get("mechanics",[level.get("mechanic","")]),
			"required_parts":level.solution.size(),"initial_valid_moves":Rules.valid_moves(state,level),"witness":level.solution}
		if int(level.id)>150:
			var solved=search(state,level)
			row.hint=solved
			expect("Initial hint solves new order %d"%level.id,solved.status=="SOLVED" and Solver.verify_path(state,level,solved.path))
			var group=(int(level.id)-151)/10
			if int(selected.get(group,0))<2:
				var example=alternate_example(level)
				if not example.is_empty():
					examples.append(example)
					selected[group]=int(selected.get(group,0))+1
			if legal_unsolvable.size()<3: find_legal_unsolvable(level)
			row.design_target=level.design_target
			row.design_evidence=level.design_evidence
		records.append(row)
	for group in range(15): expect("Two distinct-state hint/recovery examples in group %d"%group,int(selected.get(group,0))==2)
	expect("Legal-move but proven-unsolvable examples found",not legal_unsolvable.is_empty())
	var unknown=Solver.solve(Rules.new_state(levels[150]),levels[150],{"node_budget":0,"time_budget_ms":1500})
	expect("Budget exhaustion stays UNKNOWN",unknown.status=="UNKNOWN" and unknown.reason=="node_budget")
	expect("Master order uses current rules and eight pieces",levels[199].title_tr=="Usta Üretim Siparişi" and levels[199].solution.size()==8)
	var report={"result":"PASS" if failures.is_empty() else "FAIL","failures":failures,"levels":records,
		"representative_examples":examples,"legal_but_unsolvable":legal_unsolvable,"budget_boundary":unknown,
		"scope":"Production-rule technical indicators and bounded search; not human difficulty, completion time or success rate."}
	var file=FileAccess.open("res://build/test-results/phase6-content-analysis.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("PHASE6 CONTENT: ",report.result," | 300 records, 150 initial hints, ",examples.size()," alternate/recovery examples, ",legal_unsolvable.size()," legal UNSOLVABLE examples")
	quit(0 if failures.is_empty() else 1)

func alternate_example(level: Dictionary) -> Dictionary:
	var initial=Rules.new_state(level)
	var prefix: Array=[]
	var state=initial
	for step in range(mini(4,level.solution.size()-1)):
		var witnessed=apply(state,level,level.solution[step])
		var tried: Dictionary={}
		for move in Rules.valid_moves(state,level):
			var alternative=apply(state,level,move)
			var key=JSON.stringify(Rules.snapshot(alternative),"",true)
			if Rules.snapshot(alternative)==Rules.snapshot(witnessed) or tried.has(key): continue
			tried[key]=true
			if tried.size()>12: break
			var answer=search(alternative,level,500)
			if answer.status!="SOLVED" or not Solver.verify_path(alternative,level,answer.path): continue
			var recovery=recovery_example(level)
			if recovery.is_empty(): return {}
			return {"level_id":int(level.id),"group":int(level.design_group),"witness_prefix":prefix,
				"alternate_move":move,"alternate_state":alternative,"hint":answer,"full_replay_verified":true,"recovery":recovery}
		prefix.append(level.solution[step])
		state=witnessed
	return {}

func recovery_example(level: Dictionary) -> Dictionary:
	if level.get("trap_path",[]).is_empty(): return {}
	var state=Rules.new_state(level)
	for move in level.trap_path: state=apply(state,level,move)
	if not Rules.is_stuck(state,level): return {}
	var trapped=state.duplicate(true)
	var answer: Dictionary={}
	var undo_count=0
	while not state.history.is_empty():
		state=Rules.undo(state)
		undo_count+=1
		answer=search(state,level,500)
		if answer.status=="SOLVED" and Solver.verify_path(state,level,answer.path): break
	if answer.get("status")!="SOLVED": return {}
	var session=FactorySession.new()
	session.setup(level,trapped)
	session.restart()
	if session.state!=Rules.new_state(level): return {}
	return {"wrong_path":level.trap_path,"trapped_state":trapped,"undo_count":undo_count,"restored_state":state,
		"hint_after_undo":answer,"full_replay_verified":true,"session_restart_verified":true}

func find_legal_unsolvable(level: Dictionary) -> void:
	if level.get("trap_path",[]).size()<2: return
	var state=Rules.new_state(level)
	for index in range(level.trap_path.size()-1):
		state=apply(state,level,level.trap_path[index])
		var moves=Rules.valid_moves(state,level)
		if moves.is_empty(): continue
		var answer=search(state,level,300)
		if answer.status=="UNSOLVABLE":
			legal_unsolvable.append({"level_id":int(level.id),"path":level.trap_path.slice(0,index+1),"state":state,
				"legal_moves":moves,"search":answer})
			return
