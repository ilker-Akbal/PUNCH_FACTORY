extends SceneTree
var checks=0
var errors=0
func check(ok:bool,what:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what)
func _initialize():call_deferred("run")
func run():
	var lv=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	upgrade_build4(lv)
	var path="user://test52-"+str(Time.get_ticks_usec())+"/save.json"
	var old=SaveStore.new(path)
	var p=old.load_profile(lv)
	for i in range(1,5):p=FactoryEconomy.completion(p,i,lv).profile
	FactoryAssists.sync(p,lv)
	check(old.save_profile(p),"legacy setup")
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(path,false,false,false,true)
	root.add_child(app)
	await process_frame
	var service=app.mobile.privacy
	check(app.current_screen=="age","neutral first page")
	check(app.profile.completed==p.completed and app.profile.ad_progress.count==0 and CircuitBook.present(app.profile),"legacy migration")
	service.choose("teen")
	check(not service.policy and not service.started and not service.consent and not service.can_offer(),"safe path")
	service.choose("adult")
	check(not service.adult() and not service.allow_purchase(),"no switch")
	check(app.store.load_profile(lv).audience.group=="teen","persistent age")
	app.show_shop()
	check(app.current_screen=="choices","parent controls")
	check(service.route("support")=="" and service.route("privacy")=="","no external link")
	service.support()
	check(app.current_screen=="choices","no child link opens")
	app.show_home()
	for i in range(5,13):
		var res=app.transactions.complete(app.profile,i)
		check(res.ok and res.event.interstitial==(i%4==0),"cadence "+str(i))
		app.profile=res.profile
		var duplicate=app.transactions.complete(app.profile,i)
		check(not duplicate.event.get("interstitial",false),"duplicate")
	check(app.store.load_profile(lv).ad_progress.count==8,"committed")
	check(not AdPolicy.territory({},"android",34,"TR"),"no market")
	for i in 9:
		var w=CityDiscovery.world(app.profile.economy,i)
		var due=0
		for step in 4:due+=CircuitBook.price(i*4+step)
		check(w.next_cost==CircuitBook.price(i*4) and w.remaining_cost==due,"price")
	var title=app.profile.economy.wallet
	var r=app.transactions.build_circuit(app.profile,CircuitBook.quote(app.profile.economy))
	check(r.ok and r.profile.economy.wallet==title-300 and CityDiscovery.world(r.profile.economy,0).remaining_cost==1200,"debit")
	var recovered=app.store.load_profile(lv)
	check(recovered==r.profile,"restart")
	var backup=app.store._read_usable_document(path+".bak")
	check(backup==r.profile,"backup")
	for n in [1,2,3,4,5,6,7,8,9]:
		app.profile=recovered
		app.show_factory()
		app.page.get_node("CircuitHub").select(n-1)
		await process_frame
		check(app.profile==recovered,"free")
	var adult_store=SaveStore.new("user://adult"+str(Time.get_ticks_usec())+"/save.json",false,false,false,true)
	app.store=adult_store
	app.transactions=load("res://scripts/services/profile_transactions.gd").new(adult_store,lv)
	app.profile=adult_store.load_profile(lv)
	service.age_screen()
	service.choose("adult")
	check(service.adult(),"adult")
	for lang in ["tr","en"]:
		app.locale.language=lang
		for key in service.Routes.PAGES:
			check(service.route(key)=="https://ilker-akbal.github.io/punch-factory/"+lang+"/"+service.Routes.PAGES[key],"localized "+key)
			service.support(key)
			check(app.current_screen=="support","link preview")
	check(service.route("../foo")=="" and service.route("privacy?q=")=="","no injection")
	service.enable_test=true
	service.policy=true
	service.account()
	var captions=[]
	for node in app.page.find_children("*","FactoryButton",true,false):captions.append(node.caption)
	check(not "Sign in with Apple" in captions and not "Sign in with Google" in captions,"hide unavailable sign in")
	service.earn()
	check(app.current_screen=="account" and not service.can_offer() and not service.offers_visible(),"no verification, no award")
	service.withdraw()
	check(not service.offers_visible() and service.adult() and adult_store.load_profile(lv).audience.version==2,"withdraw persistent")
	service.handle({"kind":"consent","status":"ready","can_request_ads":true})
	check(not service.consent,"stale consent")
	service.user="isolated"
	service.available={"progress":{"rev":0,"state":{}}}
	var peer={"rev":1,"state":{"board":{},"settings":app.profile.settings,"completed":[1]}}
	var guest=app.profile.duplicate(true)
	check(service.apply_state(peer) and app.profile.completed==[1],"account state")
	check(app.profile.audience.version==2 and app.store.path!=adult_store.path,"separate local files")
	check(not service.apply_state({"rev":1,"state":{"board":{},"settings":{},"completed":[301]}}),"reject invalid")
	service.clear_session()
	check(app.profile==guest and service.user.is_empty() and app.store==adult_store,"guest restored")
	var old_epoch=service.epoch
	service.user="synthetic-user"
	service.available={"progress":{"rev":0,"state":{}}}
	check(service.apply_state(peer),"synthetic account cache")
	var cache=app.store.path
	service.wallet={"coins":200,"diamonds":8}
	service.issued={"fixture":"hint"}
	service.busy="deleting"
	service.reply("delete",true,{"deleted":true})
	check(not FileAccess.file_exists(cache) and not FileAccess.file_exists(cache+".bak"),"separate account cache removed")
	check(app.store==adult_store and adult_store.load_profile(lv)==guest and service.wallet.is_empty() and service.issued.is_empty(),"deletion restores guest and clears pending state")
	service.busy="login"
	service.handle({"kind":"auth","status":"ok","epoch":old_epoch,"token":"stale-fixture"})
	check(service.remote.token.is_empty() and service.user=="","ignore old session events")
	service.busy=""
	app.sound.suspend(true)
	await create_timer(.35).timeout
	app.queue_free()
	await create_timer(.35).timeout
	print("RELEASE52 ",checks," failures ",errors)
	quit(0 if errors==0 else 1)

func upgrade_build4(lv):
	var path="user://qa-b4-"+str(Time.get_ticks_usec())+"/progress.json"
	var legacy=SaveStore.new(path)
	var p=legacy.load_profile(lv)
	for n in range(1,106):p=FactoryEconomy.completion(p,n,lv).profile
	p=FactoryEconomy.command(p,{"type":"purchase_room_look","look_id":"copper_workshop"},lv).profile
	p=FactoryEconomy.command(p,{"type":"purchase","item_id":"press","target_tier":1},lv).profile
	check(CircuitBook.credit_for(p.economy)==1600,"eligible legacy investments")
	p=FactoryCommerce.receipt(p,{"platform":"ios","id":"77","product":FactoryCommerce.product_id("ios"),"bundle":FactoryPacks.BUNDLE,"proof":"legacy-fixture","revoked":false}).profile
	for sku in ["coins_500","diamonds_10"]:
		var proof={"platform":"ios","kind":"consumable","product":FactoryPacks.BUNDLE+"."+sku,"quantity":1,"id":"12345" if sku=="coins_500" else "12346","proof":"fixture","bundle":FactoryPacks.BUNDLE,"revoked":false}
		var delivery=FactoryPacks.deliver(p,proof)
		check(delivery.ok,"synthetic Build 4 consumable")
		p=delivery.profile
	var level=lv[34]
	var move=level.solution[0]
	p.active=FactoryRules.cut(FactoryRules.new_state(level),level,move.recipe,Vector2i(move.x,move.y),move.rotation)
	FactoryAssists.sync(p,lv,"campaign")
	check(legacy.save_profile(p),"save legacy transaction")
	var attempt=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,level)
	var charge=ProfileTransactions.new(legacy,lv).assist(p,{"type":"hint","mode":"campaign","attempt":attempt.id,"serial":attempt.serial,"state_key":key,"operation":attempt.id+":hint:"+key,"status":"SOLVED","path":level.solution.slice(1),"remaining_ms":1000})
	check(charge.ok and charge.profile.assists.wallet==p.assists.wallet-2,"legacy paid hint")
	p=legacy.load_profile(lv)
	check(p.schema_version==7 and not p.has("audience") and not CircuitBook.present(p.economy) and p.active.history.size()==1,"Build 4 profile")
	# Migrate the synthetic Build 4 snapshot into a distinct TestFlight slot.
	var original=[FileAccess.get_sha256(path),FileAccess.get_sha256(path+".bak")]
	var guest=SaveStore.new(path,false,false,false,true)
	var fork=guest.sandbox_copy(path+".test")
	var copy=fork.load_profile(lv)
	check(copy.active==p.active and copy.assists==p.assists and copy.completed==p.completed,"sandbox preserves active board and paid hint")
	check(copy.commerce==p.commerce and FactoryCommerce.owns(copy) and copy.economy.wallet==p.economy.wallet,"sandbox preserves old ledger")
	check(CircuitBook.credit_for(copy.economy)==1600 and fork.save_profile(copy) and fork.confirm_delivery(copy),"separate city migration")
	var test_order={"platform":"ios","kind":"consumable","product":FactoryPacks.BUNDLE+".coins_500","quantity":1,"id":"12347","proof":"fixture","bundle":FactoryPacks.BUNDLE,"revoked":false}
	var added=ProfileTransactions.new(fork,lv).commerce(copy,FactoryPacks.deliver(copy,test_order))
	check(added.ok and added.profile.economy.wallet==p.economy.wallet+500,"separate test balance")
	for cycle in 2:
		var reopened=guest.sandbox_copy(path+".test").load_profile(lv)
		check(reopened==added.profile and FactoryPacks.deliver(reopened,test_order).profile==reopened,"sandbox restart and replay")
	check(original==[FileAccess.get_sha256(path),FileAccess.get_sha256(path+".bak")] and legacy.load_profile(lv)==p,"original Build 4 files unchanged")
	var first={}
	for cycle in 3:
		var upgrade=SaveStore.new(path,false,false,false,true)
		var current=upgrade.load_profile(lv)
		check(upgrade.last_load_source=="primary" and current.active==p.active and current.assists==p.assists,"preserve cut, history and hint")
		check(current.economy.wallet==p.economy.wallet and current.economy.production==p.economy.production,"preserve net spend")
		check(FactoryCommerce.owns(current) and current.commerce==p.commerce and FactoryPacks.total(current,"coins")==500 and FactoryPacks.total(current,"diamonds")==10,"preserve purchases")
		check(CircuitBook.credit_for(current.economy)==1600,"preserve credit")
		check(not FactoryAssists.paid_hint(current,"campaign",lv).is_empty(),"preserve hint proof")
		if cycle==0:
			check(upgrade.save_profile(current) and upgrade.confirm_delivery(current),"commit migration")
			first=upgrade.load_profile(lv)
		else:check(current==first,"no second investment or refund")
