class_name FactoryRecipeCard
extends Control

var recipe: Dictionary = {}
var orientation: int = 0
var remaining: int = 0
var selected: bool = false
var places=-1
var turns: Array=[]
var can_turn := false
var timing: Array=[]
var locale: FactoryLocale

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Some early recipes allow four numeric rotations of a solid square.
	# Compare cell positions AND colours, leaving the authored recipe intact.
	var first: Array = []
	for turn in recipe.get("rotations",[]):
		var cells = FactoryRules.rotated_cells(recipe,int(turn))
		var signature: Array[int] = []
		for cell in cells:
			signature.append((int(cell[1])*FactoryRules.BOARD_SIZE+int(cell[0]))*256+int(cell[2]))
		signature.sort()
		if first.is_empty(): first=signature
		elif first!=signature:
			can_turn=true
			break

func _draw() -> void:
	if not timing.is_empty():
		timing.append(Time.get_ticks_usec())
		print("PF_TURN_US ",JSON.stringify(timing))
		timing=[]
	var rect = Rect2(Vector2.ZERO,size)
	draw_style_box(FactoryPalette.box(Color(0.08,0.18,0.2,0.1),18),Rect2(Vector2(0,5),size))
	draw_style_box(FactoryPalette.box((Color("fff2ca") if selected else Color.WHITE) if remaining>0 else Color("e6ebe4"),18,FactoryPalette.INK if selected else FactoryPalette.LINE,3 if selected else 2),rect)
	if recipe.is_empty(): return
	var cells = FactoryRules.rotated_cells(recipe,orientation)
	var bounds = Vector2.ONE
	for c in cells: bounds=bounds.max(Vector2(c[0]+1,c[1]+1))
	var step = minf(28, 72/bounds.y)
	var origin = Vector2((size.x-bounds.x*step)/2,38+(72-bounds.y*step)/2)
	for c in cells: FactoryPalette.block(self,Rect2(origin+Vector2(c[0],c[1])*step,Vector2.ONE*(step-3)),int(c[2]),1.0 if remaining>0 else 0.35)
	var font = ThemeDB.fallback_font
	var font_size=roundi(24*FactoryPalette.text_scale)
	var name_text = locale.text(str(recipe.shape))
	draw_string(font,Vector2((size.x-font.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)/2,34),name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,FactoryPalette.text_color(FactoryPalette.INK))
	var amount = locale.text("quantity",[remaining]) if remaining>0 else locale.text("done")
	draw_string(font,Vector2((size.x-font.get_string_size(amount,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)/2,139),amount,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,FactoryPalette.text_color(FactoryPalette.INK))
	if selected:
		draw_style_box(FactoryPalette.box(Color.TRANSPARENT,12,FactoryPalette.INK,2),rect.grow(-7))
		draw_circle(Vector2(size.x-21,22),14,FactoryPalette.INK)
		draw_polyline(PackedVector2Array([Vector2(size.x-29,22),Vector2(size.x-23,28),Vector2(size.x-13,16)]),Color.WHITE,3,true)
	if places>=0:
		draw_circle(Vector2(25,75),21,FactoryPalette.INK)
		draw_string(font,Vector2(6,84),str(places),HORIZONTAL_ALIGNMENT_CENTER,38,font_size,Color.WHITE)
	for i in turns.size():
		var p=Vector2(size.x-22,52+24*i)
		draw_circle(p,11,FactoryPalette.INK)
		if turns[i]: draw_circle(p,7,Color("baf488"))
		else: draw_line(p-Vector2(6,0),p+Vector2(6,0),Color.WHITE,3,true)
