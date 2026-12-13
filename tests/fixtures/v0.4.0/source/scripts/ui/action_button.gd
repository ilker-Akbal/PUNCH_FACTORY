class_name FactoryButton
extends Control

signal activated
var caption: String = ""
var primary: bool = false
var disabled: bool = false:
	set(value):
		disabled = value
		queue_redraw()
var held: bool = false
var touch_id: int = -1
var recent_touch: int = -1000
var caption_label: Label

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	caption_label = FactoryPalette.label(self, caption, Rect2(Vector2(12,0),size-Vector2(24,0)), 23, Color.WHITE if primary else FactoryPalette.INK, true)
	resized.connect(func(): caption_label.size = size - Vector2(24, 0); queue_redraw())
	gui_input.connect(_on_gui_input)

func _draw() -> void:
	var color = FactoryPalette.ACCENT if primary else Color.WHITE
	if held: color = color.darkened(0.12)
	if disabled: color = Color("e0e5de")
	draw_style_box(FactoryPalette.box(Color(0.08,0.18,0.2,0.12),18),Rect2(Vector2(0,5),size))
	draw_style_box(FactoryPalette.box(color,18,FactoryPalette.LINE,0 if primary else 2),Rect2(Vector2.ZERO,size))
	if has_focus(): draw_style_box(FactoryPalette.box(Color.TRANSPARENT,18,FactoryPalette.INK,2),Rect2(Vector2(3,3),size-Vector2(6,6)))
	if is_instance_valid(caption_label):
		caption_label.add_theme_color_override("font_color",FactoryPalette.INK if disabled or not primary else Color.WHITE)
		caption_label.modulate.a = 0.8 if disabled else 1.0

func _on_gui_input(event: InputEvent) -> void:
	if disabled: return
	if event is InputEventScreenTouch:
		recent_touch = Time.get_ticks_msec()
		if event.pressed and touch_id == -1:
			touch_id = event.index
			held = true
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			var trigger = held and Rect2(Vector2.ZERO,size).has_point(event.position) and not event.canceled
			held = false
			if trigger: activated.emit()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - recent_touch < 700: return
		if event.pressed: held = true
		else:
			var trigger = held and Rect2(Vector2.ZERO,size).has_point(event.position)
			held = false
			if trigger: activated.emit()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		activated.emit()
		accept_event()
	queue_redraw()

static func create(parent: Node, text: String, rect: Rect2, action: Callable, prominent: bool = false) -> FactoryButton:
	var b = FactoryButton.new()
	b.caption = text
	b.position = rect.position
	b.size = rect.size
	b.primary = prominent
	b.activated.connect(action)
	parent.add_child(b)
	return b
