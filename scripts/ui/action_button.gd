class_name FactoryButton
extends Control

signal activated
var caption: String = ""
var primary: bool = false
var tab=false
var icon=""
var disabled: bool = false:
	set(value):
		disabled = value
		if value:
			held = false
			touch_id = -1
		queue_redraw()
var held: bool = false
var touch_id: int = -1
var recent_touch: int = -1000
var caption_label: Label
var hit_extension=0.0

func _has_point(point: Vector2) -> bool:
	return Rect2(0,-hit_extension,size.x,size.y+hit_extension).has_point(point)

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	caption_label = FactoryPalette.label(self, caption, Rect2(Vector2(12,0),size-Vector2(24,0)), 23, Color.WHITE if primary else FactoryPalette.INK, true)
	resized.connect(func(): caption_label.size = size - Vector2(24, 0); queue_redraw())
	gui_input.connect(_on_gui_input)
	activated.connect(func():
		if is_instance_valid(FactorySound.instance): FactorySound.instance.play("ui"))
	apply_theme()

func _notification(what: int) -> void:
	if what==NOTIFICATION_SCROLL_BEGIN or what==NOTIFICATION_APPLICATION_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		held=false
		touch_id=-1
		queue_redraw()

func apply_theme() -> void:
	if is_instance_valid(caption_label):
		caption_label.add_theme_font_size_override("font_size",roundi(FactoryPalette.BUTTON_FONT*FactoryPalette.text_scale))
		caption_label.add_theme_constant_override("line_spacing",-8)
		caption_label.size=size-Vector2(24,0)

func _draw() -> void:
	if icon=="pause":
		var center=size*.5
		draw_circle(center+Vector2(0,4),41,FactoryPalette.LINE,true,-1,true)
		draw_circle(center,41,FactoryPalette.INK,true,-1,true)
		draw_circle(center,38,Color("bae5da") if held else Color.WHITE,true,-1,true)
		for dx in [-10,10]:
			draw_style_box(FactoryPalette.box(FactoryPalette.INK,4),Rect2(center+Vector2(dx-5,-20),Vector2(10,40)))
		return
	var color = (Color("21645e") if tab else FactoryPalette.ACCENT) if primary else Color.WHITE
	if held: color = color.darkened(0.12)
	if disabled: color = Color("e0e5de")
	var shadow=(Color("143c39") if tab else Color("792c22")) if primary and not disabled else Color("b9c4b9")
	draw_style_box(FactoryPalette.box(shadow,FactoryPalette.CORNER),Rect2(Vector2(0,2 if held else 6),size))
	draw_style_box(FactoryPalette.box(color,FactoryPalette.CORNER,FactoryPalette.INK if primary else FactoryPalette.LINE,2),Rect2(Vector2.ZERO,size))
	if primary and not disabled:
		draw_line(Vector2(20,6),Vector2(size.x-20,6),Color(1,1,1,.22),3,true)
	if get_meta("locked_detail",false):
		var at=Vector2(17,19)
		draw_arc(at,5,PI,TAU,12,FactoryPalette.INK,2.6,true)
		draw_style_box(FactoryPalette.box(FactoryPalette.INK,3),Rect2(at-Vector2(8,1),Vector2(16,12)))
		draw_circle(at+Vector2(0,4),2,Color("ffdf83"),true,-1,true)
	if not icon.is_empty(): _draw_icon()
	if has_focus(): draw_style_box(FactoryPalette.box(Color.TRANSPARENT,18,FactoryPalette.INK,2),Rect2(Vector2(3,3),size-Vector2(6,6)))
	if is_instance_valid(caption_label):
		caption_label.add_theme_color_override("font_color",FactoryPalette.INK if disabled or not primary else Color.WHITE)
		caption_label.modulate.a = 1.0

func decorated(symbol: String) -> FactoryButton:
	icon=symbol
	caption_label.position.x=78
	caption_label.size.x=size.x-90
	queue_redraw()
	return self

func _draw_icon() -> void:
	var ink=FactoryPalette.INK
	var sun=Color("ffcb5a")
	var mint=Color("73d9cc")
	var pink=Color("ff9177")
	draw_set_transform(Vector2(47,size.y*.5))
	match icon:
		"factory":
			draw_style_box(FactoryPalette.box(pink,3,ink,3),Rect2(-21,-21,12,37))
			var roof=PackedVector2Array([Vector2(-23,18),Vector2(-23,-2),Vector2(-1,-14),Vector2(-1,-2),Vector2(21,-14),Vector2(21,18),Vector2(-23,18)])
			draw_colored_polygon(roof,mint)
			draw_polyline(roof,ink,3,true)
			for x in [-14,0,14]: draw_circle(Vector2(x,8),4,ink)
		"product_collection":
			for side in [-1,1]: draw_circle(Vector2(side*15,-13),9,sun,true,-1,true)
			draw_circle(Vector2.ZERO,21,sun,true,-1,true)
			draw_circle(Vector2.ZERO,21,ink,false,3,true)
			for side in [-1,1]: draw_circle(Vector2(side*8,-4),3,ink)
			draw_circle(Vector2(0,7),7,Color.WHITE)
			draw_circle(Vector2(0,5),4,ink)
		"levels":
			for j in 4: draw_style_box(FactoryPalette.box([mint,sun,pink,Color("b7a2ed")][j],5,ink,3),Rect2(-22+24*(j%2),-22+24*(j/2),20,20))
		"modes":
			draw_circle(Vector2.ZERO,21,mint,true,-1,true)
			draw_circle(Vector2.ZERO,21,ink,false,3,true)
			draw_colored_polygon(PackedVector2Array([Vector2(-7,-11),Vector2(12,0),Vector2(-7,11)]),ink)
		"shop":
			draw_arc(Vector2(0,-9),12,PI,TAU,20,ink,4,true)
			draw_style_box(FactoryPalette.box(pink,6,ink,3),Rect2(-20,-9,40,30))
			draw_circle(Vector2(0,6),8,sun)
		"settings":
			for j in 8:
				var direction=Vector2.RIGHT.rotated(j*PI/4)
				draw_line(direction*15,direction*23,ink,8,true)
			draw_circle(Vector2.ZERO,17,ink)
			draw_circle(Vector2.ZERO,12,mint)
			draw_circle(Vector2.ZERO,6,ink)
	draw_set_transform(Vector2.ZERO)

func _on_gui_input(event: InputEvent) -> void:
	if disabled: return
	if event is InputEventScreenTouch:
		recent_touch = Time.get_ticks_msec()
		if event.canceled and touch_id==event.index:
			touch_id=-1
			held=false
		elif not event.canceled and event.pressed and touch_id == -1:
			touch_id = event.index
			held = true
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			var trigger = held and _has_point(event.position) and not event.canceled
			held = false
			if trigger: activated.emit()
		# Let the enclosing ScrollContainer observe the complete touch gesture.
		# Its scroll-begin notification cancels activation before finger release.
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - recent_touch < 700: return
		if event.pressed: held = true
		else:
			var trigger = held and _has_point(event.position)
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
	b.set_meta("layout_rect",rect)
	b.position = rect.position
	b.size = rect.size
	b.size.y=maxf(96,b.size.y)
	b.primary = prominent
	b.activated.connect(action)
	parent.add_child(b)
	return b
