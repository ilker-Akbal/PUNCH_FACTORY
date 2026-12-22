extends Control
## Money amounts come exclusively from the signed-in platform storefront.
var app
var selected="coins"
var buttons: Dictionary={}

func _ready() -> void:
	size=Vector2(720,1280)
	app.mobile.changed.connect(_changed)
	refresh()

func _changed() -> void:
	if is_inside_tree(): refresh()

func select(currency: String) -> void:
	selected=currency
	refresh()

func refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	buttons.clear()
	FactoryBalance.create(self,false,app.profile.economy.wallet,Rect2(32,30,214,78))
	FactoryBalance.create(self,true,app.profile.assists.wallet,Rect2(474,30,214,78))
	label(app.t("shop"),Rect2(246,14,228,108),34)
	for i in 2:
		var key=["coins","diamonds"][i]
		button(app.t(key+"_tab"),Rect2(32+336*i,142,320,110),func(): select(key),selected==key).tab=true
	var index=0
	for sku in FactoryPacks.catalog():
		var pack=FactoryPacks.catalog()[sku]
		if pack.currency!=selected: continue
		_card(sku,pack.amount,index)
		index+=1
	var service=app.mobile
	var status=service.note
	if status in ["","owned","reward_saved","complete","no_current_purchases","revoked","restoring","restore_unavailable"]:
		status=service.store_status
	var environment_failed=service.needs_environment() and service.store_environment=="failed"
	if service.needs_environment() and service.store_environment!="verified":
		status="environment_failed" if environment_failed else "environment_check"
	if not service.receipt_retries.is_empty(): status="save_failed"
	var offers=service.privacy and service.privacy.offers_visible()
	var sandbox=service.privacy and service.privacy.trial_channel()
	if offers and sandbox and status=="ready":
		label(app.t("pack_sandbox"),Rect2(30,950,660,72),23)
	else:label(app.t("shop_"+status),Rect2(32,950,656,72),24)
	if offers:
		button("Earn with ads" if app.locale.language=="en" else "Reklamla kazan",Rect2(32,1024,656,101),service.privacy.earn)
	else:label(app.t("pack_sandbox" if sandbox else "pack_device"),Rect2(30,1052,660,72),24)
	var refresh_needed=service.native!=null and (service.prices.size()!=6 or environment_failed or status in ["verification_unavailable","unavailable","unverified"])
	var needs_retry=not service.receipt_retries.is_empty() or refresh_needed
	button(app.t("back"),Rect2(32,1140,270 if needs_retry else 656,110),app.show_home)
	if not service.receipt_retries.is_empty():
		button(app.t("retry_save"),Rect2(318,1140,370,110),service.retry_save,true)
	elif refresh_needed:
		var retry=button(app.t("pack_refresh"),Rect2(318,1140,370,110),service.refresh_store)
		retry.disabled=(service.store_status=="loading" and not environment_failed) or service.purchase_busy
	app.call_deferred("dump_layout")

func _card(sku: String,amount: int,index: int) -> void:
	var service=app.mobile
	var y=282+224*index
	var panel=FactoryMenus.panel(self,Rect2(32,y,656,206))
	var gems=selected=="diamonds"
	_pack_art(panel,gems,index)
	var count=str(amount)
	if amount>=1000: count=count.insert(count.length()-3,"." if app.locale.language=="tr" else ",")
	label(count,Rect2(194,y+24,204,90),48)
	label(app.t("pack_"+selected),Rect2(194,y+108,204,66),28)
	var pending=service.pending.has(sku) or service.active_sku==sku
	var display=service.prices.get(sku,app.t("pack_loading" if service.store_status=="loading" else "pack_missing"))
	label(app.t("pack_pending") if pending else display,Rect2(399,y+1,281,86),24)
	var buy=button(app.t("pack_buy"),Rect2(415,y+86,252,106),func(): service.purchase(sku),true)
	buy.disabled=not service.can_buy(sku)
	buttons[sku]=buy

func _pack_art(panel:Panel,gems:bool,tier:int):
	if DisplayServer.get_name()=="headless":
		panel.draw.connect(func(): _art(panel,gems,tier))
		return
	# The icon is static until the currency tab changes. Rasterize the original
	# vector commands once at or above physical resolution, at full opacity.
	var scale_factor=maxi(2,ceili(panel.get_screen_transform().get_scale().x))
	var buffer=SubViewport.new()
	buffer.disable_3d=true
	buffer.transparent_bg=true
	buffer.size=Vector2i(180,206)*scale_factor
	buffer.render_target_update_mode=SubViewport.UPDATE_ONCE
	panel.add_child(buffer)
	var ink=Control.new()
	ink.scale=Vector2.ONE*scale_factor
	ink.draw.connect(func():_art(ink,gems,tier))
	buffer.add_child(ink)
	var icon=TextureRect.new()
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.size=Vector2(180,206)
	icon.texture=buffer.get_texture()
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var blend=CanvasItemMaterial.new()
	blend.blend_mode=CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	icon.material=blend
	panel.add_child(icon)

func _art(panel: Control,gems: bool,tier: int) -> void:
	var center=Vector2(88,103)
	panel.draw_circle(center,72,Color("d6f5f1") if gems else Color("fff0c4"),true,-1,true)
	for i in tier+1:
		var p=center+Vector2(40*(i-tier*.5),(-16 if i%2==1 else 12) if tier else 0)
		if gems:
			var a=p+Vector2(-39,-10)
			var b=p+Vector2(39,-10)
			var tip=p+Vector2(0,38)
			var left=p+Vector2(-21,-33)
			var right=p+Vector2(21,-33)
			var shape=PackedVector2Array([a,left,right,b,tip,a])
			panel.draw_colored_polygon(PackedVector2Array([a,left,right,b,tip]),Color("6de9de"))
			panel.draw_colored_polygon(PackedVector2Array([a,p+Vector2(-15,-10),tip,b]),Color("378eb9"))
			panel.draw_colored_polygon(PackedVector2Array([p+Vector2(-15,-10),p+Vector2(15,-10),tip]),Color("58c8d8"))
			panel.draw_polyline(PackedVector2Array([left,p+Vector2(-15,-10),p+Vector2(0,-33),p+Vector2(15,-10),right]),Color.WHITE,3,true)
			panel.draw_line(a,b,Color.WHITE,3,true)
			panel.draw_polyline(shape,FactoryPalette.INK,4,true)
		else:
			for h in tier+1:
				var c=p+Vector2(0,12*(tier-h))
				panel.draw_circle(c+Vector2(0,6),34,Color("b45625"),true,-1,true)
				panel.draw_circle(c+Vector2(0,6),34,FactoryPalette.INK,false,4,true)
				panel.draw_circle(c,33,Color("ffbf34"),true,-1,true)
				panel.draw_circle(c,33,FactoryPalette.INK,false,4,true)
				panel.draw_circle(c,25,Color("fff39b"),false,5,true)
				panel.draw_line(c-Vector2(0,12),c+Vector2(0,12),Color("964523"),8,true)
	for v in [Vector2(-36,-52),Vector2(47,42)]:
		var c=center+v
		panel.draw_line(c-Vector2(8,0),c+Vector2(8,0),FactoryPalette.INK,4,true)
		panel.draw_line(c-Vector2(0,8),c+Vector2(0,8),FactoryPalette.INK,4,true)

func label(value: String,rect: Rect2,font_size: int) -> void:
	FactoryPalette.label(self,value,rect,font_size,FactoryPalette.INK,true)

func button(value: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(self,value,rect,action,primary)
