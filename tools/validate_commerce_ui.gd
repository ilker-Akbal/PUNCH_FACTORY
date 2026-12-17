extends SceneTree
const C=preload("res://scripts/core/commerce.gd")
class FaultStore extends SaveStore:
	var fail=false
	func _replace_primary(path: String) -> Error: return ERR_CANT_CREATE if fail else super._replace_primary(path)
class Provider extends RefCounted:
	var finishes=[]
	var shows=[]
	var purchases=0
	var app
	func finish(id: String) -> void:
		assert(C.owns(SaveStore.new(app.store.path).load_profile(app.levels)))
		finishes.append(id)
	func show_rewarded(id: String) -> void: shows.append(id)
	func purchase(_sku: String) -> void: purchases+=1
	func reconcile() -> void: pass
	func restore() -> void: pass
	func load_rewarded() -> void: pass
var checks=0
var failures=[]
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures.append(label);printerr("FAIL ",label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=FaultStore.new(OS.get_environment("TEMP").path_join("pf-commerce-ui-%d.json"%OS.get_process_id()))
	root.add_child(app)
	var mobile=app.mobile
	var provider=Provider.new();provider.app=app
	mobile.native=provider
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://build/test-fixtures/phase7/earned.json"),app.store.path)
	app.profile=app.store.load_profile(app.levels)
	app._commit_profile(app.profile)
	app.continue_game()
	var before=app.profile.duplicate(true)
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	expect(app.current_screen=="pause" and app.profile==before,"Repeated native back in one gesture keeps campaign pause and full profile")
	for status in ["pending","cancelled","invalid_purchase","verification_unavailable","unavailable"]:
		mobile._native_event(JSON.stringify({"kind":"purchase","status":status}))
		expect(app.profile==before and provider.finishes.is_empty(),"No grant/finish for "+status)
	var sku=FactoryPacks.catalog().keys()[0]
	mobile.store_status="ready";mobile.prices[sku]="STORE FIXTURE PRICE";mobile.purchase_busy=false
	mobile.purchase(sku);mobile.purchase(sku)
	mobile._native_event(JSON.stringify({"kind":"purchase","status":"cancelled"}))
	expect(provider.purchases==1,"Double-tap purchase starts one provider flow")
	var receipt={"platform":"android","id":"verified-ui-provider-01","product":C.product_id(),"bundle":"com.ilkerakbal.punchfactory","proof":"AUTOMATIC_PROVIDER_NOT_REAL_SANDBOX","revoked":false}
	app.store.fail=true
	mobile._native_event(JSON.stringify({"kind":"receipt","status":"verified","receipt":receipt}))
	expect(not C.owns(app.profile) and provider.finishes.is_empty() and mobile.receipt_retries.size()==1,"Save failure keeps receipt unacknowledged and retryable")
	app.store.fail=false;mobile.retry_save()
	expect(C.owns(app.profile) and provider.finishes==[receipt.id],"Retry persists full profile before provider finish")
	mobile._native_event(JSON.stringify({"kind":"restore","status":"unavailable"}))
	expect(C.owns(app.profile),"Network error does not revoke")
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://build/test-fixtures/phase7/daily-complete.json"),app.store.path)
	app.profile=app.store.load_profile(app.levels)
	app._commit_profile(app.profile)
	mobile.ad_status="ready"
	app.show_home()
	mobile.watch("2026-12-12")
	expect(provider.shows.is_empty(),"No rewarded show outside completed Daily result")
	app.mode_controller.selected="daily"
	app.mode_controller.show_result()
	for language in ["tr","en"]:
		for large in [false,true]:
			app.profile.settings.merge({"language":language,"text_size":"large" if large else "normal","high_contrast":large},true)
			app._apply_settings()
			app.mode_controller.show_result()
			await process_frame;await process_frame
			var daily_controls=[];FactoryLayout.collect(app.page,daily_controls)
			for c in daily_controls:
				if c.has("caption"): expect(c.caption_fits,"Daily result caption fits "+language+str(large)+": "+str(c.caption))
				elif c.get("kind")=="label" and c.text in [app.t("ad_note"),app.t("ad_offer")]:
					expect(c.text_fits,"Daily bonus label fits "+language+str(large)+": "+str(c.text))
	var wallet=app.profile.economy.wallet
	mobile.watch("2026-12-11")
	expect(provider.shows.is_empty(),"Wrong series date cannot open ad")
	mobile.watch("2026-12-12")
	mobile._native_event(JSON.stringify({"kind":"ad","status":"unavailable"}))
	expect(app.profile.economy.wallet==wallet and not mobile.ad_busy and not mobile.overlay,"Provider no-fill/network failure preserves base reward and releases overlay")
	provider.shows.clear()
	mobile.ad_status="ready"
	mobile.watch("2026-12-12");mobile.watch("2026-12-12")
	expect(provider.shows.size()==1 and app.profile.economy.wallet==wallet,"Ad double-tap sends one show and no early reward")
	var id=str(provider.shows[0])
	mobile._native_event(JSON.stringify({"kind":"ad","status":"open","id":id}))
	mobile._native_event(JSON.stringify({"kind":"ad","status":"closed","id":id}))
	expect(app.profile.economy.wallet==wallet and not mobile.overlay,"Open/close grants nothing and restores input overlay")
	app.store.fail=true
	mobile._native_event(JSON.stringify({"kind":"ad","status":"earned","id":id}))
	expect(app.profile.economy.wallet==wallet and mobile.earned_retry==id,"Earned callback save failure retained in memory for retry")
	app.store.fail=false;mobile.retry_save()
	mobile._native_event(JSON.stringify({"kind":"ad","status":"earned","id":id}))
	expect(app.profile.economy.wallet==wallet+50,"Late earned/duplicate callbacks grant exactly once")
	# These provider fixtures live only in tools/, excluded from every player export.
	mobile.native=null;mobile.prices.clear();mobile.store_status="unavailable";mobile.note=""
	for language in ["tr","en"]:
		for large in [false,true]:
			app.profile.settings.merge({"language":language,"text_size":"large" if large else "normal","high_contrast":large,"sound":false,"haptics":false},true)
			app._apply_settings()
			for owned in [false,true]:
				app.profile.commerce.receipts={"android:"+receipt.id:receipt} if owned else {}
				app.show_customize()
				app.page.get_child(0)._tab("supporter")
				await process_frame;await process_frame
				var controls=[];FactoryLayout.collect(app.page,controls)
				for c in controls:
					if c.has("caption"): expect(c.caption_fits,"Store caption fits "+language+str(large)+": "+str(c.caption))
	app.queue_free();await process_frame
	var f=FileAccess.open("res://build/test-results/commerce-ui.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":checks,"failures":failures,"result":"PASS" if failures.is_empty() else "FAIL","provider":"automatic isolated provider, not native SDK/sandbox"},"\t"))
	print("COMMERCE UI ",checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
