extends SceneTree
## Runs the actual incremental solver and controller; no duplicate puzzle rules.

const Rules = preload("res://scripts/core/rules.gd")
const Solver = preload("res://scripts/core/solver.gd")
const Controller = preload("res://scripts/services/hint_controller.gd")
var failures: Array[String] = []
var checks := 0
var timings: Array = []
var controller_timing: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,label: String) -> void:
	checks+=1
	print("PASS: " if condition else "FAIL: ",label)
	if not condition: failures.append(label)

func run() -> void:
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	test_proofs()
	test_slow_frames(levels[4])
	test_alternative(levels[1])
	test_alternative(layered_alternative())
	test_keys(levels[20])
	await test_controller(levels)
	var solved:=0
	var unchanged:=true
	var replayed:=true
	for level: Dictionary in levels:
		var state:=Rules.new_state(level)
		var frozen:=state.duplicate(true)
		var answer:=Solver.solve(state,level)
		timings.append({"level":int(level.id),"status":str(answer.status),"expanded":int(answer.expanded),
			"elapsed_ms":answer.elapsed_ms,"active_ms":answer.active_ms,"max_slice_ms":answer.max_slice_ms,"path_length":answer.path.size()})
		if answer.status=="SOLVED":
			solved+=1
			replayed=replayed and Solver.verify_path(state,level,answer.path)
		unchanged=unchanged and state==frozen
	check(solved==levels.size(),"Current-state solver finds verified solutions for all %d campaign starts within default budgets"%levels.size())
	check(replayed and unchanged,"Every returned campaign path fully replays; all live inputs remain unchanged")
	var elapsed: Array=[]
	var max_slice:=0.0
	for item: Dictionary in timings:
		elapsed.append(float(item.elapsed_ms))
		max_slice=maxf(max_slice,float(item.max_slice_ms))
	elapsed.sort()
	var report: Dictionary={"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures,
		"solved":solved,"expected":levels.size(),"budget":{"node_budget":50000,"time_budget_ms":1500,"slice_ms":3},
		"median_ms":elapsed[elapsed.size()/2],"maximum_ms":elapsed.back(),"maximum_slice_ms":max_slice,"timings":timings,
		"timing_mode":"Synchronous headless wall time; incremental controller sample is separate","controller_sample":controller_timing,
		"environment":"Godot %s Windows headless; desktop CPU search measurements, not player difficulty or mobile FPS"%Engine.get_version_info().string}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	FileAccess.open("res://build/test-results/solver.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("SOLVER RESULT: ",report.result," | solved=",solved,"/",levels.size()," | median_ms=",report.median_ms," | maximum_ms=",report.maximum_ms," | errors=",failures.size())
	quit(0 if failures.is_empty() else 1)

func empty_board() -> Array:
	return Rules.normalize_board([[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0],
		[0,0,0,0,0,0],[0,0,0,0,0,0],[0,0,0,0,0,0]])

func test_proofs() -> void:
	var board:=empty_board()
	for x in [0,1,3,5]: board[5][x]=[1]
	var level: Dictionary={"id":9001,"content_version":"0.2.0","board":board,"pins":[],"recipes":[
		{"id":"pair","cells":[[0,0,1],[1,0,1]],"quantity":2,"rotations":[0],"slots":["first","second"]}]}
	var state:=Rules.new_state(level)
	check(not Rules.valid_moves(state,level).is_empty(),"Unsolvable fixture has an initially legal cut and enough material")
	var answer:=Solver.solve(state,level)
	check(answer.status=="UNSOLVABLE" and answer.reason=="exhausted" and answer.expanded>=2,"Exhaustive search distinguishes legal moves from a completable order")
	var terminal:=Rules.cut(state,level,"pair",Vector2i(0,5),0)
	check(Solver.solve(terminal,level).status=="UNSOLVABLE","A true dead end is proven unsolvable")
	var search:=Solver.new()
	search.begin(state,level,{"node_budget":0,"time_budget_ms":1000})
	check(search.step().status=="UNKNOWN","Zero node budget returns UNKNOWN, never an impossibility claim")
	search.begin(state,level,{"node_budget":100,"time_budget_ms":0})
	check(search.step().status=="UNKNOWN","Zero time budget returns UNKNOWN")
	search.begin(state,level)
	search.cancel()
	check(search.step().status=="UNKNOWN" and search.result().reason=="cancelled","Cancellation discards search work without publishing a false proof")
	var insufficient:=state.duplicate(true)
	insufficient.board[5][5]=[]
	check(Solver.solve(insufficient,level).status=="UNSOLVABLE","Color inventory deficit is a sound impossibility condition")

func test_slow_frames(level: Dictionary) -> void:
	# Same fifth puzzle as the iPad hint and the same default work budget.
	var state:=Rules.new_state(level)
	var search:=Solver.new()
	search.begin(state,level)
	var answer:=search.step(.05)
	check(answer.status=="SEARCHING","First slice yielded on the real hint board")
	OS.delay_msec(1550)
	for i in 100:
		if answer.status!="SEARCHING": break
		answer=search.step(3.0)
	print("Slow frame hint ",answer.status," ",answer.reason," wall=",answer.elapsed_ms," active=",answer.get("active_ms",-1))
	check(answer.status=="SOLVED" and answer.reason=="verified" and Solver.verify_path(state,level,answer.path),"Frame wait does not consume the solver work budget")
	check(answer.elapsed_ms>=1500 and answer.get("active_ms",INF)<1500 and answer.get("active_ms",0)>0,"Separate wall and work times")
	search.begin(state,level,{"time_budget_ms":.001})
	answer=search.step()
	check(answer.status=="UNKNOWN" and answer.reason=="time_budget" and answer.path.is_empty(),"Positive exhausted work budget stays unpaid")

func test_alternative(level: Dictionary) -> void:
	var initial:=Rules.new_state(level)
	var recorded_keys: Dictionary={Solver.state_key(initial,level):true}
	var replay:=initial
	for move: Dictionary in level.solution:
		replay=Rules.cut(replay,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		recorded_keys[Solver.state_key(replay,level)]=true
	var alternative: Dictionary={}
	for move: Dictionary in Rules.valid_moves(initial,level):
		var next:=Rules.cut(initial,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
		if not recorded_keys.has(Solver.state_key(next,level)):
			alternative=next
			break
	check(not alternative.is_empty(),"An alternative legal player move leaves the recorded solution trajectory")
	if alternative.is_empty(): return
	var before:=alternative.duplicate(true)
	var answer:=Solver.solve(alternative,level)
	check(answer.status=="SOLVED" and Solver.verify_path(alternative,level,answer.path),"Hint from the off-trajectory state is a full verified continuation, not a stored next step")
	check(alternative==before,"Off-trajectory search cannot mutate the active board or undo history")
	var repeat:=Solver.solve(alternative,level)
	check(repeat.path==answer.path and repeat.expanded==answer.expanded,"Deterministic search order gives the same path and expansion count")

func test_keys(level: Dictionary) -> void:
	var state:=Rules.new_state(level)
	var baseline:=Solver.state_key(state,level)
	var layered:=state.duplicate(true)
	for row: Array in layered.board:
		for cell: Array in row:
			if not cell.is_empty(): cell.append(4); break
		if Solver.state_key(layered,level)!=baseline: break
	check(Solver.state_key(layered,level)!=baseline,"State identity includes hidden layers")
	var pinned:=state.duplicate(true)
	pinned.pins.append([0,0])
	check(Solver.state_key(pinned,level)!=baseline,"State identity includes fixed pins")
	var changed:=level.duplicate(true)
	changed.content_version="future"
	check(Solver.state_key(state,changed)!=baseline,"State identity includes content version")
	changed=level.duplicate(true)
	changed.recipes[0].rotations=[0]
	check(Solver.state_key(state,changed)!=baseline,"State identity includes allowed orientations and rule-bearing recipe data")

func layered_alternative() -> Dictionary:
	var cells:=empty_board()
	cells[2][0]=[4]; cells[2][1]=[4]
	cells[5][0]=[1,2]; cells[5][1]=[1,2]
	cells[5][4]=[3]; cells[5][5]=[3]
	return {"id":9002,"content_version":"0.2.0","board":cells,"pins":[[0,3],[1,3]],"recipes":[
		{"id":"top","cells":[[0,0,1],[1,0,1]],"quantity":1,"rotations":[0],"slots":["roof"]},
		{"id":"under","cells":[[0,0,2],[1,0,2]],"quantity":1,"rotations":[0],"slots":["hull"]},
		{"id":"side","cells":[[0,0,3],[1,0,3]],"quantity":1,"rotations":[0],"slots":["wing"]}],
		"solution":[{"recipe":"top","x":0,"y":5,"rotation":0},{"recipe":"under","x":0,"y":5,"rotation":0},
			{"recipe":"side","x":4,"y":5,"rotation":0}]}

func test_controller(levels: Array) -> void:
	var controller=Controller.new()
	root.add_child(controller)
	var published: Array=[]
	controller.result_ready.connect(func(answer: Dictionary,revision: int,key: String): published.append({"result":answer,"revision":revision,"key":key}))
	var level: Dictionary=levels[29]
	var state:=Rules.new_state(level)
	controller.request(state,level,100,{"slice_ms":0.05})
	controller.cancel()
	await process_frame
	check(published.is_empty() and not controller.busy,"Cancelled request cannot publish stale results on a later frame")
	controller.request(state,level,101,{"slice_ms":0.05})
	var move: Dictionary=level.solution[0]
	var next:=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	controller.request(next,level,102,{"slice_ms":0.05,"time_budget_ms":3000})
	var frames:=0
	var started:=Time.get_ticks_usec()
	while controller.busy and frames<300:
		await process_frame
		frames+=1
	check(published.size()==1 and int(published[0].revision)==102 and published[0].key==Solver.state_key(next,level),"Repeated request replaces old work; only the new revision/state token is published")
	if not published.is_empty():
		check(published[0].result.status=="SOLVED" and Solver.verify_path(next,level,published[0].result.path),"Incremental controller publishes a completion path from the changed state")
	check(frames>1,"Small slices yield across multiple frames while controls can remain active")
	controller_timing={"slice_ms":0.05,"frames":frames,"wall_ms":float(Time.get_ticks_usec()-started)/1000.0,
		"purpose":"Cancellation/replacement and yielding test, not normal gameplay timing"}
	controller.queue_free()
	await process_frame
