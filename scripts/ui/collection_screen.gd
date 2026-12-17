class_name FactoryCollectionScreen
extends Control
var app: Control
var slot: int=-1
var selected_id="robot"
var content: Control
var feedback=""

func _ready() -> void:
	size=Vector2(720,1280)
	refresh()

func refresh() -> void:
	if is_instance_valid(content):
		remove_child(content)
		content.queue_free()
	content=Control.new()
	content.size=size
	add_child(content)
	var economy: Dictionary=app.profile.economy
	FactoryButton.create(content,app.t("back"),Rect2(32,14,154,108),app.show_home)
	FactoryPalette.label(content,app.t("product_collection")+"   "+str(economy.collection.size())+"/9",Rect2(200,14,490,108),32,FactoryPalette.INK,true)
	var selected=app.find_product(selected_id)
	var unlocked=economy.collection.has(selected_id)
	var art=FactoryMenus.panel(content,Rect2(32,142,656,282),Color("fff7df"))
	var premium=FactoryCommerce.effective_look(app.profile,"showroom")=="stained_glass_gallery"
	art.draw.connect(_display.bind(art,economy.equipped,premium))
	var preview=app.make_product(selected_id,Vector2(132,50),1.4,unlocked)
	if not unlocked: preview.modulate=Color("829591")
	art.add_child(preview)
	FactoryPalette.label(content,app.t(str(selected.name_key)),Rect2(32,427,656,62),31,FactoryPalette.INK,true)
	var condition=app.t("product_owned") if unlocked else app.t("product_unlock_condition",[_first_level(selected_id)])
	if not feedback.is_empty(): condition=feedback
	FactoryPalette.label(content,condition,Rect2(32,491,656,74),24,FactoryPalette.MUTED,true)
	for i in app.products.size():
		var id=str(app.products[i].id)
		var owned=economy.collection.has(id)
		var rect=Rect2(32+i%3*222,574+i/3*138,212,124)
		var card=FactoryButton.create(content,"",rect,func():
			selected_id=id
			app.collection_selected=id
			feedback=""
			refresh(),id==selected_id)
		card.set_meta("product",id)
		card.accessibility_name=app.t(str(app.products[i].name_key))
		var model=app.make_product(id,Vector2(18,22) if owned else Vector2(55,29),.62 if owned else .51,owned)
		if not owned: model.modulate=Color("819591")
		card.add_child(model)
		if not owned:
			FactoryPalette.label(card,str(_first_level(id)),Rect2(4,4,56,40),24,Color.WHITE if id==selected_id else FactoryPalette.INK,true)
	FactoryPalette.label(content,app.t("slot_note"),Rect2(34,990,652,102),22,FactoryPalette.MUTED,true)
	for i in 3:
		var item=economy.exhibits[i]
		var title=app.t("slot_label",[i+1]) if item.is_empty() else app.t(app.find_product(item).name_key)
		var place=FactoryButton.create(content,title,Rect2(32+i*222,1106,212,134),func():
			slot=i
			_place("" if item==selected_id else selected_id),item==selected_id)
		place.accessibility_name=app.t("slot_label",[i+1])+" "+title
		place.disabled=not unlocked
	app.call_deferred("dump_layout")

func _display(art: Panel,tiers: Dictionary,premium: bool) -> void:
	var frame=int(tiers.showcase)
	var base=int(tiers.pedestal)
	var lamps=int(tiers.ceiling_light)
	if premium:
		for x in range(38,654,58):
			art.draw_colored_polygon(PackedVector2Array([Vector2(x,14),Vector2(x+27,47),Vector2(x,80),Vector2(x-27,47)]),Color("9c73ad") if x%116==38 else Color("58acae"))
		art.draw_style_box(FactoryPalette.box(Color("fff8e3"),56,Color("77518f"),7),Rect2(98,12,460,256))
	for i in frame:
		art.draw_style_box(FactoryPalette.box(Color.TRANSPARENT,32,FactoryPalette.COLORS[1+i],5),Rect2(6,6,644,270).grow(-8*i))
	for i in base:
		art.draw_style_box(FactoryPalette.box(FactoryPalette.INK.lerp(Color("eca957"),i*.42),6),Rect2(165-20*i,241+10*i,326+40*i,9))
	for i in lamps:
		var x=328+(i-(lamps-1)*.5)*178
		art.draw_colored_polygon(PackedVector2Array([Vector2(x-18,26),Vector2(x+18,26),Vector2(x+99,219),Vector2(x-99,219)]),Color("ffd56c5a"))
		art.draw_style_box(FactoryPalette.box(FactoryPalette.INK,10),Rect2(x-27,14,54,23))

func _first_level(id: String) -> int:
	for level in app.levels:
		if str(level.product)==id: return int(level.id)
	return 1

func _place(id: String) -> void:
	var result: Dictionary=app.economy_command({"type":"exhibit","slot":slot,"product_id":id})
	if result.ok: refresh()
	else:
		feedback=app.t("save_error" if result.error=="save_failed" else "exhibit_unavailable")
		refresh()
