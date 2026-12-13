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
	app.text_at(app.t("factory_guide"),Rect2(44,72,632,96),44)
	app.text_at(app.t("factory_purpose"),Rect2(44,190,632,164),28,FactoryPalette.INK,true)
	app.text_at(app.t("factory_overall",[app.profile.economy.collection.size(),tiers(app.profile)]),Rect2(44,382,632,70),25,FactoryPalette.MUTED,true)
	var next=target(app.profile)
	if not next.is_empty():
		app.text_at(app.t(next.name),Rect2(44,484,632,64),32,FactoryPalette.INK,true)
		if not str(next.item).is_empty():
			var owned=int(app.profile.economy.owned[next.item])
			for index in [0,1]:
				var art=FactoryObjectArt.new()
				art.object_id=next.item
				art.tier=int(app.profile.economy.equipped[next.item]) if index==0 else owned+1
				art.position=Vector2(95+330*index,620)
				art.size=Vector2(200,180)
				app.page.add_child(art)
			app.text_at(app.t("f_current_look"),Rect2(44,560,290,48),23,FactoryPalette.MUTED,true)
			app.text_at(app.t("f_preview_tier",[owned+1]),Rect2(374,560,290,48),23,FactoryPalette.MUTED,true)
		app.text_at(app.t("factory_guide_cost",[int(next.cost),int(app.profile.economy.wallet)]),Rect2(44,830,632,136),25,FactoryPalette.INK,true)
		if int(app.profile.economy.wallet)<int(next.cost):
			app.text_at(app.t("factory_earn_coins"),Rect2(44,994,632,118),24,FactoryPalette.MUTED,true)
		app.button(app.t("factory_guide_view"),Rect2(60,1140,600,100),func(): acknowledge(app,next),true)
	else:
		app.text_at(app.t("factory_base_complete"),Rect2(44,540,632,150),28,FactoryPalette.INK,true)
	app.button(app.t("factory_guide_skip"),Rect2(60,1270,600,100),func(): acknowledge(app,{}))

static func acknowledge(app,next: Dictionary) -> void:
	var candidate=app.profile.duplicate(true)
	candidate.assists.factory_intro_seen=true
	if not app._commit_profile(candidate): return
	app.factory_focus=str(next.get("item",""))
	app.show_factory(str(next.get("room",app.factory_room)))
