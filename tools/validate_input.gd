extends SceneTree
## Synthetic engine touch events exercise the actual adapter without desktop input.
## This is logic validation, not an Android device or visual test.

const Rules = preload("res://scripts/core/rules.gd")
const Session = preload("res://scripts/game_session.gd")
const Placement = preload("res://scripts/ui/placement_input.gd")
var tick := 0
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_touch_adapter()
	_test_mouse_adapter()
	_test_session_transactions()
	_test_touch_to_transaction()
	print("INPUT_VALIDATION: %d checks, %d failures; synthetic ScreenTouch/ScreenDrag and mouse, no desktop automation" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _adapter() -> RefCounted:
	var input := Placement.new()
	input.card_rects = [Rect2(45, 970, 195, 170), Rect2(260, 970, 195, 170), Rect2(475, 970, 195, 170)]
	return input

func _test_touch_adapter() -> void:
	var input = _adapter()
	var selections: Array = []
	var requests: Array = []
	var previews: Array = []
	input.selected.connect(func(index: int): selections.append(index))
	input.requested.connect(func(anchor: Vector2i): requests.append(anchor))
	input.preview.connect(func(anchor: Vector2i, visible: bool): previews.append([anchor, visible]))
	var card := Vector2(140, 1040)
	_expect(input.feed(_touch(1, true), card) and input.feed(_touch(1, false), card)
		and selections == [0] and requests.is_empty(), "Touch card tap selects once and never cuts")
	input.feed(_touch(1, false), card)
	_expect(selections.size() == 1 and requests.is_empty(), "Duplicate release cannot reselect or cut")
	var tap: Vector2 = input.board_rect.position+Vector2(2.5,4.5)*96 # Board anchor (2,4), with no drag offset.
	input.feed(_touch(2, true), tap)
	input.feed(_touch(2, false), tap)
	_expect(requests == [Vector2i(2, 4)], "Board touch tap emits the exact integer anchor")
	requests.clear()
	previews.clear()
	var finger: Vector2 = input.board_rect.position+Vector2(2.5*96,2.5*96+92)
	input.feed(_touch(3, true), card)
	input.feed(_drag(3), finger)
	var projected := Vector2i(2, 2) # (729 - 92 - 422) / 82.
	_expect(not previews.is_empty() and previews.back() == [projected, true],
		"Interior touch drag raises the preview 92 pixels above the finger")
	input.feed(_touch(3, false), finger)
	_expect(requests == [projected] and input.pointer == -1 and not input.dragging,
		"Drag release emits the same preview anchor and clears pointer state")
	requests.clear()
	input.feed(_touch(30, true), card)
	input.feed(_drag(30), input.board_rect.position+Vector2(2.5*96,576-12))
	input.feed(_touch(30, false), input.board_rect.position+Vector2(2.5*96,576-12))
	_expect(requests == [Vector2i(2, 5)], "Tapered touch offset reaches the bottom row with finger inside board")
	requests.clear()
	input.feed(_touch(4, true), card)
	input.feed(_drag(4), input.board_rect.position+Vector2(2.5*96,576+20))
	input.feed(_touch(4, false), input.board_rect.position+Vector2(2.5*96,576+20))
	_expect(requests.is_empty(), "Drop outside board cannot cut even when raised target overlaps board")
	var previous_selections := selections.size()
	input.feed(_touch(5, true), tap)
	_expect(not input.feed(_touch(6, true), card), "Second finger cannot replace the active pointer")
	input.feed(_drag(6), finger)
	input.feed(_touch(6, false), finger)
	_expect(requests.is_empty() and selections.size() == previous_selections and input.pointer == 5,
		"Second-finger drag and release cannot select or commit")
	input.feed(_touch(5, false), tap)
	_expect(requests == [Vector2i(2, 4)], "Primary finger still commits exactly once after multitouch")
	requests.clear()
	input.feed(_touch(7, true), tap)
	input.feed(_drag(7), finger)
	input.feed(_touch(7, false, true), finger)
	input.feed(_touch(7, false), finger)
	_expect(requests.is_empty() and input.pointer == -1 and not input.dragging
		and previews.back() == [Vector2i.ZERO, false], "Touch cancellation clears preview and cannot commit on late release")
	var emulated_press := _mouse_button(true)
	emulated_press.device = InputEvent.DEVICE_ID_EMULATION
	var emulated_release := _mouse_button(false)
	emulated_release.device = InputEvent.DEVICE_ID_EMULATION
	_expect(not input.feed(emulated_press, tap) and not input.feed(emulated_release, tap)
		and requests.is_empty(), "Emulated duplicate mouse events are suppressed after touch")
	_expect(not input.feed(_mouse_button(true), tap) and not input.feed(_mouse_button(false), tap)
		and requests.is_empty(), "Immediate native mouse duplicate is suppressed by touch guard")
	input.enabled = false
	_expect(not input.feed(_touch(8, true), tap) and input.pointer == -1,
		"Disabled adapter rejects new touches")

func _test_mouse_adapter() -> void:
	var input = _adapter()
	var selections: Array = []
	var requests: Array = []
	input.selected.connect(func(index: int): selections.append(index))
	input.requested.connect(func(anchor: Vector2i): requests.append(anchor))
	var card := Vector2(140, 1040)
	var point: Vector2 = input.board_rect.position+Vector2(2.5,4.5)*96
	input.feed(_mouse_button(true), card)
	input.feed(_mouse_button(false), card)
	input.feed(_mouse_button(true), point)
	input.feed(_mouse_button(false), point)
	_expect(selections == [0] and requests == [Vector2i(2, 4)],
		"Native mouse selection and tap use the same cell command")
	requests.clear()
	input.feed(_mouse_button(true), card)
	input.feed(InputEventMouseMotion.new(), point)
	input.feed(_mouse_button(false), point)
	_expect(requests == [Vector2i(2, 4)], "Mouse drag has no touch offset")

func _test_session_transactions() -> void:
	var campaign: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var level: Dictionary = campaign[9]
	var session := Session.new()
	session.now_provider=func(): return tick
	var commits: Array = []
	session.committed.connect(func(before: Dictionary, after: Dictionary, recipe: String, anchor: Vector2i, rotation: int):
		commits.append({"before": before, "after": after, "recipe": recipe, "anchor": anchor, "rotation": rotation}))
	session.setup(level)
	var initial: Dictionary = session.state.duplicate(true)
	var first: Dictionary = level.solution[0]
	_expect(not session.request_cut(str(first.recipe), Vector2i(-1, -1), int(first.rotation))
		and session.state == initial and not session.busy and commits.is_empty(),
		"Invalid session placement has no state, signal or lock side effects")
	_expect(_cut_move(session, first) and session.busy and commits.size() == 1,
		"A valid command commits once and locks input before presentation")
	var committed: Dictionary = session.state.duplicate(true)
	var token: int = session.revision
	var second: Dictionary = level.solution[1]
	var duplicate_results: Array = []
	for attempt in range(10):
		duplicate_results.append(_cut_move(session, first))
		duplicate_results.append(_cut_move(session, second))
	_expect(not duplicate_results.has(true) and session.state == committed and commits.size() == 1,
		"Rapid repeated and otherwise-valid commands cannot make a second cut while busy")
	session.release_animation(token - 1)
	_expect(session.busy and not session.undo() and session.state == committed,
		"Stale animation token does not unlock, and undo refuses busy state")
	tick+=650
	session.release_animation(token)
	_expect(not session.busy and session.undo() and session.state == initial,
		"Matching animation token unlocks and undo restores the complete transaction")
	# A different level invalidates outstanding animation tokens.
	session.setup(level)
	session.release_animation(token)
	_expect(not session.busy and session.state == initial, "Stale token cannot alter a freshly set up attempt")
	var last_level: Dictionary = campaign[0]
	session.setup(last_level)
	for move in last_level.solution:
		_cut_move(session, move)
		tick+=650
		session.release_animation(session.revision)
	_expect(Rules.is_complete(session.state) and session.closed and not session.undo()
		and not _cut_move(session, last_level.solution[0]),
		"Product completion closes the attempt and rejects further cuts or undo")
	session.restart()
	_expect(not session.closed and not session.busy and session.state.history.is_empty()
		and not Rules.is_complete(session.state), "Restart opens a clean replay without retained assembly")

func _test_touch_to_transaction() -> void:
	var campaign: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var level: Dictionary = campaign[0]
	var session := Session.new()
	session.now_provider=func(): return tick
	session.setup(level)
	var input = _adapter()
	var selected_recipe: Array = [""]
	var accepted: Array = []
	input.selected.connect(func(index: int): selected_recipe[0] = str(level.recipes[index].id))
	input.requested.connect(func(anchor: Vector2i): accepted.append(session.request_cut(selected_recipe[0], anchor, 0)))
	var move: Dictionary = level.solution[0]
	var index := 0
	for recipe_index in range(level.recipes.size()):
		if str(level.recipes[recipe_index].id) == str(move.recipe):
			index = recipe_index
	var card: Vector2 = input.card_rects[index].get_center()
	var target: Vector2 = input.board_rect.position + Vector2(float(move.x) + 0.5, float(move.y) + 0.5) * 96.0
	var before: Dictionary = session.state.duplicate(true)
	input.feed(_touch(20, true), card)
	input.feed(_touch(20, false), card)
	input.feed(_touch(21, true), target)
	_expect(session.state == before, "Actual touch selection and preview do not mutate production state")
	input.feed(_touch(21, false), target)
	input.feed(_touch(22, true), target)
	input.feed(_touch(22, false), target)
	_expect(accepted == [true, false] and session.state.history.size() == 1,
		"Real adapter-to-session touch route commits one cut under rapid double tap")

func _cut_move(session: RefCounted, move: Dictionary) -> bool:
	return session.request_cut(str(move.recipe), Vector2i(int(move.x), int(move.y)), int(move.rotation))

func _touch(index: int, pressed: bool, canceled: bool = false) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.canceled = canceled
	return event

func _drag(index: int) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	return event

func _mouse_button(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event

func _expect(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		failures.append(label)
		printerr("FAIL: " + label)
