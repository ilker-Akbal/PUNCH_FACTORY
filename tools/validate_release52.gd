extends SceneTree

class AgeStore extends SaveStore:
	var fail_write=false
	func _replace_primary(temp:String) -> Error:
		return ERR_CANT_CREATE if fail_write else super._replace_primary(temp)

var credit_screens=[]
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
	online_costs(lv)
	await age_groups(lv)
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
		check(res.ok and res.event.interstitial==(i in [7,10]),"cadence "+str(i))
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
		var current=app.page.get_node("CircuitHub")
		# The headless renderer can race a background texture allocation
		# against another synchronous load within one frame. Exercise and
		# verify the real prefetch before switching to the next world.
		var deadline=Time.get_ticks_msec()+5000
		while not current.in_flight.is_empty() and Time.get_ticks_msec()<deadline:
			await process_frame
		check(current.in_flight.is_empty() and not current.warm_images.is_empty(),"factory upgrade texture ready")
		current.select(n-1)
		check(current.index==n-1 and (n==1 or current.art.actor!=null),"factory preview texture ready")
		await process_frame
		check(app.profile==recovered,"free")
	for sample in credit_screens:
		for language in ["tr","en"]:
			app.locale.language=language
			app.profile=sample
			app.show_factory()
			await process_frame
			var hub=app.page.get_node("CircuitHub")
			var action=hub.shown_button
			var zero_price="0 Jeton" if language=="tr" else "0 coins"
			var credit=CircuitBook.quote(sample.economy).credit
			var explanation=("Eski fabrika yatırımından %d Jeton" if language=="tr" else "%d coins from past upgrades")%credit
			check(action!=null and zero_price in action.caption and not "Ücretsiz" in action.caption and not "Free" in action.caption,"zero debit displayed")
			check(action!=null and explanation in action.accessibility_name,"spoken credit")
			check(hub.find_children("*","Label",true,false).any(func(l):return explanation in l.text),"visible credit")
	app.profile=recovered
	var adult_store=SaveStore.new("user://adult"+str(Time.get_ticks_usec())+"/save.json",false,false,false,true)
	app.store=adult_store
	app.transactions=load("res://scripts/services/profile_transactions.gd").new(adult_store,lv)
	app.profile=adult_store.load_profile(lv)
	service.age_screen()
	service.choose("adult")
	check(service.adult(),"adult")
	for lang in ["tr","en"]:
		app.locale.language=lang
		for key in service.Routes.PAGES.keys()+["delete_account"]:
			if key=="delete_account":check(service.route(key)=="","no external deletion URL")
			else:check(service.route(key)=="https://ilker-akbal.github.io/punch-factory/"+lang+"/"+service.Routes.PAGES[key],"localized "+key)
			service.support(key)
			check(app.current_screen==("delete" if key=="delete_account" else "support"),"account deletion stays in the game")
			if key=="delete_account":
				for label in app.page.find_children("*","Label",true,false):
					check(not "@" in label.text and not "mailto:" in label.text,"no email on deletion route")
				for button in app.page.find_children("*","FactoryButton",true,false):
					check(not button.caption in ["Sayfayı aç","Open page","E-postayı kopyala","Copy email address"],"no external deletion action")
	check(service.route("../foo")=="" and service.route("privacy?q=")=="","no injection")
	service.enable_test=true
	service.policy=true
	service.account()
	var captions=[]
	for node in app.page.find_children("*","FactoryButton",true,false):captions.append(node.caption)
	check(not "Sign in with Apple" in captions and not "Sign in with Google" in captions,"hide unavailable sign in")
	service.earn()
	check(app.current_screen=="account" and not service.can_offer() and not service.offers_visible(),"no verification, no award")
	service.banner_height=178.0
	service.banner_reserved=true
	service.handle({"kind":"banner","status":"failed","generation":service.generation-1})
	check(service.banner_reserved and service.banner_height>0,"ignore obsolete failure")
	service.handle({"kind":"banner","status":"failed","generation":service.generation})
	check(not service.banner_reserved and service.banner_height==0,"failed banner gives space back")
	app.completion_event.interstitial=true
	var instant=Time.get_ticks_msec()
	service.purchase_cooldown()
	check(service.next_ms>=instant+120000 and not app.completion_event.has("interstitial"),"no ad after purchase")
	for status in ["denied","error","ready"]:
		service.handle({"kind":"consent","status":status,"can_request_ads":false})
		check(not service.consent and not service.ad_ready,"UMP refusal or unavailable")
	service.handle({"kind":"consent","status":"denied","can_request_ads":true})
	check(not service.consent,"refusal wins over status bit")
	service.handle({"kind":"consent","status":"ready","can_request_ads":true})
	check(service.consent and service.page_ready(),"independent UMP test path")
	var previous_config=service.service.config.duplicate(true)
	service.enable_test=false
	service.service.config.environment="distribution"
	service.service.config.live_traffic=true
	service.checked_page=service.generation
	service.ads_until=Time.get_ticks_msec()+1000
	check(service.page_ready(),"current edge approval")
	service.checked_page-=1
	check(not service.page_ready(),"a previous page cannot authorize a new one")
	service.policy_reply("ad-policy",false,{},service.policy_revision,service.user)
	check(not service.policy and not service.consent and not service.service.config.live_traffic and app.current_screen=="account","edge outage disables ads only")
	service.service.config=previous_config
	service.enable_test=true
	service.policy=true
	service.withdraw()
	check(not service.offers_visible() and service.adult() and adult_store.load_profile(lv).audience.version==2,"withdraw persistent")
	service.handle({"kind":"consent","status":"ready","can_request_ads":true})
	check(not service.consent,"stale consent")
	service.recheck_ads()
	check(app.profile.audience.version==1 and not service.consent,"recheck does not consent")
	service.withdraw()
	check(app.profile.audience.version==2 and not service.consent,"second withdrawal persists")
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
	service.reply("session",true,{"delete_only":true,"account":"12345678-1234-1234-1234-123456789012","provider":"google","apple_linked":false})
	check(service.delete_only and not service.allow_purchase() and not service.can_offer(),"withdrawn grant cannot spend")
	service.sync_screen()
	check(app.current_screen=="account","restricted session cannot merge")
	service.delete_screen()
	check(app.current_screen=="delete" and app.profile==guest,"delete path without advertising consent")
	service.clear_session()
	app.sound.suspend(true)
	await create_timer(.35).timeout
	app.queue_free()
	await create_timer(.35).timeout
	print("RELEASE52 ",checks," failures ",errors)
	quit(0 if errors==0 else 1)

func age_groups(lv):
	var groups=["child","teen","adult"]
	for lang in ["tr","en"]:
		var captions=["13 yaş altı","13–17 yaş","18 yaş ve üstü"] if lang=="tr" else ["Under 13","13–17","18 or over"]
		for index in groups.size():
			var storage=AgeStore.new("user://ages-%d/save.json"%Time.get_ticks_usec(),false,false,false,true)
			var seed=storage.load_profile(lv)
			seed.settings.language=lang
			if lang=="en" or index==1:
				seed.settings.text_size="large"
				seed.settings.high_contrast=true
			if lang=="en":
				seed.audience={"group":"unknown","version":2}
			seed=ProfileTransactions.new(storage,lv).complete(seed,1).profile
			FactoryAssists.sync(seed,lv)
			check(storage.save_profile(seed),"age fixture "+storage.last_error)
			var app=load("res://scenes/main.tscn").instantiate()
			app.store=storage
			root.add_child(app)
			await process_frame
			var gate=app.mobile.privacy
			var original=app.profile.duplicate(true)
			var buttons=app.page.find_children("*","FactoryButton",true,false)
			check(app.current_screen=="age" and buttons.size()==3,"three choices on new and legacy saves")
			if buttons.size()!=3:
				app.queue_free()
				continue
			for i in buttons.size():
				var b=buttons[i]
				check(b.caption==captions[i] and b.size==buttons[0].size and not b.disabled and not b.primary,"equal age options")
			var boxes=[]
			FactoryLayout.collect(app.page,boxes)
			for box in boxes:
				check(box.get("text_fits",true) and box.get("caption_fits",true),"age text fits "+lang)
			var bottom=0.0
			for item in app.page.get_children():
				check(item.position.y>=bottom and item.position.y+item.size.y<=1280,"no age overlap")
				bottom=item.position.y+item.size.y
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			for bad in ["unknown","unset","",true,0,null]:
				gate.choose(bad)
			check(app.current_screen=="age" and app.profile==original and not gate.started and not gate.consent,"invalid choices do nothing")
			storage.fail_write=true
			gate.choose("adult")
			check(app.current_screen=="age" and app.profile==original and app.save_failed and not gate.adult(),"failed write blocks adult access")
			storage.fail_write=false
			var selected=buttons[index]
			for down in [true,false]:
				var touch=InputEventScreenTouch.new()
				touch.pressed=down
				touch.position=selected.size/2
				selected.gui_input.emit(touch)
			var expected=original.duplicate(true)
			expected.audience.group=groups[index]
			gate.choose(groups[(index+1)%3])
			check(app.current_screen=="home" and app.profile==expected and not gate.consent,"only selected group changes")
			check(not gate.can_offer() and gate.remote.token.is_empty(),"age choice grants no permissions")
			var reopened=SaveStore.new(storage.path,false,false,false,true)
			gate.change_store(reopened,reopened.load_profile(lv))
			app.show_home()
			check(app.current_screen=="home" and app.profile==expected,"age persists with progress and ad preferences")
			app.queue_free()
			await process_frame

func upgrade_build4(lv):
	var path="user://qa-b4-"+str(Time.get_ticks_usec())+"/progress.json"
	var legacy=SaveStore.new(path)
	var p=legacy.load_profile(lv)
	for n in range(1,106):p=FactoryEconomy.completion(p,n,lv).profile
	p=FactoryEconomy.command(p,{"type":"purchase_room_look","look_id":"copper_workshop"},lv).profile
	p=FactoryEconomy.command(p,{"type":"purchase","item_id":"press","target_tier":1},lv).profile
	check(CircuitBook.credit_for(p.economy)==1600,"eligible legacy investments")
	station_credit(p.duplicate(true),lv)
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

func station_credit(legacy,lv):
	var fresh=SaveStore.new("user://no-credit-%d/new.json"%Time.get_ticks_usec(),false,false,false,true).load_profile(lv)
	for i in range(1,4):fresh=FactoryEconomy.completion(fresh,i,lv).profile
	var price=CircuitBook.quote(fresh.economy)
	check(price.credit==0 and price.cost==300 and fresh.economy.wallet==300,"new player pays full track price")
	var built=CircuitBook.build(fresh,price)
	check(built.economy.wallet==0 and CircuitBook.quote(built.economy).cost==300,"no repeatable new-player credit")
	# Reproduce the TestFlight report using only purchases from the old catalogue.
	for part in ["press","showcase","pedestal","ceiling_light"]:
		for tier in range(legacy.economy.owned[part]+1,4):
			legacy=FactoryEconomy.command(legacy,{"type":"purchase","item_id":part,"target_tier":tier},lv).profile
	for count in [12,16]:
		if count==16:
			for n in range(106,151):legacy=FactoryEconomy.completion(legacy,n,lv).profile
			legacy=FactoryEconomy.command(legacy,{"type":"purchase_room_look","look_id":"modern_gallery"},lv).profile
			for tier in [1,2]:
				legacy=FactoryEconomy.command(legacy,{"type":"purchase","item_id":"packing_table","target_tier":tier},lv).profile
		var file="user://city-credit-%d/old.json"%Time.get_ticks_usec()
		var old=SaveStore.new(file)
		old.load_profile(lv)
		FactoryAssists.sync(legacy,lv)
		check(old.save_profile(legacy),"save prior investments")
		var migrated=SaveStore.new(file,false,false,false,true)
		var p=migrated.load_profile(lv)
		var credit=5700 if count==12 else 8400
		check(CircuitBook.credit_for(p.economy)==credit,"investment value %d"%credit)
		for i in count:
			var offer=CircuitBook.quote(p.economy)
			if i==count-1:credit_screens.append(p.duplicate(true))
			check(offer.cost==0 and offer.credit==CircuitBook.price(i),"past investment covers step %d"%i)
			p=CircuitBook.build(p,offer)
			check(CircuitBook.build(p,offer).is_empty(),"spent credit cannot replay")
		check(p.economy.wallet==legacy.economy.wallet and migrated.save_profile(p),"preserve balance")
		var next=CircuitBook.quote(migrated.load_profile(lv).economy)
		check(next.step==count and next.credit==0 and next.cost==(1200 if count==12 else 1500),"credit exhausted once")

func online_costs(levels):
	var path="user://costs-%d/profile.json"%Time.get_ticks_usec()
	var storage=SaveStore.new(path,false,false,false,true)
	storage.account_owner="account-one".sha256_text()
	var t=ProfileTransactions.new(storage,levels)
	var p=storage.load_profile(levels)
	p.audience.group="adult"
	for i in range(1,4):
		p=t.complete(p,i).profile
	var level=levels[3]
	p.active=FactoryRules.new_state(level)
	FactoryAssists.sync(p,levels,"campaign")
	check(storage.save_profile(p),"funded save initial")
	var coins=p.economy.wallet
	var diamonds=p.assists.wallet
	for kind in ["hint","undo"]:
		if kind=="undo":
			var move=level.solution[0]
			p.active=FactoryRules.cut(p.active,level,move.recipe,Vector2i(move.x,move.y),move.rotation)
			FactoryAssists.sync(p,levels)
		var ctx=p.assists.attempts.campaign
		var key=FactorySolver.state_key(p.active,level)
		var op=ctx.id+(":hint:"+key if kind=="hint" else ":undo:"+str(ctx.serial))
		var request={"type":kind,"mode":"campaign","serial":ctx.serial,"attempt":ctx.id,"state_key":key,"operation":op,"status":"SOLVED","path":level.solution}
		var id=FactoryPacks.Costs.command(storage.account_owner,op)
		p.commerce.outbox={"id":id,"fund":"diamonds"}
		check(storage.save_profile(p),"pending command "+kind)
		p=storage.load_profile(levels)
		check(not t.assist(p,request,"bad").ok,"reject wrong command")
		if kind=="hint":
			var split=p.duplicate(true)
			split.commerce.outbox.part=1
			var mixed=t.assist(split,request,id)
			check(mixed.ok and mixed.profile.assists.wallet==diamonds-1 and FactoryPacks.Costs.amount(mixed.profile,"diamonds")==1,"split hint uses exactly two diamonds")
			check(storage.save_profile(p),"restore independent full-cost fixture")
		var result=t.assist(p,request,id)
		check(result.ok and result.profile.assists.wallet==diamonds and not result.profile.commerce.has("outbox"),"account expense "+kind)
		if not result.ok:return
		p=result.profile
		check(t.assist(p,request,id).profile==p,"no second account expense")
	var paid=FactoryPacks.Costs.build(p,storage.account_owner,CircuitBook.quote(p.economy))
	check(not paid.is_empty() and paid.economy.wallet==coins and storage.save_profile(paid),"online city does not spend local coins")
	if paid.is_empty():return
	check(FactoryPacks.total(paid,"coins")==0 and FactoryPacks.total(paid,"diamonds")==0,"no fabricated store receipts")
	check(FactoryPacks.Costs.amount(paid,"coins")==300 and FactoryPacks.Costs.amount(paid,"diamonds")==3,"matches exact confirmed costs")
	var saved=storage.last_saved_profile.duplicate(true)
	check(storage.load_profile(levels)==saved and storage.confirm_delivery(saved),"primary and backup")
	var combined=FactoryPacks.Costs.build(saved,storage.account_owner,CircuitBook.quote(saved.economy),100)
	check(not combined.is_empty() and combined.economy.wallet==coins-200 and FactoryPacks.Costs.amount(combined,"coins")==400,"city second step combines 200 local and 100 online")
	check(storage.save_profile(combined) and storage.load_profile(levels)==storage.last_saved_profile,"mixed receipts round-trip")
	check(FactoryPacks.Costs.build(saved,storage.account_owner,CircuitBook.quote(saved.economy),301).is_empty(),"no oversubsidy")
	var bad=saved.duplicate(true)
	bad.commerce.funded.expenses["city:1"]="wrong"
	check(not storage.save_profile(bad),"reject altered debit")
	storage.account_owner="other".sha256_text()
	check(not storage.save_profile(saved),"no other account")
	storage.account_owner=""
	check(not storage.save_profile(saved),"no import into guest")
