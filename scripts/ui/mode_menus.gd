extends RefCounted

const Modes=preload("res://scripts/core/mode_rules.gd")
const Generator=preload("res://scripts/core/order_generator.gd")

static func hub(app, controller) -> void:
	app.button(app.t("back"),Rect2(42,24,154,66),app.show_home)
	FactoryMenus.title(app,app.t("modes"),app.t("mode_unlocked") if Modes.unlocked(app.profile) else app.t("mode_locked",[app.profile.completed.size()]))
	var names=["daily","endless","rush"]
	for i in range(3):
		var mode: String=names[i]
		var y=310+i*242
		var button=app.button(app.t("mode_"+mode),Rect2(44,y,632,82),func(): controller.open(mode),true)
		button.disabled=not Modes.unlocked(app.profile)
		app.text_at(app.t(mode+"_desc"),Rect2(52,y+94,616,118),23,FactoryPalette.MUTED,true)
	app.text_at(app.t("mode_local_records"),Rect2(44,1060,632,38),24,FactoryPalette.INK,true)
	var record: Dictionary=app.profile.modes.records.get(Generator.RULES_VERSION,{})
	app.text_at(app.t("mode_records",[int(record.get("endless_total",0)),int(record.get("endless_clean",0)),int(record.get("rush_best",0)),int(record.get("rush_unassisted",0))]),Rect2(44,1112,632,100),22,FactoryPalette.MUTED,true)

static func detail(app, controller) -> void:
	var mode: String=controller.selected
	var run: Dictionary=controller.run_data()
	app.button(app.t("back"),Rect2(42,24,154,66),controller.hub)
	FactoryMenus.title(app,app.t("mode_"+mode))
	app.text_at(app.t(mode+"_desc"),Rect2(48,250,624,150),26,FactoryPalette.MUTED,true)
	if mode=="daily":
		app.text_at(app.t("daily_day",[str(run.day) if not run.is_empty() else controller.today()]),Rect2(44,432,632,50),27,FactoryPalette.INK,true)
		app.text_at(app.t("daily_reset",[controller.countdown()]),Rect2(44,500,632,62),23,FactoryPalette.MUTED,true)
		app.text_at(app.t("daily_offline"),Rect2(44,572,632,40),20,FactoryPalette.MUTED,true)
		if app.profile.economy.daily_rewarded_ids.has("daily:"+controller.today()):
			app.text_at(app.t("mode_daily_paid"),Rect2(44,638,632,66),23,FactoryPalette.MUTED,true)
	elif not run.is_empty():
		app.text_at(app.t("mode_total",[int(run.total_completed)]),Rect2(44,446,632,52),29,FactoryPalette.INK,true)
		if mode=="rush" and run.status=="INTERRUPTED":
			app.text_at(app.t("mode_interrupted_note"),Rect2(52,520,616,150),24,FactoryPalette.MUTED,true)
	if not run.is_empty() and run.status in ["ACTIVE","PAUSED"]:
		app.button(app.t("mode_continue"),Rect2(84,756,552,88),controller.resume,true)
		if mode=="daily":
			if run.day!=controller.today(): app.button(app.t("daily_today"),Rect2(84,866,552,78),controller.abandon_daily)
		else: app.button(app.t("mode_finish"),Rect2(84,866,552,78),controller.finish)
	else:
		app.button(app.t("mode_start" if run.is_empty() else "mode_new"),Rect2(84,756,552,88),func(): controller.start(),true)
		if mode=="rush" and not run.is_empty(): app.button(app.t("mode_retry"),Rect2(84,866,552,78),func(): controller.start(true))
		if mode=="daily" and run.get("status")=="COMPLETE": app.button(app.t("daily_result"),Rect2(84,866,552,96),controller.show_result)
	app.button(app.t("home"),Rect2(84,1076,552,78),app.show_home)

static func pause(app, controller, panel: Panel) -> void:
	FactoryPalette.label(panel,app.t("rush_pause_note" if controller.selected=="rush" else "mode_pause_note"),Rect2(60,360,600,130),28,FactoryPalette.MUTED,true)
	FactoryButton.create(panel,app.t("resume"),Rect2(84,610,552,88),controller.resume,true)
	FactoryButton.create(panel,app.t("mode_back"),Rect2(84,722,552,78),func(): controller.leave())
	FactoryButton.create(panel,app.t("home"),Rect2(84,824,552,78),func(): controller.leave("home"))
	if controller.selected!="daily": FactoryButton.create(panel,app.t("mode_finish"),Rect2(84,926,552,78),controller.finish)
	FactoryButton.create(panel,app.t("settings"),Rect2(84,1036,552,96),func(): app.show_settings("mode_pause"))

static func result(app, controller) -> void:
	var run: Dictionary=controller.run_data()
	FactoryMenus.title(app,app.t("mode_interrupted" if run.status=="INTERRUPTED" else "mode_finished"),app.t("mode_"+controller.selected))
	if controller.selected=="daily":
		app.text_at(app.t("daily_day",[str(run.day)]),Rect2(44,348,632,60),28,FactoryPalette.INK,true)
		var coins=int(controller.last_event.get("coins",0))
		app.text_at(app.t("reward_coins",[coins]) if coins>0 else app.t("reward_already_claimed"),Rect2(44,460,632,86),33,FactoryPalette.INK,true)
		app.text_at(app.t("coins_balance",[int(app.profile.economy.wallet)]),Rect2(44,574,632,60),26,FactoryPalette.MUTED,true)
		app.text_at(app.t("reward_diamonds",[int(controller.last_event.get("diamonds",0))])+" · "+app.t("diamonds_balance",[int(app.profile.assists.wallet)]),Rect2(44,654,632,78),25,FactoryPalette.INK,true)
	else:
		app.text_at(app.t("mode_score",[int(run.score),app.t("mode_helped" if run.assisted else "mode_clean")]) if controller.selected=="rush" else app.t("mode_total",[int(run.total_completed)]),Rect2(44,350,632,90),36,FactoryPalette.INK,true)
		app.text_at(app.t("mode_clean_streak",[int(run.best_clean)]),Rect2(44,470,632,62),26,FactoryPalette.MUTED,true)
		app.text_at(app.t("mode_no_coins"),Rect2(44,568,632,60),24,FactoryPalette.MUTED,true)
	app.button(app.t("mode_new"),Rect2(84,756,552,88),func(): controller.start(),true)
	if controller.selected=="rush": app.button(app.t("mode_retry"),Rect2(84,866,552,78),func(): controller.start(true))
	app.button(app.t("mode_back"),Rect2(84,976,552,78),controller.hub)
	app.button(app.t("home"),Rect2(84,1076,552,78),app.show_home)
	if controller.selected=="daily" and run.get("status")=="COMPLETE" and app.profile.economy.daily_rewarded_ids.has("daily:"+str(run.day)):
		var bonus=load("res://scripts/ui/daily_bonus.gd").new()
		bonus.app=app
		bonus.day=str(run.day)
		bonus.position=Vector2(44,1240)
		bonus.size=Vector2(632,560)
		app.page.add_child(bonus)
