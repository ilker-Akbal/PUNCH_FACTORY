class_name FactoryRecipeCard
extends Control

var recipe: Dictionary = {}
var orientation: int = 0
var remaining: int = 0
var selected: bool = false
var locale: FactoryLocale

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var rect = Rect2(Vector2.ZERO,size)
	draw_style_box(FactoryPalette.box(Color(0.08,0.18,0.2,0.1),18),Rect2(Vector2(0,5),size))
	draw_style_box(FactoryPalette.box(Color.WHITE if remaining>0 else Color("e6ebe4"),18,FactoryPalette.INK if selected else FactoryPalette.LINE,3 if selected else 2),rect)
	if recipe.is_empty(): return
	var cells = FactoryRules.rotated_cells(recipe,orientation)
	var bounds = Vector2.ONE
	for c in cells: bounds=bounds.max(Vector2(c[0]+1,c[1]+1))
	var step = minf(28, 72/bounds.y)
	var origin = Vector2((size.x-bounds.x*step)/2,45+(72-bounds.y*step)/2)
	for c in cells: FactoryPalette.block(self,Rect2(origin+Vector2(c[0],c[1])*step,Vector2.ONE*(step-3)),int(c[2]),1.0 if remaining>0 else 0.35)
	var font = ThemeDB.fallback_font
	var font_size=roundi(24*FactoryPalette.text_scale)
	var name_text = locale.text(str(recipe.shape))
	draw_string(font,Vector2((size.x-font.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)/2,34),name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,FactoryPalette.text_color(FactoryPalette.INK))
	var amount = locale.text("quantity",[remaining]) if remaining>0 else locale.text("done")
	draw_string(font,Vector2((size.x-font.get_string_size(amount,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)/2,148),amount,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,FactoryPalette.text_color(FactoryPalette.INK))
	if selected:
		draw_style_box(FactoryPalette.box(Color.TRANSPARENT,12,FactoryPalette.INK,2),rect.grow(-7))
		draw_polyline(PackedVector2Array([Vector2(size.x-32,18),Vector2(size.x-25,25),Vector2(size.x-15,12)]),FactoryPalette.INK,3,true)
