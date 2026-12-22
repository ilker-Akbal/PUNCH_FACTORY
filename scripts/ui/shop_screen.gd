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
	FactoryBalance.create(self,false,FactoryBalance.visible_amount(app,false),Rect2(32,30,214,78))
	FactoryBalance.create(self,true,FactoryBalance.visible_amount(app,true),Rect2(474,30,214,78))
	label(app.t("shop"),Rect2(246,14,228,108),34)
	var names=[app.t("coins_tab"),app.t("diamonds_tab"),tr2("Reklamsız","Remove Ads")]
	for i in 3:
		var key=["coins","diamonds","remove"][i]
		button(names[i],Rect2(32+222*i,142,212,104),func(): select(key),selected==key).tab=true
	var service=app.mobile
	if selected=="remove":_permanent(service)
	else:
		var index=0
		for sku in FactoryPacks.catalog():
			var pack=FactoryPacks.catalog()[sku]
			if pack.currency!=selected:continue
			_card(sku,pack.amount,index)
			index+=1
	var help=service.receipt_retries.size()>0
	var offers=service.privacy and service.privacy.offers_visible()
	var reason=service.purchase_reason(service.REMOVE if selected=="remove" else buttons.keys()[0])
	var status=service.note
	if status in ["","owned","reward_saved","complete","no_current_purchases","revoked","restoring","restore_unavailable"]:status=service.store_status
	var line=app.t("shop_"+status)
	if status=="ready":
		line=tr2("Fiyatları mağaza belirler.","Prices are set by the store.")
		if service.privacy and service.privacy.local_guest():line=app.t("pack_device")
	match reason:
		"restricted":line=tr2("Bu cihazda satın alma izni kapalı.","Purchases are restricted on this device.")
		"session","confirming","account","payment":line=tr2("İşlem tamamlanıyor…","Finishing your request…")
		"conflict":line=tr2("Devam etmek için kaydını seç.","Choose a save to continue.")
		"offline":line=tr2("Bağlantı gelince tekrar dene.","Reconnect to try again.")
		"price","store":line=tr2("Fiyat alınamadı. Yeniden dene.","Price unavailable. Please try again.")
		"environment","route":line=app.t("shop_environment_check" if service.store_environment=="checking" else "shop_environment_failed")
		"ownership":line=tr2("Satın alımlar kontrol ediliyor…","Checking purchases…")
		"pending":line=app.t("pack_pending")
	if help:line=app.t("shop_save_failed")
	if reason=="" and service.note in ["restoring","restore_unavailable","no_current_purchases","complete"]:
		line=app.t("shop_"+service.note)
	if service.removed and selected=="remove":line=tr2("Reklamsız oynuyorsun.","Ad removal is active.")
	label(line,Rect2(28,928,664,87),22)
	var restore=button(tr2("Alımları geri yükle","Restore purchases"),Rect2(32,1022,328 if offers else 656,102),service.restore)
	restore.disabled=service.native==null or service.store_channel=="catalog" or service.restoring or service.purchase_busy
	if offers:button(tr2("Reklamla kazan","Earn with ads"),Rect2(374,1022,314,102),service.privacy.earn)
	var refresh_needed=service.native!=null and (service.prices.size()<7 or reason in ["environment","store","offline","conflict","ownership"] or status in ["verification_unavailable","unavailable","unverified"])
	button(app.t("back"),Rect2(32,1140,268 if help or refresh_needed else 656,110),app.show_home)
	if help:button(app.t("retry_save"),Rect2(316,1140,372,110),service.retry_save,true)
	elif refresh_needed:
		var retry=button(app.t("pack_refresh"),Rect2(316,1140,372,110),service.refresh_store)
		retry.disabled=service.purchase_busy or (service.store_status=="loading" and service.store_environment!="failed")
		if reason=="conflict":
			retry.queue_free()
			button(tr2("Kayıt seç","Choose save"),Rect2(316,1140,372,110),service.privacy.sync_screen,true)
	app.call_deferred("dump_layout")

func tr2(tr_value,en_value):return en_value if app.locale.language=="en" else tr_value

func _permanent(service):
	var panel=FactoryMenus.panel(self,Rect2(32,268,656,650))
	panel.draw.connect(func():
		var c=Vector2(328,99)
		panel.draw_circle(c+Vector2(0,5),77,Color("b0d7cf"),true,-1,true)
		panel.draw_circle(c,77,Color("ddf7ec"),true,-1,true)
		panel.draw_style_box(FactoryPalette.box(Color.WHITE,11,FactoryPalette.INK,5),Rect2(c-Vector2(49,34),Vector2(98,68)))
		panel.draw_colored_polygon(PackedVector2Array([c+Vector2(-12,-19),c+Vector2(21,0),c+Vector2(-12,19)]),Color("128474"))
		for width in [19,11]:
			panel.draw_line(c+Vector2(-47,47),c+Vector2(47,-47),Color.WHITE if width==19 else Color("db4d28"),width,true)
		for d in [-1,1]:
			var star=c+Vector2(101*d,27*d)
			panel.draw_colored_polygon(PackedVector2Array([star+Vector2(0,-19),star+Vector2(5,-4),star+Vector2(16,0),star+Vector2(5,4),star+Vector2(0,19),star+Vector2(-5,4),star+Vector2(-16,0),star+Vector2(-5,-4)]),Color("f3a320"))
	)
	label(tr2("Reklamları Kaldır","Remove Ads"),Rect2(48,455,624,76),38)
	label(tr2("Banner ve otomatik geçiş reklamlarını kalıcı olarak kaldırır. İstersen ödüllü reklamları izlemeye devam edebilirsin.","Permanently removes banners and automatic interstitial ads. You can still choose to watch rewarded ads."),Rect2(71,530,578,174),25)
	var price=service.prices.get(service.REMOVE,app.t("pack_missing"))
	label(tr2("Tek seferlik","One-time purchase")+(" · "+price if not service.removed else ""),Rect2(56,709,608,72),24)
	var buy=button(tr2("Sahipsin","Owned") if service.removed else app.t("pack_buy"),Rect2(78,789,564,105),service.purchase.bind(service.REMOVE),true)
	buy.disabled=not service.can_buy(service.REMOVE)
	buy.name="RemoveAds"

func _card(sku: String,amount: int,index: int) -> void:
	var service=app.mobile
	var y=262+221*index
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
