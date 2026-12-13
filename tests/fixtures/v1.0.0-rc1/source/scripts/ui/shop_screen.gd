extends Control
const Commerce=preload("res://scripts/core/commerce.gd")
var app
var selected="assembly"

func _ready() -> void:
	app.mobile.changed.connect(refresh)
	refresh()

func refresh() -> void:
	for child in get_children(): remove_child(child); child.queue_free()
	button(app.t("back"),Rect2(42,24,154,66),app.show_home)
	label(app.t("supporter"),Rect2(44,112,632,70),42)
	label(app.t("supporter_sub"),Rect2(44,196,632,70),27)
	var index=0
	for room in Commerce.LOOKS:
		var captured=str(room)
		button(app.t(Commerce.LOOKS[room]),Rect2(44+216*index,294,200,120),func(): selected=captured;refresh(),selected==room)
		index+=1
	var preview=FactoryRoomView.new()
	preview.app=app
	preview.room_id=selected
	preview.look_override=Commerce.LOOKS[selected]
	preview.economy=app.profile.economy.duplicate(true)
	# A display-only copy: previews neither open rooms nor change ownership.
	preview.economy.rooms=["assembly","showroom","shipping"]
	preview.position=Vector2(44,438)
	preview.size=Vector2(632,380)
	preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(preview)
	label(app.t("supporter_terms"),Rect2(44,846,632,240),25)
	var owned=Commerce.owns(app.profile)
	var status="owned" if owned else app.mobile.store_status
	label(app.t("shop_"+status),Rect2(44,1112,632,120),25)
	if owned:
		var open=app.profile.economy.rooms.has(selected)
		var equipped=app.profile.commerce.premium_equipped.get(selected,"")==Commerce.LOOKS[selected]
		var b=button(app.t("premium_locked" if not open else ("premium_remove" if equipped else "premium_apply")),Rect2(44,1250,632,96),func(): app.mobile.equip(selected,not equipped),true)
		b.disabled=not open
	else:
		var b=button(app.t("buy_supporter",[app.mobile.price]) if not app.mobile.price.is_empty() else app.t("shop_unavailable"),Rect2(44,1250,632,120),app.mobile.purchase,true)
		b.disabled=app.mobile.store_status!="ready" or app.mobile.price.is_empty() or app.mobile.purchase_busy
	button(app.t("restore_purchases"),Rect2(44,1396,632,96),app.mobile.restore)
	if not app.mobile.note.is_empty(): label(app.t("shop_"+app.mobile.note),Rect2(44,1520,632,128),24)
	if not app.mobile.receipt_retries.is_empty(): button(app.t("retry_save"),Rect2(44,1668,632,96),app.mobile.retry_save)
	label(app.t("shop_offline"),Rect2(44,1794,632,132),24)
	if app.mobile.privacy_required: button(app.t("privacy_options"),Rect2(44,1950,632,96),app.mobile.privacy_options)
	var url=str(app.mobile.config.get("privacy_url",""))
	if url.begins_with("https://"): button(app.t("privacy_policy"),Rect2(44,2072,632,96),func(): OS.shell_open(url))
	else: label(app.t("privacy_pending"),Rect2(44,2072,632,120),23)
	FactoryLayout.adapt(self)
	app.call_deferred("dump_layout")

func label(value: String,rect: Rect2,font_size: int) -> void:
	FactoryPalette.label(self,value,rect,font_size,FactoryPalette.INK,true)

func button(value: String,rect: Rect2,action: Callable,primary: bool=false) -> FactoryButton:
	return FactoryButton.create(self,value,rect,action,primary)
