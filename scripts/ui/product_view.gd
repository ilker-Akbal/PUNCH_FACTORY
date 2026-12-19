class_name FactoryProduct
extends Control

var product: Dictionary = {}
var recipes: Array = []
var produced: Array = []
var landing_slot: String = ""
var display_scale: float = 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	if product.is_empty(): return
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*display_scale)
	var id = str(product.id)
	var base = Color("e6ebe6")
	var outline = FactoryPalette.INK if FactoryPalette.high_contrast else Color("839b99")
	if id.contains("robot"):
		draw_style_box(FactoryPalette.box(base,14,outline,2),Rect2(83,35,114,76))
		draw_style_box(FactoryPalette.box(base,10,outline,2),Rect2(102,2,76,34))
		draw_circle(Vector2(123,19),5,FactoryPalette.INK)
		draw_circle(Vector2(157,19),5,FactoryPalette.INK)
		draw_line(Vector2(140,2),Vector2(140,-8),outline,4,true)
		draw_circle(Vector2(140,-10),5,FactoryPalette.ACCENT)
		draw_style_box(FactoryPalette.box(base,8),Rect2(63,42,18,59))
		draw_style_box(FactoryPalette.box(base,8),Rect2(199,42,18,59))
		draw_style_box(FactoryPalette.box(outline,6),Rect2(95,110,34,20))
		draw_style_box(FactoryPalette.box(outline,6),Rect2(151,110,34,20))
	elif id.contains("car"):
		draw_style_box(FactoryPalette.box(base,24,outline,2),Rect2(24,52,232,57))
		draw_colored_polygon(PackedVector2Array([Vector2(68,52),Vector2(91,18),Vector2(180,18),Vector2(212,52)]),base)
		draw_style_box(FactoryPalette.box(Color("bcd7db"),8),Rect2(98,25,73,27))
		for x in [73,207]:
			draw_circle(Vector2(x,110),22,FactoryPalette.INK)
			draw_circle(Vector2(x,110),10,outline)
	elif FactoryProductShapes.draw_new(self,id,base,outline):
		pass
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(140,-8),Vector2(110,18),Vector2(170,18)]),outline)
		draw_style_box(FactoryPalette.box(base,8,outline,2),Rect2(110,0,60,30))
		draw_style_box(FactoryPalette.box(base,16,outline,2),Rect2(107,24,66,87))
		draw_circle(Vector2(140,47),14,Color("bcd7db"))
		draw_style_box(FactoryPalette.box(base,10,outline,2),Rect2(56,56,52,48))
		draw_style_box(FactoryPalette.box(base,10,outline,2),Rect2(172,56,52,48))
		draw_colored_polygon(PackedVector2Array([Vector2(107,94),Vector2(58,120),Vector2(58,94)]),outline)
		draw_colored_polygon(PackedVector2Array([Vector2(173,94),Vector2(222,120),Vector2(222,94)]),outline)
		draw_style_box(FactoryPalette.box(base,7,outline,2),Rect2(92,96,42,42))
		draw_style_box(FactoryPalette.box(base,7,outline,2),Rect2(144,96,42,42))
		draw_colored_polygon(PackedVector2Array([Vector2(124,114),Vector2(140,140),Vector2(156,114)]),FactoryPalette.ACCENT)
	for recipe: Dictionary in recipes:
		for slot_id in recipe.slots:
			var slot = get_slot(str(slot_id))
			if slot.is_empty(): continue
			var cells = FactoryRules.rotated_cells(recipe,int(slot.get("rotation",0)))
			var cell_size = float(slot.get("cell_size",product.get("cell_size",16)))
			for cell in cells:
				var rect = Rect2(Vector2(float(slot.x),float(slot.y))+Vector2(cell[0],cell[1])*cell_size,Vector2.ONE*(cell_size-1))
				if produced.has(str(slot_id)): FactoryPalette.block(self,rect,int(cell[2]))
				else: draw_style_box(FactoryPalette.box(Color("d0dcd5"),3,FactoryPalette.INK,1),rect)
				if landing_slot==str(slot_id):
					draw_rect(rect.grow(1.5),FactoryPalette.INK,false,3.0)
					draw_rect(rect.grow(-.5),Color.WHITE,false,1.5)
	draw_set_transform(Vector2.ZERO)

func get_slot(id: String) -> Dictionary:
	for slot: Dictionary in product.get("slots",[]):
		if str(slot.id)==id: return slot
	return {}

func slot_position(id: String) -> Vector2:
	var slot = get_slot(id)
	return Vector2(float(slot.get("x",140)),float(slot.get("y",70)))*display_scale
