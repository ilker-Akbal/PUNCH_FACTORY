extends Control
## One local project, one inline confirmation. This view never awards anything.
const P=preload("res://scripts/ui/palette.gd")
const T=preload("res://scripts/core/track_pilot.gd")
var app
var world: TrackWorld
var action: Control
var quote: Dictionary={}
var confirming=false
var confirm_after_ms=0
var settling=false
var coins: FactoryBalance

static func add_world(parent,profile: Dictionary,rect: Rect2) -> TrackWorld:
	var scene=TrackWorld.new()
	scene.installed=T.built(profile)
	scene.owns_car=profile.economy.collection.has("car")
	scene.position=rect.position
	scene.scale=Vector2.ONE*(rect.size.x/720)
	parent.add_child(scene)
	return scene

static func home(owner) -> void:
	owner.text_at("PUNCH FACTORY",Rect2(28,108,664,89),49,P.INK,true)
	add_world(owner.page,owner.profile,Rect2(86,210,548,456))
	var id=int(owner.profile.active.get("level_id",owner.profile.unlocked))
	var label=owner.t("new_game") if id==1 and owner.profile.active.is_empty() else owner.t("play_order",[id])
	owner.button(label,Rect2(36,699,648,124),owner.continue_game,true).tab=true
	var actions=[owner.show_factory,func(): owner.show_collection(),owner.show_levels,owner.show_modes,owner.show_shop,func(): owner.show_settings("home")]
	var keys=["factory","product_collection","levels","modes","shop","settings"]
	for i in keys.size():
		owner.button(owner.t(keys[i]),Rect2(36+i%2*332,850+i/2*139,316,119),actions[i]).decorated(keys[i])

func _ready() -> void:
	size=Vector2(720,1280)
	FactoryButton.create(self,app.t("back"),Rect2(24,10,137,109),app.show_home)
	P.label(self,app.t("factory"),Rect2(164,14,174,100),28,P.INK,true)
	coins=FactoryBalance.create(self,false,app.profile.economy.wallet,Rect2(342,26,190,76))
	FactoryBalance.create(self,true,app.profile.assists.wallet,Rect2(538,26,164,76))
	world=add_world(self,app.profile,Rect2(0,153,720,602))
	FactoryButton.create(self,app.t("cust"),Rect2(25,1141,260,112),func(): app.show_customize())
	FactoryButton.create(self,app.t("continue"),Rect2(300,1141,395,112),app.continue_game,true).tab=true
	_details()

func _details() -> void:
	if is_instance_valid(action):
		remove_child(action)
		action.queue_free()
	var p=app.profile
	coins.amount.text=str(p.economy.wallet)
	action=FactoryMenus.panel(self,Rect2(24,753,672,367))
	var color=Color("155951") if not P.high_contrast else P.INK
	if T.built(p):
		P.label(action,app.t("pilot_built"),Rect2(16,9,640,72),34,color,true)
		var line=app.t("pilot_balance",[T.remaining(p,"hint"),T.remaining(p,"undo")])
		var badge=FactoryMenus.panel(action,Rect2(39,93,594,75),Color("dcf4e7"))
		P.label(badge,line,Rect2(6,0,582,75),26,P.INK,true)
		var count=p.completed.size()
		var until=5-(count-p.economy.track.receipt.at)%5
		var next=app.t("pilot_progress",[until]) if count+until<=300 else app.t("pilot_end")
		P.label(action,next,Rect2(14,172,644,91),24,P.MUTED,true)
		var tip=app.t("pilot_title") if P.reduced_motion else app.t("pilot_again")
		P.label(action,tip,Rect2(16,261,640,94),24,color,true)
	else:
		if not confirming: quote=T.quote(p)
		var info=app.t("pilot_late" if quote.late else "pilot_perks")
		var title=app.t("pilot_price",[quote.cost]) if confirming else app.t("pilot_title")
		P.label(action,title,Rect2(10,4,652,72),25 if confirming else 32,P.INK,true)
		var extra=quote.cost<T.PRICE or quote.short>0 or not quote.car
		P.label(action,info,Rect2(12,78 if extra else 97,648,90),24,color,true)
		var needs=[]
		if not quote.car: needs.append(app.t("pilot_car"))
		if quote.short>0: needs.append(app.t("pilot_short",[quote.short]))
		if needs.is_empty() and quote.cost<T.PRICE: needs.append(app.t("pilot_credit",[T.PRICE-quote.cost]))
		P.label(action," · ".join(needs),Rect2(12,166,648,66),24,P.ACCENT,true)
		if confirming:
			FactoryButton.create(action,app.t("pilot_cancel"),Rect2(14,237,205,107),cancel_quote)
			FactoryButton.create(action,app.t("pilot_confirm",[quote.cost]),Rect2(232,237,426,107),_commit,true).tab=true
		else:
			var b=FactoryButton.create(action,app.t("pilot_build",[quote.cost]),Rect2(18,237,636,107),_ask,true)
			b.tab=true
			b.disabled=not quote.car or quote.short>0
	app.call_deferred("dump_layout")

func _ask() -> void:
	if confirming or settling or not is_inside_tree() or quote!=T.quote(app.profile) or not quote.car or quote.short: return
	confirming=true
	confirm_after_ms=Time.get_ticks_msec()+350
	_details()

func cancel_quote() -> bool:
	if not confirming or settling: return false
	confirming=false
	_details()
	return true

func _commit() -> void:
	if not confirming or settling or not is_inside_tree() or Time.get_ticks_msec()<confirm_after_ms: return
	settling=true
	confirming=false
	var r=T.install(app.transactions,app.profile,quote)
	app._set_save_status(r.error=="save_failed")
	if r.ok:
		app.profile=r.profile
		app.sound.play("upgrade")
		world.refresh(true,true)
	_details()
	settling=false
