class_name FactoryMobileServices
extends Node
signal changed
const Commerce=preload("res://scripts/core/commerce.gd")
var app
var native
var config: Dictionary
var price=""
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
	config.product_id=Commerce.product_id("ios" if OS.get_name()=="iOS" else "android")
	if OS.get_name()=="Android" and Engine.has_singleton("PunchFactoryMobile"):
		native=Engine.get_singleton("PunchFactoryMobile")
	elif OS.get_name()=="iOS" and ClassDB.class_exists("PunchFactoryMobile"):
		native=ClassDB.instantiate("PunchFactoryMobile")
	if native!=null:
		store_status="loading"
		native.mobile_event.connect(_native_event,CONNECT_DEFERRED)
		native.start(JSON.stringify(config))

func resume() -> void:
	if native!=null: native.reconcile()

func purchase() -> void:
	if native==null or store_status!="ready" or price.is_empty() or purchase_busy or Commerce.owns(app.profile): return
	purchase_busy=true
	_set_overlay(true)
	note="purchase_starting"
	changed.emit()
	native.purchase()

func restore() -> void:
	if native==null: note="unavailable"; changed.emit(); return
	note="restoring"
	changed.emit()
	native.restore()

func privacy_options() -> void:
	if native!=null: native.privacy_options()

func load_ad() -> void:
	if native==null or ad_busy: return
	ad_status="loading"
	changed.emit()
	native.load_rewarded()

func watch(day: String) -> void:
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
	var bundle=str(config.android_package if receipt.get("platform")=="android" else config.ios_bundle)
	if bundle.is_empty() or receipt.get("bundle")!=bundle or not Commerce.valid_receipt(receipt):
		note="invalid_purchase"
		return
	if not _commit(Commerce.receipt(app.profile,receipt)):
		receipt_retries[receipt.id]=receipt
		return
	receipt_retries.erase(receipt.id)
	note="owned" if Commerce.owns(app.profile) else "revoked"
	# This is the only acknowledgement/finish call: the full profile is durable.
	if native!=null: native.finish(str(receipt.id))

func _native_event(encoded: String) -> void:
	var event=JSON.parse_string(encoded)
	if not event is Dictionary: return
	var status=str(event.get("status","unavailable"))
	if OS.is_debug_build(): print("PF_MOBILE:",JSON.stringify({"kind":event.get("kind",""),"status":status,"code":event.get("code"),"can_request_ads":event.get("can_request_ads"),"privacy_required":event.get("privacy_required")}))
	match str(event.get("kind","")):
		"store":
			store_status=status
			price=str(event.get("price",""))
		"receipt":
			purchase_busy=false
			_set_overlay(false)
			if status=="verified" and event.get("receipt") is Dictionary: _save_receipt(event.receipt)
		"purchase":
			purchase_busy=status=="pending"
			_set_overlay(false)
			note=status
		"restore":
			if not receipt_retries.is_empty(): note="save_failed"
			elif note=="restoring" or status!="complete": note="restore_unavailable" if status=="unavailable" else status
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
