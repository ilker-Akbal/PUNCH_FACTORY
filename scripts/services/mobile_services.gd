class_name FactoryMobileServices
extends Node
signal changed
const Commerce=preload("res://scripts/core/commerce.gd")
var app
var native
var privacy
var config: Dictionary
var prices: Dictionary={}
var pending: Dictionary={}
var active_sku=""
var store_queries=0
var query_result=""
var store_status="unavailable"
var note=""
var ad_status="unavailable"
var privacy_required=false
var overlay=false
var ad_busy=false
var active_operation=""
var earned_retry=""
var receipt_retries: Dictionary={}
var purchase_busy=false
var shield: ColorRect

func _ready() -> void:
	config=JSON.parse_string(FileAccess.get_file_as_string("res://data/mobile_services.json"))
	config.pack_ids=FactoryPacks.catalog().keys()
	config.product_id=Commerce.product_id("ios" if OS.get_name()=="iOS" else "android")
	# The local pilot has no live commerce or ads.
	if app.store.release_city:
		privacy=preload("res://scripts/services/privacy.gd").new()
		privacy.setup(self)
		add_child(privacy)
	elif TrackPilot.enabled() or CircuitBook.enabled() or (app and CircuitBook.present(app.profile)): return
	if OS.get_name()=="Android" and Engine.has_singleton("PunchFactoryMobile"):
		native=Engine.get_singleton("PunchFactoryMobile")
	elif OS.get_name()=="iOS" and ClassDB.class_exists("PunchFactoryMobile"):
		native=ClassDB.instantiate("PunchFactoryMobile")
	if native!=null:
		store_status="loading"
		native.mobile_event.connect(_native_event,CONNECT_DEFERRED)
		native.start(JSON.stringify(config))
		if privacy:privacy.call_deferred("begin")

func resume() -> void:
	if native!=null: native.reconcile()

func can_buy(sku: String) -> bool:
	return (privacy==null or privacy.allow_purchase()) and native!=null and store_status=="ready" and prices.has(sku) and FactoryPacks.catalog().has(sku) \
		and not pending.has(sku) and not purchase_busy and receipt_retries.is_empty()

func purchase(sku: String) -> void:
	if not can_buy(sku): return
	purchase_busy=true
	active_sku=sku
	_set_overlay(true)
	note="purchase_starting"
	changed.emit()
	native.purchase(sku)

func refresh_store() -> void:
	if native==null or purchase_busy: return
	store_status="loading"
	prices.clear()
	note=""
	changed.emit()
	resume()

func restore() -> void:
	if native==null: note="unavailable"; changed.emit(); return
	note="restoring"
	changed.emit()
	native.restore()

func privacy_options() -> void:
	if privacy:
		if not privacy.adult() or not privacy_required:return
		privacy.suspend_ads()
	if native!=null: native.privacy_options()

func load_ad() -> void:
	if privacy:return
	if native==null or ad_busy: return
	ad_status="loading"
	changed.emit()
	native.load_rewarded()

func watch(day: String) -> void:
	if privacy:return
	if native==null or ad_busy or ad_status!="ready" or not earned_retry.is_empty(): return
	if app.current_screen!="mode_result" or app.mode_controller.selected!="daily": return
	var daily: Dictionary=app.profile.modes.daily
	if daily.get("status")!="COMPLETE" or daily.get("day")!=day: return
	var id=Crypto.new().generate_random_bytes(24).hex_encode()
	if not _commit(Commerce.request_ad(app.profile,day,id)): return
	active_operation=id
	ad_busy=true
	ad_status="showing"
	_set_overlay(true)
	changed.emit()
	native.show_rewarded(id)

func equip(room: String,enabled: bool) -> void:
	_commit(Commerce.equip(app.profile,room,enabled))
	changed.emit()

func retry_save() -> void:
	if not earned_retry.is_empty():
		if _commit(Commerce.earned_ad(app.profile,earned_retry)):
			earned_retry=""
			note="reward_saved"
	for receipt in receipt_retries.values().duplicate(true): _save_receipt(receipt)
	changed.emit()

func _commit(result: Dictionary) -> bool:
	var committed=app.transactions.commerce(app.profile,result)
	if not committed.ok:
		note=str(committed.error)
		changed.emit()
		return false
	app.profile=committed.profile
	return true

func _save_receipt(receipt: Dictionary) -> void:
	var platform=receipt.get("platform")
	var bundle=str(config.android_package if platform=="android" else config.ios_bundle)
	if (OS.get_name() in ["Android","iOS"] and platform!=OS.get_name().to_lower()) or bundle!=FactoryPacks.BUNDLE or receipt.get("bundle")!=bundle:
		note="invalid_purchase"
		return
	var pack=FactoryPacks.valid(receipt)
	if not pack and (receipt.get("kind","legacy")!="legacy" or not Commerce.valid_receipt(receipt)):
		note="invalid_purchase"
		return
	if pack and not str(receipt.get("account","")).is_empty():
		# A tagged transaction can never fall through into a guest's local balance.
		if privacy:privacy.deliver_owned(receipt)
		return
	var key=FactoryPacks.identity(platform,receipt.id)
	var result=FactoryPacks.deliver(app.profile,receipt) if pack else Commerce.receipt(app.profile,receipt)
	if not result.ok:
		note="invalid_purchase"
		return
	if not _commit(result) or not app.store.confirm_delivery(app.profile):
		receipt_retries[key]=receipt
		note="save_failed"
		return
	receipt_retries.erase(key)
	if pack:
		pending.erase(receipt.product)
		note=result.event.status
		for chip in get_tree().get_nodes_in_group("balances"):
			chip.amount.text=str(app.profile.assists.wallet if chip.diamond else app.profile.economy.wallet)
	else:
		note="owned" if Commerce.owns(app.profile) else "revoked"
	# Acknowledge only after the primary and recovery copy both verify.
	if native!=null: native.finish(str(receipt.id))

func _close_purchase(sku: String) -> void:
	if purchase_busy and (sku.is_empty() or sku==active_sku):
		purchase_busy=false
		active_sku=""
		_set_overlay(false)

func _native_event(encoded: String) -> void:
	var event=JSON.parse_string(encoded)
	if not event is Dictionary: return
	var status=str(event.get("status","unavailable"))
	if OS.is_debug_build(): print("PF_MOBILE:",JSON.stringify({"kind":event.get("kind",""),"status":status,"can_request_ads":event.get("can_request_ads"),"privacy_required":event.get("privacy_required")}))
	if privacy and privacy.handle(event):return
	match str(event.get("kind","")):
		"store":
			store_queries+=1
			query_result=str(event.get("query",""))
			prices.clear()
			if status=="ready" and event.get("prices") is Dictionary:
				for sku in FactoryPacks.catalog():
					var value=event.prices.get(sku)
					if value is String and not value.strip_edges().is_empty(): prices[sku]=value
			store_status="unavailable" if status=="ready" and prices.is_empty() else status
		"receipt":
			var receipt=event.get("receipt")
			var expected=str(event.get("requested",""))
			_close_purchase(expected if not expected.is_empty() else str(receipt.get("product","") if receipt is Dictionary else ""))
			if status!="verified" or not receipt is Dictionary:
				note="unverified"
			elif not expected.is_empty() and receipt.get("product")!=expected:
				note="invalid_purchase"
			else: _save_receipt(receipt)
		"purchase":
			var sku=str(event.get("product",active_sku))
			if status=="pending" and FactoryPacks.catalog().has(sku): pending[sku]=true
			elif status=="cancelled": pending.erase(sku)
			_close_purchase(sku)
			note=status
		"restore":
			if event.get("pending") is Array:
				pending.clear()
				for sku in event.pending:
					if FactoryPacks.catalog().has(sku): pending[sku]=true
				if pending.is_empty() and note=="pending": note=""
			if not receipt_retries.is_empty(): note="save_failed"
			elif note=="restoring": note="restore_unavailable" if status=="unavailable" else status
		"finish":
			if status=="retry": note="finish_retry"
		"consent": privacy_required=bool(event.get("privacy_required",false))
		"overlay": _set_overlay(status=="open")
		"ad":
			if status=="earned":
				var id=str(event.get("id",""))
				if not id.is_empty() and id==active_operation:
					earned_retry=id
					if _commit(Commerce.earned_ad(app.profile,id)):
						earned_retry=""
						note="reward_saved"
			elif status in ["closed","unavailable"]:
				ad_busy=false
				ad_status="unavailable"
				_set_overlay(false)
			elif status=="open": _set_overlay(true)
			elif status=="ready": ad_status="ready"
	changed.emit()

func _set_overlay(value: bool) -> void:
	overlay=value
	if value and not is_instance_valid(shield) and is_instance_valid(app.canvas):
		shield=ColorRect.new()
		shield.color=Color(0,0,0,.65)
		shield.size=Vector2(720,1280)
		shield.z_index=110
		app.canvas.add_child(shield)
	if is_instance_valid(shield): shield.visible=value
	if is_instance_valid(app.game): app.game.cancel_interaction()
	if is_instance_valid(app.sound): app.sound.suspend(value or app.current_screen in ["pause","mode_pause","settings"])
