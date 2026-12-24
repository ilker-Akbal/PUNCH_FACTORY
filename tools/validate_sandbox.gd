extends SceneTree
## Exercise the shipped screens, transactions and files. Only the native
## and network boundaries are synthetic. Neither a StoreKit dialog nor an advertising SDK is reachable.
const BUNDLE="com.ilkerakbal.punchfactory"
const COIN=BUNDLE+".coins_500"
const GEM=BUNDLE+".diamonds_10"
const PRODUCTS={
	"coins":[COIN,BUNDLE+".coins_1500",BUNDLE+".coins_4500"],
	"diamonds":[GEM,BUNDLE+".diamonds_30",BUNDLE+".diamonds_80"]
}

class FaultStore extends SaveStore:
	var reject_write=false
	var reject_mirror=false
	func _replace_primary(temp:String) -> Error:
		return ERR_CANT_CREATE if reject_write else super._replace_primary(temp)
	func confirm_delivery(profile:Dictionary) -> bool:
		return not reject_mirror and super.confirm_delivery(profile)

class TestCloud extends "res://scripts/services/cloud_client.gd":
	var calls=[]
	var offline=false
	var status_result={}
	var delete_fields=[]
	func deletion_status(receipt:String,callback:Callable):
		calls.append(["delete-status",token.is_empty() and receipt.length()==64])
		callback.call("delete-status",not offline,status_result)
		return not offline
	func send(path:String,data:Dictionary):
		if offline:return false
		if path=="delete":delete_fields=data.keys()
		calls.append([path,data.get("code","")!=""])
		return true
	func check_policy(_callback:Callable):return false
	func test_units(_callback:Callable):return false

class Provider extends RefCounted:
	var app
	var refreshes=0
	var restores=0
	func restore():restores+=1
	var orders=[]
	var approvals=[]
	var finishes=[]
	var forbidden=0
	var deletion_provider=""
	var early=false
	var starts=[]
	var placements=[]
	func start(raw):starts.append(JSON.parse_string(raw).get("adult_allowed"))
	func reconcile():refreshes+=1
	func action(raw):
		var cmd=JSON.parse_string(raw)
		if cmd.action in ["show","banner"]:placements.append(cmd.data)
		if cmd.action=="authorize_purchase":
			approvals.append([cmd.data.product,cmd.data.audience,cmd.data.guest])
		elif cmd.action=="auth" and cmd.data.operation=="delete":
			forbidden+=1
			deletion_provider=cmd.data.provider
		elif cmd.action in ["auth","consent","prepare","banner","reward","show","interstitial"]:
			forbidden+=1
	func purchase(sku):orders.append(sku)
	func finish(id):
		# Observe both files without repairing either one.
		var key=FactoryPacks.identity("ios",id)
		for file in [app.store.path,app.store.path+".bak"]:
			var p=app.store._read_usable_document(file)
			if p!=app.profile or (not p.get("commerce",{}).get("purchases",{}).has(key) and p.get("commerce",{}).get("ad_delivery",{}).get("ref")!=key):early=true
		finishes.append(id)

var checks=0
var failures=0
var folder="user://sandbox-check-%d-%d/"%[OS.get_process_id(),Time.get_ticks_usec()]
var app
var mobile
var privacy
var source
var fake=Provider.new()
var shop
var prices={}
var levels
var seed
var hashes

func _initialize():call_deferred("run")
func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",what)

func tap(button):
	for down in [true,false]:
		var e=InputEventScreenTouch.new()
		e.position=button.size/2
		e.index=0
		e.pressed=down
		button.gui_input.emit(e)

func event(kind,status,fields={}):
	mobile._native_event(JSON.stringify(fields.merged({"kind":kind,"status":status})))

func environment(state="verified",channel="sandbox",bundle=BUNDLE):
	event("store_environment",state,{"environment":channel,"bundle":bundle})

func catalog(items):
	event("store","ready",{"prices":items,"query":"returned"})

func receipt(sku,id):
	return {"platform":"ios","bundle":BUNDLE,"app_bundle":BUNDLE,"kind":"consumable","product":sku,
		"quantity":1,"id":str(id),"proof":"test-only","revoked":false,"account":"","ownership":"purchased",
		"environment":"sandbox","app_environment":"sandbox"}

func deliver(r,requested="",status="verified"):
	event("receipt",status,{"receipt":r,"requested":requested})

func files(store):
	return [FileAccess.get_sha256(store.path),FileAccess.get_sha256(store.path+".bak")]

func prepare():
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	source=SaveStore.new(folder+"guest.json",false,false,false,true)
	var p=source.load_profile(levels)
	for n in range(1,4):p=FactoryEconomy.completion(p,n,levels).profile
	p.ad_progress=AdPolicy.initial(p.completed)
	p.audience.group="adult"
	p.lessons[CityDiscovery.MIXED]=true
	FactoryAssists.sync(p,levels)
	var first=ProfileTransactions.new(source,levels).build_circuit(p,CircuitBook.quote(p.economy))
	check(first.ok and first.profile.economy.wallet==0,"zero balance after one city purchase")
	seed=source.load_profile(levels)
	hashes=files(source)
	check(hashes[0]!="" and hashes[0]==hashes[1],"guest and recovery copies exist")
	for skus in PRODUCTS.values():
		for sku in skus:prices[sku]="fixture price"

func launch(filename="test.json"):
	app=load("res://scenes/main.tscn").instantiate()
	var slot=FaultStore.new(folder+filename,false,false,false,true)
	slot.sandbox_source=source
	app.store=slot
	root.add_child(app)
	app.set_process(false)
	mobile=app.mobile
	privacy=mobile.privacy
	fake.app=app
	mobile.native=fake
	check(mobile.store_channel=="catalog","desktop defaults closed")
	mobile.config.ios_store="sandbox"
	mobile.store_channel=mobile.channel_for("iOS",OS.has_feature("ios_sandbox_iap"),OS.has_feature("ios_production_iap"))
	check(mobile.store_channel=="sandbox" and not privacy.remote.available,"offline sandbox")
	check(mobile.config.environment=="official_test_ads" and not mobile.config.live_traffic,"official ads only")

func open_shop():
	app.show_shop()
	shop=app.page.get_child(0)

func availability(expected:int,reason:String):
	# The oracle is the fixture, never the production predicate.
	var enabled=0
	for tab in PRODUCTS:
		shop.select(tab)
		check(shop.buttons.size()==3,reason+" row count")
		for sku in PRODUCTS[tab]:
			check(shop.buttons.has(sku) and shop.buttons[sku].is_visible_in_tree(),reason+" SKU")
			if not shop.buttons[sku].disabled:enabled+=1
	check(enabled==expected,reason+" enabled count")

func blocked(reason):
	availability(0,reason)
	var order_count=fake.orders.size()
	var approval_count=fake.approvals.size()
	for sku in prices:mobile.purchase(sku)
	check(fake.orders.size()==order_count and fake.approvals.size()==approval_count,reason+" direct call")

func channels():
	check(mobile.channel_for("iOS",false,false)=="catalog","no flag")
	check(mobile.channel_for("iOS",true,true)=="catalog","conflicting flags")
	check(mobile.channel_for("iOS",false,true)=="catalog","no production crossover")
	for platform in ["Android","Windows","macOS"]:
		check(mobile.channel_for(platform,true,false)=="catalog","no platform crossover")
	for changed in [{"ios_bundle":"other"},{"ios_store":"catalog"},{"accounts":true},{"apple_oauth":true},{"api":"invalid"}]:
		var original=mobile.config
		mobile.config=original.merged(changed,true)
		check(mobile.channel_for("iOS",true,false)=="catalog","incompatible configuration")
		mobile.config=original
	var slot=app.store
	app.store=source
	check(mobile.channel_for("iOS",true,false)=="catalog","original slot cannot receive test credit")
	app.store=slot

func ages():
	catalog(prices)
	environment()
	for age in ["child","teen","unknown","unset"]:
		app.profile.audience.group=age
		app.show_shop()
		check(app.current_screen=="choices","no store entry for protected age")
		# Also force the real component to render so a bypass is tested.
		shop=load("res://scripts/ui/shop_screen.gd").new()
		shop.app=app
		app.page.add_child(shop)
		blocked("protected profile")
		for tab in PRODUCTS:
			shop.select(tab)
			for sku in PRODUCTS[tab]:tap(shop.buttons[sku])
		privacy.begin()
		mobile.start_services()
		mobile.resume()
		check(fake.starts.is_empty() and not mobile.sdk_started,"no protected store initialization")
		privacy.auth("apple","login")
		privacy.auth("google","login")
		privacy.delete_screen()
		privacy.support("delete_account")
		check(app.current_screen=="choices","protected age cannot start deletion")
		mobile.privacy_options()
		privacy.place(privacy.generation)
		check(not privacy.started and not privacy.consent and not privacy.can_offer(),"protected age guard")
		check(fake.orders.is_empty() and fake.approvals.is_empty() and fake.forbidden==0,"no consumer SDK calls")
	app.profile.audience.group="adult"
	privacy.begin()
	check(privacy.enable_test,"official test mode selected by production code")
	check(fake.starts==[true],"one adult initialization")
	open_shop()

func retry(language):
	app.locale.language=language
	environment("failed")
	blocked("unverified app")
	var message=false
	var retry_button
	for control in shop.get_children():
		if control is Label and control.text.contains("doğrulanamadı" if language=="tr" else "verification failed"):message=true
		if control is FactoryButton and control.caption==app.t("pack_refresh"):retry_button=control
	check(message and retry_button!=null and not retry_button.disabled,"localized failure and retry")
	var before=fake.refreshes
	if retry_button!=null:tap(retry_button)
	check(fake.refreshes==before+1 and mobile.prices.is_empty(),"refresh is a real call")
	environment()
	blocked("app ready before prices")
	catalog(prices)
	check(not shop.buttons[GEM].disabled,"visible prices update without reopening")
	availability(6,"late prices")

func storefront():
	environment("checking")
	blocked("prices without verification")
	for other in ["production","xcode","unknown",""]:
		environment("verified",other)
		blocked("wrong environment")
	environment("verified","sandbox","other")
	blocked("wrong app")
	retry("tr")
	retry("en")
	environment("checking")
	catalog(prices)
	blocked("waiting for store")
	environment()
	check(not shop.buttons[GEM].disabled,"visible environment updates without reopening")
	availability(6,"late environment")
	var partial=prices.duplicate()
	partial[GEM]="  "
	partial["other"]="fixture"
	catalog(partial)
	availability(5,"one missing price")
	mobile.purchase(GEM)
	mobile.purchase("other")
	catalog({})
	blocked("empty price response")
	catalog(prices)
	availability(6,"all prices restored")
	privacy.user="other"
	blocked("linked account")
	privacy.user=""
	privacy.remote.token="fixture"
	blocked("active session")
	privacy.remote.token=""
	privacy.busy="login"
	blocked("login pending")
	privacy.busy=""
	privacy.background()
	blocked("backgrounded")
	# Return with environment first. Yesterday's prices cannot authorize a new order.
	mobile.resume()
	privacy.foreground()
	environment()
	blocked("refresh after foreground")
	catalog(prices)
	availability(6,"fresh storefront")
	mobile.ad_busy=true
	blocked("busy")
	mobile.ad_busy=false
	check(fake.orders.is_empty() and fake.approvals.is_empty(),"no invalid request")
	for tab in PRODUCTS:
		shop.select(tab)
		for sku in PRODUCTS[tab]:
			var n=fake.orders.size()
			tap(shop.buttons[sku])
			tap(shop.buttons[sku])
			mobile.purchase(GEM)
			check(fake.orders.size()==n+1 and fake.orders.back()==sku,"one touch, exact SKU, debounce")
			check(fake.approvals.size()==n+1 and fake.approvals.back()==[sku,"adult",true],"one adult guest authorization")
			check(mobile.purchase_busy and mobile.overlay,"in flight")
			event("purchase","cancelled" if tab=="coins" else "interrupted",{"product":sku})
			var protected=seed.duplicate(true)
			protected.ad_progress.until=app.profile.ad_progress.until
			check(not mobile.purchase_busy and not mobile.overlay and app.profile==protected and protected.ad_progress.until>0,"cancel without credit")
	check(fake.orders.size()==6 and fake.forbidden==0,"six requests and no ads")
	privacy.withdraw()
	open_shop()
	availability(6,"withdrawal independent of payments")
	environment("failed")
	app.show_home()
	check(app.current_screen=="home","play after failed verification")
	open_shop()
	environment()

func rejections():
	var prior=app.profile.duplicate(true)
	var r=receipt(COIN,90)
	for invalid in [{"app_environment":"production"},{"environment":"production"},{"environment":"xcode"},
			{"environment":""},{"app_environment":"unknown"},{"bundle":"other"},{"app_bundle":"other"},
			{"account":"tagged"},{"ownership":"shared"},{"revoked":true},{"quantity":2},{"product":"other"},
			{"kind":"legacy"},{"platform":"android"},{"proof":""},{"id":"invalid"}]:
		deliver(r.merged(invalid,true))
		check(fake.finishes.is_empty() and app.profile==prior,"invalid receipt rejected")
	deliver(r,GEM)
	deliver(r,"","unverified")
	privacy.user="different"
	deliver(r)
	privacy.user=""
	mobile.store_channel="catalog"
	environment()
	blocked("simulator even with a forged ready event")
	deliver(r)
	mobile.store_channel="production"
	environment()
	blocked("sandbox app cannot authorize production")
	deliver(r)
	mobile.store_channel="sandbox"
	environment()
	check(app.profile==prior and fake.finishes.is_empty(),"unverified or mismatched update")

func buy_and_spend():
	shop.select("coins")
	tap(shop.buttons[COIN])
	event("purchase","pending",{"product":COIN})
	blocked("pending order")
	# Valid unfinished transactions still reconcile when a fresh order would be denied.
	catalog({})
	environment("failed")
	var one=receipt(COIN,101)
	deliver(one)
	check(fake.finishes==["101"] and app.profile.economy.wallet==500 and mobile.pending.is_empty(),"500 on pending return")
	var tx=app.transactions.build_circuit(app.profile,CircuitBook.quote(app.profile.economy))
	check(tx.ok and tx.profile.economy.wallet==200 and CircuitBook.count(tx.profile.economy)==2,"spend 300 on upgrade")
	app.profile=tx.profile
	deliver(one)
	check(app.profile.economy.wallet==200,"replayed order stays at 200")
	environment()
	catalog(prices)
	shop.select("coins")
	tap(shop.buttons[COIN])
	deliver(one)
	check(mobile.purchase_busy,"a replay cannot dismiss another order")
	deliver(receipt(COIN,102),COIN)
	check(not mobile.purchase_busy and app.profile.economy.wallet==700,"new order same SKU reaches 700")
	var two=receipt(GEM,103)
	deliver(two)
	check(app.profile.assists.wallet==18,"diamonds credited")
	var candidate=app.profile.duplicate(true)
	var level=levels[1]
	var move=level.solution[0]
	candidate.active=FactoryRules.cut(FactoryRules.new_state(level),level,move.recipe,Vector2i(move.x,move.y),move.rotation)
	FactoryAssists.sync(candidate,levels,"campaign")
	check(app._commit_profile(candidate),"active puzzle saved")
	var ctx=app.profile.assists.attempts.campaign
	var key=FactorySolver.state_key(app.profile.active,level)
	var undo=app.transactions.assist(app.profile,{"type":"undo","mode":"campaign","attempt":ctx.id,
		"serial":ctx.serial,"state_key":key,"operation":ctx.id+":undo:"+str(ctx.serial)})
	check(undo.ok and undo.profile.assists.wallet==17,"paid undo")
	app.profile=undo.profile
	deliver(two)
	check(app.profile.assists.wallet==17,"no replayed diamonds")
	deliver(receipt(GEM,104))
	check(app.profile.assists.wallet==27 and app.profile.commerce.purchases.size()==4,"new diamond delivery")

func durability():
	var prior=fake.finishes.size()
	var r=receipt(COIN,105)
	app.store.reject_write=true
	deliver(r)
	check(app.profile.economy.wallet==700 and fake.finishes.size()==prior,"no finish on primary write failure")
	blocked("retry required")
	app.store.reject_write=false
	app.store.reject_mirror=true
	mobile.retry_save()
	check(app.profile.economy.wallet==1200 and fake.finishes.size()==prior and not mobile.receipt_retries.is_empty(),"no finish without backup")
	app.store.reject_mirror=false
	mobile.retry_save()
	check(app.profile.economy.wallet==1200 and fake.finishes.size()==prior+1 and mobile.receipt_retries.is_empty(),"finish after both copies verify")
	check(not FileAccess.get_file_as_string(app.store.path).contains("test-only"),"no proof retained")
	var after=app.profile.duplicate(true)
	var path=app.store.path
	# No permission to start purchases does not discard a previously paid order.
	var before=fake.orders.size()
	var protected_copy=after.duplicate(true)
	protected_copy.audience.group="teen"
	check(app._commit_profile(protected_copy),"protect synthetic profile")
	mobile.purchase(COIN)
	deliver(r)
	check(fake.orders.size()==before and mobile.note=="already_processed","protected profile can reconcile but cannot order")
	check(app._commit_profile(after),"restore test adult")
	await close_app()
	FileAccess.open(path,FileAccess.WRITE).store_string("invalid")
	launch()
	check(app.store.last_load_source=="backup" and app.profile==after,"mirror restores balances and city")
	open_shop()
	catalog(prices)
	blocked("fresh verification required after restart")
	deliver(r)
	check(app.profile==after and app.profile.commerce.purchases.size()==5,"replay after recovery")
	check(not fake.early,"every finish follows durable delivery")
	await close_app()
	launch()
	check(app.profile==after and app.store.last_load_source=="primary","cold restart")
	check(source.load_profile(levels)==seed and hashes==files(source),"production and backup never changed")
	await close_app()
	for f in [path,path+".bak"]:FileAccess.open(f,FileAccess.WRITE).store_string("invalid")
	var damaged=source.sandbox_copy(path)
	var damaged_files=files(damaged)
	var fallback=damaged.load_profile(levels)
	check(damaged.sandbox_blocked and not damaged.save_profile(fallback) and files(damaged)==damaged_files,"never reseed a damaged ledger")

func close_app():
	# Button taps enqueue a short WAV. Let the audio thread release it before
	# destroying this fixture and immediately instantiating another one.
	var limit=Time.get_ticks_msec()+2500
	while app.sound.voices.any(func(v):return v.playing) and Time.get_ticks_msec()<limit:
		await process_frame
	check(not app.sound.voices.any(func(v):return v.playing),"UI audio released")
	app.sound.suspend(true)
	await create_timer(.18).timeout
	app.queue_free()
	await process_frame
	await create_timer(.15).timeout

func hit_caption(labels):
	for button in app.page.find_children("*","FactoryButton",true,false):
		if button.caption in labels and not button.disabled:
			tap(button)
			return true
	return false

func deletion_layout():
	var boxes=[]
	FactoryLayout.collect(app.page,boxes)
	for box in boxes:
		check(box.get("text_fits",true) and box.get("caption_fits",true),"deletion layout "+app.locale.language)
	var bottom=0.0
	for item in app.page.get_children():
		check(item.position.y>=bottom and item.position.y+item.size.y<=1280,"no deletion overlap "+app.locale.language)
		bottom=item.position.y+item.size.y
	for label in app.page.find_children("*","Label",true,false):
		check(not "@" in label.text and not "http" in label.text and not "mailto:" in label.text,"in-app deletion")

func normal_delete(provider):
	var cloud=TestCloud.new()
	privacy.add_child(cloud)
	privacy.remote=cloud
	cloud.configure(mobile.config.api,privacy.reply)
	var original=app.profile.duplicate(true)
	var isolated=mobile.config.api==mobile.REVIEW_API
	var owner="12345678-1234-1234-1234-123456789012"
	var entry=["Hesabı sil","Delete account"]
	var verify=["Yeniden doğrula","Verify again"]
	var confirm=["Silinmesini onayla","Confirm deletion"]
	var auth_button=["Apple ile giriş","Sign in with Apple"] if provider=="apple" else ["Google ile giriş","Sign in with Google"]
	var proof={"token":"fixture","code":"fixture" if provider=="apple" else ""}
	app.locale.language="tr" if provider=="apple" else "en"
	FactoryPalette.text_scale=1.25
	privacy.account()
	var before=fake.forbidden
	check(hit_caption(["Hesap silme","Account deletion"]) and app.current_screen=="delete","guest sees in-game explanation")
	deletion_layout()
	check(not hit_caption(confirm) and not hit_caption(verify) and cloud.calls.is_empty() and fake.forbidden==before,"no automatic guest registration or deletion")
	check(hit_caption(["Giriş seçenekleri","Sign-in options"]) and app.current_screen=="account","guest can return to sign in")
	check(hit_caption(auth_button),"start provider")
	event("auth","failed",{"epoch":privacy.epoch})
	check(privacy.local_guest() and not mobile.overlay and cloud.calls.is_empty(),"provider cancellation keeps guest")
	check(hit_caption(auth_button),"retry provider")
	event("auth","ok",{"epoch":privacy.epoch,"token":"fixture"})
	check(cloud.calls==[["session",false]] and mobile.overlay,"exchange token before continuing")
	cloud.http_status=403
	privacy.reply("session",false,{})
	cloud.http_status=200
	check(not mobile.overlay and privacy.local_guest() and original==app.profile,"server rejection cannot expose account")
	check(hit_caption(auth_button),"fresh login")
	event("auth","ok",{"epoch":privacy.epoch,"token":"fixture"})
	privacy.reply("session",true,{"account":owner,"provider":provider,"apple_linked":provider=="apple","wallet":{"coins":4,"diamonds":1},"progress":{"rev":0,"state":{}}})
	cloud.calls.clear()
	check(not privacy.delete_only and privacy.user==owner and not mobile.overlay,"normal signed-in session")
	check(not hit_caption(["Hesabımı sil · Bilgi","Account deletion · Help"]),"no competing support route")
	check(hit_caption(entry) and app.current_screen=="delete","open erasure without email")
	var words=""
	for label in app.page.find_children("*","Label",true,false):words+=label.text.to_lower()
	check(("bu sürümdeki" in words or "for this edition" in words)==isolated and not "test account" in words and not "deneme hesab" in words,"only the disposable account in Sandbox")
	deletion_layout()
	privacy.confirm_delete(proof.code,owner,privacy.epoch,privacy.generation)
	check(cloud.calls.is_empty() and privacy.busy=="","no confirmation from introduction screen")
	check(hit_caption(verify),"verify before deletion")
	event("auth","failed",{"epoch":privacy.epoch})
	check(cloud.calls.is_empty() and not hit_caption(confirm) and privacy.user==owner,"failed verification leaves account intact")
	for failure in ["missing","back","offline","timeout","malformed","realm","ok"]:
		privacy.delete_screen()
		check(hit_caption(verify) and privacy.busy=="delete","verify "+failure)
		privacy.reply("sync",false,{})
		check(privacy.busy=="delete","late sync cannot cancel verification")
		var auth_data=proof.duplicate()
		auth_data.epoch=privacy.epoch
		if failure=="missing":auth_data["code" if provider=="apple" else "token"]=""
		event("auth","ok",auth_data)
		if failure=="missing":
			check(not hit_caption(confirm) and cloud.calls.is_empty(),"require Apple code and Firebase token")
			continue
		deletion_layout()
		var page=privacy.generation
		var stamp=privacy.epoch
		if failure=="back":
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			check(app.current_screen=="account" and hit_caption(entry),"back cancels prompt")
			privacy.confirm_delete(proof.code,owner,stamp,page)
			check(cloud.calls.is_empty(),"reopening cannot replay old confirmation")
			continue
		cloud.offline=failure=="offline"
		check(hit_caption(confirm),"explicit confirmation "+failure)
		privacy.confirm_delete(proof.code,owner,stamp,page)
		if not cloud.offline:
			check(cloud.calls==[["delete",provider=="apple" and not isolated]],"single deletion request even on double tap")
			check(cloud.delete_fields.has("receipt") and cloud.delete_fields.has("code")!=isolated,"no Apple code reaches Sandbox")
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			privacy.reply("sync",false,{})
			check(privacy.busy=="deleting" and app.current_screen=="delete","keep waiting for server")
			privacy.reply("delete",failure!="timeout",{"deleted":"true"} if failure=="malformed" else {"deleted":true,"sandbox":not isolated if failure=="realm" else isolated})
		else:check(cloud.calls.is_empty(),"offline cannot send")
		if failure!="ok":
			check(privacy.busy=="" and privacy.user==owner and app.current_screen=="delete","no false success "+failure)
			deletion_layout()
			check(hit_caption(["Tekrar dene","Try again"]) and not hit_caption(confirm),"retry requires new verification")
		cloud.calls.clear()
	check(privacy.local_guest() and app.current_screen=="delete_done" and original==app.profile,"success restores same guest")
	deletion_layout()
	check(hit_caption([app.t("home")]) and app.current_screen=="home","continue after deletion")
	FactoryPalette.configure(original.settings)

func restricted_delete(provider):
	# The verified session lost both server claims. The local adult choice
	# still protects younger players. No native provider or network is called.
	var cloud=TestCloud.new()
	privacy.add_child(cloud)
	privacy.remote=cloud
	cloud.configure(mobile.config.api,privacy.reply)
	privacy.consent=false
	privacy.policy=false
	privacy.reply("session",true,{"delete_only":true,"provider":provider,"apple_linked":provider=="apple","account":"12345678-1234-1234-1234-123456789012"})
	check(privacy.delete_only and not privacy.allow_purchase() and not privacy.can_offer(),"restricted session")
	check(hit_caption(["Hesabı sil","Delete account"]) and app.current_screen=="delete","deletion button without grants")
	check(hit_caption(["Yeniden doğrula","Verify again"]) and privacy.busy=="delete" and fake.deletion_provider==provider,"reauth provider")
	event("auth","ok",{"epoch":privacy.epoch-1,"token":"fixture"})
	check(cloud.token=="" and cloud.calls.is_empty(),"ignore stale reauthentication")
	event("auth","ok",{"epoch":privacy.epoch,"token":"fixture","code":"synthetic" if provider=="apple" else ""})
	check(cloud.calls.is_empty(),"reauthentication is not consent to delete")
	check(hit_caption(["Silinmesini onayla","Confirm deletion"]) and cloud.calls==[["delete",provider=="apple" and mobile.config.api!=mobile.REVIEW_API]],"one authenticated erasure")
	privacy.reply("delete",true,{"deleted":true,"sandbox":mobile.config.api==mobile.REVIEW_API})
	check(privacy.local_guest() and app.current_screen=="delete_done" and cloud.token.is_empty(),"erasure drops session but keeps guest")
	check(hit_caption([app.t("home")]) and app.current_screen=="home","acknowledge deletion")

func distribution_routing():
	for channel in ["production","sandbox"]:
		app=load("res://scenes/main.tscn").instantiate()
		app.store=source
		root.add_child(app)
		app.set_process(false)
		mobile=app.mobile
		privacy=mobile.privacy
		fake.app=app
		mobile.native=fake
		mobile.store_channel="production"
		mobile.distribution_pending=true
		mobile.config.merge({"ios_store":"production","api":mobile.PRODUCTION_API,"review_api":mobile.REVIEW_API,"environment":"distribution","accounts":true,"apple_oauth":true,"account_store_ready":true},true)
		environment("verified",channel,"invalid")
		check(mobile.distribution_pending and not privacy.remote.available,"wrong distribution bundle denied")
		environment("verified","xcode")
		check(mobile.distribution_pending and mobile.store_environment=="failed","unknown distribution environment denied")
		environment("verified",channel)
		check(not mobile.distribution_pending and mobile.store_environment=="verified","signed distribution selected")
		check(mobile.store_channel==channel and not mobile.config.live_traffic,"pinned channel with ads off")
		if channel=="production":
			check(app.store==source and privacy.remote.url==mobile.PRODUCTION_API,"production store retained")
		else:
			check(app.store!=source and app.store.sandbox_source==source and privacy.remote.url==mobile.REVIEW_API,"review profile and service isolation")
			check(privacy.sandbox_owner("") and app.profile.completed==seed.completed,"review guest purchase isolation")
		shop_copy(false)
		var provider="apple" if channel=="sandbox" else "google"
		normal_delete(provider)
		restricted_delete(provider)
		environment("verified","production" if channel=="sandbox" else "sandbox")
		check(mobile.store_channel==channel and mobile.store_environment=="failed","no environment changes during replay")
		await close_app()
	check(hashes==files(source),"distribution kept guest files intact")

func shop_copy(trial):
	for lang in ["tr","en"]:
		app.locale.language=lang
		open_shop()
		for currency in ["coins","diamonds"]:
			shop.select(currency)
			var labels=[]
			for node in shop.find_children("*","Label",true,false):labels.append(node.text)
			check(not ("test balance" in " ".join(labels).to_lower() or "test bakiyesi" in " ".join(labels).to_lower()),"retail balance explanation "+lang)
			if not trial:
				var copy=" ".join(labels).to_lower()
				for word in ["demo","test ","pilot","yakında","ileride eklenecek","yapılandırılmadı","not configured","coming soon"]:
					check(not word in copy,"no development copy "+lang)

func recover_after_restart():
	var owner="12345678-1234-1234-1234-123456789012"
	launch("recovery.json")
	var guest=app.profile.duplicate(true)
	check(app._commit_profile(guest),"save guest before interrupted response")
	privacy.user=owner
	privacy.available={"progress":{"rev":0,"state":{}}}
	# Simulate the scoped files left by the last connected session.
	var cache=app.store.path+"."+owner.sha256_text()+".account"
	var other=app.store.path+"."+"other".sha256_text()+".account"
	for file in [cache,cache+".bak",cache+".tmp",cache+".bak.tmp",other]:
		FileAccess.open(file,FileAccess.WRITE).store_string("fixture")
	check(privacy.remember_deletion("a".repeat(64)),"durable status-only capability")
	await close_app()
	launch("recovery.json")
	mobile.config.accounts=true
	var cloud=TestCloud.new()
	privacy.add_child(cloud)
	privacy.remote=cloud
	cloud.configure(mobile.REVIEW_API,privacy.reply)
	for failed in [{},{"deleted":false},{"deleted":"true"}]:
		cloud.status_result=failed
		privacy.recover_deletions()
		check(FileAccess.file_exists(cache) and app.profile==guest,"pending or invalid status retains guest and cache")
	cloud.status_result={"deleted":true,"sandbox":true}
	cloud.offline=true
	privacy.recover_deletions()
	check(FileAccess.file_exists(cache),"no removal without online confirmation")
	cloud.offline=false
	privacy.recovered("delete-status",true,cloud.status_result,app.store.path,owner.sha256_text(),"b".repeat(64))
	check(FileAccess.file_exists(cache),"stale status receipt ignored")
	privacy.recover_deletions()
	for file in [cache,cache+".bak",cache+".tmp",cache+".bak.tmp"]:check(not FileAccess.file_exists(file),"matching cache removed")
	check(FileAccess.file_exists(other) and app.store.load_profile(levels)==guest and files(source)==hashes,"guest, purchases and other account protected")
	check(cloud.calls.size()==5 and cloud.calls.all(func(v):return v==["delete-status",true]),"status only, no replay of deletion or credentials")
	privacy.user=owner
	check(privacy.remember_deletion("d".repeat(64)),"remember final Sandbox instruction")
	privacy.user=""
	var marker=app.store.path+".pending-"+owner.sha256_text()
	var copied=app.store.path+".pending-"+"other".sha256_text()
	check(DirAccess.copy_absolute(marker,copied)==OK,"misplaced marker fixture")
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		FileAccess.open(cache+suffix,FileAccess.WRITE).store_string("fixture")
	privacy.recover_deletions(FileAccess.get_modified_time(marker)+86401)
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		check(not FileAccess.file_exists(cache+suffix),"expired Sandbox cache and backup")
	check(not FileAccess.file_exists(marker) and FileAccess.file_exists(other),"misplaced marker cannot affect another player")
	check(cloud.calls.size()==5 and app.current_screen!="delete_done" and app.profile==guest and files(source)==hashes,"no replay or false success after 24 hours")
	cloud.configure(mobile.PRODUCTION_API,privacy.reply)
	privacy.user=owner
	check(privacy.remember_deletion("c".repeat(64)),"uncertain case")
	cloud.status_result={"deleted":false,"cloud_purged":true}
	privacy.recover_deletions()
	check(privacy.local_guest() and app.current_screen!="delete_done" and app.profile==guest,"unacknowledged Firebase never reported as success")
	for stage in privacy.LOGIN_STAGES:
		privacy.diagnostic(stage,"rejected",403)
		check(privacy.diagnosis==stage+" / rejected / 403","safe "+stage)
	privacy.diagnostic("untrusted-message","private-payload",9123)
	check(privacy.diagnosis=="auth_config / rejected","no reflection of untrusted diagnostics")
	await close_app()

func request_fixture(slot,day=""):
	var count=fake.placements.size()
	privacy.request(slot,day)
	privacy.request(slot,day)
	var id=privacy.request_id
	check(id.length()==32 and fake.placements.size()==count+1 and fake.placements.back().get("trial")==true,"one trial request "+slot)
	return id

func earned_fixture(slot,day=""):
	var id=request_fixture(slot,day)
	var old=app.profile.duplicate(true)
	event("ad","earned",{"id":"stale"})
	check(app.profile==old,"unrelated event ignored")
	event("ad","open",{"id":id})
	event("ad","earned",{"id":id})
	var result=app.profile.duplicate(true)
	event("ad","earned",{"id":id})
	event("ad","closed",{"id":id})
	event("ad","earned",{"id":id})
	check(result==app.profile and result!=old and app.store.load_profile(levels)==result,"durable single trial reward "+slot)
	check(not privacy.offer("undo").show and privacy.quota.remaining>=0,"fullscreen gap "+slot)
	privacy.trial_time+=121
	privacy.next_ms=0

func trial_day():
	var day="2026-12-10"
	var base=app.profile.duplicate(true)
	for n in range(4,31):base=FactoryEconomy.completion(base,n,levels).profile
	base.ad_progress=AdPolicy.initial(base.completed)
	check(FactoryModes.unlocked(base),"campaign unlocks daily at 30")
	var p=FactoryModes.command(base,{"type":"start","mode":"daily","run_id":"daily-"+day,"seed":"fixture","day":day,"replace":true},levels).profile
	for n in 3:
		for action in p.modes.daily.level.solution:
			var data=action.merged({"type":"cut","mode":"daily","run_id":p.modes.daily.run_id,"order_index":p.modes.daily.order_index},true)
			p=FactoryModes.command(p,data,levels).profile
	FactoryAssists.sync(p,levels)
	check(app._commit_profile(p) and p.modes.daily.status=="COMPLETE","daily campaign fixture")
	app._new_page("mode_result")
	var old=app.profile.economy.wallet
	earned_fixture("daily_bonus",day)
	check(app.profile.economy.wallet==old+50 and privacy.quota.remaining==0 and not privacy.offer("daily_bonus",day).show,"six total incl daily")
	privacy.trial_time+=86400
	check(privacy.offer("coins").show and privacy.quota.remaining==6 and not privacy.offer("daily_bonus",day).show,"new UTC date without daily replay")

func test_grants():
	var p=app.profile.duplicate(true)
	var level=levels[1]
	var move=level.solution[0]
	p.active=FactoryRules.cut(FactoryRules.new_state(level),level,move.recipe,Vector2i(move.x,move.y),move.rotation)
	FactoryAssists.sync(p,levels,"campaign")
	check(app._commit_profile(p),"save board for trial helper")
	var context=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,level)
	var command={"mode":"campaign","type":"undo","attempt":context.id,"serial":context.serial,"state_key":key,"operation":context.id+":undo:"+str(context.serial)}
	var result=app.transactions.assist(app.profile,command)
	check(result.ok and result.profile.assists.wallet==p.assists.wallet and TrackPilot.remaining(result.profile,"undo")==1,"one ad undo actually used")
	app.profile=result.profile
	context=app.profile.assists.attempts.campaign
	key=FactorySolver.state_key(app.profile.active,level)
	result=app.transactions.assist(app.profile,{"mode":"campaign","type":"hint","attempt":context.id,"serial":context.serial,"state_key":key,"operation":context.id+":hint:"+key,"status":"SOLVED","path":level.solution})
	check(result.ok and result.profile.assists.wallet==p.assists.wallet and TrackPilot.remaining(result.profile,"hint")==1,"earned factory hint used first")
	p=result.profile
	level=levels[0]
	p.active=FactoryRules.new_state(level)
	FactoryAssists.sync(p,levels,"campaign")
	check(app._commit_profile(p),"second puzzle")
	context=app.profile.assists.attempts.campaign
	key=FactorySolver.state_key(app.profile.active,level)
	result=app.transactions.assist(app.profile,{"mode":"campaign","type":"hint","attempt":context.id,"serial":context.serial,"state_key":key,"operation":context.id+":hint:"+key,"status":"SOLVED","path":level.solution})
	check(result.ok and result.profile.assists.wallet==p.assists.wallet and TrackPilot.remaining(result.profile,"hint")==0,"ad hint actually used")
	app.profile=result.profile

func trial_ads():
	launch("ads.json")
	app.set_anchors_preset(Control.PRESET_TOP_LEFT)
	app.size=Vector2(720,1500)
	privacy.begin()
	privacy.policy=true
	mobile.apply_ownership(false,true)
	privacy.trial_time=1735690800
	privacy.trial_ticks=Time.get_ticks_msec()
	catalog(prices)
	environment()
	shop_copy(true)
	check(not privacy.offers_visible(),"consent cannot be assumed")
	event("consent","ready",{"can_request_ads":true})
	check(not privacy.offers_visible(),"SDK must finish starting")
	event("ads","initialized")
	check(privacy.offers_visible(),"adult trial with UMP and verified AppTransaction")
	for group in ["unset","child","teen","unknown"]:
		app.profile.audience.group=group
		check(not privacy.offers_visible(),"no offers for "+group)
	app.profile.audience.group="adult"
	environment("failed")
	check(not privacy.offers_visible(),"unverified sandbox")
	environment()
	var slots=mobile.config.ad_slots.ios.duplicate(true)
	mobile.config.ad_slots.ios.banner="other"
	check(not privacy.offers_visible(),"unit substitution denied")
	mobile.config.ad_slots.ios=slots
	mobile.config.api=mobile.PRODUCTION_API
	check(not privacy.offers_visible(),"no production route in trial mode")
	mobile.config.api=""
	for screen in ["home","levels","collection"]:
		app._new_page(screen)
		var gen=privacy.generation
		privacy.place(gen,Vector2i(1170,2532))
		check(privacy.banner_reserved and privacy.banner_height==178 and privacy.banner_px==259,"reserved safe strip "+screen)
		event("banner","ready",{"generation":gen-1,"height_px":140})
		check(privacy.banner_deadline>0,"stale banner ignored")
		event("banner","ready",{"generation":gen,"height_px":180})
		check(privacy.banner_deadline==0 and privacy.banner_state=="ready","SDK measured height "+screen)
		event("banner","ready",{"generation":gen,"height_px":350})
		check(not privacy.banner_reserved and privacy.banner_height==0,"oversize banner dismissed")
		privacy.place(gen,Vector2i(1170,2532))
		privacy.banner_deadline=1
		privacy._process(0)
		check(not privacy.banner_reserved and privacy.banner_height==0 and privacy.banner_state=="timeout","timeout frees space")
		privacy.place(gen,Vector2i(1170,2532))
		check(privacy.banner_reserved,"late initialization recovery")
	open_shop()
	check(not privacy.banner_reserved and privacy.banner_height==0,"shop has no banner")
	check(hit_caption(["Reklamla kazan","Earn with ads"]) and app.current_screen=="earn","actual trial button")
	check(privacy.offer_buttons.size()==4 and privacy.summary_caption().contains("6/6"),"four offers and UTC countdown")
	var id=request_fixture("coins")
	event("ad","unavailable",{"id":id})
	event("ad","earned",{"id":id})
	check(app.profile==seed,"failed request and late earn ignored")
	id=request_fixture("coins")
	event("ad","open",{"id":id})
	event("ad","closed",{"id":id})
	event("ad","earned",{"id":id})
	check(app.profile.economy.wallet==0 and privacy.quota.remaining==6 and privacy.offer("coins").wait_s>0,"closed before earned, no reward")
	privacy.trial_time+=121
	privacy.next_ms=0
	id=request_fixture("coins")
	event("ad","open",{"id":id})
	app.store.reject_write=true
	event("ad","earned",{"id":id})
	app.store.reject_write=false
	event("ad","closed",{"id":id})
	check(app.profile.economy.wallet==0 and privacy.quota.remaining==6,"failed durable write does not credit")
	privacy.trial_time+=121
	privacy.next_ms=0
	earned_fixture("coins")
	check(app.profile.economy.wallet==300 and not privacy.offer("coins").show,"coins granted once")
	earned_fixture("diamond")
	check(app.profile.assists.wallet==seed.assists.wallet+1,"diamond")
	earned_fixture("hint")
	earned_fixture("undo")
	earned_fixture("undo")
	check(TrackPilot.remaining(seed,"hint")==1 and TrackPilot.remaining(app.profile,"hint")==2 and TrackPilot.remaining(app.profile,"undo")==2 and privacy.quota.remaining==1,"helper counts")
	test_grants()
	trial_day()
	check(app.profile.commerce==seed.commerce and files(source)==hashes,"independent trial wallet")
	privacy.earn()
	var before=app.profile.duplicate(true)
	id=request_fixture("coins")
	privacy.background()
	event("ad","open",{"id":id})
	event("ad","earned",{"id":id})
	event("ad","closed",{"id":id})
	privacy.foreground()
	check(app.profile==before,"late reward after background cancellation ignored")
	privacy.next_ms=0
	privacy.automatic_ms=0
	app._new_page("result")
	app.completion_event.interstitial=true
	event("interstitial","ready")
	privacy.advance(4,app.page)
	id=privacy.request_id
	check(privacy.placement=="interstitial" and id!="" and privacy.pending_level==5,"campaign advance opens full-screen test ad")
	event("ad","open",{"id":id})
	event("ad","closed",{"id":id})
	check(privacy.pending_level==0 and app.current_screen=="game" and app.profile.active.level_id==5,"continue exactly once after ad")
	privacy.next_ms=0
	privacy.quota.clear()
	check(privacy.ctx().next_fullscreen_s>=privacy.trial_now()+119,"saved interstitial gap applies before shop opens")
	app.show_home()
	var other=SaveStore.new(folder+"nontrial.json",false,false,false,true)
	other.load_profile(levels)
	check(not other.save_profile(app.profile),"cannot import trial rewards into production")
	var forged=app.profile.duplicate(true)
	forged.economy.wallet+=300
	check(not app.store.save_profile(forged),"currency must reconcile")
	event("consent","denied",{"can_request_ads":false})
	check(not privacy.offers_visible() and not privacy.sdk_ready,"revoked")
	var saved=app.profile.duplicate(true)
	await close_app()
	launch("ads.json")
	check(app.profile==saved and files(source)==hashes,"trial rewards survive restart, independent guest intact")
	await close_app()

func fixture_cloud():
	var cloud=TestCloud.new()
	privacy.add_child(cloud)
	privacy.remote=cloud
	mobile.review_selected=true
	mobile.config.merge({"environment":"distribution","api":mobile.REVIEW_API,"accounts":true,"apple_oauth":true,"account_store_ready":true},true)
	cloud.configure(mobile.REVIEW_API,privacy.reply)
	environment()
	catalog(prices)
	return cloud

# Exercise the distribution sandbox, not just the standalone internal build.
# The store chips, the spendable profile and the durable record must agree.
func launch_review(slot):
	app=load("res://scenes/main.tscn").instantiate()
	var base=SaveStore.new(folder+slot+"/guest.json",false,false,false,true)
	base.load_profile(levels)
	if base.last_load_source=="new":check(base.save_profile(seed),"prepare separate base")
	app.store=base
	root.add_child(app)
	app.set_process(false)
	mobile=app.mobile
	privacy=mobile.privacy
	fake.app=app
	mobile.native=fake
	var cloud=TestCloud.new()
	privacy.add_child(cloud)
	privacy.remote=cloud
	mobile.config.merge({"ios_store":"production","api":mobile.PRODUCTION_API,"review_api":mobile.REVIEW_API,"environment":"distribution","accounts":true,"apple_oauth":true,"account_store_ready":true},true)
	mobile.store_channel=mobile.channel_for("iOS",OS.has_feature("ios_sandbox_iap"),OS.has_feature("ios_production_iap"))
	mobile.distribution_pending=true
	environment()
	catalog(prices)
	check(mobile.review_selected and mobile.sandbox_cloud() and app.store.sandbox_source==base,"verified review channel "+slot)

func reward_wallet(provider):
	var slot="reward-"+provider+".json"
	var owner="12345678-1234-1234-1234-123456789012"
	var state={"account":owner,"provider":provider,"apple_linked":provider=="apple","wallet":{"coins":500,"diamonds":10},"progress":{"rev":0,"state":{}}}
	launch_review(slot)
	privacy.started=true
	privacy.restore_started=true
	var guest=app.store
	var guest_before=guest.load_profile(levels)
	if provider!="guest":
		privacy.account()
		privacy.auth(provider,"login")
		event("auth","ok",{"epoch":privacy.epoch,"token":"fixture"})
		privacy.reply("session",true,state)
		environment()
		check(privacy.connected_cache(),"attached "+provider)
	app.locale.language="en" if provider=="google" else "tr"
	var units=mobile.config.ad_slots.ios.duplicate()
	units.erase("app_id")
	privacy.review_units("",true,{"units":units})
	event("consent","ready",{"can_request_ads":true})
	event("ads","initialized")
	mobile.apply_ownership(true,true)
	privacy.trial_time=1735690800
	privacy.trial_ticks=Time.get_ticks_msec()
	var coins=FactoryBalance.visible_amount(app,false)
	var gems=FactoryBalance.visible_amount(app,true)
	var online=privacy.wallet.duplicate()
	var initial=app.profile.duplicate(true)
	open_shop()
	check(hit_caption(["Reklamla kazan","Earn with ads"]) and app.current_screen=="earn","optional offers after ad removal "+provider)
	if app.current_screen!="earn":
		await close_app()
		return
	for kind in ["coins","diamond","hint","undo"]:
		var sent=fake.placements.size()
		tap(privacy.offer_buttons[kind])
		var id=privacy.request_id
		check(id.length()==32 and fake.placements.size()==sent+1 and fake.placements.back().slot==kind,"single tap "+provider+" "+kind)
		event("ad","open",{"id":id})
		event("ad","earned",{"id":id})
		event("ad","earned",{"id":id})
		event("ad","closed",{"id":id})
		var total=FactoryBalance.visible_amount(app,kind=="diamond")
		if kind in ["coins","diamond"]:
			var gain=300 if kind=="coins" else 1
			var expected=(coins if kind=="coins" else gems)+gain
			print("Reward ",provider," ",kind," expected=",expected," actual=",total," caption=",privacy.summary_caption().replace("\n"," / "))
			check(total==expected,"visible "+provider+" "+kind)
			check(privacy.earn_summary.text.contains("+"+str(gain)) and privacy.earn_summary.text.contains(str(expected)),"immediate receipt "+provider+" "+kind)
		else:
			check(TrackPilot.remaining(app.profile,kind)==TrackPilot.remaining(initial,kind)+1,"usable "+provider+" "+kind)
		privacy.trial_time+=121
		privacy.next_ms=0
		privacy.earn_clock=-1
		privacy._process(0)
	check(privacy.quota.remaining==2 and privacy.wallet==online and mobile.removed,"quota, cloud and ownership "+provider)
	check(not privacy.snapshot(app.profile).has("economy"),"no journal in server progress")
	check(files(source)==hashes and guest.sandbox_source.load_profile(levels)==seed and app.store.load_profile(levels)==app.profile,"persistence "+provider)
	open_shop()
	check(shop.get_node("Coins").amount.text==str(coins+300) and shop.get_node("Diamonds").amount.text==str(gems+1),"shop chips "+provider)
	if provider!="guest":
		check(guest.load_profile(levels)==guest_before,"guest untouched "+provider)
		state.progress={"rev":1,"state":privacy.snapshot(app.profile)}
		var stranger=privacy.cache_for("22345678-1234-1234-1234-123456789012")
		stranger.load_profile(levels)
		check(not stranger.save_profile(app.profile) and not guest.save_profile(app.profile),"reward journal bound to owner "+provider)
		var production=SaveStore.new(folder+"live-"+slot,false,false,false,true)
		production.account_owner=app.store.account_owner
		production.load_profile(levels)
		check(not production.save_profile(app.profile),"distribution forbids sandbox income in production "+provider)
	await close_app()
	launch_review(slot)
	if provider!="guest":
		privacy.restore_account()
		event("resume_auth","ok",{"epoch":privacy.epoch,"token":"renewed","account":owner})
		privacy.reply("session",true,state)
		check(privacy.connected_cache(),"restored "+provider)
	else:
		privacy.restore_account()
		event("resume_auth","none",{"epoch":privacy.epoch})
	check(FactoryBalance.visible_amount(app,false)==coins+300 and FactoryBalance.visible_amount(app,true)==gems+1,"cold start balance "+provider)
	if provider!="guest":
		privacy.sign_out()
		check(app.profile==guest_before,"logout returns unchanged guest "+provider)
	await close_app()

func logged_shop(provider):
	var slot="linked-"+provider+".json"
	var owner="12345678-1234-1234-1234-123456789012"
	var state={"account":owner,"provider":provider,"apple_linked":provider=="apple","wallet":{"coins":500,"diamonds":10},"progress":{"rev":0,"state":{}}}
	launch(slot)
	var cloud=fixture_cloud()
	open_shop()
	availability(6,"guest")
	privacy.withdrawn=true
	privacy.consent=false
	privacy.sdk_ready=false
	availability(6,"declined ads")
	privacy.account()
	privacy.auth(provider,"login")
	event("auth","ok",{"epoch":privacy.epoch,"token":"fixture"})
	privacy.reply("session",true,state)
	check(privacy.connected_cache() and not privacy.awaiting_choice,provider+" auto-attached before choosing a save")
	environment()
	catalog(prices)
	open_shop()
	availability(6,provider+" login")
	check(privacy.wallet.coins==500 and privacy.wallet.diamonds==10,"wallet ready")
	check(FactoryBalance.visible_amount(app,false)==app.profile.economy.wallet+500,"visible wallet")
	var account_path=app.store.path
	var completed=app.profile.completed.duplicate()
	check(not "fixture" in FileAccess.get_file_as_string(account_path),"credentials not in profile")
	state.progress={"rev":1,"state":privacy.snapshot(app.profile)}
	await close_app()
	launch(slot)
	cloud=fixture_cloud()
	privacy.restore_account()
	check(not mobile.can_buy(prices.keys()[0]) and mobile.overlay,"no orders while resolving identity")
	event("resume_auth","offline",{"epoch":privacy.epoch,"account":owner})
	check(privacy.offline_account and app.store.path==account_path and app.profile.completed==completed,"offline relaunch with matching cache")
	privacy.restore_account()
	event("resume_auth","ok",{"epoch":privacy.epoch,"token":"renewed","account":owner})
	privacy.reply("session",true,state)
	check(privacy.connected_cache() and privacy.user==owner and app.store.path==account_path and not privacy.offline_account,"restored account")
	environment()
	catalog(prices)
	open_shop()
	availability(6,provider+" restored")
	privacy.restore_account()
	event("resume_auth","ok",{"epoch":privacy.epoch,"token":"renewed","account":owner})
	cloud.http_status=503
	privacy.reply("session",false,{})
	check(privacy.user==owner and privacy.offline_account and app.store.path==account_path,"503 keeps cache")
	privacy.restore_account()
	event("resume_auth","ok",{"epoch":privacy.epoch,"token":"renewed","account":owner})
	cloud.http_status=200
	privacy.reply("session",true,state)
	privacy.sign_out()
	check(privacy.local_guest() and app.store.path!=account_path,"explicit logout")
	environment()
	catalog(prices)
	open_shop()
	availability(6,"logout")
	privacy.restore_account()
	event("resume_auth","none",{"epoch":privacy.epoch})
	check(privacy.local_guest() and not mobile.overlay,"manual logout retained")
	privacy.auth(provider,"login")
	event("auth","ok",{"epoch":privacy.epoch,"token":"renewed"})
	cloud.http_status=403
	privacy.reply("session",false,{})
	check(privacy.local_guest(),"rejected login never adopts old wallet")
	environment()
	catalog(prices)
	open_shop()
	availability(6,"guest after 403")
	await close_app()

func no_ads():
	launch("rights.json")
	environment()
	var full=prices.duplicate()
	full[mobile.REMOVE]="fixture price"
	var partial=full.duplicate()
	partial.erase(prices.keys()[1])
	catalog(partial)
	open_shop()
	availability(5,"one missing")
	catalog(full)
	availability(6,"all consumables before entitlement query")
	shop.select("remove")
	check(not mobile.automatic_allowed() and shop.get_node("RemoveAds").disabled,"ownership pending")
	var status={"product":mobile.REMOVE,"environment":"sandbox","owned":false}
	event("ownership","verified",status)
	check(mobile.automatic_allowed(),"verified empty entitlements")
	for lang in ["tr","en"]:
		app.locale.language=lang
		for scale in [1.0,1.25]:
			FactoryPalette.text_scale=scale
			FactoryPalette.high_contrast=scale>1
			for tab in ["coins","diamonds","remove"]:
				shop.select(tab)
				var boxes=[]
				FactoryLayout.collect(app.page,boxes)
				for box in boxes:check(box.get("text_fits",true) and box.get("caption_fits",true),"store fit "+lang+" "+tab)
	FactoryPalette.configure(app.profile.settings)
	shop.select("remove")
	var count=fake.orders.size()
	var buy=shop.get_node("RemoveAds")
	check(not buy.disabled,"one time product enabled")
	tap(buy)
	mobile.purchase(mobile.REMOVE)
	check(fake.orders.size()==count+1 and fake.orders.back()==mobile.REMOVE,"one sheet")
	var r=receipt(mobile.REMOVE,777701)
	r.kind="permanent"
	var wallet=app.profile.economy.wallet
	privacy.ad_ready=true
	deliver(r,mobile.REMOVE)
	shop.select("remove")
	check(mobile.removed and not mobile.automatic_allowed() and not privacy.ad_ready and shop.get_node("RemoveAds").disabled,"activation cancels automatic ads")
	check(not fake.early and fake.finishes.has(r.id),"ack after two durable copies")
	mobile.purchase(mobile.REMOVE)
	check(fake.orders.size()==count+1,"no repeated charge")
	availability(6,"right does not block consumables")
	check(app.profile.economy.wallet==wallet,"no currency for permanent product")
	await close_app()
	launch("rights.json")
	environment()
	catalog(full)
	status.owned=true
	event("ownership","unknown",status)
	check(mobile.removed and not mobile.automatic_allowed() and not mobile.can_buy(mobile.REMOVE),"protected on offline launch")
	open_shop()
	check(hit_caption(["Alımları geri yükle","Restore purchases"]),"restore tap")
	event("ownership","verified",status)
	event("restore","complete",{"pending":[]})
	check(mobile.removed and fake.restores>0 and app.profile.economy.wallet==wallet,"restore without currency replay")
	status.owned=false
	event("ownership","verified",status)
	shop.select("remove")
	check(not mobile.removed and not shop.get_node("RemoveAds").disabled,"verified revocation")
	event("store_environment","verified",{"environment":"sandbox","bundle":BUNDLE,"payments":false})
	availability(0,"platform restriction")
	check(privacy.automatic_wait("interstitial")==60 and privacy.automatic_wait("undo")==120 and privacy.automatic_wait("purchase")==120,"separate deadlines")
	privacy.protect_transition("purchase")
	check(app.profile.ad_progress.until>=int(Time.get_unix_time_from_system())+119,"durable protection after payment")
	await close_app()

func run():
	# Godot caches feature checks. Start a fresh process for the retail feature set.
	if "--reward-wallet" in OS.get_cmdline_user_args():
		ProjectSettings.set_setting("_custom_features","ios_production_iap,store_distribution")
		check(OS.has_feature("store_distribution") and not OS.has_feature("internal_ads"),"distribution reward features")
		prepare()
		for provider in ["guest","apple","google"]:await reward_wallet(provider)
		print("REWARD_WALLET ",checks," checks, ",failures," failures")
		quit(0 if failures==0 else 1)
		return
	# This standalone headless process must see the same OS.has_feature values
	# as the internal device PCK. Never save settings or ship the test script.
	ProjectSettings.set_setting("_custom_features","internal_ads,ios_sandbox_iap")
	check(OS.has_feature("internal_ads") and OS.has_feature("ios_sandbox_iap"),"internal device features")
	prepare()
	launch()
	check(app.profile==seed and app.store.last_load_source=="new","first clone")
	channels()
	ages()
	storefront()
	rejections()
	buy_and_spend()
	await durability()
	await distribution_routing()
	await trial_ads()
	await recover_after_restart()
	for provider in ["apple","google"]:await logged_shop(provider)
	await no_ads()
	print("SANDBOX ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
