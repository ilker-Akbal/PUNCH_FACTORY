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
	if CircuitBook.present(app.profile):
		load("res://scripts/ui/city_hub.gd" if app.store.city else "res://scripts/ui/circuit_hub.gd").home(app)
		return
	FactoryBalance.pair(app)
	if TrackPilot.active(app.profile):
		load("res://scripts/ui/track_screen.gd").home(app)
		return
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
	var rows=["language","text_size","high_contrast","reduced_motion","effects","sound","music_volume","sfx_volume","haptics"]
	for i in rows.size():
		var key: String=rows[i]
		app.text_at(app.t(key),Rect2(42,155+i*123,326,108),26)
		var value=app.t("language_value") if key=="language" else app.t("on" if app.profile.settings[key] else "off")
		if key in ["text_size","effects"]: value=app.t(str(app.profile.settings[key]))
		elif key in ["music_volume","sfx_volume"]: value="%d %%"%roundi(float(app.profile.settings[key])*100)
		app.button(value,Rect2(380,155+i*123,304,108),func(): app.toggle_setting(key,source))

	var y=1284
	if source=="home":
		app.button(app.t("tutorial_replay"),Rect2(44,y,632,110),func(): app.start_level(1))
		app.text_at(app.t("tutorial_note"),Rect2(44,y+120,632,136),23,FactoryPalette.MUTED,true)
		y+=270
	if app.store.release_city:
		app.button("Account & privacy" if app.locale.language=="en" else "Hesap ve gizlilik",Rect2(44,y,632,110),app.mobile.privacy.account)
		y+=128
	if CircuitBook.present(app.profile) and (not app.store.release_city or app.profile.audience.group=="adult"):
		var status=app.text_at("",Rect2(44,y+112,632,65),22,FactoryPalette.MUTED,true)
		app.button(app.t("restore_purchases"),Rect2(44,y,632,110),func():
			app.mobile.restore()
			if app.mobile.native==null: status.text="Offline pilot" if app.locale.language=="en" else "Çevrimdışı deneme")
		y+=196
	if app.mobile.privacy_required:
		app.button(app.t("privacy_options"),Rect2(44,y,632,110),app.mobile.privacy_options)
		y+=128
	if app.store.release_city and app.mobile.privacy.adult():
		var links=app.mobile.privacy
		app.button(links.tr2("Destek","Support"),Rect2(44,y,632,110),links.support)
		y+=128
		app.button(app.t("privacy_policy"),Rect2(44,y,632,110),links.support.bind("privacy"))
		y+=128
		app.button(links.tr2("Reklam bildir","Report an ad"),Rect2(44,y,632,110),links.report)
		y+=128
	app.button(app.t("license_b4"),Rect2(44,y,632,110),func(): licenses(app,source))
	app.text_at("PUNCH FACTORY   "+str(ProjectSettings.get_setting("application/config/version")),Rect2(40,y+132,640,74),24,FactoryPalette.MUTED,true)

static func licenses(app,source: String) -> void:
	app._new_page("licenses")
	app.button(app.t("back"),Rect2(36,16,162,110),func(): app.show_settings(source))
	app.text_at(app.t("license_b4"),Rect2(218,16,448,108),32,FactoryPalette.INK,true)
	var notices=RichTextLabel.new()
	notices.position=Vector2(42,154)
	notices.size=Vector2(636,1080)
	notices.add_theme_color_override("default_color",FactoryPalette.INK)
	notices.add_theme_font_size_override("normal_font_size",roundi(22*FactoryPalette.text_scale))
	notices.text=Engine.get_license_text()
	for path in ["res://assets/THIRD_PARTY_NOTICES.txt","res://assets/MOBILE_NOTICES.txt"]:
		notices.text+="\n\n"+FileAccess.get_file_as_string(path)
	app.page.add_child(notices)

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
	var coins=int(event.get("coins",0))-int(event.get("world_coins",0))
	var gems=int(event.get("diamonds",0))
	var reward=app.t("reward_coins",[coins]) if coins>0 else app.t("reward_already_claimed")
	if gems>0: reward+="   ·   "+app.t("reward_diamonds",[gems])
	app.text_at(reward,Rect2(36,598,648,82),27,FactoryPalette.INK,true)
	var last=int(app.session.level.id)==app.levels.size()
	var full=FactoryEconomy.campaign_complete(app.profile.completed,app.levels)
	var note=app.t("campaign_complete",[app.levels.size()]) if full else app.t(str(app.find_product(str(app.session.level.product)).name_key))
	var shipment=event.get("shipment","")
	if CircuitBook.present(app.profile):
		load("res://scripts/ui/city_hub.gd" if app.store.city else "res://scripts/ui/circuit_hub.gd").result_line(app,note,event)
	elif TrackPilot.active(app.profile):
		if event.get("track_undo",false): note=app.t("pilot_earned")+"\n"+note
		elif not full and not TrackPilot.built(app.profile):
			var plan=TrackPilot.quote(app.profile)
			if plan.car and plan.short==0: note=app.t("pilot_ready")
		app.button(app.t("factory"),Rect2(36,807,648,112),app.show_factory)
	elif event.get("first_completion",false):
		note=app.t("box_earned",[event.boxes-1,event.boxes])
		if not shipment.is_empty(): note+="   ·   +1 "+app.t(shipment)
		if full: note+="\n"+app.t("boxes_done")
	elif full: note+="\n"+app.t("boxes_done")
	if not CircuitBook.present(app.profile): app.text_at(note,Rect2(32,676,656,110),26,FactoryPalette.INK,true)
	if not shipment.is_empty(): conveyor(app,app.page,Vector2(36,794),5,str(app.session.level.product),true)
	if event.get("machine_bonus",0)>0:
		app.text_at(app.t("bonus_b4",[event.machine_bonus]),Rect2(40,920,640,54),22,FactoryPalette.INK,true)
	app.button(app.t("levels" if last else "next"),Rect2(36,984,648,124),app.show_levels if last else (app.mobile.privacy.advance.bind(int(app.session.level.id),app.page) if app.store.release_city else func(): app.start_level(int(app.session.level.id)+1)),true)
	app.button(app.t("replay"),Rect2(36,1128,316,112),app.restart_level)
	app.button(app.t("home"),Rect2(368,1128,316,112),app.show_home)

static func conveyor(app,parent,origin: Vector2,boxes: int,product: String,departing: bool) -> void:
	var line=Control.new()
	line.position=origin
	line.size=Vector2(648,130)
	line.clip_contents=true
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	var ink=FactoryPalette.INK
	var honey=Color("ffcc69")
	line.draw.connect(func():
		line.draw_style_box(FactoryPalette.box(ink,16),Rect2(6,94,422,30))
		for i in 15:
			line.draw_circle(Vector2(22+27*i,109),8,Color("80b8b3"))
		for i in 5:
			var x=22+79*i
			line.draw_style_box(FactoryPalette.box(honey if i<boxes else Color("fff4d9"),7,ink,3),Rect2(x,42,64,52))
			if i<boxes:
				line.draw_rect(Rect2(x+24,44,16,23),Color("e78648"))
				line.draw_rect(Rect2(x+7,69,21,13),Color.WHITE)
			else: line.draw_circle(Vector2(x+32,68),6,Color("bcaa87")))
	if boxes<5:
		var toy=app.make_product(product,Vector2(22+79*boxes,3),.245,true)
		line.add_child(toy)
		if not FactoryPalette.reduced_motion:
			var tween=line.create_tween().set_loops()
			tween.tween_property(toy,"position:y",17.0,.9).set_trans(Tween.TRANS_SINE)
			tween.tween_property(toy,"position:y",3.0,.9).set_trans(Tween.TRANS_SINE)
	var truck=Node2D.new()
	truck.position=Vector2(444,0)
	line.add_child(truck)
	truck.draw.connect(func():
		truck.draw_style_box(FactoryPalette.box(Color("ef8269"),14,ink,4),Rect2(105,32,80,66))
		truck.draw_style_box(FactoryPalette.box(Color("def8f9"),6,ink,3),Rect2(135,40,40,29))
		truck.draw_style_box(FactoryPalette.box(Color("36aa98"),12,ink,4),Rect2(2,6,118,90))
		truck.draw_style_box(FactoryPalette.box(honey,5,ink,3),Rect2(36,28,50,46))
		truck.draw_rect(Rect2(54,30,14,21),Color.WHITE)
		truck.draw_rect(Rect2(178,74,11,14),honey)
		for x in [39,149]:
			truck.draw_circle(Vector2(x,98),24,ink,true,-1,true)
			truck.draw_circle(Vector2(x,98),11,Color.WHITE,true,-1,true))
	if departing and not FactoryPalette.reduced_motion:
		var exit=line.create_tween()
		exit.tween_interval(.48)
		exit.tween_property(truck,"position:x",660.0,1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
