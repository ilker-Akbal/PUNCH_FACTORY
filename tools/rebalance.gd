extends SceneTree
## Input is the Build 1 campaign (git show f618794:data/levels.json).
## Reconstruct material origins through the production gravity trace. Choose
## a new pattern per die, then solve the resulting state graph from scratch.
const R=preload("res://scripts/core/rules.gd")
const Validator=preload("res://tools/validate_content.gd")
var graph={}
var level: Dictionary
var rng=RandomNumberGenerator.new()
var overflow=false
var used={}

func _initialize() -> void:
	var args=OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Pass the Build 1 levels.json path")
		quit(1)
		return
	var source=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result=[]
	var audit=[]
	for old in source:
		var id=int(old.id)
		rng.seed=42041+id
		var chosen={}
		var stats={}
		var score=-INF
		var preserve=id<=20 or id in [46,81]
		var origins=[] if preserve else trace(old)
		for trial in range(1 if preserve else 18):
			level=old.duplicate(true)
			if not preserve: pattern(id,origins,trial)
			var structure=Validator.structure_key(level)
			if used.has(structure): continue
			graph.clear()
			overflow=false
			var initial=R.new_state(level)
			var node=explore(initial)
			if overflow or node.wins==0: continue
			if id>=181 and node.anchors<2: continue
			var metrics=measure(initial,node)
			var relief=level.solution.size()<=4 or id%5==1
			var target=2 if relief else 1
			var fit=-absf(node.good-target)-absf(node.choices-(3 if relief else 4))*.5
			if node.dead.is_empty(): fit-=5
			if not relief and node.good==node.choices: fit-=2
			if relief and node.wins>1: fit+=1
			if id>=151 and node.wins>1: fit+=2
			if fit<=score: continue
			score=fit
			chosen=level.duplicate(true)
			stats=metrics
			if not preserve:
				chosen.solution=node.path
				if id>=96 and not Validator.has_mixed_cut(chosen):
					# Keep a verified mixed-depth route for the layer lesson.
					chosen.solution=prescribed(old,chosen)
					if not FactorySolver.verify_path(initial,chosen,chosen.solution):
						printerr("Invalid mixed witness ",id)
						quit(1)
						return
				chosen.erase("trap_path")
				chosen.erase("recovery_undo_count")
				if not node.dead.is_empty():
					chosen.trap_path=node.dead
					chosen.recovery_undo_count=node.dead.size()
				chosen.design_metrics=stats
				if id>150: chosen.design_evidence=evidence(chosen)
			if fit>=0.0: break
		if chosen.is_empty():
			printerr("No candidate ",id)
			quit(1)
			return
		used[Validator.structure_key(chosen)]=true
		result.append(chosen)
		audit.append(stats)
		if id%10==0: print("Analyzed ",id)
	var check=Validator.validate(result,JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")))
	write("res://build/revision/curve.json",audit)
	write("res://build/revision/candidate.json",result)
	print("Solutions ",check.solutions_verified," traps ",check.traps_verified," errors ",check.failures.slice(0,6))
	quit(0 if check.failures.is_empty() else 1)

func write(path: String,value: Array) -> void:
	var f=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(value,"\t",true)+"\n")
	f.close()

func trace(old: Dictionary) -> Array:
	var state=R.new_state(old)
	var map={}
	var cuts=[]
	for y in 6:
		for x in 6:
			map[Vector2i(x,y)]=[]
			for depth in state.board[y][x].size(): map[Vector2i(x,y)].append(Vector3i(x,y,depth))
	for move in old.solution:
		var anchor=Vector2i(move.x,move.y)
		var recipe=R.find_recipe(old,move.recipe)
		var consumed=[]
		for cell in R.rotated_cells(recipe,int(move.rotation)):
			consumed.append(map[anchor+Vector2i(cell[0],cell[1])].pop_front())
		cuts.append({"id":move.recipe,"from":consumed})
		var trace_data=R.transition(state,old,move.recipe,anchor,int(move.rotation))
		var next={}
		for shift in trace_data.movements:
			next[Vector2i(shift.x,shift.to_y)]=map[Vector2i(shift.x,shift.from_y)]
		map=next
		state=trace_data.state
	return cuts

func pattern(id: int,origins: Array,trial: int) -> void:
	var colors=2 if id<=45 else (3 if id<=100 or id%5==1 else 4)
	var palette=[]
	for n in colors: palette.append(1+(id+n)%4)
	var mixed=0 if id<=40 or id in [47,48,82,83] else (1 if id<=55 or id in [84,85] else (2 if id<=70 else 3))
	var highest=2 if id<=100 or id in [116,117] else 3
	if id>140 and id%5!=1: highest=4
	var special=-1
	for index in level.recipes.size():
		var recipe=level.recipes[index]
		if recipe.cells.size()>=highest and special<0: special=index
	for index in level.recipes.size():
		var recipe=level.recipes[index]
		var count=1 if index>=mixed else 2
		if highest>2 and index==special: count=mini(colors,highest)
		var offset=(trial+index)%colors
		var step=1 if rng.randi_range(0,1)==0 else -1
		for i in recipe.cells.size():
			var band=i if i<count else rng.randi_range(0,count-1)
			recipe.cells[i][2]=palette[posmod(offset+step*band,colors)]
		recipe.rotations=[]
		var patterns=[]
		for turn in 4:
			var cells=R.rotated_cells(recipe,turn)
			cells.sort()
			if not patterns.has(cells):
				recipe.rotations.append(turn)
				patterns.append(cells)
	var board=R.normalize_board(level.board)
	for row in board:
		for cell in row:
			for z in cell.size(): cell[z]=palette[rng.randi_range(0,colors-1)]
	for cut in origins:
		var die=R.find_recipe(level,cut.id)
		for index in cut.from.size():
			var p=cut.from[index]
			board[p.y][p.x][p.z]=int(die.cells[index][2])
	level.board=board
	level.content_version="1.0.0"
	var tags=["gravity","rotation","order"]
	if mixed>0: tags.append("multicolor")
	if not level.get("pins",[]).is_empty(): tags.append("pins")
	if id>=81: tags.append("layers")
	if id>=181: tags.append("position_choice")
	level.mechanics=tags
	level.mechanic="_".join(tags)
	if id<=45:
		var titles=["Ortak kenar","Dar geçit","Çapraz sıra","Alttan kes","Basamak"]
		var names=["Shared edge","Narrow pass","Cross order","Cut below","Staircase"]
		if id>40:
			titles=["İki renk","Ters çift","Renk köprüsü","Çift desen","Son dönüş"]
			names=["Two colors","Reversed pair","Color bridge","Twin pattern","Last turn"]
		level.title_tr=titles[(id-1)%5]+(" %d"%((id-21)/5+1) if id<=40 else "")
		level.title_en=names[(id-1)%5]+(" %d"%((id-21)/5+1) if id<=40 else "")
	if id<=40:
		level.objective_tr="Aynı renkteki kesimlerden sonra hangi sütun düşecek?"
		level.objective_en="Which column will fall after a single-color cut?"
	elif id<=45:
		level.objective_tr="İki renkli kalıbı çevir ve iki sembolü de eşleştir."
		level.objective_en="Rotate the two-color die to match both symbols."
	elif id<=80:
		level.objective_tr="Pim sütunu ayırır. Üstteki parçanın nereye düşeceğini düşün."
		level.objective_en="A pin splits the column. Plan where the upper piece will land."
	elif id<=115:
		level.objective_tr="Üst katmanı kesince alttaki rengi kullan."
		level.objective_en="Use the color revealed under the first layer."
	else:
		level.objective_tr="Katmanları açarken sonraki kalıbın desteğini koru."
		level.objective_en="Keep the next die supported as you expose the lower layers."
	if level.has("author_seed"): level.author_seed=42041+id

func prescribed(old: Dictionary,d: Dictionary) -> Array:
	var route=[]
	for move in old.solution:
		var recipe=R.find_recipe(d,move.recipe)
		var cells=R.rotated_cells(recipe,move.rotation)
		cells.sort()
		for turn in recipe.rotations:
			var other=R.rotated_cells(recipe,turn)
			other.sort()
			if cells==other:
				var step=move.duplicate()
				step.rotation=turn
				route.append(step)
				break
	return route

func explore(state: Dictionary) -> Dictionary:
	var key=JSON.stringify([state.board,state.remaining])
	if graph.has(key): return graph[key]
	var node={"wins":0,"path":[],"dead":[],"good":0,"anchors":0,"choices":0,"legal":0,"forced":0,"rotations":0,"gravity":0}
	if graph.size()>1400:
		overflow=true
		return node
	graph[key]=node
	if R.is_complete(state):
		node.wins=1
		return node
	var moves=R.valid_moves(state,level)
	node.legal=moves.size()
	var anchors={}
	var distinct={}
	for move in moves:
		var point=Vector2i(move.x,move.y)
		anchors[point]=true
		var t=R.transition(state,level,move.recipe,point,move.rotation)
		t.state.history=[]
		var child=explore(t.state)
		if overflow: return node
		var child_key=JSON.stringify([t.state.board,t.state.remaining])
		if distinct.has(child_key): continue
		distinct[child_key]=true
		node.choices+=1
		if child.wins:
			node.good+=1
			node.wins+=child.wins
			var rotations=child.rotations+int(move.rotation!=0)
			if node.path.is_empty() or rotations<node.rotations:
				node.path=[move]+child.path
				node.rotations=rotations
				node.forced=child.forced
				node.gravity=child.gravity
				for shift in t.movements: node.gravity+=shift.to_y-shift.from_y
		if (not child.wins or not child.dead.is_empty()) and (node.dead.is_empty() or child.dead.size()+1<node.dead.size()):
			node.dead=[move]+child.dead
	node.anchors=anchors.size()
	if node.good==1: node.forced+=1
	return node

func measure(state: Dictionary,node: Dictionary) -> Dictionary:
	var board_colors={}
	var layers=0
	for row in state.board:
		for cell in row:
			if cell.size()>1: layers+=1
			for color in cell: board_colors[color]=true
	var peak=0
	for die in level.recipes:
		var colors={}
		for cell in die.cells: colors[cell[2]]=true
		peak=maxi(peak,colors.size())
	return {"id":int(level.id),"cuts":level.solution.size(),"initial_legal_moves":node.legal,
		"distinct_openings":node.choices,"winning_openings":node.good,"distinct_solution_paths":node.wins,
		"forced_steps_on_min_rotation_path":node.forced,"minimum_rotated_cuts":node.rotations,
		"gravity_distance":node.gravity,"has_trap":not node.dead.is_empty(),"shortest_trap":node.dead.size(),
		"board_colors":board_colors.size(),"die_colors":peak,"pins":state.pins.size(),"layers":layers}

func evidence(d: Dictionary) -> Dictionary:
	var state=R.new_state(d)
	var result={"witness_steps":[],"initial_alternatives":[]}
	for move in R.valid_moves(state,d):
		var child=R.cut(state,d,move.recipe,Vector2i(move.x,move.y),move.rotation)
		result.initial_alternatives.append({"move":move,"snapshot_key":JSON.stringify(R.snapshot(child),"",true).sha256_text()})
	for move in d.solution:
		var t=R.transition(state,d,move.recipe,Vector2i(move.x,move.y),move.rotation)
		var falling=0
		for shift in t.movements:
			if shift.from_y!=shift.to_y: falling+=1
		result.witness_steps.append({"move":move,"step":t.state.produced.size(),"exposed_cells":t.exposed,"falling_cells":falling})
		state=t.state
	return result
