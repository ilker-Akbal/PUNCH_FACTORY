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
	func send(path:String,data:Dictionary):
		calls.append([path,data.get("code","")!=""])
		return true

class Provider extends RefCounted:
	var app
	var refreshes=0
	var orders=[]
	var approvals=[]
	var finishes=[]
	var forbidden=0
	var deletion_provider=""
	var early=false
	var starts=[]
	func start(raw):starts.append(JSON.parse_string(raw).get("adult_allowed"))
	func reconcile():refreshes+=1
	func action(raw):
		var cmd=JSON.parse_string(raw)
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
			if p!=app.profile or not p.get("commerce",{}).get("purchases",{}).has(key):early=true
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

func launch():
	app=load("res://scenes/main.tscn").instantiate()
	var slot=FaultStore.new(folder+"test.json",false,false,false,true)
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
			check(not mobile.purchase_busy and not mobile.overlay and app.profile==seed,"cancel without credit")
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
	check(hit_caption(["Silinmesini onayla","Confirm deletion"]) and cloud.calls==[["delete",provider=="apple"]],"one authenticated erasure")
	privacy.reply("delete",true,{"deleted":true})
	check(privacy.local_guest() and app.current_screen=="home" and cloud.token.is_empty(),"erasure drops session but keeps guest")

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
		restricted_delete("apple" if channel=="sandbox" else "google")
		environment("verified","production" if channel=="sandbox" else "sandbox")
		check(mobile.store_channel==channel and mobile.store_environment=="failed","no environment changes during replay")
		await close_app()
	check(hashes==files(source),"distribution kept guest files intact")

func run():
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
	print("SANDBOX ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
