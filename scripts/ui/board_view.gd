class_name FactoryBoard
extends Control

const CELL = 96.0
var board: Array = []
var pins: Array = []:
	set(value):
		if pins==value: return
		pins=value
		if is_instance_valid(base): base.queue_redraw()
var base: Node2D
var preview_cells: Array = []
var preview_anchor = Vector2i(-10, -10)
var preview_valid: bool = false
var fall_items: Array = []
var fall_progress: float = 1.0
var animating_fall: bool = false
var exposed: Array = []
var press_cells: Array = []
var press_anchor = Vector2i.ZERO
var press_progress: float = 0.0
var show_press: bool = false
var tutorial_target: bool = false
var hint_mark: bool = false
var markers: Array=[]
var pastel=false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	base=Node2D.new()
	base.show_behind_parent=true
	add_child(base)
	base.draw.connect(_draw_base)

func _draw_base() -> void:
	base.draw_style_box(FactoryPalette.box(Color(0.08,0.18,0.2,0.16),22), Rect2(Vector2(-12,-4),Vector2(600,604)))
	base.draw_style_box(FactoryPalette.box(Color("193644"),22,FactoryPalette.INK,3),Rect2(Vector2(-12,-12),Vector2(600,600)))
	for y in range(6):
		for x in range(6):
			var rect = Rect2(Vector2(x,y)*CELL+Vector2(4,4),Vector2(CELL-8,CELL-8))
			base.draw_style_box(FactoryPalette.box(Color("294956"),10,Color("a4bbc5") if FactoryPalette.high_contrast else Color.TRANSPARENT,2 if FactoryPalette.high_contrast else 0),rect)
			if FactoryRules.has_pin({"pins":pins},Vector2i(x,y)):
				FactoryPalette.pin(base,rect)

func _draw() -> void:
	if board.size()==6 and not animating_fall:
		for y in range(6):
			for x in range(6):
				if not FactoryRules.has_pin({"pins":pins},Vector2i(x,y)):
					FactoryPalette.material(self,Rect2(Vector2(x,y)*CELL+Vector2(4,4),Vector2(CELL-8,CELL-8)),FactoryRules.layers(board[y][x]))
	for item in fall_items:
		var p = Vector2(float(item.x),lerpf(float(item.from_y),float(item.to_y),fall_progress))*CELL
		FactoryPalette.material(self,Rect2(p+Vector2(4,4),Vector2(CELL-8,CELL-8)),item.layers)
	for cell in exposed:
		var p=Vector2(cell[0],cell[1])*CELL+Vector2(3,3)
		draw_style_box(FactoryPalette.box(Color.TRANSPARENT,10,Color(1,1,1,1-fall_progress),4),Rect2(p,Vector2(CELL-6,CELL-6)))
	if preview_cells.is_empty() and not show_press:
		for p in markers:
			var center=Vector2(p)*CELL+Vector2(20,20)
			draw_circle(center,15,FactoryPalette.INK,true,-1,true)
			draw_circle(center,10,Color("ffe680"),false,4,true)
			draw_circle(center,3,Color.WHITE)
	for c in preview_cells:
		var pos = Vector2(preview_anchor+Vector2i(int(c[0]),int(c[1])))*CELL
		if not Rect2(Vector2.ZERO,size).has_point(pos): continue
		if FactoryRules.has_pin({"pins":pins},preview_anchor+Vector2i(int(c[0]),int(c[1]))):
			draw_circle(pos+Vector2.ONE*CELL/2,34,Color("ffbd6b"),false,5,true)
		var rect = Rect2(pos+Vector2(3,3),Vector2(CELL-6,CELL-6))
		var color = Color("d4f5a2") if preview_valid else Color("ff9c99")
		draw_style_box(FactoryPalette.box(Color.TRANSPARENT,9,FactoryPalette.INK,7),rect.grow(1))
		draw_style_box(FactoryPalette.box(Color(color,0.2),9,color,4),rect)
		if hint_mark: draw_style_box(FactoryPalette.box(Color.TRANSPARENT,5,Color.WHITE,2),rect.grow(-8))
		var mark=pos+Vector2(CELL-18,18)
		draw_circle(mark,12,color,true,-1,true)
		if preview_valid:
			draw_polyline(PackedVector2Array([mark+Vector2(-6,0),mark+Vector2(-1,5),mark+Vector2(7,-5)]),FactoryPalette.INK,3,true)
		else:
			draw_line(mark-Vector2(5,5),mark+Vector2(5,5),FactoryPalette.INK,3,true)
			draw_line(mark+Vector2(5,-5),mark+Vector2(-5,5),FactoryPalette.INK,3,true)
	if show_press:
		for c in press_cells:
			var pos = Vector2(press_anchor+Vector2i(int(c[0]),int(c[1])))*CELL
			draw_style_box(FactoryPalette.box(Color(0.91,0.96,0.9,0.15),10,Color.WHITE,5),Rect2(pos+Vector2(2,2-12*(1-press_progress)),Vector2(CELL-4,CELL-4)))
			if pastel:
				draw_style_box(FactoryPalette.box(Color("ffbfde66"),18,Color("ffda8c"),6),Rect2(pos+Vector2(8,8),Vector2(CELL-16,CELL-16)))
				if not FactoryPalette.low_effects:
					for corner in [Vector2(17,17),Vector2(79,79)]:
						var spark=pos+corner
						draw_line(spark-Vector2(10,0),spark+Vector2(10,0),Color.WHITE,4,true)
						draw_line(spark-Vector2(0,10),spark+Vector2(0,10),Color.WHITE,4,true)
	if tutorial_target and board.size()==6:
		for y in range(6):
			for x in range(6):
				if FactoryRules.top_color(board[y][x])>0:
					draw_arc(Vector2(x,y)*CELL+Vector2.ONE*CELL/2,40,0,TAU,32,Color.WHITE,3,true)

func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func set_preview(cells: Array, anchor: Vector2i, valid: bool) -> void:
	preview_cells = cells
	preview_anchor = anchor
	preview_valid = valid
	queue_redraw()

func clear_preview() -> void:
	preview_cells = []
	hint_mark=false
	queue_redraw()

