class_name PlacementInput
extends RefCounted

signal selected(index: int)
signal preview(anchor: Vector2i, visible: bool)
signal requested(anchor: Vector2i)
var board_rect = Rect2(72,406,576,576)
var card_rects: Array = []
var pointer: int = -1
var origin = Vector2.ZERO
var dragging: bool = false
var started_on_card: bool = false
var last_touch: int = -1000
var enabled: bool = true

func cancel() -> void:
	pointer=-1
	dragging=false
	preview.emit(Vector2i.ZERO,false)

func feed(event: InputEvent, point: Vector2) -> bool:
	if not enabled: return false
	if event is InputEventScreenTouch:
		last_touch=Time.get_ticks_msec()
		if event.pressed: return _press(event.index,point)
		if event.canceled and pointer==event.index:
			cancel()
			return true
		return _release(event.index,point,true)
	if event is InputEventScreenDrag:
		last_touch=Time.get_ticks_msec()
		return _move(event.index,point,true)
	if event is InputEventMouse and (event.device==InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec()-last_touch<700): return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		return _press(-2,point) if event.pressed else _release(-2,point,false)
	if event is InputEventMouseMotion:
		if pointer==-2: return _move(-2,point,false)
		if pointer==-1:
			preview.emit(_cell(point),board_rect.has_point(point))
	return false

func _press(id: int, point: Vector2) -> bool:
	if pointer!=-1: return false
	var card_index=-1
	for i in range(card_rects.size()):
		if card_rects[i].has_point(point): card_index=i; break
	if card_index<0 and not board_rect.has_point(point): return false
	pointer=id
	origin=point
	dragging=false
	started_on_card=card_index>=0
	if started_on_card: selected.emit(card_index)
	else: preview.emit(_cell(point),true)
	return true

func _move(id: int, point: Vector2, touch: bool) -> bool:
	if pointer!=id: return false
	if point.distance_to(origin)>16: dragging=true
	var target=_target(point,touch)
	preview.emit(_cell(target),dragging and board_rect.has_point(point))
	return true

func _release(id: int, point: Vector2, touch: bool) -> bool:
	if pointer!=id: return false
	var target=_target(point,touch)
	var should_cut=board_rect.has_point(point) and (dragging or not started_on_card)
	pointer=-1
	dragging=false
	preview.emit(Vector2i.ZERO,false)
	if should_cut: requested.emit(_cell(target))
	return true

func _cell(point: Vector2) -> Vector2i:
	var local=point-board_rect.position
	return Vector2i(floori(local.x/(board_rect.size.x/6)),floori(local.y/(board_rect.size.y/6)))

func _target(point: Vector2,touch: bool) -> Vector2:
	# Lift the die above the finger; taper at the bottom so the last row stays reachable.
	if touch and dragging:
		var lift=minf(92,maxf(0,(board_rect.end.y-point.y)*1.6))
		return point-Vector2(0,lift)
	return point
