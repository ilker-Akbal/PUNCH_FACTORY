class_name FactoryPalette
extends RefCounted

const INK = Color("193644")
const MUTED = Color("607780")
const PAPER = Color("f4f3e9")
const PANEL = Color("ffffff")
const LINE = Color("d9e3dd")
const ACCENT = Color("f57851")
const COLORS = [Color("263f4a"), Color("ff8964"), Color("6dd1df"), Color("c4e780"), Color("b7a2ed")]

static func box(color: Color, radius: int = 20, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(width)
	return s

static func block(c: CanvasItem, rect: Rect2, color_id: int, alpha: float = 1.0) -> void:
	var color: Color = COLORS[clampi(color_id, 0, 4)]
	color.a = alpha
	c.draw_style_box(box(Color(0.03, 0.1, 0.14, 0.17 * alpha), 9), Rect2(rect.position + Vector2(0, 5), rect.size))
	c.draw_style_box(box(color.darkened(0.2), 9), rect)
	c.draw_style_box(box(color, 8), Rect2(rect.position, rect.size - Vector2(0, 5)))
	c.draw_line(rect.position + Vector2(10, 4), rect.position + Vector2(rect.size.x - 10, 4), Color(1, 1, 1, 0.45 * alpha), 2, true)
	var center = rect.get_center() - Vector2(0, 2)
	var r = minf(rect.size.x, rect.size.y) * 0.14
	symbol(c,center,r,color_id,alpha)

static func symbol(c: CanvasItem, center: Vector2, r: float, color_id: int, alpha: float=1.0) -> void:
	var mark = Color(0.08, 0.18, 0.22, 0.65 * alpha)
	match color_id:
		1:
			c.draw_circle(center, r, mark, false, 2, true)
		2:
			c.draw_line(center - Vector2(r, 0), center + Vector2(r, 0), mark, 2, true)
			c.draw_line(center - Vector2(0, r), center + Vector2(0, r), mark, 2, true)
		3:
			c.draw_polyline(PackedVector2Array([center + Vector2(0,-r),center + Vector2(r,r),center + Vector2(-r,r),center + Vector2(0,-r)]), mark, 2, true)
		4:
			c.draw_polyline(PackedVector2Array([center + Vector2(0,-r),center + Vector2(r,0),center + Vector2(0,r),center + Vector2(-r,0),center + Vector2(0,-r)]), mark, 2, true)

static func material(c: CanvasItem, rect: Rect2, layers: Array) -> void:
	if layers.is_empty(): return
	if layers.size()==1:
		block(c,rect,int(layers[0]))
		return
	# The lower layer is a visible ledge with the same accessible symbol as a tile.
	block(c,rect,int(layers[1]))
	block(c,Rect2(rect.position,rect.size-Vector2(0,19)),int(layers[0]))
	var ledge=Rect2(rect.position+Vector2(3,rect.size.y-18),Vector2(rect.size.x-6,14))
	c.draw_style_box(box(COLORS[int(layers[1])],4),ledge)
	symbol(c,ledge.get_center(),5,int(layers[1]))
	c.draw_line(ledge.position+Vector2(5,2),ledge.position+Vector2(13,2),Color(1,1,1,.65),2,true)

static func pin(c: CanvasItem, rect: Rect2, conflict: bool=false) -> void:
	var center=rect.get_center()
	c.draw_circle(center+Vector2(0,5),28,Color(0,0,0,.25),true,-1,true)
	c.draw_circle(center,29,Color("0e2935"),true,-1,true)
	var points=PackedVector2Array()
	for i in range(6): points.append(center+Vector2.from_angle(TAU*i/6+PI/6)*24)
	c.draw_colored_polygon(points,Color("e1e9e6"))
	points.append(points[0])
	c.draw_polyline(points,Color("839a9e"),3,true)
	c.draw_circle(center,14,Color("9db0b3"),true,-1,true)
	c.draw_line(center-Vector2(9,0),center+Vector2(9,0),INK,4,true)
	c.draw_line(center-Vector2(0,9),center+Vector2(0,9),INK,4,true)
	if conflict: c.draw_circle(center,34,Color("ffbd6b"),false,5,true)

static func label(parent: Node, value: String, rect: Rect2, font_size: int = 24, color: Color = INK, center: bool = false) -> Label:
	var l = Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = value
	l.position = rect.position
	l.size = rect.size
	parent.add_child(l)
	# Set the requested rectangle after wrapping/theme are configured; otherwise
	# Label can retain the minimum width of its initially unwrapped text.
	l.size = rect.size
	return l
