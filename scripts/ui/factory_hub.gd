extends Control
## Fixed 720 × 1280 safe canvas. No retained wallet or inventory views.
const B=preload("res://scripts/core/production.gd")
const P=preload("res://scripts/ui/palette.gd")
var app

func _ready() -> void:
	size=Vector2(720,1280)
	var p=app.profile
	var e=p.economy
	FactoryButton.create(self,app.t("back"),Rect2(24,10,134,110),app.show_home)
	FactoryPalette.label(self,app.t("factory"),Rect2(164,14,174,100),28,P.INK,true)
	FactoryBalance.create(self,false,e.wallet,Rect2(342,26,190,76))
	FactoryBalance.create(self,true,p.assists.wallet,Rect2(538,26,164,76))
	var count=p.completed.size()
	var kind="trial" if count%10<5 else "rescue"
	var title=app.t("boxes_done") if count==300 else app.t("next_box",[count%5,app.t(kind)])
	var scene=FactoryMenus.panel(self,Rect2(24,140,672,264),Color("d3eee5"))
	FactoryPalette.label(scene,title,Rect2(8,3,656,62),27,P.INK,true)
	var detail=app.t("box_rule")
	if e.production.room_refund>0:
		detail=app.t("room_refund",[e.production.room_refund])
		if e.production.get("migration_bonus",0)>0: detail+=" · "+app.t("bonus_history",[e.production.migration_bonus])
	FactoryPalette.label(scene,detail,Rect2(12,60,648,60),21,P.MUTED,true)
	var id=p.active.get("level_id",p.unlocked)
	FactoryMenus.conveyor(app,scene,Vector2(11,124),count%5 if count<300 else 5,app.levels[id-1].product,false)
	var tier=B.belt(e.owned)
	for i in 2:
		var boost=B.BOOSTS[i]
		var offer=B.quote(p,boost)
		var card=FactoryMenus.panel(self,Rect2(24,420+i*188,672,174),Color.WHITE)
		FactoryPalette.label(card,app.t("factory_stock",[app.t(boost),B.stock(e,boost)]),Rect2(20,8,408,66),27,P.INK)
		FactoryPalette.label(card,app.t(boost+"_short"),Rect2(20,70,408,98),21,P.MUTED)
		var title_text=app.t("make_boost")+"\n"+app.t("pay_now",[offer.cost])
		FactoryButton.create(card,title_text,Rect2(442,20,210,128),func():
			ask(offer,"+1 "+app.t(boost),app.t(boost+"_short")),true).tab=true
	var line=FactoryMenus.panel(self,Rect2(24,796,672,204),Color("fff1ca"))
	FactoryPalette.label(line,app.t("line_title",[tier]),Rect2(18,4,636,64),26,P.INK,true)
	if tier<3:
		var upgrade=B.quote(p,"upgrade")
		var prices=app.t("line_prices",[B.price("trial",tier),B.price("trial",tier+1),B.price("rescue",tier),B.price("rescue",tier+1)])
		FactoryPalette.label(line,prices.replace("   ·   ","\n"),Rect2(22,63,332,120),24,P.INK,true)
		var upgrade_title=app.t("line_up")+"\n"+app.t("pay_now",[upgrade.cost])
		FactoryButton.create(line,upgrade_title,Rect2(380,64,268,116),func():
			ask(upgrade,app.t("line_preview",[tier,tier+1]),prices))
	else:
		FactoryPalette.label(line,app.t("line_top"),Rect2(14,80,644,84),26,P.MUTED,true)
	FactoryButton.create(self,app.t("cust"),Rect2(24,1016,672,108),func(): app.show_customize())
	var play=app.t("play_order",[id]) if p.active.is_empty() else app.t("continue")
	FactoryButton.create(self,play,Rect2(24,1142,672,116),app.continue_game,true)

func ask(offer: Dictionary,title: String,description: String) -> void:
	if not is_inside_tree(): return
	app.confirm_cost(title,description,app.t("pay_now",[offer.cost]),offer.cost,func():
		var r=app.transactions.produce(app.profile,offer)
		app._set_save_status(r.error=="save_failed")
		if r.ok:
			app.profile=r.profile
			app.sound.play("upgrade")
			app.show_factory())
