class_name FactoryBoard
extends Control

const CELL = 82.0
var board: Array = []
var pins: Array = []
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

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	draw_style_box(FactoryPalette.box(Color(0.08,0.18,0.2,0.13),26), Rect2(Vector2(-14,-6),Vector2(520,524)))
	draw_style_box(FactoryPalette.box(Color("193644"),26),Rect2(Vector2(-14,-14),Vector2(520,520)))
	for y in range(6):
		for x in range(6):
			var rect = Rect2(Vector2(x,y)*CELL+Vector2(4,4),Vector2(CELL-8,CELL-8))
			draw_style_box(FactoryPalette.box(Color("294956"),10),rect)
			if FactoryRules.has_pin({"pins":pins},Vector2i(x,y)):
				var collision=false
				for c in preview_cells:
					if preview_anchor+Vector2i(int(c[0]),int(c[1]))==Vector2i(x,y): collision=true
				FactoryPalette.pin(self,rect,collision)
			elif board.size() == 6 and not animating_fall:
				FactoryPalette.material(self,rect,FactoryRules.layers(board[y][x]))
	for item in fall_items:
		var p = Vector2(float(item.x),lerpf(float(item.from_y),float(item.to_y),fall_progress))*CELL
		FactoryPalette.material(self,Rect2(p+Vector2(4,4),Vector2(CELL-8,CELL-8)),item.layers)
	for cell in exposed:
		var p=Vector2(cell[0],cell[1])*CELL+Vector2(3,3)
		draw_style_box(FactoryPalette.box(Color.TRANSPARENT,10,Color(1,1,1,1-fall_progress),4),Rect2(p,Vector2(76,76)))
	for c in preview_cells:
		var pos = Vector2(preview_anchor+Vector2i(int(c[0]),int(c[1])))*CELL
		var rect = Rect2(pos+Vector2(3,3),Vector2(CELL-6,CELL-6))
		var color = Color("d4f5a2") if preview_valid else Color("ff9c99")
		draw_style_box(FactoryPalette.box(Color(color,0.2),9,color,4),rect)
		if preview_valid:
			draw_polyline(PackedVector2Array([pos+Vector2(27,40),pos+Vector2(37,50),pos+Vector2(57,28)]),Color.WHITE,4,true)
		else:
			draw_line(pos+Vector2(29,29),pos+Vector2(53,53),Color.WHITE,4,true)
			draw_line(pos+Vector2(53,29),pos+Vector2(29,53),Color.WHITE,4,true)
	if show_press:
		for c in press_cells:
			var pos = Vector2(press_anchor+Vector2i(int(c[0]),int(c[1])))*CELL
			draw_style_box(FactoryPalette.box(Color(0.91,0.96,0.9,0.28),10,Color.WHITE,5),Rect2(pos+Vector2(2,2-12*(1-press_progress)),Vector2(78,78)))
	if tutorial_target and board.size()==6:
		for y in range(6):
			for x in range(6):
				if FactoryRules.top_color(board[y][x])>0:
					draw_arc(Vector2(x,y)*CELL+Vector2(41,41),34,0,TAU,32,Color.WHITE,3,true)

func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func set_preview(cells: Array, anchor: Vector2i, valid: bool) -> void:
	preview_cells = cells
	preview_anchor = anchor
	preview_valid = valid
	queue_redraw()

func clear_preview() -> void:
	preview_cells = []
	queue_redraw()

func animate_cut(before: Dictionary, after: Dictionary, cells: Array, anchor: Vector2i, sound: FactorySound, trace: Dictionary) -> void:
	clear_preview()
	tutorial_target = false
	board = before.board
	pins = before.get("pins",[])
	press_cells = cells
	press_anchor = anchor
	show_press = true
	press_progress = 0
	var tween = create_tween()
	tween.tween_method(func(v: float): press_progress=v; queue_redraw(),0.0,1.0,0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	sound.play("press")
	await get_tree().create_timer(0.06).timeout
	show_press = false
	fall_items = trace.movements
	exposed = trace.exposed
	animating_fall = true
	fall_progress = 0
	tween = create_tween()
	tween.tween_method(func(v: float): fall_progress=v; queue_redraw(),0.0,1.0,0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	sound.play("fall")
	board = after.board
	fall_items = []
	exposed = []
	animating_fall = false
	queue_redraw()
