class_name FactoryOrderGenerator
extends RefCounted
## Bounded selection and colour-only variation of independently witnessed orders.
## Frozen generated levels are self-contained; validation never consults today's pool.

const Rules = preload("res://scripts/core/rules.gd")
const CONTENT_VERSION := "0.4.0-modes.1"
const GENERATOR_VERSION := "1"
const RULES_VERSION := "factory-rules-2"
const MAX_CANDIDATES := 3
const HISTORY_LENGTH := 3
const MAX_CUTS := 8
const GROUPS := ["easy", "medium", "advanced"]
const MODES := ["daily", "endless", "rush"]
const FOOTPRINTS := {"domino":[[0,0,1],[1,0,1]], "line3":[[0,0,1],[1,0,1],[2,0,1]],
	"L":[[0,0,1],[0,1,1],[1,1,1]], "square":[[0,0,1],[1,0,1],[0,1,1],[1,1,1]],
	"T":[[0,0,1],[1,0,1],[2,0,1],[1,1,1]]}

static var _pool: Array = []
static var _pool_loaded := false
static var _products: Dictionary = {}

static func templates() -> Array:
	if not _pool_loaded:
		_pool_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/mode_templates.json"))
		if parsed is Array:
			for item in parsed:
				if validate_level(item): _pool.append(item.duplicate(true))
	return _pool.duplicate(true)

static func difficulty_for(mode: String, index: int) -> String:
	if index < 1: return ""
	match mode:
		"daily": return GROUPS[index - 1] if index <= 3 else ""
		"endless":
			if index <= 5: return "easy"
			if index <= 15: return "medium"
			return "advanced" if (index - 16) % 3 == 1 else "medium"
		"rush": return "easy" if index <= 3 or index % 3 != 0 else "medium"
	return ""

static func generate(mode: String, seed: String, index: int, history: Array = [], options: Dictionary = {}) -> Dictionary:
	if mode not in MODES or index < 1: return {}
	var group := str(options.get("difficulty_group", difficulty_for(mode, index)))
	if group not in GROUPS or (mode == "rush" and group == "advanced"): return {}
	var version := str(options.get("content_version", CONTENT_VERSION))
	var eligible: Array = []
	for template: Dictionary in templates():
		if template.difficulty_group != group or mode not in template.allowed_modes: continue
		if mode == "rush" and not template.rush_eligible: continue
		eligible.append(template)
	if eligible.is_empty(): return {}
	var recent := history.slice(maxi(0, history.size() - HISTORY_LENGTH))
	var without_recent: Array = []
	for template: Dictionary in eligible:
		if template.template_id not in recent: without_recent.append(template)
	if not without_recent.is_empty(): eligible = without_recent
	var different_products: Array = []
	var excluded: Array = options.get("exclude_products", [])
	for template: Dictionary in eligible:
		if template.product not in excluded: different_products.append(template)
	if not different_products.is_empty(): eligible = different_products
	var key := JSON.stringify([GENERATOR_VERSION, version, mode, seed, index])
	var first := _hash(key + ":template") % eligible.size()
	for attempt in range(mini(MAX_CANDIDATES, eligible.size())):
		var template: Dictionary = eligible[(first + attempt) % eligible.size()]
		var palette := _palette(key + ":" + str(attempt))
		var candidate := _derive(template, mode, seed, index, version, key, palette, attempt + 1, false)
		# This seam exercises a real exhausted-candidate path without corrupting the pool.
		if bool(options.get("force_candidate_failure", false)): candidate.solution[0].x = -1
		if validate_level(candidate): return candidate
	# At most one pass over this finite, startup-verified difficulty group.
	# The unmodified palette is deliberate: no failed variation can leak into fallback.
	for offset in range(eligible.size()):
		var fallback := _derive(eligible[(first + offset) % eligible.size()], mode, seed, index,
			version, key, [1,2,3,4], mini(MAX_CANDIDATES, eligible.size()), true)
		if validate_level(fallback): return fallback
	return {}

static func daily_series(day: String, content_version: String = CONTENT_VERSION) -> Array:
	var orders: Array = []
	var recent: Array = []
	var products: Array = []
	for index in range(1, 4):
		var order := generate("daily", day, index, recent,
			{"content_version":content_version, "exclude_products":products})
		if order.is_empty(): return []
		orders.append(order)
		recent.append(order.template_id)
		products.append(order.product)
	return orders

static func _hash(value: String) -> int:
	# SHA-256 bytes have a stable meaning across locales, devices and engine RNGs.
	return value.sha256_text().substr(0, 8).hex_to_int()

static func _palette(key: String) -> Array:
	var palette: Array = [1,2,3,4]
	for index in range(3, 0, -1):
		var other := _hash(key + ":palette:" + str(index)) % (index + 1)
		var saved: int = palette[index]
		palette[index] = palette[other]
		palette[other] = saved
	return palette

static func _derive(template: Dictionary, mode: String, seed: String, index: int,
		version: String, key: String, palette: Array, attempts: int, fallback: bool) -> Dictionary:
	var result := template.duplicate(true)
	for row: Array in result.board:
		for cell: Array in row:
			for layer in range(cell.size()): cell[layer] = palette[int(cell[layer]) - 1]
	# Product assembly draws these exact recipe cells, including their colours.
	for recipe: Dictionary in result.recipes:
		for cell: Array in recipe.cells: cell[2] = palette[int(cell[2]) - 1]
	result["mode"] = mode
	result["order_index"] = index
	result["generation_seed"] = seed
	result["content_version"] = version
	result["generator_version"] = GENERATOR_VERSION
	result["rules_version"] = RULES_VERSION
	result["palette"] = palette.duplicate()
	result["generation_attempts"] = attempts
	result["generation_fallback"] = fallback
	result["order_id"] = "mode_order_" + (key + ":" + result.template_id + ":" + JSON.stringify(palette)).sha256_text().substr(0, 24)
	return result

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) and value >= low and value <= high

static func _product_map() -> Dictionary:
	if _products.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
		if parsed is Array:
			for product: Dictionary in parsed: _products[str(product.id)] = product
	return _products

static func _shape_key(cells: Array) -> String:
	var points: Array = []
	for cell: Array in cells: points.append(int(cell[1]) * 4 + int(cell[0]))
	points.sort()
	return JSON.stringify(points)

static func _shape_valid(recipe: Dictionary) -> bool:
	var key := _shape_key(recipe.cells)
	for rotation in range(4):
		if _shape_key(Rules.rotated_cells({"cells":FOOTPRINTS[recipe.shape]}, rotation)) == key: return true
	return false

static func validate_level(value: Variant) -> bool:
	# Validate hostile/corrupt persisted starts before calling any indexed rule code.
	# No current template/version comparison: an ongoing run owns its frozen start.
	if not value is Dictionary: return false
	var level: Dictionary = value
	if not _integer(level.get("id"), 100001, 2147483647): return false
	if not level.get("template_id") is String or not level.template_id.begins_with("mode_") or level.template_id.length() > 96: return false
	if level.get("difficulty_group") not in GROUPS: return false
	for field in ["content_version", "generator_version", "rules_version"]:
		if not level.get(field) is String or level[field].is_empty() or level[field].length() > 96: return false
	if not level.get("allowed_modes") is Array or level.allowed_modes.is_empty() or level.allowed_modes.size() > 3: return false
	for mode in level.allowed_modes:
		if mode not in MODES: return false
	if not level.get("rush_eligible") is bool: return false
	if not level.get("board") is Array or level.board.size() != 6: return false
	for row in level.board:
		if not row is Array or row.size() != 6: return false
		for cell in row:
			if not cell is Array or cell.size() > 2: return false
			for color in cell:
				if not _integer(color, 1, 4): return false
	if not level.get("pins") is Array or level.pins.size() > 36: return false
	var pin_set: Dictionary = {}
	for pin in level.pins:
		if not pin is Array or pin.size() != 2 or not _integer(pin[0], 0, 5) or not _integer(pin[1], 0, 5): return false
		var point := Vector2i(int(pin[0]), int(pin[1]))
		if pin_set.has(point) or not level.board[point.y][point.x].is_empty(): return false
		pin_set[point] = true
	var products := _product_map()
	if not level.get("product") is String or not products.has(level.product): return false
	var product: Dictionary = products[level.product]
	var slots: Dictionary = {}
	for slot: Dictionary in product.slots: slots[slot.id] = slot
	if not level.get("recipes") is Array or level.recipes.is_empty() or level.recipes.size() > 3: return false
	var ids: Dictionary = {}
	var used_slots: Dictionary = {}
	var rectangles: Array = []
	var cuts := 0
	for recipe in level.recipes:
		if not recipe is Dictionary or not recipe.get("id") is String: return false
		if not recipe.id.begins_with("mode_") or recipe.id.length() > 128 or ids.has(recipe.id): return false
		ids[recipe.id] = true
		if not recipe.get("shape") is String or not FOOTPRINTS.has(recipe.shape): return false
		if not recipe.get("cells") is Array or recipe.cells.size() != FOOTPRINTS[recipe.shape].size(): return false
		var occupied: Dictionary = {}
		for cell in recipe.cells:
			if not cell is Array or cell.size() != 3: return false
			if not _integer(cell[0], 0, 2) or not _integer(cell[1], 0, 2) or not _integer(cell[2], 1, 4): return false
			var point := Vector2i(int(cell[0]), int(cell[1]))
			if occupied.has(point): return false
			occupied[point] = true
		if not _shape_valid(recipe): return false
		if not _integer(recipe.get("quantity"), 1, MAX_CUTS): return false
		cuts += int(recipe.quantity)
		if cuts > MAX_CUTS: return false
		if not recipe.get("rotations") is Array or recipe.rotations.is_empty() or recipe.rotations.size() > 4: return false
		var rotations: Dictionary = {}
		for rotation in recipe.rotations:
			if not _integer(rotation, 0, 3) or rotations.has(int(rotation)): return false
			rotations[int(rotation)] = true
		if not recipe.get("slots") is Array or recipe.slots.size() != int(recipe.quantity): return false
		for slot_id in recipe.slots:
			if not slot_id is String or not slots.has(slot_id) or used_slots.has(slot_id): return false
			used_slots[slot_id] = true
			var target: Dictionary = slots[slot_id]
			var span := Vector2i.ZERO
			for cell: Array in Rules.rotated_cells(recipe, int(target.rotation)):
				span.x = maxi(span.x, int(cell[0]) + 1)
				span.y = maxi(span.y, int(cell[1]) + 1)
			var rect := Rect2i(Vector2i(int(target.x), int(target.y)), span * int(product.cell_size))
			if not Rect2i(0, 0, 280, 140).encloses(rect): return false
			for previous: Rect2i in rectangles:
				if previous.intersects(rect): return false
			rectangles.append(rect)
	if cuts < 2: return false
	if level.rush_eligible and (level.difficulty_group == "advanced" or cuts > 4): return false
	if "rush" in level.allowed_modes and not level.rush_eligible: return false
	if not level.get("solution") is Array or level.solution.size() != cuts: return false
	for move in level.solution:
		if not move is Dictionary or not move.get("recipe") is String or not ids.has(move.recipe): return false
		if not _integer(move.get("x"), 0, 5) or not _integer(move.get("y"), 0, 5) or not _integer(move.get("rotation"), 0, 3): return false
	var normalized := Rules.normalize_board(level.board)
	var settled := normalized.duplicate(true)
	Rules.apply_gravity(settled, level.pins)
	if settled != normalized: return false
	var state := Rules.new_state(level)
	for move: Dictionary in level.solution:
		var anchor := Vector2i(int(move.x), int(move.y))
		if not Rules.can_cut(state, level, str(move.recipe), anchor, int(move.rotation)): return false
		state = Rules.cut(state, level, str(move.recipe), anchor, int(move.rotation))
	return Rules.is_complete(state)
