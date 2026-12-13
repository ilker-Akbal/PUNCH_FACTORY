class_name FactoryRules
extends RefCounted
## Deterministic production rules, shared by play, hints, content tools and tests.
## A board cell is [] / [top] / [top, underneath]. Pins are separate [x,y] pairs.

const BOARD_SIZE := 6

static func layers(cell: Variant) -> Array:
	if cell is Array:
		var result: Array = []
		for color in cell: result.append(int(color))
		return result
	return [] if int(cell) == 0 else [int(cell)]

static func top_color(cell: Variant) -> int:
	if cell is Array: return 0 if cell.is_empty() else int(cell[0])
	return int(cell)

static func normalize_board(board: Array) -> Array:
	var result: Array = []
	for row: Array in board:
		var next_row: Array = []
		for cell in row: next_row.append(layers(cell))
		result.append(next_row)
	return result

static func normalize_pins(pins: Array) -> Array:
	var result: Array = []
	for pin in pins: result.append([int(pin[0]),int(pin[1])])
	result.sort_custom(func(a: Array,b: Array): return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	return result

static func normalize_state(state: Dictionary) -> Dictionary:
	var result := snapshot(state)
	result["history"] = []
	for previous: Dictionary in state.get("history",[]): result.history.append(snapshot(previous))
	return result

static func new_state(level: Dictionary) -> Dictionary:
	var remaining: Dictionary = {}
	for recipe: Dictionary in level["recipes"]: remaining[str(recipe.id)] = int(recipe.quantity)
	return {"level_id":int(level.id),"board":normalize_board(level.board),
		"pins":normalize_pins(level.get("pins",[])),"remaining":remaining,"produced":[],"history":[]}

static func find_recipe(level: Dictionary, recipe_id: String) -> Dictionary:
	for recipe: Dictionary in level["recipes"]:
		if str(recipe.id) == recipe_id: return recipe
	return {}

static func rotated_cells(recipe: Dictionary, rotation: int) -> Array:
	var result: Array = []
	var min_x := 100
	var min_y := 100
	for cell: Array in recipe.get("cells",[]):
		var x := int(cell[0])
		var y := int(cell[1])
		for _turn in range(posmod(rotation,4)):
			var old_x := x
			x = -y
			y = old_x
		min_x = mini(min_x,x)
		min_y = mini(min_y,y)
		result.append([x,y,int(cell[2])])
	for cell: Array in result:
		cell[0] -= min_x
		cell[1] -= min_y
	return result

static func has_pin(state: Dictionary, anchor: Vector2i) -> bool:
	for pin in state.get("pins",[]):
		if int(pin[0]) == anchor.x and int(pin[1]) == anchor.y: return true
	return false

static func _pin_set(pins: Array) -> Dictionary:
	var result: Dictionary = {}
	for pin in pins: result[Vector2i(int(pin[0]),int(pin[1]))] = true
	return result

static func _fits(board: Array, pins: Dictionary, cells: Array, anchor: Vector2i) -> bool:
	if cells.is_empty(): return false
	for cell: Array in cells:
		var point := anchor + Vector2i(int(cell[0]),int(cell[1]))
		if point.x < 0 or point.x >= BOARD_SIZE or point.y < 0 or point.y >= BOARD_SIZE: return false
		if pins.has(point) or int(cell[2]) == 0 or top_color(board[point.y][point.x]) != int(cell[2]): return false
	return true

static func can_cut(state: Dictionary, level: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> bool:
	if int(state.get("remaining",{}).get(recipe_id,0)) <= 0: return false
	var recipe := find_recipe(level,recipe_id)
	var permitted := false
	for allowed in recipe.get("rotations",[0]):
		if int(allowed) == rotation: permitted = true
	if recipe.is_empty() or not permitted: return false
	return _fits(state.board,_pin_set(state.get("pins",[])),rotated_cells(recipe,rotation),anchor)

static func snapshot(state: Dictionary) -> Dictionary:
	var remaining: Dictionary = {}
	for id in state.get("remaining",{}): remaining[str(id)] = int(state.remaining[id])
	var produced: Array = []
	for slot in state.get("produced",[]): produced.append(str(slot))
	return {"level_id":int(state.level_id),"board":normalize_board(state.board),
		"pins":normalize_pins(state.get("pins",[])),"remaining":remaining,"produced":produced}

static func transition(state: Dictionary, level: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> Dictionary:
	if not can_cut(state,level,recipe_id,anchor,rotation):
		return {"state":state,"movements":[],"exposed":[]}
	var next := normalize_state(state)
	next.history.append(snapshot(state))
	var recipe := find_recipe(level,recipe_id)
	var exposed: Array = []
	for cell: Array in rotated_cells(recipe,rotation):
		var point := anchor + Vector2i(int(cell[0]),int(cell[1]))
		next.board[point.y][point.x].pop_front()
		if not next.board[point.y][point.x].is_empty(): exposed.append([point.x,point.y])
	var movements := _gravity(next.board,next.pins,true)
	var slot_index := int(recipe.quantity) - int(next.remaining[recipe_id])
	next.remaining[recipe_id] = int(next.remaining[recipe_id]) - 1
	next.produced.append(str(recipe.slots[slot_index]))
	return {"state":next,"movements":movements,"exposed":exposed}

static func cut(state: Dictionary, level: Dictionary, recipe_id: String, anchor: Vector2i, rotation: int) -> Dictionary:
	return transition(state,level,recipe_id,anchor,rotation).state

static func apply_gravity(board: Array, pins: Array = []) -> void:
	_gravity(board,pins,false)

static func _gravity(board: Array, pins: Array, trace: bool) -> Array:
	var movements: Array = []
	var fixed := _pin_set(pins)
	for x in range(BOARD_SIZE):
		var bottom := BOARD_SIZE - 1
		for boundary in range(BOARD_SIZE - 1,-2,-1):
			if boundary >= 0 and not fixed.has(Vector2i(x,boundary)): continue
			var retained: Array = []
			for y in range(boundary + 1,bottom + 1):
				var cell := layers(board[y][x])
				if not cell.is_empty(): retained.append({"y":y,"layers":cell})
				board[y][x] = []
			var destination := bottom - retained.size() + 1
			for item: Dictionary in retained:
				board[destination][x] = item.layers
				if trace: movements.append({"x":x,"from_y":int(item.y),"to_y":destination,"layers":item.layers.duplicate()})
				destination += 1
			bottom = boundary - 1
	return movements

static func undo(state: Dictionary) -> Dictionary:
	if state.get("history",[]).is_empty(): return state
	var history: Array = state.history.duplicate(true)
	var previous: Dictionary = history.pop_back()
	previous["history"] = history
	return previous

static func is_complete(state: Dictionary) -> bool:
	for count in state.get("remaining",{}).values():
		if int(count) > 0: return false
	return not state.get("remaining",{}).is_empty()

static func valid_moves(state: Dictionary, level: Dictionary) -> Array:
	var result: Array = []
	var pins := _pin_set(state.get("pins",[]))
	for recipe: Dictionary in level.recipes:
		var id := str(recipe.id)
		if int(state.remaining.get(id,0)) <= 0: continue
		for rotation in recipe.get("rotations",[0]):
			var cells := rotated_cells(recipe,int(rotation))
			for y in range(BOARD_SIZE):
				for x in range(BOARD_SIZE):
					if _fits(state.board,pins,cells,Vector2i(x,y)):
						result.append({"recipe":id,"x":x,"y":y,"rotation":int(rotation)})
	return result

static func is_stuck(state: Dictionary, level: Dictionary) -> bool:
	return not is_complete(state) and valid_moves(state,level).is_empty()
