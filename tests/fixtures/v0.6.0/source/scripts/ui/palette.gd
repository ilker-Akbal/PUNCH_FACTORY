class_name FactoryPalette
extends RefCounted

const INK = Color("193644")
const MUTED = Color("4e6470")
const PAPER = Color("f6f0e3")
const PANEL = Color("ffffff")
const LINE = Color("607780")
const ACCENT = Color("ae3e22")
const COLORS = [Color("263f4a"), Color("ff8964"), Color("6dd1df"), Color("c4e780"), Color("b7a2ed")]
const HIGH_COLORS = [Color("101f29"),Color("ffd29b"),Color("9eeaf1"),Color("dced9d"),Color("d7c6ff")]
const MIN_FONT = 24
const BUTTON_FONT = 28
const CORNER = 16
static var text_scale=1.0
static var high_contrast=false
static var reduced_motion=false
static var low_effects=false
static var _boxes: Dictionary={}
static var _grid: Texture2D
static var _material_tiles: Dictionary={}

static func workshop_grid() -> Texture2D:
	if _grid!=null: return _grid
	# A single repeated tile replaces hundreds of individual circle draw calls.
	var image=Image.create(36,36,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in range(15,21):
		for x in range(15,21):
			var coverage=0.0
			for sy in range(4):
				for sx in range(4):
					if (Vector2(x+(sx+.5)/4.0,y+(sy+.5)/4.0)-Vector2(18,18)).length()<=1.1: coverage+=1.0/16
			image.set_pixel(x,y,Color(.3,.45,.4,.08*coverage))
	_grid=ImageTexture.create_from_image(image)
	return _grid

static func configure(settings: Dictionary) -> void:
	text_scale=1.25 if settings.get("text_size","normal")=="large" else 1.0
	high_contrast=bool(settings.get("high_contrast",false))
	reduced_motion=bool(settings.get("reduced_motion",false))
	low_effects=settings.get("effects","standard")=="low"
	_boxes.clear()
	_material_tiles.clear()

static func material_color(id: int) -> Color:
	return HIGH_COLORS[clampi(id,0,4)] if high_contrast else COLORS[clampi(id,0,4)]

static func text_color(value: Color) -> Color:
	if high_contrast and (value==INK or value==MUTED): return Color("071923")
	return value

static func box(color: Color, radius: int = 20, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	if high_contrast and width>0 and border==LINE: border=INK; width=maxi(3,width)
	var key="%s/%d/%s/%d"%[color.to_html(),radius,border.to_html(),width]
	if _boxes.has(key): return _boxes[key]
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(width)
	# Bound the immutable resource cache even for continuously varying alpha.
	if _boxes.size()<512: _boxes[key]=s
	return s

static func block(c: CanvasItem, rect: Rect2, color_id: int, alpha: float = 1.0) -> void:
	# Keep the same vector-defined tile and symbol, rasterized once at 2x size.
	# Animated cuts then submit one quad per tile instead of rebuilding meshes.
	var key="%d/%.2f/%.2f"%[color_id,rect.size.x,rect.size.y]
	if not _material_tiles.has(key):
		var texture=_make_material_tile(rect.size,color_id)
		if _material_tiles.size()<128: _material_tiles[key]=texture
		else:
			c.draw_texture_rect(texture,Rect2(rect.position-Vector2(2,2),rect.size+Vector2(4,9)),false,Color(1,1,1,alpha))
			return
	c.draw_texture_rect(_material_tiles[key],Rect2(rect.position-Vector2(2,2),rect.size+Vector2(4,9)),false,Color(1,1,1,alpha))

static func _make_material_tile(dimensions: Vector2,color_id: int) -> Texture2D:
	var w=dimensions.x
	var h=dimensions.y
	var color=material_color(color_id)
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s" viewBox="0 0 %s %s"><g transform="translate(2 2)">'%[w+4,h+9,w+4,h+9]
	if not low_effects: svg+='<rect x="0" y="5" width="%s" height="%s" rx="9" fill="#081a24" opacity=".17"/>'%[w,h]
	svg+='<rect width="%s" height="%s" rx="9" fill="#%s"/><rect width="%s" height="%s" rx="8" fill="#%s"/>'%[w,h,color.darkened(.2).to_html(false),w,h-5,color.to_html(false)]
	if high_contrast: svg+='<rect x="1" y="1" width="%s" height="%s" rx="7" fill="none" stroke="#193644" stroke-width="2"/>'%[w-2,h-2]
	svg+='<path d="M10 4 H%s" stroke="white" stroke-width="2" opacity=".45"/>'%[w-10]
	var r=minf(w,h)*.14
	var x=w/2
	var y=h/2-2
	svg+='<g fill="none" stroke="#193644" stroke-width="2">'
	match color_id:
		1: svg+='<circle cx="%s" cy="%s" r="%s"/>'%[x,y,r]
		2: svg+='<path d="M%s %s H%s M%s %s V%s"/>'%[x-r,y,x+r,x,y-r,y+r]
		3: svg+='<path d="M%s %s L%s %s L%s %s Z"/>'%[x,y-r,x+r,y+r,x-r,y+r]
		4: svg+='<path d="M%s %s L%s %s L%s %s L%s %s Z"/>'%[x,y-r,x+r,y,x,y+r,x-r,y]
	svg+='</g></g></svg>'
	var image=Image.new()
	var error=image.load_svg_from_string(svg,2.0)
	assert(error==OK)
	return ImageTexture.create_from_image(image)

static func symbol(c: CanvasItem, center: Vector2, r: float, color_id: int, alpha: float=1.0) -> void:
	var mark = Color(INK,alpha)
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
	block(c,Rect2(rect.position,rect.size-Vector2(0,27)),int(layers[0]))
	var ledge=Rect2(rect.position+Vector2(3,rect.size.y-26),Vector2(rect.size.x-6,22))
	c.draw_style_box(box(material_color(int(layers[1])),4,INK,2),ledge)
	symbol(c,ledge.get_center(),7,int(layers[1]))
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
	l.set_meta("layout_rect",rect)
	l.set_meta("base_font",font_size)
	l.add_theme_font_size_override("font_size", roundi(maxi(MIN_FONT,font_size)*text_scale))
	l.add_theme_color_override("font_color", text_color(color))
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
