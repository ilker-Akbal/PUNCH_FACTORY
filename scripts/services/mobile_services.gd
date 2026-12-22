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
var store_channel="standard"
var store_environment="unchecked"
var note=""
var ad_status="unavailable"
var privacy_required=false
var overlay=false
var ad_busy=false
var active_operation=""
var earned_retry=""
var receipt_retries: Dictionary={}
var purchase_busy=false
var sdk_started=false
var distribution_pending=false
var review_selected=false
const PRODUCTION_API="https://punch-factory-production.ilkerakbal2.workers.dev/v1/"
const REVIEW_API="https://punch-factory-sandbox.ilkerakbal2.workers.dev/v1/"
const REMOVE="com.ilkerakbal.punchfactory.remove_ads"
var removed=false
var ownership_known=false
var payments_allowed=true
var store_deadline=0
var retry_at=0
var restoring=false
var restore_deadline=0
var shield: ColorRect

func _ready() -> void:
	config=JSON.parse_string(FileAccess.get_file_as_string("res://data/mobile_services.json"))
	config.remove_id=REMOVE
	config.pack_ids=FactoryPacks.catalog().keys()
	config.product_id=Commerce.product_id("ios" if OS.get_name()=="iOS" else "android")
	# The local pilot has no live commerce or ads.
	if app.store.release_city:
		store_channel=channel_for(OS.get_name(),OS.has_feature("ios_sandbox_iap"),OS.has_feature("ios_production_iap"))
		config.ios_store=store_channel
		distribution_pending=store_channel=="production" and OS.has_feature("store_distribution")
		privacy=preload("res://scripts/services/privacy.gd").new()
		privacy.setup(self)
		add_child(privacy)
	elif TrackPilot.enabled() or CircuitBook.enabled() or (app and CircuitBook.present(app.profile)): return
	if OS.get_name()=="Android" and Engine.has_singleton("PunchFactoryMobile"):
		native=Engine.get_singleton("PunchFactoryMobile")
	elif OS.get_name()=="iOS" and ClassDB.class_exists("PunchFactoryMobile"):
		native=ClassDB.instantiate("PunchFactoryMobile")
	if native!=null:
		native.mobile_event.connect(_native_event,CONNECT_DEFERRED)
		if distribution_pending:native.action(JSON.stringify({"action":"resolve_store","data":{}}))
		elif privacy:privacy.call_deferred("begin")
		else:start_services()
	elif needs_environment():
		store_environment="failed"

func start_services():
	if distribution_pending or sdk_started or native==null or (privacy and (not privacy.active or not privacy.adult())):return
	sdk_started=true
	store_deadline=Time.get_ticks_msec()+22000
	store_status="loading"
	config.adult_allowed=privacy==null or privacy.adult()
	native.start(JSON.stringify(config))

# A store binary can be run in Apple's review sandbox. Select the route
# once, before enabling sign-in or acknowledging any transactions.
func select_distribution(channel:String)->bool:
	if not distribution_pending or store_channel!="production" or not privacy.local_guest():return false
	if config.get("environment")!="distribution" or config.get("api")!=PRODUCTION_API or config.get("review_api")!=REVIEW_API:return false
	if config.get("live_traffic")!=false or config.get("tracking")!=false or not pending.is_empty() or purchase_busy:return false
	if channel=="sandbox":
		if app.current_screen not in ["home","shop","account","opening","age"] or app.store.sandbox_source!=null:return false
		var isolated=app.store.sandbox_copy("user://testflight/sandbox-v1.json" if OS.get_name()=="iOS" else app.store.path.get_base_dir().path_join("app-review/sandbox-v1.json"))
		var snapshot=isolated.load_profile(app.levels)
		if isolated.sandbox_blocked:return false
		privacy.change_store(isolated,snapshot)
		review_selected=true
		store_channel="sandbox"
		config.ios_store="sandbox"
		config.api=REVIEW_API
	elif channel!="production":return false
	distribution_pending=false
	privacy.remote.configure(config.api,privacy.reply)
	privacy.next_recovery=Time.get_ticks_msec()+1000
	if app.current_screen=="account":privacy.account()
	if app.current_screen=="home" and review_selected:app.show_home()
	if app.current_screen=="shop" and review_selected:app.show_shop()
	return true

func sandbox_cloud()->bool:
	if review_selected:
		return store_channel=="sandbox" and config.get("api")==REVIEW_API and not config.live_traffic and not config.tracking
	if not OS.has_feature("verified_sandbox_cloud") or not OS.has_feature("ios_sandbox_iap"):return false
	if config.get("accounts")!=true or config.get("apple_oauth")!=true or config.get("ios_store")!="sandbox":return false
	if config.get("live_traffic")!=false or config.get("tracking")!=false or config.get("environment")!="official_test_ads":return false
	var pattern=RegEx.new()
	pattern.compile("^https://punch-factory-sandbox[.][a-z0-9-]+[.]workers[.]dev/v1/$")
	return config.get("api") is String and pattern.search(config.api)!=null

func channel_for(platform:String, sandbox_build:bool, production_build:bool) -> String:
	if platform!="iOS":
		return "standard" if platform=="Android" and not OS.has_feature("store_catalog_only") and not sandbox_build else "catalog"
	if sandbox_build==production_build or config.get("ios_bundle")!=FactoryPacks.BUNDLE:
		return "catalog"
	if sandbox_build and config.get("ios_store")=="sandbox" and app.store.sandbox_source!=null \
			and (sandbox_cloud() or (config.get("accounts")==false and config.get("apple_oauth")==false and config.get("api")=="")):
		return "sandbox"
	if production_build and config.get("ios_store")=="production" and app.store.sandbox_source==null:
		return "production"
	return "catalog"

func needs_environment() -> bool:
	return store_channel in ["sandbox","production"]

func resume() -> void:
	if native==null or distribution_pending or (privacy and not privacy.adult()):return
	store_deadline=Time.get_ticks_msec()+22000
	if needs_environment():
		store_environment="checking"
		store_status="loading"
		prices.clear()
		changed.emit()
	native.reconcile()

# Only coarse stable categories, never transaction IDs, receipts, handles or prices.
func purchase_reason(sku:String)->String:
	if native==null or store_channel=="catalog":return "catalog"
	if distribution_pending:return "route"
	if needs_environment() and (privacy==null or store_environment!="verified"):return "environment"
	if not payments_allowed:return "restricted"
	if sku==REMOVE:
		if removed:return "owned"
		if not ownership_known:return "ownership"
	elif not FactoryPacks.catalog().has(sku):return "product"
	if privacy:
		var reason=privacy.purchase_reason()
		if reason!="":return reason
	if store_status!="ready":return "loading" if store_status=="loading" else "store"
	if not prices.get(sku) is String or prices[sku].strip_edges().is_empty():return "price"
	if not pending.is_empty():return "pending"
	if purchase_busy or restoring:return "payment"
	if overlay or ad_busy:return "overlay"
	if not receipt_retries.is_empty():return "storage"
	return ""

func can_buy(sku: String) -> bool:
	return purchase_reason(sku).is_empty()

func diagnoses()->Dictionary:
	var values={}
	for item in FactoryPacks.catalog().keys()+[REMOVE]:
		values[item]=purchase_reason(item)
	return values

func apply_ownership(owned:bool,verified:bool):
	# Cached positive ownership suppresses ads only. Never sell twice or
	# turn a missing/failed refresh into a revocation.
	if verified or owned:removed=owned
	ownership_known=verified
	if privacy and (removed or not verified):privacy.cancel_automatic()
	if verified:pending.erase(REMOVE)
	changed.emit()
	if verified and not owned and privacy:privacy.call_deferred("place",privacy.generation)

func automatic_allowed()->bool:
	return ownership_known and not removed

func _process(_dt):
	var now=Time.get_ticks_msec()
	if store_deadline and now>=store_deadline:
		store_deadline=0
		if store_status=="loading" or store_environment=="checking":
			if store_environment=="checking":store_environment="failed"
			store_status="unavailable"
			retry_at=now+15000
			changed.emit()
	if restore_deadline and now>=restore_deadline:
		restore_deadline=0
		restoring=false
		note="restore_unavailable"
		changed.emit()
	if retry_at and now>=retry_at and not purchase_busy and not overlay and privacy and privacy.active:
		retry_at=0
		resume()

func purchase(sku: String) -> void:
	if not can_buy(sku): return
	if needs_environment() and not privacy.native_call("authorize_purchase",{"product":sku,"audience":app.profile.audience.group,"guest":privacy.local_guest()}):
		return
	if privacy:privacy.purchase_cooldown()
	purchase_busy=true
	active_sku=sku
	_set_overlay(true)
	note="purchase_starting"
	changed.emit()
	native.purchase(sku)

func refresh_store() -> void:
	if native==null or purchase_busy: return
	note=""
	if not needs_environment():
		store_status="loading"
		prices.clear()
		changed.emit()
	resume()

func restore() -> void:
	if privacy and (not privacy.adult() or not privacy.active):return
	if native==null or restoring or purchase_busy or distribution_pending or overlay: return
	restoring=true
	restore_deadline=Time.get_ticks_msec()+45000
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
	if privacy and not privacy.adult():return
	var platform=receipt.get("platform")
	var bundle=str(config.android_package if platform=="android" else config.ios_bundle)
	if (OS.get_name() in ["Android","iOS"] and platform!=OS.get_name().to_lower()) or bundle!=FactoryPacks.BUNDLE or receipt.get("bundle")!=bundle:
		note="invalid_purchase"
		return
	var pack=FactoryPacks.valid(receipt)
	var permanent=receipt.get("product")==REMOVE and receipt.get("kind")=="permanent" and receipt.get("quantity")==1 and receipt.get("revoked") is bool and receipt.get("id") is String and not receipt.id.is_empty()
	# A verified recovery may arrive without a live price or a new order.
	# It still needs matching signed app and transaction environments.
	if platform=="ios" and not needs_environment() and (store_channel=="catalog" or receipt.has("environment")):
		note="invalid_purchase"
		return
	if needs_environment():
		if platform!="ios" or receipt.get("app_bundle")!=FactoryPacks.BUNDLE \
				or receipt.get("app_environment")!=store_channel or receipt.get("environment")!=store_channel \
				or (pack and receipt.get("ownership")!="purchased"):
			note="invalid_purchase"
			return
		if not permanent and store_channel=="sandbox" and (privacy==null or not privacy.sandbox_owner(receipt.get("account"))):
			note="invalid_purchase"
			return
	if permanent:
		if store_channel=="catalog" or (platform=="ios" and (not needs_environment() or receipt.get("ownership")!="purchased" or not receipt.id.is_valid_int())):return
		var proof=app.profile.duplicate(true)
		# Durable delivery marker, never used to authorize an entitlement.
		proof.commerce.ad_delivery={"ref":FactoryPacks.identity(platform,receipt.id),"revoked":receipt.revoked}
		if not _commit({"ok":true,"profile":proof,"event":{},"changed":true}) or not app.store.confirm_delivery(app.profile):
			note="save_failed"
			receipt_retries[FactoryPacks.identity(platform,receipt.id)]=receipt
			return
		receipt_retries.erase(FactoryPacks.identity(platform,receipt.id))
		pending.erase(REMOVE)
		if not receipt.revoked:apply_ownership(true,true)
		elif platform=="ios" and removed:apply_ownership(true,false)
		if privacy and platform=="ios" and receipt.get("account","")!="" and receipt.account==privacy.user:
			privacy.deliver_owned(receipt)
		else:native.finish(receipt.id)
		note="revoked" if receipt.revoked else "owned"
		return
	if not pack and (receipt.get("kind","legacy")!="legacy" or not Commerce.valid_receipt(receipt)):
		note="invalid_purchase"
		return
	if pack and str(receipt.get("account","")).is_empty() and privacy and not privacy.local_guest():return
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
		FactoryBalance.refresh(app)
	else:
		note="owned" if Commerce.owns(app.profile) else "revoked"
	# Acknowledge only after the primary and recovery copy both verify.
	if native!=null: native.finish(str(receipt.id))

func _close_purchase(sku: String) -> void:
	if purchase_busy and (sku.is_empty() or sku==active_sku):
		if privacy:privacy.purchase_cooldown()
		purchase_busy=false
		active_sku=""
		_set_overlay(false)

func _native_event(encoded: String) -> void:
	var parser=JSON.new()
	if parser.parse(encoded)!=OK:return
	var event=parser.data
	if not event is Dictionary: return
	var status=str(event.get("status","unavailable"))
	if OS.is_debug_build() and event.get("kind") in ["consent","ads","banner","interstitial","ad"] and status in ["ready","failed","initialized","unavailable","open","closed","earned","error"]:
		print("PF_MOBILE ",event.kind," ",status)
	if privacy and privacy.handle(event):return
	match str(event.get("kind","")):
		"route":
			if not distribution_pending:return
			if status in ["verified","offline"] and event.get("bundle")==FactoryPacks.BUNDLE and select_distribution(event.get("environment","")):
				app.finish_opening()
				privacy.begin()
			else:app.retry_opening()
			return
		"ownership":
			if not distribution_pending and event.get("product")==REMOVE and event.get("owned") is bool and (not needs_environment() or event.get("environment")==store_channel):
				apply_ownership(event.owned,status=="verified")
			return
		"store_environment":
			if not needs_environment():return
			payments_allowed=event.get("payments",true)==true
			store_environment="checking" if status=="checking" else "failed"
			if status=="verified" and event.get("bundle")==FactoryPacks.BUNDLE and distribution_pending:
				if not select_distribution(str(event.get("environment",""))):
					changed.emit()
					return
				if review_selected:call_deferred("resume")
			if status=="verified" and event.get("environment")==store_channel and event.get("bundle")==FactoryPacks.BUNDLE:
				store_environment="verified"
				if store_channel=="production":privacy.refresh_guest_policy()
				if privacy:privacy.services_verified()
			elif store_environment=="failed":retry_at=Time.get_ticks_msec()+15000
		"store":
			store_queries+=1
			query_result=str(event.get("query",""))
			prices.clear()
			if status=="ready" and event.get("prices") is Dictionary:
				for sku in FactoryPacks.catalog().keys()+[REMOVE]:
					var value=event.prices.get(sku)
					if value is String and not value.strip_edges().is_empty(): prices[sku]=value
			store_status="unavailable" if status=="ready" and prices.is_empty() else status
			if store_status!="ready" or prices.size()<7:retry_at=Time.get_ticks_msec()+30000
			else:retry_at=0
		"receipt":
			if distribution_pending:return
			var receipt=event.get("receipt")
			var expected=str(event.get("requested",""))
			if not needs_environment() or not expected.is_empty():
				_close_purchase(expected if not expected.is_empty() else str(receipt.get("product","") if receipt is Dictionary else ""))
			if status!="verified" or not receipt is Dictionary:
				note="unverified"
			elif not expected.is_empty() and receipt.get("product")!=expected:
				note="invalid_purchase"
			else: _save_receipt(receipt)
		"purchase":
			var sku=str(event.get("product",active_sku))
			if status=="pending" and (FactoryPacks.catalog().has(sku) or sku==REMOVE): pending[sku]=true
			elif status=="cancelled": pending.erase(sku)
			_close_purchase(sku)
			note=status
		"restore":
			restoring=false
			restore_deadline=0
			if event.get("pending") is Array:
				pending.clear()
				for sku in event.pending:
					if FactoryPacks.catalog().has(sku) or sku==REMOVE: pending[sku]=true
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
