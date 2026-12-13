class_name FactoryFactoryScreen
extends Control

var app: Control
var room_id := "assembly"
var selected_item := ""
var target_tier := 1
var feedback := ""
var feedback_error := false
var view: FactoryRoomView
var purchase_button: FactoryButton
var preview_next_button: FactoryButton
var room_unlock_button: FactoryButton
var appearance_buttons: Dictionary = {}
var room_look_purchase_button: FactoryButton
var room_look_buttons: Dictionary = {}

func _ready() -> void:
	size=Vector2(720,1280)
	var room=FactoryEconomy.room(room_id)
	if room.is_empty(): room_id="assembly"
	selected_item=str(FactoryEconomy.room(room_id).items[0])
	if FactoryEconomy.room(room_id).items.has(app.factory_focus): selected_item=app.factory_focus
	_select_item(selected_item)

func label(value: String,rect: Rect2,font_size: int=22,color: Color=FactoryPalette.INK,center: bool=false) -> Label:
	return FactoryPalette.label(self,value,rect,font_size,color,center)

func button(value: String,rect: Rect2,action: Callable,primary: bool=false,font_size: int=22) -> FactoryButton:
	var result=FactoryButton.create(self,value,rect,action,primary)
	result.apply_theme()
	return result

func _draw() -> void:
	pass

func refresh() -> void:
	purchase_button=null
	preview_next_button=null
	room_unlock_button=null
	appearance_buttons.clear()
	room_look_buttons.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var economy: Dictionary=app.profile.economy
	var room=FactoryEconomy.room(room_id)
	var room_open=economy.rooms.has(room_id)
	button(app.t("back"),Rect2(42,24,154,66),app.show_home)
	label(app.t("f_balance",[int(economy.wallet)]),Rect2(350,24,326,66),28,FactoryPalette.INK,true)
	label(app.t(str(room.name_key)),Rect2(44,104,632,56),36)
	var owned_count=0
	for id in room.items: owned_count+=int(economy.owned.get(id,0))
	label(app.t("f_room_progress",[owned_count,room.items.size()*3,app.profile.completed.size()]),Rect2(44,163,632,32),20,FactoryPalette.MUTED)
	var catalog=FactoryEconomy.catalog()
	for i in range(catalog.rooms.size()):
		var id=str(catalog.rooms[i].id)
		var b=button(app.t("f_tab_"+id),Rect2(44+216*i,207,200,58),func(): app.show_factory(id),id==room_id,21)
		if not economy.rooms.has(id):
			var marker=ColorRect.new()
			marker.color=FactoryPalette.MUTED
			marker.position=Vector2(181,8)
			marker.size=Vector2(7,7)
			marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
			b.add_child(marker)
	view=FactoryRoomView.new()
	view.app=app
	view.room_id=room_id
	view.economy=economy.duplicate(true)
	view.look_override=FactoryCommerce.effective_look(app.profile,room_id)
	view.selected_item=selected_item
	view.position=Vector2(44,278)
	view.size=Vector2(632,380)
	view.object_selected.connect(_select_item)
	view.exhibit_selected.connect(func(slot: int): app.show_collection(slot))
	add_child(view)
	for i in range(room.items.size()):
		var id=str(room.items[i])
		var entry=FactoryEconomy.item(id)
		var b=button(app.t(str(entry.name_key)),Rect2(44+216*i,675,200,62),func(): _select_item(id),id==selected_item and room_open,18)
		b.disabled=not room_open
	if room_open: _render_detail(economy)
	else: _render_locked(economy,room)
	_render_room_look(economy)
	button(app.t("continue"),Rect2(44,1740,304,96),app.continue_game,true,22)
	button(app.t("f_collection"),Rect2(364,1740,312,96),func(): app.show_collection(),false,22)
	button(app.t("supporter"),Rect2(44,1860,632,96),app.show_shop)
	# Put the purpose and real owned progress at entry, before the room scene.
	for child in get_children():
		if child is Control and child.position.y>=207:
			child.position.y+=378
			if child.has_meta("layout_rect"):
				var original: Rect2=child.get_meta("layout_rect")
				original.position.y+=378
				child.set_meta("layout_rect",original)
	label(app.t("factory_purpose"),Rect2(44,207,632,124),25,FactoryPalette.INK)
	label(app.t("factory_room_"+room_id),Rect2(44,347,632,112),24,FactoryPalette.MUTED)
	label(app.t("factory_overall",[economy.collection.size(),FactoryGuide.tiers(app.profile)]),Rect2(44,475,632,94),24,FactoryPalette.INK)
	var next=FactoryGuide.target(app.profile)
	if next.is_empty():
		label(app.t("factory_base_complete"),Rect2(44,2400,632,148),25,FactoryPalette.MUTED)
	else:
		label(app.t("factory_next",[app.t(next.name),int(next.required),int(next.cost),app.profile.completed.size(),int(economy.wallet)]),Rect2(44,2400,632,190),25,FactoryPalette.MUTED)
		button(app.t("factory_target_open"),Rect2(44,2620,632,96),func(): app.factory_focus=str(next.item);app.show_factory(str(next.room)))
	button(app.t("factory_guide"),Rect2(44,2740,632,96),app.show_factory_guide)
	FactoryLayout.adapt(self)
	app.call_deferred("dump_layout")
	queue_redraw()

func _render_room_look(economy: Dictionary) -> void:
	var look=FactoryEconomy.look_for_room(room_id)
	var owned=economy.room_looks_owned.has(look.id)
	var equipped=str(economy.room_looks_equipped.get(room_id,""))
	label(app.t("room_look_heading"),Rect2(44,1272,632,44),30)
	label(app.t(look.name_key),Rect2(44,1328,632,48),28)
	label(app.t("room_look_owned") if owned else app.t("room_look_requirement",[int(look.required_completed)]),Rect2(44,1388,632,94),24,FactoryPalette.MUTED)
	var captured_room=room_id
	var captured_look=str(look.id)
	room_look_buttons[""]=button(app.t("room_look_default"),Rect2(44,1498,304,96),func(): _command({"type":"equip_room_look","room_id":captured_room,"look_id":""}),equipped.is_empty())
	room_look_buttons[captured_look]=button(app.t(look.name_key),Rect2(364,1498,312,96),func(): _command({"type":"equip_room_look","room_id":captured_room,"look_id":captured_look}),equipped==captured_look)
	room_look_buttons[""].disabled=not economy.rooms.has(room_id)
	room_look_buttons[captured_look].disabled=not owned
	room_look_purchase_button=button(app.t("f_owned") if owned else app.t("f_buy",[int(look.price)]),Rect2(44,1610,304,96),func(): _command({"type":"purchase_room_look","look_id":captured_look}),not owned)
	room_look_purchase_button.name="PurchaseRoomLook"
	room_look_purchase_button.disabled=owned or not economy.rooms.has(room_id) or app.profile.completed.size()<int(look.required_completed) or int(economy.wallet)<int(look.price)
	label(app.t("room_look_optional"),Rect2(364,1610,312,96),23,FactoryPalette.MUTED)

func _select_item(id: String) -> void:
	selected_item=id
	target_tier=mini(3,int(app.profile.economy.owned.get(id,0))+1)
	feedback=""
	feedback_error=false
	refresh()

func _preview_next() -> void:
	target_tier=mini(3,int(app.profile.economy.owned.get(selected_item,0))+1)
	feedback=""
	feedback_error=false
	refresh()

func _art(id: String,tier: int,rect: Rect2) -> void:
	var art=FactoryObjectArt.new()
	art.object_id=id
	art.tier=tier
	art.position=rect.position
	art.size=rect.size
	add_child(art)

func _render_detail(economy: Dictionary) -> void:
	var entry=FactoryEconomy.item(selected_item)
	var owned=int(economy.owned.get(selected_item,0))
	var equipped=int(economy.equipped.get(selected_item,0))
	var already_owned=owned>=target_tier
	var cost=FactoryEconomy.price(selected_item,target_tier)
	label(app.t(str(entry.name_key)),Rect2(64,766,592,42),28)
	label(app.t("f_current_look"),Rect2(70,810,250,30),19,FactoryPalette.MUTED,true)
	label(app.t("f_preview_tier",[target_tier]),Rect2(394,810,250,30),19,FactoryPalette.MUTED,true)
	_art(selected_item,equipped,Rect2(111,844,168,139))
	_art(selected_item,target_tier,Rect2(433,844,168,139))
	label(app.t("f_owned_tier",[owned]),Rect2(66,984,266,28),18,FactoryPalette.MUTED,true)
	label(app.t("f_tier_installed",[equipped]),Rect2(386,984,266,28),18,FactoryPalette.MUTED,true)
	if already_owned and owned<3:
		preview_next_button=button(app.t("f_preview_next"),Rect2(392,1024,254,36),_preview_next,false,17)
	var message=feedback
	if message.is_empty():
		if owned==3: message=app.t("f_fully_owned")
		elif already_owned: message=app.t("f_purchased")
		elif int(economy.wallet)<cost: message=app.t("f_need_coins",[cost-int(economy.wallet)])
		elif not bool(economy.seen.get("first_upgrade",false)): message=app.t("f_first_upgrade_hint")
		else: message=app.t("f_affordable")
	label(message,Rect2(64,1078,270,66),18,Color("ad493a") if feedback_error else FactoryPalette.MUTED)
	var captured_item=selected_item
	var captured_tier=target_tier
	var buy=button(app.t("f_owned") if already_owned else app.t("f_buy",[cost]),Rect2(356,1080,300,62),func(): _command({"type":"purchase","item_id":captured_item,"target_tier":captured_tier}),true,22)
	purchase_button=buy
	purchase_button.name="PurchaseTargetTier"
	buy.disabled=already_owned or int(economy.wallet)<cost
	label(app.t("f_free_looks"),Rect2(64,1150,592,30),18,FactoryPalette.MUTED)
	for tier in range(4):
		var selected_tier=tier
		var caption=app.t("f_uninstalled_short") if tier==0 else app.t("f_tier_short",[tier])
		var b=button(caption,Rect2(64+149*tier,1188,141,42),func(): _command({"type":"equip","item_id":captured_item,"tier":selected_tier}),tier==equipped,17)
		b.disabled=tier>owned
		appearance_buttons[tier]=b

func _render_locked(economy: Dictionary,room: Dictionary) -> void:
	label(app.t("f_locked_room"),Rect2(70,772,580,46),29,FactoryPalette.INK,true)
	var completed=app.profile.completed.size()
	var required=int(room.required_completed)
	var cost=int(room.unlock_cost)
	label(app.t("f_room_requirement",[required]),Rect2(74,836,572,38),24,FactoryPalette.INK,true)
	label(app.t("f_room_completed",[mini(completed,required),required]),Rect2(74,881,572,34),21,FactoryPalette.MUTED,true)
	label(app.t("f_room_cost",[cost]),Rect2(74,934,572,40),25,FactoryPalette.INK,true)
	var message=feedback
	if message.is_empty():
		if completed<required: message=app.t("f_need_levels",[required-completed])
		elif int(economy.wallet)<cost: message=app.t("f_need_coins",[cost-int(economy.wallet)])
		else: message=app.t("f_room_ready")
	label(message,Rect2(74,986,572,54),20,Color("ad493a") if feedback_error else FactoryPalette.MUTED,true)
	var captured_room=room_id
	var unlock=button(app.t("f_unlock_room",[cost]),Rect2(100,1054,520,64),func(): _command({"type":"unlock_room","room_id":captured_room}),true,23)
	room_unlock_button=unlock
	unlock.disabled=completed<required or int(economy.wallet)<cost
	label(app.t("f_cosmetic_only"),Rect2(74,1133,572,40),18,FactoryPalette.MUTED,true)

func _command(command: Dictionary) -> void:
	var result: Dictionary=app.economy_command(command)
	feedback_error=not bool(result.get("ok",false))
	if feedback_error:
		feedback=app.t("f_save_retry" if str(result.get("error","")).contains("save") else "f_action_failed")
	else:
		if bool(result.get("event",{}).get("first_upgrade",false)): feedback=app.t("f_first_upgrade_done")
		elif str(command.type) in ["equip","equip_room_look"]: feedback=app.t("f_look_selected")
		elif str(command.type)=="unlock_room": feedback=app.t("f_room_opened")
		else: feedback=app.t("f_purchased")
	# Deliberately preserve target_tier after purchase. A second tap at the same
	# location sees an already-owned target; only explicit Preview next advances it.
	refresh()
