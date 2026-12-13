class_name FactoryMenus
extends RefCounted

static func title(app: Control, heading: String, sub: String = "") -> void:
	app.text_at(heading,Rect2(42,106,636,96),44)
	if not sub.is_empty(): app.text_at(sub,Rect2(44,209,632,76),24,FactoryPalette.MUTED)

static func home(app: Control) -> void:
	app.text_at(app.t("workshop"),Rect2(44,54,632,40),19,FactoryPalette.MUTED,true)
	app.text_at(app.t("brand").replace(" ","\n"),Rect2(44,112,632,192),70,FactoryPalette.INK,true)
	app.text_at(app.t("tagline"),Rect2(44,326,632,52),25,FactoryPalette.MUTED,true)
	var model=app.make_product("robot",Vector2(108,418),1.8,true)
	app.page.add_child(model)
	app.text_at(app.t("collection",[app.profile.completed.size(),app.levels.size()]),Rect2(44,682,632,42),23,FactoryPalette.MUTED,true)
	app.text_at(app.t("coins_balance",[int(app.profile.economy.wallet)]),Rect2(44,746,632,58),34,FactoryPalette.INK,true)
	app.button(app.t("new_game" if int(app.profile.unlocked)==1 and app.profile.active.is_empty() else "continue"),Rect2(84,842,552,88),app.continue_game,true)
	app.button(app.t("factory"),Rect2(84,952,268,78),func(): app.show_factory())
	app.button(app.t("product_collection"),Rect2(368,952,268,78),func(): app.show_collection())
	app.button(app.t("levels"),Rect2(84,1050,268,78),app.show_levels)
	app.button(app.t("settings"),Rect2(368,1050,268,78),func(): app.show_settings("home"))
	app.button(app.t("modes"),Rect2(84,1148,552,72),app.show_modes)
	app.text_at("0.5.0",Rect2(44,1236,632,26),16,FactoryPalette.MUTED,true)

static func levels(app: Control) -> void:
	app.button(app.t("back"),Rect2(42,24,154,66),app.show_home)
	title(app,app.t("levels"),app.t("collection",[app.profile.completed.size(),app.levels.size()]))
	var start=int(app.level_page)*30
	for i in range(mini(30,app.levels.size()-start)):
		var id=start+i+1
		var caption="%02d"%id
		if app.profile.completed.has(id): caption+="  ✓"
		var b=app.button(caption,Rect2(42+(i%5)*130,322+(i/5)*124,116,100),func(): app.start_level(id),id==int(app.profile.unlocked))
		b.disabled=id>int(app.profile.unlocked)
	var previous=app.button(app.t("page_previous"),Rect2(42,1112,192,72),func(): app.show_level_page(app.level_page-1))
	previous.disabled=app.level_page==0
	app.text_at(app.t("level_range",[start+1,mini(start+30,app.levels.size())]),Rect2(246,1112,228,72),24,FactoryPalette.MUTED,true)
	var next_page=app.button(app.t("page_next"),Rect2(488,1112,192,72),func(): app.show_level_page(app.level_page+1))
	next_page.disabled=start+30>=app.levels.size()

static func settings(app: Control, source: String) -> void:
	app.button(app.t("back"),Rect2(42,24,154,96),app.return_settings)
	title(app,app.t("settings"))
	var rows=["language","text_size","high_contrast","reduced_motion","effects","sound","music_volume","sfx_volume","haptics"]
	for i in range(rows.size()):
		var key: String=rows[i]
		app.text_at(app.t(key),Rect2(48,300+i*126,264,96),28)
		var value=app.t("language_value") if key=="language" else app.t("on" if app.profile.settings[key] else "off")
		if key in ["text_size","effects"]: value=app.t(str(app.profile.settings[key]))
		elif key in ["music_volume","sfx_volume"]: value="%d %%"%roundi(float(app.profile.settings[key])*100)
		app.button(value,Rect2(336,300+i*126,336,96),func(): app.toggle_setting(key,source))
	app.text_at(app.t("settings_note"),Rect2(48,1460,624,120),25,FactoryPalette.MUTED,true)
	if source=="home":
		app.button(app.t("tutorial_replay"),Rect2(48,1610,624,96),func(): app.start_level(1),true)
		app.text_at(app.t("tutorial_note"),Rect2(48,1720,624,120),22,FactoryPalette.MUTED,true)

static func pause(app: Control) -> void:
	title(app,app.t("paused"),app.t("paused_sub"))
	app.text_at(app.t(str(app.session.level.title_key)),Rect2(48,320,624,80),33,FactoryPalette.INK,true)
	app.text_at(app.t("objective_%02d"%int(app.session.level.id)),Rect2(64,414,592,110),24,FactoryPalette.MUTED,true)
	app.button(app.t("resume"),Rect2(84,610,552,88),app.show_game,true)
	app.button(app.t("restart"),Rect2(84,722,552,78),app.restart_level)
	app.button(app.t("settings"),Rect2(84,824,552,78),func(): app.show_settings("pause"))
	app.button(app.t("home"),Rect2(84,926,552,78),app.show_home)
	app.button(app.t("factory"),Rect2(84,1028,268,78),func(): app.show_factory())
	app.button(app.t("product_collection"),Rect2(368,1028,268,78),func(): app.show_collection())

static func result(app: Control) -> void:
	app.text_at(app.t("level",[int(app.session.level.id)]),Rect2(44,42,632,36),22,FactoryPalette.MUTED,true)
	app.text_at(app.t("complete"),Rect2(44,104,632,90),50,FactoryPalette.INK,true)
	var model=app.make_product(str(app.session.level.product),Vector2(108,264),1.8,false)
	model.recipes=app.session.level.recipes
	model.produced=app.session.state.produced
	app.page.add_child(model)
	app.text_at(app.t(str(app.find_product(str(app.session.level.product)).name_key)),Rect2(44,542,632,58),32,FactoryPalette.INK,true)
	var coins=int(app.completion_event.get("coins",0))
	app.text_at(app.t("reward_coins",[coins]) if coins>0 else app.t("reward_already_claimed"),Rect2(44,630,632,66),32,FactoryPalette.INK,true)
	app.text_at(app.t("coins_balance",[int(app.profile.economy.wallet)]),Rect2(44,704,632,42),23,FactoryPalette.MUTED,true)
	if not str(app.completion_event.get("new_product","")).is_empty():
		app.text_at(app.t("new_collection_product"),Rect2(44,760,632,42),25,FactoryPalette.ACCENT,true)
	if bool(app.completion_event.get("first_reward",false)):
		app.text_at(app.t("first_reward_guide"),Rect2(52,812,616,70),23,FactoryPalette.MUTED,true)
	var last=int(app.session.level.id)==app.levels.size()
	if last: app.text_at(app.t("campaign_complete",[app.levels.size()]),Rect2(44,820,632,66),25,FactoryPalette.MUTED,true)
	app.button(app.t("levels" if last else "next"),Rect2(84,936,552,88),app.show_levels if last else func(): app.start_level(int(app.session.level.id)+1),true)
	app.button(app.t("go_factory"),Rect2(84,1044,552,72),func(): app.show_factory())
	app.button(app.t("replay"),Rect2(84,1136,268,72),app.restart_level)
	app.button(app.t("home"),Rect2(368,1136,268,72),app.show_home)
