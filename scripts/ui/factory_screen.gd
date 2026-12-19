class_name FactoryFactoryScreen
extends Control
## A single, target-bound checkout for the workshop.
var app: Control
var room_id="assembly"
var selected_item=""
var target_tier=1
var feedback=""
var feedback_error=false
var view: FactoryRoomView
var purchase_button: FactoryButton
var preview_next_button: FactoryButton
var appearance_buttons={}
var room_look_purchase_button: FactoryButton
var room_look_buttons={}
var tab="upgrade"
var previous_tier=-1

func _ready() -> void:
	size=Vector2(720,1280)
	app.mobile.changed.connect(_mobile_changed)
	var room=FactoryEconomy.room(room_id)
	if room.is_empty(): room_id="assembly"
	var ids=FactoryEconomy.room(room_id).items
	selected_item=str(ids[0])
	for id in ids:
		if int(app.profile.economy.owned[id])<3:
			selected_item=id
			break
	_select_item(selected_item)

func label(value: String,rect: Rect2,scale: int=24,color: Color=FactoryPalette.INK) -> Label:
	return FactoryPalette.label(self,value,rect,scale,color,true)

func button(value: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(self,value,rect,action,primary)

func change_room(id: String) -> void:
	app.show_customize(id)

func _mobile_changed() -> void:
	if is_inside_tree() and tab=="supporter": refresh()

func refresh() -> void:
	purchase_button=null
	preview_next_button=null
	room_look_purchase_button=null
	appearance_buttons.clear()
	room_look_buttons.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var economy: Dictionary=app.profile.economy
	var room=FactoryEconomy.room(room_id)
	var opened=economy.rooms.has(room_id)
	button(app.t("back"),Rect2(32,14,146,108),app.show_factory)
	label(app.t("cust"),Rect2(186,14,270,108),27)
	FactoryBalance.create(self,false,economy.wallet,Rect2(462,28,230,78))
	var y=144
	for i in 3:
		var id=str(FactoryEconomy.catalog().rooms[i].id)
		button(app.t("f_tab_"+id),Rect2(32+222*i,y,212,108),func(): change_room(id),id==room_id).tab=true
	_room_view(economy,Vector2(32,270),.75)
	button(app.t("looks"),Rect2(522,272,166,122),func(): _tab("look"),tab=="look").disabled=not opened
	button(app.t("supporter"),Rect2(522,415,166,122),func(): _tab("supporter"))
	if tab=="supporter" and opened:
		_supporter()
	elif tab=="look" and opened:
		_looks(economy)
	else:
		for i in 3:
			var id=str(room.items[i])
			var entry=FactoryEconomy.item(id)
			var title=app.t(entry.name_key)
			var rect=Rect2(32+222*i,572,212,108)
			var b=button(title,rect,func(): _select_item(id),id==selected_item and opened)
			b.tab=true
			b.disabled=not opened
		FactoryMenus.panel(self,Rect2(30,700,660,402))
		_detail(economy)
	app.call_deferred("dump_layout")

func _room_view(economy: Dictionary,pos: Vector2,factor: float,look: String="") -> void:
	view=FactoryRoomView.new()
	view.app=app
	view.room_id=room_id
	view.economy=economy.duplicate(true)
	view.look_override=FactoryCommerce.effective_look(app.profile,room_id) if look.is_empty() else look
	view.selected_item=selected_item
	view.position=pos
	view.size=Vector2(632,380)
	view.scale=Vector2.ONE*factor
	view.preview_only=not look.is_empty()
	view.object_selected.connect(_select_item)
	view.exhibit_selected.connect(func(slot: int): app.show_collection(slot))
	add_child(view)

func _tab(name_id: String) -> void:
	tab=name_id
	feedback=""
	feedback_error=false
	refresh()

func _select_item(id: String) -> void:
	selected_item=id
	previous_tier=-1
	target_tier=mini(3,int(app.profile.economy.owned.get(id,0))+1)
	_tab("look" if TrackPilot.active(app.profile) else "upgrade")

func _preview_next() -> void:
	_select_item(selected_item)

func _art(tier: int,rect: Rect2) -> void:
	var art=FactoryObjectArt.new()
	art.object_id=selected_item
	art.tier=tier
	art.position=rect.position
	art.size=rect.size
	art.skin=FactoryCommerce.effective_look(app.profile,room_id)
	add_child(art)

func benefit() -> String:
	var contract=FactoryEconomy.contract(selected_item,target_tier)
	if not contract.is_empty(): return app.t("benefit_shipping",[contract.goal,contract.coins])
	return app.t("benefit_"+selected_item,[target_tier])

func _detail(economy: Dictionary) -> void:
	var owned=int(economy.owned[selected_item])
	var equipped=int(economy.equipped[selected_item])
	var bought=owned>=target_tier
	var cost=FactoryEconomy.price(selected_item,target_tier)
	var job=FactoryEconomy.contract(selected_item,target_tier)
	if tab=="skins" or TrackPilot.active(app.profile):
		label(app.t("f_owned_tier",[owned]),Rect2(46,722,308,60))
		label(app.t("f_tier_installed",[equipped]),Rect2(366,722,308,60))
		for i in 4:
			_art(i,Rect2(54+156*i,796,140,125))
			var tier=i
			var b=button(str(tier),Rect2(52+i*156,955,146,108),func(): _command({"type":"equip","item_id":selected_item,"tier":tier}),tier==equipped)
			b.disabled=tier>owned
			appearance_buttons[tier]=b
		button(app.t("back"),Rect2(32,1126,656,118),func(): _tab("look" if TrackPilot.active(app.profile) else "upgrade"))
		return
	var before=previous_tier if previous_tier>=0 and bought else equipped
	label(app.t("tier_before" if previous_tier>=0 else "tier_active",[before]),Rect2(46,711,299,54))
	label(app.t("tier_bought" if bought else "tier_next",[target_tier]),Rect2(375,711,299,54),24,FactoryPalette.ACCENT)
	_art(before,Rect2(115,773,160,140))
	_art(target_tier,Rect2(445,773,160,140))
	label("→",Rect2(292,785,136,110),42)
	label(benefit(),Rect2(48,916,624,108),23)
	var status=app.t("f_owned_tier",[owned]) if bought else app.t("tool_price",[cost])
	if not bought and economy.wallet<cost: status+=" · "+app.t("missing_coins",[cost-economy.wallet])
	if not job.is_empty() and economy.deliveries.has(job.key): status=app.t("bonus_b4",[job.coins])
	if feedback_error or not feedback.is_empty(): status=feedback
	label(status,Rect2(46,1026,628,64),22,FactoryPalette.ACCENT if feedback_error else FactoryPalette.MUTED)
	var id=selected_item
	var tier=target_tier
	if not bought:
		purchase_button=button(app.t("f_buy",[cost]),Rect2(310,1126,378,118),func():
			app.confirm_cost(app.t(FactoryEconomy.item(id).name_key)+" · "+str(tier),benefit(),app.t("pay_now",[cost]),cost,_command.bind({"type":"purchase","item_id":id,"target_tier":tier})),true)
		purchase_button.disabled=int(economy.wallet)<cost
		purchase_button.name="PurchaseTargetTier"
	if bought and owned<3:
		preview_next_button=button(app.t("next_tier"),Rect2(310,1126,378,118),_preview_next)
	button(app.t("tool_levels"),Rect2(32,1126,656 if bought and owned==3 else 264,118),func(): _tab("skins"))

func _looks(economy: Dictionary) -> void:
	var look=FactoryEconomy.look_for_room(room_id)
	var owned=economy.room_looks_owned.has(look.id)
	var equipped=FactoryCommerce.effective_look(app.profile,room_id)
	label(app.t(look.name_key),Rect2(36,578,648,88),28)
	var details=app.t("orders_short",[app.profile.completed.size(),look.required_completed])+" · "+app.t("tool_price",[look.price])
	if not owned and economy.wallet<look.price: details+=" · "+app.t("short_b4",[look.price-economy.wallet])
	if TrackPilot.active(app.profile): details=app.t("pilot_old")
	label(details,Rect2(36,680,648,82),22)
	var captured=room_id
	room_look_buttons[""]=button(app.t("room_look_default"),Rect2(32,786,270,114),func(): _command({"type":"equip_room_look","room_id":captured,"look_id":""}),equipped.is_empty())
	room_look_buttons[look.id]=button(app.t(look.name_key),Rect2(316,786,372,114),func(): _command({"type":"equip_room_look","room_id":captured,"look_id":look.id}),equipped==look.id)
	room_look_buttons[look.id].disabled=not owned
	if not owned and not TrackPilot.active(app.profile):
		room_look_purchase_button=button(app.t("f_buy",[look.price]),Rect2(32,932,656,118),func():
			app.confirm_cost(app.t(look.name_key),app.t("looks"),app.t("pay_now",[look.price]),int(look.price),_command.bind({"type":"purchase_room_look","look_id":look.id})),true)
		room_look_purchase_button.disabled=app.profile.completed.size()<look.required_completed or economy.wallet<look.price
	if TrackPilot.active(app.profile):
		button(app.t("pilot_skins"),Rect2(32,1110,656,118),func(): _tab("skins"))
	else:
		button(app.t("back"),Rect2(32,1110,656,118),func(): _tab("upgrade"))

func _supporter() -> void:
	var owned=FactoryCommerce.owns(app.profile)
	var equipped=app.profile.commerce.premium_equipped.get(room_id,"")==FactoryCommerce.LOOKS[room_id]
	FactoryMenus.panel(self,Rect2(32,574,656,366))
	label(app.t(FactoryCommerce.LOOKS[room_id]),Rect2(44,590,632,70),30)
	label(app.t("pack_"+room_id),Rect2(48,662,624,86))
	var status=app.mobile.note
	if status not in ["restoring","restore_unavailable","complete","no_current_purchases","save_failed","revoked","unavailable"]:
		status="owned" if owned else "legacy"
	label(app.t("shop_"+status),Rect2(48,751,624,156))
	if owned:
		button(app.t("premium_remove" if equipped else "premium_apply"),Rect2(32,966,656,114),func(): app.mobile.equip(room_id,not equipped),true)
	elif not app.mobile.receipt_retries.is_empty():
		button(app.t("retry_save"),Rect2(32,966,656,114),app.mobile.retry_save)
	button(app.t("back"),Rect2(32,1110,188,118),func(): _tab("look"))
	button(app.t("restore_purchases"),Rect2(236,1110,452,118),app.mobile.restore)

func _command(command: Dictionary) -> void:
	var old=int(app.profile.economy.equipped[selected_item])
	var result: Dictionary=app.economy_command(command)
	feedback_error=not result.ok
	if feedback_error: feedback=app.t("f_save_retry" if result.error=="save_failed" else "f_action_failed")
	elif command.type=="purchase":
		if result.changed: previous_tier=old
		feedback=app.t("bonus_b4",[result.event.machine_bonus]) if result.event.get("machine_bonus",0)>0 else ""
	else:
		previous_tier=-1
		feedback=""
	refresh()
