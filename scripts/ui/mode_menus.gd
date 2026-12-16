extends RefCounted

const Modes=preload("res://scripts/core/mode_rules.gd")
const Generator=preload("res://scripts/core/order_generator.gd")

static func hub(app, controller) -> void:
	app.button(app.t("back"),Rect2(36,14,164,108),app.show_home)
	FactoryMenus.title(app,app.t("modes"),app.t("mode_unlocked") if Modes.unlocked(app.profile) else app.t("mode_locked",[app.profile.completed.size()]))
	var names=["daily","endless","rush"]
	for i in range(3):
		var mode: String=names[i]
		var y=326+i*244
		var button=app.button(app.t("mode_"+mode),Rect2(44,y,632,108),func(): controller.open(mode),true)
		button.disabled=not Modes.unlocked(app.profile)
		app.text_at(app.t(mode+"_desc"),Rect2(52,y+112,616,124),23,FactoryPalette.MUTED,true)
	app.text_at(app.t("mode_local_records"),Rect2(44,1065,632,54),24,FactoryPalette.INK,true)
	var record: Dictionary=app.profile.modes.records.get(Generator.RULES_VERSION,{})
	app.text_at(app.t("mode_records",[int(record.get("endless_total",0)),int(record.get("endless_clean",0)),int(record.get("rush_best",0)),int(record.get("rush_unassisted",0))]),Rect2(44,1126,632,138),22,FactoryPalette.MUTED,true)

static func detail(app, controller) -> void:
	var mode: String=controller.selected
	var run: Dictionary=controller.run_data()
	app.button(app.t("back"),Rect2(36,14,164,108),controller.hub)
	FactoryMenus.title(app,app.t("mode_"+mode))
	app.text_at(app.t(mode+"_desc"),Rect2(48,250,624,150),26,FactoryPalette.MUTED,true)
	if mode=="daily":
		app.text_at(app.t("daily_day",[str(run.day) if not run.is_empty() else controller.today()]),Rect2(44,432,632,50),27,FactoryPalette.INK,true)
		app.text_at(app.t("daily_reset",[controller.countdown()]),Rect2(44,500,632,62),23,FactoryPalette.MUTED,true)
		app.text_at(app.t("daily_offline"),Rect2(44,572,632,48),20,FactoryPalette.MUTED,true)
		if app.profile.economy.daily_rewarded_ids.has("daily:"+controller.today()):
			app.text_at(app.t("mode_daily_paid"),Rect2(44,638,632,66),23,FactoryPalette.MUTED,true)
	elif not run.is_empty():
		app.text_at(app.t("mode_total",[int(run.total_completed)]),Rect2(44,446,632,52),29,FactoryPalette.INK,true)
		if mode=="rush" and run.status=="INTERRUPTED":
			app.text_at(app.t("mode_interrupted_note"),Rect2(52,520,616,150),24,FactoryPalette.MUTED,true)
	if not run.is_empty() and run.status in ["ACTIVE","PAUSED"]:
		app.button(app.t("mode_continue"),Rect2(84,749,552,108),controller.resume,true)
		if mode=="daily":
			if run.day!=controller.today(): app.button(app.t("daily_today"),Rect2(84,880,552,108),controller.abandon_daily)
		else: app.button(app.t("mode_finish"),Rect2(84,880,552,108),controller.finish)
	else:
		app.button(app.t("mode_start" if run.is_empty() else "mode_new"),Rect2(84,749,552,108),func(): controller.start(),true)
		if mode=="rush" and not run.is_empty(): app.button(app.t("mode_retry"),Rect2(84,880,552,108),func(): controller.start(true))
		if mode=="daily" and run.get("status")=="COMPLETE": app.button(app.t("daily_result"),Rect2(84,880,552,108),controller.show_result)
	app.button(app.t("home"),Rect2(84,1118,552,108),app.show_home)

static func pause(app, controller, panel: Panel) -> void:
	FactoryPalette.label(panel,app.t("rush_pause_note" if controller.selected=="rush" else "mode_pause_note"),Rect2(60,360,600,130),28,FactoryPalette.MUTED,true)
	var actions=[controller.resume,controller.restart_paused,func(): app.show_settings("mode_pause"),func(): controller.leave("home")]
	for i in 4:
		FactoryButton.create(panel,app.t(["resume","restart","settings","home"][i]),Rect2(64,535+i*135,592,108),actions[i],i==0)
	FactoryButton.create(panel,app.t("mode_back"),Rect2(64,1085,592 if controller.selected=="daily" else 288,108),func(): controller.leave())
	if controller.selected!="daily": FactoryButton.create(panel,app.t("mode_finish"),Rect2(368,1085,288,108),controller.finish)

static func result(app, controller) -> void:
	var run: Dictionary=controller.run_data()
	FactoryBalance.pair(app)
	FactoryMenus.title(app,app.t("mode_interrupted" if run.status=="INTERRUPTED" else "mode_finished"),app.t("mode_"+controller.selected))
	if controller.selected=="daily":
		app.text_at(app.t("daily_day",[str(run.day)]),Rect2(44,324,632,64),26,FactoryPalette.INK,true)
		var coins=int(controller.last_event.get("coins",0))
		var reward=app.t("reward_coins",[coins])+"   ·   "+app.t("reward_diamonds",[int(controller.last_event.get("diamonds",0))]) if coins>0 else app.t("reward_already_claimed")
		app.text_at(reward,Rect2(40,406,640,90),26,FactoryPalette.INK,true)
		if run.get("status")=="COMPLETE" and app.profile.economy.daily_rewarded_ids.has("daily:"+str(run.day)):
			var bonus=load("res://scripts/ui/daily_bonus.gd").new()
			bonus.app=app
			bonus.day=str(run.day)
			bonus.position=Vector2(44,530)
			bonus.size=Vector2(632,414)
			app.page.add_child(bonus)
	else:
		app.text_at(app.t("mode_score",[int(run.score),app.t("mode_helped" if run.assisted else "mode_clean")]) if controller.selected=="rush" else app.t("mode_total",[int(run.total_completed)]),Rect2(44,350,632,100),32,FactoryPalette.INK,true)
		app.text_at(app.t("mode_clean_streak",[int(run.best_clean)]),Rect2(44,470,632,86),26,FactoryPalette.MUTED,true)
		app.text_at(app.t("mode_no_coins"),Rect2(44,568,632,96),24,FactoryPalette.MUTED,true)
		if controller.selected=="rush": app.button(app.t("mode_retry"),Rect2(44,780,632,108),func(): controller.start(true))
	app.button(app.t("mode_new"),Rect2(44,958,632,116),func(): controller.start(),true)
	app.button(app.t("mode_back"),Rect2(44,1108,308,112),controller.hub)
	app.button(app.t("home"),Rect2(368,1108,308,112),app.show_home)
