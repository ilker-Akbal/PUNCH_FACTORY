class_name FactoryGuide
extends RefCounted

static func tiers(profile: Dictionary) -> int:
	var count=0
	for value in profile.economy.owned.values(): count+=int(value)
	return count

static func target(profile: Dictionary) -> Dictionary:
	var economy: Dictionary=profile.economy
	for room in FactoryEconomy.catalog().rooms:
		if not economy.rooms.has(room.id):
			return {"room":room.id,"item":"","name":room.name_key,"required":room.required_completed,"cost":room.unlock_cost}
		for id in room.items:
			var owned=int(economy.owned[id])
			if owned<3:
				var item=FactoryEconomy.item(id)
				return {"room":room.id,"item":id,"name":item.name_key,"required":room.required_completed,"cost":FactoryEconomy.price(id,owned+1)}
	return {}

static func show(app) -> void:
	app._new_page("factory_guide")
	app.button(app.t("back"),Rect2(32,14,160,108),func(): app.show_factory(app.factory_room))
	app.text_at(app.t("guide_title"),Rect2(202,14,486,108),32,FactoryPalette.INK,true)
	for i in 3:
		var id=FactoryEconomy.catalog().rooms[i].id
		var panel=FactoryMenus.panel(app.page,Rect2(34,146+228*i,652,208))
		FactoryPalette.label(panel,app.t("f_tab_"+id),Rect2(20,10,612,60),28,FactoryPalette.ACCENT,true)
		FactoryPalette.label(panel,app.t("tool_catalog_"+id),Rect2(20,74,612,122),24,FactoryPalette.INK,true)
	var next=target(app.profile)
	app.text_at(app.t("earning_note"),Rect2(42,834,636,216),24,FactoryPalette.INK,true)
	var caption=app.t("factory_base_complete") if next.is_empty() else app.t(next.name)+" · "+app.t("tool_price",[next.cost])
	app.button(caption,Rect2(36,1090,648,126),func(): acknowledge(app,next),true)

static func acknowledge(app,next: Dictionary) -> void:
	var candidate=app.profile.duplicate(true)
	candidate.assists.factory_intro_seen=true
	if not app._commit_profile(candidate): return
	app.factory_focus=str(next.get("item",""))
	app.show_factory(str(next.get("room",app.factory_room)))
