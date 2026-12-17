extends SceneTree
## Production-rule regressions; content schema/duplicates/slots live in validate_content.

const Rules = preload("res://scripts/core/rules.gd")
var failures: Array[String] = []
var checks := 0
var completed_levels := 0
var legacy_levels := 0
var verified_traps := 0

func _initialize() -> void:
	test_transactions()
	test_rotation()
	test_pins()
	test_layers()
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	validate_legacy(levels)
	validate_solutions(levels)
	var report := {"result":"PASS" if failures.is_empty() else "FAIL","levels_completed":completed_levels,
		"levels_expected":300,"legacy_levels_preserved":legacy_levels,"trap_paths_and_recoveries":verified_traps,
		"checks":checks,"failures":failures,"engine":Engine.get_version_info().string,
		"scope":"Production rules, all recorded solutions and pre-change v0.1.0 state/legal-move oracles"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	FileAccess.open("res://build/test-results/core.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("CORE RESULT: ",report.result," | solutions=",completed_levels,"/300 | legacy=",legacy_levels,"/30 | traps=",verified_traps," | errors=",failures.size())
	for failure in failures: printerr("FAIL: ",failure)
	quit(0 if failures.is_empty() else 1)

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func board() -> Array:
	return Rules.normalize_board([[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0],
		[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0]])

func recipe(id: String,cells: Array,quantity: int = 1) -> Dictionary:
	var slots: Array = []
	for i in range(quantity): slots.append(id+str(i))
	return {"id":id,"cells":cells,"quantity":quantity,"rotations":[0],"slots":slots}

func test_transactions() -> void:
	var cells := board()
	cells[3][0]=[4]; cells[3][1]=[3]; cells[4][0]=[1]; cells[4][1]=[2]; cells[5][0]=[1]; cells[5][1]=[1]
	var level := {"id":999,"board":cells,"recipes":[recipe("corner",[[0,0,1],[0,1,1],[1,1,1]])]}
	var initial := Rules.new_state(level)
	var frozen := initial.duplicate(true)
	for anchor in [Vector2i(-1,4),Vector2i(5,5),Vector2i(1,4),Vector2i(0,0)]:
		check(Rules.cut(initial,level,"corner",anchor,0)==frozen and initial==frozen,"Invalid placement is a complete no-op: %s"%anchor)
	check(Rules.cut(initial,level,"missing",Vector2i(0,4),0)==frozen,"Unknown recipe cannot mutate state")
	check(Rules.cut(initial,level,"corner",Vector2i(0,4),1)==frozen,"Disallowed rotation cannot mutate state")
	var after := Rules.cut(initial,level,"corner",Vector2i(0,4),0)
	var expected := board()
	expected[5][0]=[4]; expected[4][1]=[3]; expected[5][1]=[2]
	check(initial==frozen and after.board==expected,"L cut leaves its hole untouched and gravity preserves column order")
	check(after.remaining.corner==0 and after.produced==["corner0"] and after.history.size()==1,"One cut commits one recipe, one slot and one history snapshot")
	check(Rules.is_complete(after),"Leftover material does not prevent completion")
	check(Rules.cut(after,level,"corner",Vector2i(0,4),0)==after,"Completed recipe cannot be cut again")
	check(Rules.undo(after)==initial,"Undo restores the whole transaction")

func test_rotation() -> void:
	var pattern := {"cells":[[0,0,1],[0,1,2],[1,1,3]]}
	check(Rules.rotated_cells(pattern,1)==[[1,0,1],[0,0,2],[0,1,3]],"Quarter turn carries colors with cells")
	check(Rules.rotated_cells(pattern,2)==[[1,1,1],[1,0,2],[0,0,3]],"Half turn is rotation, never reflection")
	check(Rules.rotated_cells(pattern,4)==pattern.cells,"Four turns recover the unchanged original recipe")

func test_pins() -> void:
	var cells := board()
	cells[4][0]=[1]; cells[5][0]=[1]; cells[5][1]=[1]
	var die := recipe("L",[[0,0,1],[0,1,1],[1,1,1]])
	die.rotations=[0,1]
	var level := {"id":1000,"board":cells,"pins":[[1,4]],"recipes":[die]}
	var initial := Rules.new_state(level)
	check(Rules.can_cut(initial,level,"L",Vector2i(0,4),0),"Pin in an unoccupied L hole does not block the die")
	check(not Rules.can_cut(initial,level,"L",Vector2i(0,4),1),"Pin directly beneath an occupied die cell rejects the cut")
	check(Rules.cut(initial,level,"L",Vector2i(0,4),1)==initial,"Pin collision cannot change board, inventory or history")
	var after := Rules.cut(initial,level,"L",Vector2i(0,4),0)
	check(after.pins==initial.pins and Rules.has_pin(after,Vector2i(1,4)),"Pins remain fixed after successful cuts")
	var falling := board()
	falling[0][0]=[1,4]; falling[3][0]=[2,3]; falling[5][0]=[4]
	falling[1][1]=[2]; falling[5][1]=[3,1]
	Rules.apply_gravity(falling,[[0,2]])
	var expected := board()
	expected[1][0]=[1,4]; expected[4][0]=[2,3]; expected[5][0]=[4]
	expected[4][1]=[2]; expected[5][1]=[3,1]
	check(falling==expected,"Stable gravity compacts each pin-separated compartment and moves full stacks intact")
	var twice := falling.duplicate(true)
	Rules.apply_gravity(twice,[[0,2]])
	check(twice==falling,"Settled pin-separated gravity is idempotent")

func test_layers() -> void:
	var cells := board()
	cells[3][0]=[4,3]; cells[4][0]=[1]; cells[5][0]=[1,2]
	cells[4][1]=[2,4]; cells[5][1]=[1]
	var level := {"id":1001,"board":cells,"recipes":[recipe("pair",[[0,0,1],[1,0,1]],2)]}
	var initial := Rules.new_state(level)
	var trace := Rules.transition(initial,level,"pair",Vector2i(0,5),0)
	var after: Dictionary = trace.state
	var expected := board()
	expected[3][0]=[4,3]; expected[4][0]=[1]; expected[5][0]=[2]; expected[5][1]=[2,4]
	check(after.board==expected,"Mixed one/two-layer cut removes only visible tops, exposes lower color and then drops surviving cells")
	check(trace.exposed==[[0,5]],"Presentation reveal trace identifies the actual remaining lower layer")
	check(after.remaining.pair==1 and after.produced==["pair0"] and after.history.size()==1,"Mixed-layer cut still produces exactly one recipe part")
	check(Rules.undo(after)==initial,"Layer colors, positions, inventory and assembly undo together")
	var buried := recipe("buried",[[0,0,2],[1,0,1]])
	var wrong := {"id":1002,"board":cells,"recipes":[buried]}
	check(not Rules.can_cut(Rules.new_state(wrong),wrong,"buried",Vector2i(0,5),0),"A buried matching color cannot satisfy a visible-top recipe")
	var reconstructed := board()
	for movement: Dictionary in trace.movements: reconstructed[int(movement.to_y)][int(movement.x)]=movement.layers
	check(reconstructed==after.board,"Animation movement trace reconstructs the exact production board")
	check(initial.board==cells,"Transition calculation never changes its live input")

func normalize_moves(moves: Array) -> Array:
	var result: Array = []
	for move: Dictionary in moves:
		result.append({"recipe":str(move.recipe),"x":int(move.x),"y":int(move.y),"rotation":int(move.rotation)})
	return result

func validate_legacy(levels: Array) -> void:
	var legacy: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.1.0/levels.json"))
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.1.0/solution_traces.json"))
	check(levels.size()>=30 and legacy.size()==30 and oracle.traces.size()==30,"Pre-change 0.1.0 fixtures contain the original 30 levels")
	if levels.size()<30: return
	for index in range(30):
		var before := failures.size()
		var level: Dictionary = levels[index]
		var trace: Dictionary = oracle.traces[index]
		check(level.id==legacy[index].id and level.product==legacy[index].product,"Level %d identity and product"%(index+1))
		if index<20: check(level==legacy[index],"Tutorial %d unchanged"%(index+1))
		# Replay all archived moves on their original content as a rules oracle.
		level=legacy[index]
		var state := Rules.new_state(level)
		for step in range(trace.states.size()):
			check(state==Rules.normalize_state(trace.states[step]),"Level %d legacy state/history preserved at step %d"%[index+1,step])
			check(Rules.valid_moves(state,level)==normalize_moves(trace.valid_moves[step]),"Level %d legal move ordering and choices preserved at step %d"%[index+1,step])
			if step<trace.solution.size():
				var move: Dictionary=trace.solution[step]
				state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		if failures.size()==before: legacy_levels+=1

func validate_solutions(levels: Array) -> void:
	check(levels.size()==300,"Campaign contains exactly 300 levels")
	for level: Dictionary in levels:
		var initial:=Rules.new_state(level)
		var final:=replay(initial,level,level.solution)
		if Rules.is_complete(final): completed_levels+=1
		else: check(false,"Level %d full solution does not complete the product"%int(level.id))
		if level.has("trap_path"):
			var trapped:=replay(initial,level,level.trap_path)
			check(Rules.is_stuck(trapped,level),"Level %d trap really has no legal continuation"%int(level.id))
			var recovered:=trapped
			for _i in range(int(level.get("recovery_undo_count",level.trap_path.size()))): recovered=Rules.undo(recovered)
			check(recovered==initial,"Level %d undo recovers all pin/layer state"%int(level.id))
			if recovered==initial and Rules.is_stuck(trapped,level) and Rules.is_complete(replay(recovered,level,level.solution)): verified_traps+=1

func replay(start: Dictionary,level: Dictionary,path: Array) -> Dictionary:
	var state:=start
	for move: Dictionary in path:
		var anchor:=Vector2i(int(move.x),int(move.y))
		if not Rules.can_cut(state,level,str(move.recipe),anchor,int(move.rotation)):
			check(false,"Level %d recorded move must be legal"%int(level.id))
			return state
		state=Rules.cut(state,level,str(move.recipe),anchor,int(move.rotation))
	return state
