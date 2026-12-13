class_name FactoryCollectionScreen
extends Control

var app: Control
var slot: int = -1
var selected_id: String = "robot"
var content: Control
var feedback: String = ""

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
	FactoryButton.create(content,app.t("back"),Rect2(42,24,154,66),func(): app.show_factory("showroom") if slot>=0 else app.show_home())
	FactoryPalette.label(content,app.t("collection_count",[app.profile.economy.collection.size(),app.products.size()]),Rect2(218,24,460,66),23,FactoryPalette.MUTED,true)
	FactoryPalette.label(content,app.t("product_collection"),Rect2(42,114,636,62),42)
	FactoryPalette.label(content,app.t("choose_exhibit",[slot+1]) if slot>=0 else app.t("collection_instruction"),Rect2(44,178,632,42),21,FactoryPalette.MUTED)
	for index in range(app.products.size()):
		var product: Dictionary=app.products[index]
		var id=str(product.id)
		var owned=app.profile.economy.collection.has(id)
		var position_value=Vector2(42+(index%3)*216,232+(index/3)*176)
		var card=FactoryButton.create(content,"",Rect2(position_value,Vector2(204,160)),func():
			selected_id=id
			app.collection_selected=id
			feedback=""
			refresh(),id==selected_id)
		var model=app.make_product(id,Vector2(25,20),0.55,owned)
		card.size.y=196
		if not owned: model.modulate=Color("829591")
		card.add_child(model)
		FactoryPalette.label(card,app.t(str(product.name_key)),Rect2(8,104,188,80),24,Color.WHITE if id==selected_id else FactoryPalette.INK,true)
		if not owned:
			FactoryPalette.label(card,app.t("locked_short"),Rect2(8,4,188,26),15,Color.WHITE if id==selected_id else FactoryPalette.MUTED,true)
	var selected=app.find_product(selected_id)
	var unlocked=app.profile.economy.collection.has(selected_id)
	FactoryPalette.label(content,app.t(str(selected.name_key)),Rect2(44,780,632,46),29,FactoryPalette.INK,true)
	var preview=app.make_product(selected_id,Vector2(185,846),1.25,unlocked)
	if not unlocked: preview.modulate=Color("829591")
	content.add_child(preview)
	var condition=app.t("product_owned") if unlocked else app.t("product_unlock_condition",[_first_level(selected_id)])
	FactoryPalette.label(content,condition,Rect2(52,1030,616,58),22,FactoryPalette.MUTED,true)
	if slot>=0:
		var place=FactoryButton.create(content,app.t("place_in_slot",[slot+1]),Rect2(42,1110,406,76),func(): _place(selected_id),true)
		place.disabled=not unlocked or not app.profile.economy.rooms.has("showroom")
		FactoryButton.create(content,app.t("remove_exhibit"),Rect2(464,1110,214,76),func(): _place(""))
	else:
		FactoryButton.create(content,app.t("go_showroom"),Rect2(84,1110,552,76),func(): app.show_factory("showroom"),true)
	if not feedback.is_empty(): FactoryPalette.label(content,feedback,Rect2(44,1200,632,48),20,FactoryPalette.MUTED,true)
	FactoryLayout.adapt(content)
	app.call_deferred("dump_layout")

func _first_level(product_id: String) -> int:
	for level: Dictionary in app.levels:
		if str(level.product)==product_id: return int(level.id)
	return 1

func _place(product_id: String) -> void:
	var result: Dictionary=app.economy_command({"type":"exhibit","slot":slot,"product_id":product_id})
	if result.ok:
		app.show_factory("showroom")
	else:
		feedback=app.t("save_error" if str(result.error)=="save_failed" else "exhibit_unavailable")
		refresh()
