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
const DRAG_SLOP = 16.0
var shown: bool = false
var shown_anchor := Vector2i.ZERO
var last_sample := Vector2.ZERO

func cancel() -> void:
	pointer=-1
	dragging=false
	shown=false
	preview.emit(Vector2i.ZERO,false)

func feed(event: InputEvent, point: Vector2) -> bool:
	if not enabled: return false
	if event is InputEventScreenTouch:
		last_touch=Time.get_ticks_msec()
		if event.canceled:
			if pointer!=event.index: return false
			cancel()
			return true
		if event.pressed: return _press(event.index,point)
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
	shown=false
	started_on_card=card_index>=0
	if started_on_card: selected.emit(card_index)
	else: _show(point,false)
	return true

func _show(point: Vector2, touch: bool) -> void:
	last_sample=point
	shown=board_rect.has_point(point) and (dragging or not started_on_card)
	# The tap anchor stays pinned until this is a real drag.
	shown_anchor=_cell(_target(point,touch) if dragging else origin)
	preview.emit(shown_anchor,shown)

func _move(id: int, point: Vector2, touch: bool) -> bool:
	if pointer!=id: return false
	if point.distance_to(origin)>DRAG_SLOP: dragging=true
	_show(point,touch)
	return true

func _release(id: int, point: Vector2, touch: bool) -> bool:
	if pointer!=id: return false
	# Never commit an anchor that the player did not see. A small release
	# jitter keeps the preview. A jump to an unseen destination cancels.
	var anchor := shown_anchor
	var consistent := _cell(_target(point,touch))==anchor or point.distance_to(last_sample)<=DRAG_SLOP
	var should_cut := shown and board_rect.has_point(point) and consistent
	cancel()
	if should_cut: requested.emit(anchor)
	return true

func _cell(point: Vector2) -> Vector2i:
	var local=point-board_rect.position
	return Vector2i(floori(local.x/(board_rect.size.x/6)),floori(local.y/(board_rect.size.y/6)))

func _target(point: Vector2,touch: bool) -> Vector2:
	# Lift the die above the finger; taper at the bottom so the last row stays reachable.
	if touch and dragging and started_on_card:
		var lift=minf(92,maxf(0,(board_rect.end.y-point.y)*1.6))
		return point-Vector2(0,lift)
	return point
