extends Control
const Commerce=preload("res://scripts/core/commerce.gd")
var app
var selected="assembly"
var premium=false
var catalog: FactoryFactoryScreen

func _ready() -> void:
	size=Vector2(720,1280)
	app.mobile.changed.connect(_changed)
	refresh()

func _changed() -> void:
	if not is_inside_tree(): return
	if premium: refresh()
	elif is_instance_valid(catalog): catalog.refresh()

func show_pack(value: bool) -> void:
	premium=value
	refresh()

func refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	button(app.t("back"),Rect2(32,14,148,108),app.show_home)
	label(app.t("shop"),Rect2(184,14,270,108),32)
	if not premium:
		catalog=FactoryFactoryScreen.new()
		catalog.app=app
		catalog.shop=true
		catalog.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(catalog)
	else:
		FactoryBalance.create(self,false,app.profile.economy.wallet,Rect2(462,28,230,78))
		_pack()
	button(app.t("coins_tab"),Rect2(32,140,284,108),func(): show_pack(false),not premium).tab=true
	button(app.t("supporter"),Rect2(330,140,358,108),func(): show_pack(true),premium).tab=true
	app.call_deferred("dump_layout")

func _pack() -> void:
	var index=0
	for room in Commerce.LOOKS:
		var captured=str(room)
		button(app.t("f_tab_"+room),Rect2(32+222*index,272,212,108),func(): selected=captured;refresh(),selected==room).tab=true
		index+=1
	var preview=FactoryRoomView.new()
	preview.app=app
	preview.room_id=selected
	preview.look_override=Commerce.LOOKS[selected]
	preview.economy=app.profile.economy.duplicate(true)
	preview.economy.rooms=["assembly","showroom","shipping"]
	for id in FactoryEconomy.room(selected).items: preview.economy.equipped[id]=3
	preview.economy.exhibits=["robot","car","rocket"]
	preview.preview_only=true
	preview.position=Vector2(123,398)
	preview.size=Vector2(632,380)
	preview.scale=Vector2.ONE*.75
	add_child(preview)
	label(app.t(Commerce.LOOKS[selected]),Rect2(34,690,652,56),28)
	label(app.t("pack_"+selected),Rect2(34,750,652,80),24)
	label(app.t("supporter_terms"),Rect2(34,836,652,86),24)
	var owned=Commerce.owns(app.profile)
	var status="owned" if owned else app.mobile.store_status
	if not app.mobile.note.is_empty(): status=app.mobile.note
	label(app.t("shop_"+status),Rect2(34,924,652,88),24)
	if owned:
		var open=app.profile.economy.rooms.has(selected)
		var equipped=app.profile.commerce.premium_equipped.get(selected,"")==Commerce.LOOKS[selected]
		var b=button(app.t("premium_locked" if not open else ("premium_remove" if equipped else "premium_apply")),Rect2(32,1024,656,108),func(): app.mobile.equip(selected,not equipped),true)
		b.disabled=not open
	else:
		var b=button(app.t("buy_supporter",[app.mobile.price]) if not app.mobile.price.is_empty() else app.t("no_price"),Rect2(32,1024,656,108),app.mobile.purchase,true)
		b.disabled=app.mobile.store_status!="ready" or app.mobile.price.is_empty() or app.mobile.purchase_busy
	button(app.t("restore_purchases"),Rect2(32,1148,426,108),app.mobile.restore)
	if not app.mobile.receipt_retries.is_empty(): button(app.t("retry_save"),Rect2(470,1148,218,108),app.mobile.retry_save)
	else: button(app.t("more"),Rect2(470,1148,218,108),func(): FactoryMenus.more(app,"shop"))

func label(value: String,rect: Rect2,font_size: int) -> void:
	FactoryPalette.label(self,value,rect,font_size,FactoryPalette.INK,true)

func button(value: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(self,value,rect,action,primary)
