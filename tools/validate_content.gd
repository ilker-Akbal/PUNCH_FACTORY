extends SceneTree
## Static validation is shared with the small CLI; all moves use FactoryRules.
const Rules = preload("res://scripts/core/rules.gd")
const SHAPES = {"domino":2,"line3":3,"L":3,"square":4,"T":4}
const FOOTPRINTS = {"domino":[[0,0,1],[1,0,1]],"line3":[[0,0,1],[1,0,1],[2,0,1]],
	"L":[[0,0,1],[0,1,1],[1,1,1]],"square":[[0,0,1],[1,0,1],[0,1,1],[1,1,1]],"T":[[0,0,1],[1,0,1],[2,0,1],[1,1,1]]}

func _initialize() -> void:
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var products=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	var report=validate(levels,products)
	var frozen=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.2.0/levels.json"))
	report.phase2_campaign_preserved=identities(levels,150)==identities(frozen,150)
	if not report.phase2_campaign_preserved: report.failures.append("The 150 level IDs or products changed from frozen0.2.0 data")
	var negative=negative_checks(levels,products) if report.failures.is_empty() else {"cases":[],"failures":[]}
	report.negative_validation=negative
	for failure in negative.failures: report.failures.append(failure)
	report.result="PASS" if report.failures.is_empty() else "FAIL"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var file=FileAccess.open("res://build/test-results/content.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	for failure in report.failures: printerr("CONTENT FAIL: ",failure)
	print("CONTENT RESULT: ",report.result," | solutions=",report.solutions_verified,"/300 | products=",report.products," | legacy=",report.legacy_preserved," | trap recoveries=",report.traps_verified)
	quit(0 if report.failures.is_empty() else 1)

static func validate(levels: Variant,products: Variant,expected_count: int=300) -> Dictionary:
	var report={"result":"FAIL","solutions_verified":0,"products":0,"legacy_preserved":false,"traps_verified":0,"failures":[],"levels":[],"scope":"Production-rule content validation; not measured human difficulty"}
	if not levels is Array or not products is Array:
		report.failures.append("Level and product roots must be arrays")
		return report
	if levels.size()!=expected_count: report.failures.append("Expected %d levels, got %d"%[expected_count,levels.size()])
	var product_map: Dictionary={}
	for product in products:
		var previous_errors=report.failures.size()
		if not product is Dictionary or not product.get("id") is String or not product.get("slots") is Array:
			report.failures.append("Malformed product")
			continue
		if product_map.has(product.id): report.failures.append("Duplicate product ID "+product.id)
		var used: Dictionary={}
		for slot in product.slots:
			if not slot is Dictionary or not slot.get("id") is String or not integer(slot.get("x")) or not integer(slot.get("y")) or not integer(slot.get("rotation")):
				report.failures.append("Malformed product slot "+product.id)
				continue
			if used.has(slot.id): report.failures.append("Duplicate product slot "+product.id+":"+slot.id)
			used[slot.id]=true
			if int(slot.rotation)<0 or int(slot.rotation)>3 or int(slot.x)<0 or int(slot.y)<0: report.failures.append("Invalid slot geometry "+product.id)
		if not integer(product.get("cell_size")) or int(product.get("cell_size",0))<1: report.failures.append("Invalid product cell_size "+product.id)
		if report.failures.size()==previous_errors: product_map[product.id]=product
	report.products=product_map.size()
	if expected_count in [150,200,300] and product_map.size()!=9: report.failures.append("Expected nine distinct product IDs")
	var ids: Dictionary={}
	var recipes: Dictionary={}
	var structures: Dictionary={}
	for index in range(levels.size()):
		var level=levels[index]
		var errors=schema_errors(level,product_map)
		if not level is Dictionary:
			report.failures.append("Malformed level at index%d"%index)
			continue
		var id=int(level.get("id",-1))
		if ids.has(id): errors.append("duplicate level ID")
		if expected_count in [150,200,300] and id!=index+1: errors.append("level IDs/order must be1..%d"%expected_count)
		ids[id]=true
		if not errors.is_empty():
			for error in errors: report.failures.append("Level%d: %s"%[id,error])
			report.levels.append({"id":id,"result":"INVALID_SCHEMA"})
			continue
		for recipe: Dictionary in level.recipes:
			if recipes.has(recipe.id): errors.append("recipe ID repeats across campaign: "+recipe.id)
			recipes[recipe.id]=true
		var signature=structure_key(level)
		if structures.has(signature): errors.append("board repeats level%d up to a palette permutation"%int(structures[signature]))
		structures[signature]=id
		var state=Rules.new_state(level)
		var settled=state.board.duplicate(true)
		Rules.apply_gravity(settled,state.pins)
		if settled!=state.board: errors.append("initial board is not settled within pin compartments")
		var replay=replay_solution(level,level.solution)
		if replay.ok: report.solutions_verified+=1
		else: errors.append("complete solution failed at step%d"%replay.step)
		if level.has("trap_path"):
			var trap=replay_moves(state,level,level.trap_path)
			if not trap.ok or not Rules.is_stuck(trap.state,level): errors.append("documented trap is not a legal dead end")
			else:
				var recovered: Dictionary=trap.state
				for _i in range(int(level.get("recovery_undo_count",0))): recovered=Rules.undo(recovered)
				if recovered!=state: errors.append("trap undo does not restore complete initial state")
				else: report.traps_verified+=1
		if id>=31 and id<=150:
			var pins: Array=level.get("pins",[])
			var has_layers=false
			for row: Array in state.board:
				for cell: Array in row:
					if cell.size()==2: has_layers=true
			var expect_pins=(id>=46 and id<=80) or id>=116
			if expect_pins==pins.is_empty(): errors.append("pins do not match the authored curriculum band")
			if has_layers!=(id>=81): errors.append("layers do not match the authored curriculum band")
			if expect_pins:
				var no_pins=state.board.duplicate(true)
				Rules.apply_gravity(no_pins,[])
				if no_pins==state.board: errors.append("pins are decorative: none supports an otherwise falling material")
			if int(level.id)>=96 and replay.ok and not has_mixed_cut(level): errors.append("advanced layered order must include a mixed single/double cut")
		if id>=201 and id<=300:
			if level.recipes.size()!=3 or level.solution.size()<5 or level.solution.size()>8: errors.append("Expected three dies and 5..8 cuts")
			if not level.has("trap_path") or level.trap_path.is_empty() or not level.has("design_evidence"): errors.append("Missing replay evidence")
			for lang in ["tr","en"]:
				if level.get("title_"+lang,"").is_empty(): errors.append("Missing localized title")
		if id>=151 and id<=200:
			if level.solution.size()<5 or level.solution.size()>8: errors.append("advanced orders require 5..8 cuts")
			if level.get("content_version") not in ["0.6.0","1.0.0"] or level.get("design_evidence",{}).is_empty(): errors.append("missing Phase 6 design evidence/version")
			if (id>=161)==level.pins.is_empty(): errors.append("new group pin contract")
			if not has_mixed_cut(level): errors.append("new order must use single/double layer timing")
			if id>=181:
				var anchors: Dictionary={}
				for move in Rules.valid_moves(state,level): anchors[Vector2i(move.x,move.y)]=true
				if anchors.size()<2: errors.append("choice group needs distinct legal starting positions")
		for error in errors: report.failures.append("Level%d: %s"%[id,error])
		report.levels.append({"id":id,"product":level.product,"mechanic":level.get("mechanic",""),"cuts":level.solution.size(),"result":"PASS" if errors.is_empty() else "FAIL"})
	if expected_count in [150,200,300]:
		var legacy=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.1.0/levels.json"))
		report.legacy_preserved=levels.size()>=30 and levels.slice(0,20)==legacy.slice(0,20) and identities(levels,30)==identities(legacy,30)
		if not report.legacy_preserved: report.failures.append("Tutorial or product mapping changed from the frozen0.1.0 data")
	report.result="PASS" if report.failures.is_empty() else "FAIL"
	return report

static func identities(levels: Array,count: int) -> Array:
	var pairs=[]
	for d in levels.slice(0,count): pairs.append([int(d.id),d.product])
	return pairs

static func integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value==floor(value))

static func schema_errors(value: Variant,products: Dictionary) -> Array:
	var errors: Array=[]
	if not value is Dictionary: return ["level must be a dictionary"]
	var level: Dictionary=value
	if not integer(level.get("id")) or int(level.get("id",0))<1: errors.append("positive integer ID required")
	if not level.get("board") is Array or level.board.size()!=6: return errors+["board must have six rows"]
	for row in level.board:
		if not row is Array or row.size()!=6: return errors+["board must have six columns"]
		for cell in row:
			if cell is Array:
				if cell.size()>2: errors.append("material has more than two layers")
				for color in cell:
					if not integer(color) or int(color)<1 or int(color)>4: errors.append("invalid layer color")
			elif not integer(cell) or int(cell)<0 or int(cell)>4: errors.append("invalid legacy color/cell")
	if not errors.is_empty(): return errors
	var pins=level.get("pins",[])
	if not pins is Array: return errors+["pins must be an array"]
	var pin_set: Dictionary={}
	for pin in pins:
		if not pin is Array or pin.size()!=2 or not integer(pin[0]) or not integer(pin[1]): errors.append("pin coordinate malformed"); continue
		var p=Vector2i(int(pin[0]),int(pin[1]))
		if p.x<0 or p.x>5 or p.y<0 or p.y>5: errors.append("pin outside board"); continue
		if pin_set.has(p): errors.append("duplicate pin")
		pin_set[p]=true
		if not Rules.layers(level.board[p.y][p.x]).is_empty(): errors.append("material overlaps a pin")
	if not level.get("product") is String or not products.has(level.get("product")): return errors+["missing product"]
	if not level.get("recipes") is Array or level.recipes.size()<1 or level.recipes.size()>3: return errors+["one to three recipes required"]
	var slots: Dictionary={}
	for slot: Dictionary in products[level.product].slots: slots[slot.id]=slot
	var used: Dictionary={}
	var recipe_ids: Dictionary={}
	var rectangles: Array=[]
	var total=0
	for recipe in level.recipes:
		if not recipe is Dictionary: errors.append("recipe must be a dictionary"); continue
		if not recipe.get("id") is String or str(recipe.get("id","")).is_empty(): errors.append("recipe ID missing"); continue
		if recipe_ids.has(recipe.id): errors.append("duplicate recipe ID")
		recipe_ids[recipe.id]=true
		if not recipe.get("shape") is String or not SHAPES.has(recipe.get("shape")): errors.append("unknown shape family"); continue
		if not recipe.get("cells") is Array or recipe.cells.size()!=SHAPES[recipe.shape]: errors.append("shape cell count mismatch"); continue
		var valid_cells=true
		for cell in recipe.cells:
			if not cell is Array or cell.size()!=3: valid_cells=false; continue
			if not integer(cell[0]) or not integer(cell[1]) or int(cell[0])<0 or int(cell[1])<0 or int(cell[0])>2 or int(cell[1])>2: valid_cells=false
			if not integer(cell[2]) or int(cell[2])<1 or int(cell[2])>4: valid_cells=false
		if not valid_cells or not connected(recipe.cells): errors.append("recipe cells malformed, repeated or disconnected"); continue
		if not family_matches(recipe): errors.append("recipe footprint does not belong to its shape family")
		if not integer(recipe.get("quantity")) or int(recipe.get("quantity",0))<1 or int(recipe.get("quantity",0))>8: errors.append("invalid recipe quantity"); continue
		total+=int(recipe.quantity)
		var rotations=recipe.get("rotations",[])
		if not rotations is Array or rotations.is_empty(): errors.append("allowed rotations missing"); continue
		var rotation_set: Dictionary={}
		for rotation in rotations:
			if not integer(rotation) or int(rotation)<0 or int(rotation)>3 or rotation_set.has(int(rotation)): errors.append("invalid/duplicate allowed rotation")
			rotation_set[int(rotation)]=true
		if not recipe.get("slots") is Array or recipe.slots.size()!=int(recipe.quantity): errors.append("quantity/assembly slot mismatch"); continue
		for name in recipe.slots:
			if not name is String or not slots.has(name) or used.has(name): errors.append("missing or reused assembly slot"); continue
			used[name]=true
			var target: Dictionary=slots[name]
			var span=Vector2i.ZERO
			for cell: Array in Rules.rotated_cells(recipe,int(target.rotation)):
				span.x=maxi(span.x,int(cell[0])+1); span.y=maxi(span.y,int(cell[1])+1)
			var rectangle=Rect2i(Vector2i(int(target.x),int(target.y)),span*int(products[level.product].cell_size))
			if not Rect2i(0,0,280,140).encloses(rectangle): errors.append("assembly shape extends outside product")
			for previous: Rect2i in rectangles:
				if previous.intersects(rectangle): errors.append("required assembly shapes overlap")
			rectangles.append(rectangle)
	if not level.get("solution") is Array or level.solution.size()!=total: errors.append("solution length does not equal required pieces")
	if int(level.get("id",0))>=31 and (total<3 or total>8): errors.append("new orders must contain three to eight pieces")
	if str(level.get("objective_tr","")).is_empty() or str(level.get("objective_en","")).is_empty(): errors.append("bilingual design objective missing")
	if not level.get("content_version") is String: errors.append("content version missing")
	return errors

static func family_matches(recipe: Dictionary) -> bool:
	var target: Array=[]
	for cell in recipe.cells: target.append(int(cell[1])*6+int(cell[0]))
	target.sort()
	for rotation in range(4):
		var positions: Array=[]
		for cell in Rules.rotated_cells({"cells":FOOTPRINTS[recipe.shape]},rotation): positions.append(int(cell[1])*6+int(cell[0]))
		positions.sort()
		if positions==target: return true
	return false

static func has_mixed_cut(level: Dictionary) -> bool:
	var state=Rules.new_state(level)
	for move: Dictionary in level.solution:
		var depths: Dictionary={}
		for cell in Rules.rotated_cells(Rules.find_recipe(level,str(move.recipe)),int(move.rotation)):
			depths[state.board[int(move.y)+int(cell[1])][int(move.x)+int(cell[0])].size()]=true
		if depths.has(1) and depths.has(2): return true
		state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	return false

static func connected(cells: Array) -> bool:
	var points: Dictionary={}
	for cell in cells:
		if not cell is Array or cell.size()!=3: return false
		points[Vector2i(int(cell[0]),int(cell[1]))]=true
	if points.size()!=cells.size() or points.is_empty(): return false
	var pending: Array=[points.keys()[0]]
	var visited: Dictionary={}
	while not pending.is_empty():
		var p: Vector2i=pending.pop_back()
		if visited.has(p): continue
		visited[p]=true
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if points.has(p+d) and not visited.has(p+d): pending.append(p+d)
	return visited.size()==points.size()

static func structure_key(level: Dictionary) -> String:
	var palette: Dictionary={}
	var board: Array=[]
	for row: Array in level.board:
		var output: Array=[]
		for raw in row:
			var stack: Array=[]
			for color in Rules.layers(raw):
				if not palette.has(int(color)): palette[int(color)]=palette.size()+1
				stack.append(palette[int(color)])
			output.append(stack)
		board.append(output)
	var pins: Array=level.get("pins",[]).duplicate(true)
	pins.sort_custom(func(a,b): return int(a[1])*6+int(a[0])<int(b[1])*6+int(b[0]))
	return JSON.stringify([board,pins])

static func replay_moves(start: Dictionary,level: Dictionary,moves: Array) -> Dictionary:
	var state=start.duplicate(true)
	for index in range(moves.size()):
		var move=moves[index]
		if not move is Dictionary or not move.get("recipe") is String or not integer(move.get("x")) or not integer(move.get("y")) or not integer(move.get("rotation")):
			return {"ok":false,"state":state,"step":index+1}
		var anchor=Vector2i(int(move.x),int(move.y))
		if not Rules.can_cut(state,level,str(move.recipe),anchor,int(move.rotation)): return {"ok":false,"state":state,"step":index+1}
		state=Rules.cut(state,level,str(move.recipe),anchor,int(move.rotation))
	return {"ok":true,"state":state,"step":moves.size()}

static func replay_solution(level: Dictionary,moves: Array) -> Dictionary:
	var result=replay_moves(Rules.new_state(level),level,moves)
	result.ok=result.ok and Rules.is_complete(result.state)
	return result

static func negative_checks(levels: Array,products: Array) -> Dictionary:
	var failures: Array=[]
	var tested: Array=[]
	var product_map: Dictionary={}
	for product: Dictionary in products: product_map[product.id]=product
	var cases=["board_size","color","depth","pin_material","quantity","rotation","slot","solution","duplicate","palette_copy"]
	for name in cases:
		var candidate: Dictionary=levels[45 if name=="pin_material" else 80].duplicate(true)
		match name:
			"board_size": candidate.board.pop_back()
			"color": candidate.board[0][0]=[5]
			"depth": candidate.board[0][0]=[1,2,3]
			"pin_material": candidate.board[4][3]=[1]
			"quantity": candidate.recipes[0].quantity=0
			"rotation": candidate.recipes[0].rotations=[4]
			"slot": candidate.recipes[0].slots=["does_not_exist"]
			"solution": candidate.solution[0].x=99
			"duplicate", "palette_copy":
				var copy=candidate.duplicate(true)
				if name=="palette_copy":
					copy.id=int(candidate.id)+1
					for row: Array in copy.board:
						for cell: Array in row:
							for i in range(cell.size()): cell[i]=5-int(cell[i])
					for recipe: Dictionary in copy.recipes:
						var previous_id=str(recipe.id)
						recipe.id=previous_id+"_copy"
						for cell: Array in recipe.cells: cell[2]=5-int(cell[2])
						for move: Dictionary in copy.solution:
							if str(move.recipe)==previous_id: move.recipe=recipe.id
				var duplicate_report=validate([candidate,copy],products,2)
				var caught=false
				for message in duplicate_report.failures:
					if (name=="duplicate" and "duplicate level ID" in str(message)) or (name=="palette_copy" and "palette permutation" in str(message)): caught=true
				if not caught: failures.append("Duplicate/recolor detection failed")
				tested.append(name)
				continue
		var errors=schema_errors(candidate,product_map)
		var rejected=not errors.is_empty()
		if name=="solution": rejected=not replay_solution(candidate,candidate.solution).ok
		if not rejected: failures.append("Malformed fixture not rejected: "+name)
		tested.append(name)
	return {"cases":tested,"failures":failures}
