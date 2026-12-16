class_name FactoryMenus
extends RefCounted

static func title(app: Control,heading: String,sub: String="") -> void:
	app.text_at(heading,Rect2(40,132,640,90),38,FactoryPalette.INK,true)
	if not sub.is_empty(): app.text_at(sub,Rect2(40,226,640,80),24,FactoryPalette.MUTED,true)

static func panel(parent: Control,rect: Rect2,color: Color=Color.WHITE) -> Panel:
	var surface=Panel.new()
	surface.position=rect.position
	surface.size=rect.size
	surface.mouse_filter=Control.MOUSE_FILTER_IGNORE
	surface.add_theme_stylebox_override("panel",FactoryPalette.box(color,32,FactoryPalette.INK if FactoryPalette.high_contrast else Color("c6d4c8"),2))
	parent.add_child(surface)
	return surface

static func stage(parent: Control,rect: Rect2,progress: float=-1.0) -> Panel:
	var base=panel(parent,rect,Color("d7ebe4"))
	base.draw.connect(func():
		var mid=base.size.x/2
		var h=base.size.y
		base.draw_circle(Vector2(mid,h*.45),h*.43,Color("fff4da"))
		for side in [-1,1]:
			for i in 3:
				var x=mid+side*(205+(i%2)*58)
				var y=52+i*70
				base.draw_circle(Vector2(x,y),10 if i%2 else 6,Color("80b9ae"))
				if i==1:
					base.draw_line(Vector2(x-18,y),Vector2(x+18,y),Color.WHITE,6,true)
					base.draw_line(Vector2(x,y-18),Vector2(x,y+18),Color.WHITE,6,true)
		base.draw_style_box(FactoryPalette.box(FactoryPalette.INK,16),Rect2(46,h-47,base.size.x-92,32))
		for i in 14:
			base.draw_circle(Vector2(66+(base.size.x-132)*i/13.0,h-31),8,Color("87b6b0"))
		if progress>=0:
			base.draw_style_box(FactoryPalette.box(Color("ffd575"),10),Rect2(53,h-40,maxf(16,(base.size.x-106)*progress),18)))
	return base

static func home(app: Control) -> void:
	FactoryBalance.pair(app)
	app.text_at("PUNCH",Rect2(40,104,640,111),64,FactoryPalette.ACCENT,true)
	app.text_at("FACTORY",Rect2(40,215,640,111),64,FactoryPalette.INK,true)
	var base=stage(app.page,Rect2(36,333,648,304),float(app.profile.completed.size())/app.levels.size())
	base.add_child(app.make_product("robot",Vector2(100,52),1.6,true))
	app.text_at(app.t("collection",[app.profile.completed.size(),app.levels.size()]),Rect2(40,650,640,56),26,FactoryPalette.MUTED,true)
	var id=int(app.profile.active.get("level_id",app.profile.unlocked))
	var go=app.t("new_game") if id==1 and app.profile.active.is_empty() else app.t("continue")
	app.button(go,Rect2(36,723,648,126),app.continue_game,true)
	var actions=[func(): app.show_factory(),func(): app.show_collection(),app.show_levels,app.show_modes,app.show_shop,func(): app.show_settings("home")]
	var captions=["factory","product_collection","levels","modes","shop","settings"]
	for i in captions.size():
		app.button(app.t(captions[i]),Rect2(36+i%2*332,870+i/2*132,316,112),actions[i]).decorated(captions[i])

static func levels(app: Control) -> void:
	var selector=load("res://scripts/ui/level_selector.gd").new()
	selector.app=app
	app.page.add_child(selector)

static func settings(app: Control,source: String) -> void:
	app.button(app.t("back"),Rect2(36,16,160,108),app.return_settings)
	app.text_at(app.t("settings"),Rect2(218,16,280,108),32,FactoryPalette.INK,true)
	app.button(app.t("more"),Rect2(514,16,170,108),func(): more(app,source))
	var rows=["language","text_size","high_contrast","reduced_motion","effects","sound","music_volume","sfx_volume","haptics"]
	for i in rows.size():
		var key: String=rows[i]
		app.text_at(app.t(key),Rect2(42,155+i*123,326,108),26)
		var value=app.t("language_value") if key=="language" else app.t("on" if app.profile.settings[key] else "off")
		if key in ["text_size","effects"]: value=app.t(str(app.profile.settings[key]))
		elif key in ["music_volume","sfx_volume"]: value="%d %%"%roundi(float(app.profile.settings[key])*100)
		app.button(value,Rect2(380,155+i*123,304,108),func(): app.toggle_setting(key,source))

static func more(app,source: String) -> void:
	app.settings_source=source
	app._new_page("settings")
	app.button(app.t("back"),Rect2(36,16,174,108),func(): app.show_shop(true) if source=="shop" else app.show_settings(source))
	title(app,app.t("more"))
	app.text_at(app.t("settings_note"),Rect2(52,244,616,164),24,FactoryPalette.MUTED,true)
	if source=="home":
		app.button(app.t("tutorial_replay"),Rect2(48,434,624,108),func(): app.start_level(1),true)
		app.text_at(app.t("tutorial_note"),Rect2(48,566,624,134),24,FactoryPalette.MUTED,true)
	if app.mobile.privacy_required:
		app.button(app.t("privacy_options"),Rect2(48,758,624,108),app.mobile.privacy_options)
	var policy=str(app.mobile.config.get("privacy_url",""))
	if policy.begins_with("https://"):
		app.button(app.t("privacy_policy"),Rect2(48,892,624,108),func(): OS.shell_open(policy))
	else: app.text_at(app.t("privacy_pending"),Rect2(48,892,624,140),24,FactoryPalette.MUTED,true)
	app.text_at(str(ProjectSettings.get_setting("application/config/version")),Rect2(44,1150,632,64),24,FactoryPalette.MUTED,true)

static func pause(app: Control) -> void:
	title(app,app.t("paused"),app.t("level",[app.session.level.id]))
	var panel_node=panel(app.page,Rect2(46,324,628,240))
	FactoryPalette.label(panel_node,app.t(str(app.session.level.title_key)),Rect2(16,10,596,90),28,FactoryPalette.INK,true)
	FactoryPalette.label(panel_node,app.t("objective_%02d"%int(app.session.level.id)),Rect2(20,100,588,130),24,FactoryPalette.MUTED,true)
	var actions=[app.show_game,app.restart_level,func(): app.show_settings("pause"),app.show_home]
	for i in 4: app.button(app.t(["resume","restart","settings","home"][i]),Rect2(66,605+i*154,588,122),actions[i],i==0)

static func result(app: Control) -> void:
	FactoryBalance.pair(app)
	app.text_at(app.t("level",[int(app.session.level.id)]),Rect2(38,119,644,52),24,FactoryPalette.MUTED,true)
	app.text_at(app.t("complete"),Rect2(38,180,644,84),42,FactoryPalette.INK,true)
	var base=stage(app.page,Rect2(36,290,648,290))
	var model=app.make_product(str(app.session.level.product),Vector2(114,40),1.5,false)
	model.recipes=app.session.level.recipes
	model.produced=app.session.state.produced
	base.add_child(model)
	var event: Dictionary=app.completion_event
	var coins=int(event.get("coins",0))
	var gems=int(event.get("diamonds",0))
	var reward=app.t("reward_coins",[coins]) if coins>0 else app.t("reward_already_claimed")
	if gems>0: reward+="   ·   "+app.t("reward_diamonds",[gems])
	app.text_at(reward,Rect2(36,598,648,82),27,FactoryPalette.INK,true)
	var last=int(app.session.level.id)==app.levels.size()
	var note=app.t(str(app.find_product(str(app.session.level.product)).name_key))
	if FactoryEconomy.campaign_complete(app.profile.completed,app.levels): note=app.t("campaign_complete",[app.levels.size()])
	elif event.get("first_reward",false): note=app.t("first_tool")
	elif not str(event.get("new_product","")).is_empty(): note=app.t("new_collection_product")
	app.text_at(note,Rect2(42,686,636,90),24,FactoryPalette.MUTED,true)
	app.button(app.t("levels" if last else "next"),Rect2(36,798,648,134),app.show_levels if last else func(): app.start_level(int(app.session.level.id)+1),true)
	app.button(app.t("go_factory"),Rect2(36,958,316,116),func(): app.show_factory())
	app.button(app.t("modes" if last else "product_collection"),Rect2(368,958,316,116),app.show_modes if last else app.view_new_product)
	app.button(app.t("replay"),Rect2(36,1100,316,116),app.restart_level)
	app.button(app.t("home"),Rect2(368,1100,316,116),app.show_home)
