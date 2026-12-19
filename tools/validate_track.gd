extends SceneTree
const T=preload("res://scripts/core/track_pilot.gd")
const E=preload("res://scripts/core/economy.gd")
const B=preload("res://scripts/core/production.gd")
var OUT="res://build/b51/regression/track/" if OS.has_environment("PF_REAL_APPDATA") else "res://build/b5/fixtures/"
var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
var path="user://isolated-b5/%s.json"%Time.get_ticks_usec()
var store=SaveStore.new(path,true)
var tx=ProfileTransactions.new(store,levels)
var checks=0
var failures=[]
var snapshots={}

class Interrupt extends SaveStore:
	func _replace_primary(_temporary: String) -> Error:
		return ERR_CANT_CREATE

func check(value: bool, label: String) -> void:
	checks+=1
	if not value:
		failures.append(label)
		printerr("FAIL: "+label)

func saved(p: Dictionary) -> Dictionary:
	check(store.save_profile(p),"write "+store.last_error)
	var loaded=SaveStore.new(path,true).load_profile(levels)
	check(loaded==store.last_saved_profile,"exact reload")
	return loaded

func board(p: Dictionary, id: int, moves: Array=[]) -> Dictionary:
	var q=p.duplicate(true)
	q.active=FactoryRules.new_state(levels[id-1])
	for m in moves:
		q.active=FactoryRules.cut(q.active,levels[id-1],m.recipe,Vector2i(m.x,m.y),m.rotation)
	FactoryAssists.sync(q,levels,"campaign")
	return saved(q)

func fixture(p: Dictionary, name: String) -> void:
	check(store._write_document(OUT+name+".json",p),"write fixture "+name)

func req(p: Dictionary,kind: String) -> Dictionary:
	var ctx=p.assists.attempts.campaign
	var level=levels[p.active.level_id-1]
	var key=FactorySolver.state_key(p.active,level)
	return {"type":kind,"mode":"campaign","attempt":ctx.id,"state_key":key,"serial":ctx.serial,
		"operation":ctx.id+":"+kind+":"+(key if kind=="hint" else str(ctx.serial)),"status":"SOLVED","path":level.solution}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var p=store.load_profile(levels)
	for i in range(301):
		if i:
			var r=E.completion(p,i,levels)
			check(r.ok and r.event.coins==100 and not r.event.has("shipment") and not r.event.track_undo,"free campaign %d"%i)
			p=r.profile
			check(p.assists.wallet==8+2*floori(i/5.0) and p.unlocked==mini(i+1,300),"normal reward %d"%i)
			check(B.stock(p.economy,"trial")==0 and B.stock(p.economy,"rescue")==0,"no old boxes")
		if i in [0,1,2,3,5,7,8,10,13,19,34,35,36,116,295,296,299,300]:
			snapshots[i]=saved(p)
			var q=T.quote(p)
			check(q.short==maxi(0,300-i*100) and q.car==(i>=2) and q.late==(i>295),"quote %d"%i)
			if i<3: check(not T.install(tx,p,q).ok,"insufficient")
			fixture(snapshots[i],"p%d"%i)
	check(not tx.complete(p,301).ok and p.unlocked==300,"no 301")
	check(not tx.produce(p,{}).ok and B.quote(p,"upgrade").is_empty(),"no belt")
	var price=snapshots[3].duplicate(true)
	for n in [0,100,200,299,300,301]:
		price.economy.wallet=n
		var q=T.quote(price)
		check(q.cost==300 and q.short==maxi(0,300-n),"price boundary "+str(n))
		if n!=300: check(not T.install(tx,price,q).ok,"short or incoherent wallet")
	for n in [295,296,299,300]:
		var late=T.install(tx,snapshots[n],T.quote(snapshots[n]))
		check(late.ok and T.remaining(late.profile,"hint")==1 and T.remaining(late.profile,"undo")==0,"late %d"%n)
		for i in range(n+1,301): late=tx.complete(late.profile,i)
		check(T.remaining(late.profile,"undo")==int(n==295),"cap %d"%n)
	var original=saved(snapshots[3])
	var broken=Interrupt.new(path,true)
	broken.load_profile(levels)
	var failing=ProfileTransactions.new(broken,levels)
	var offer=T.quote(original)
	check(not T.install(failing,original,offer).ok and broken.last_error=="primary_replace_failed","failed primary")
	check(SaveStore.new(path,true).load_profile(levels)==original and FileAccess.file_exists(path+".tmp"),"interrupted transaction ignored")
	var r=T.install(tx,original,offer)
	check(r.ok and r.profile.economy.wallet==0 and T.remaining(r.profile,"hint")==1,"atomic install at 3")
	p=r.profile
	fixture(p,"built")
	check(not T.install(tx,p,offer).ok and not T.install(tx,snapshots[7],offer).ok,"double and stale")
	check(store._read_usable_document(path+".bak")==p,"first post-purchase backup keeps receipt")
	check(saved(p)==p,"reload keeps receipt")
	var f=FileAccess.open(path,FileAccess.WRITE)
	f.store_string("interrupted")
	f.close()
	var recover=SaveStore.new(path,true)
	check(recover.load_profile(levels)==p and recover.last_load_source=="backup","backup exact")
	check(not T.install(tx,p,T.quote(p)).ok,"no second refund")
	var fake=p.duplicate(true)
	fake.economy.track.receipt.cost=0
	check(not store.save_profile(fake),"wrong price refused")
	var normal=SaveStore.new("user://isolated-b5/normal.json")
	normal.load_profile(levels)
	check(not normal.save_profile(p) and not store.save_profile(normal.fresh_profile()),"both namespaces reject cross-use")
	var everyday=E.daily_completion(p,"2026-12-18",levels)
	check(everyday.ok and T.remaining(everyday.profile,"undo")==0 and everyday.profile.assists.wallet==9,"daily unaffected")
	var test_buy=FactoryPacks.deliver(p,{"platform":"ios","kind":"consumable","product":"com.ilkerakbal.punchfactory.coins_500","quantity":1,"id":"12345","proof":"test","bundle":FactoryPacks.BUNDLE,"revoked":false})
	check(test_buy.ok and T.remaining(test_buy.profile,"undo")==0 and saved(test_buy.profile).economy.wallet==500,"synthetic purchase separate")
	for n in range(4,14):
		r=tx.complete(p,n)
		p=r.profile
		check(r.ok and r.event.track_undo==(n in [8,13]) and T.remaining(p,"undo")==floori((n-3)/5.0),"undo award %d"%n)
		check(tx.complete(p,n).profile==p and not tx.complete(p,n).event.get("track_undo",false),"replay %d"%n)
		if n in [7,8,13]: fixture(p,"built%d"%n)
	var play=board(p,4)
	var hint=req(play,"hint")
	var unknown=hint.duplicate(true)
	unknown.status="UNKNOWN"
	check(not tx.assist(play,unknown).ok,"unknown")
	unknown.status="SOLVED"
	unknown.path=[]
	check(not tx.assist(play,unknown).ok and not tx.assist(play,req(play,"undo")).ok,"invalid hints and empty undo")
	check(not failing.assist(play,hint).ok and saved(play)==play,"failed hint")
	r=tx.assist(play,hint)
	check(r.ok and r.event.diamonds_spent==0 and T.remaining(r.profile,"hint")==0,"free proved hint")
	check(tx.assist(saved(r.profile),hint).profile==r.profile,"free reopen")
	var cut=levels[3].solution[0]
	var next=board(r.profile,4,[cut])
	var undo=req(next,"undo")
	check(not failing.assist(next,undo).ok and saved(next)==next,"failed undo")
	r=tx.assist(next,undo)
	check(r.ok and r.profile.active.history.is_empty() and r.event.diamonds_spent==0 and T.remaining(r.profile,"undo")==1,"free valid undo")
	check(tx.assist(r.profile,undo).profile==r.profile,"no double undo")
	var second=board(r.profile,4,[cut])
	r=tx.assist(second,req(second,"undo"))
	check(r.ok and T.remaining(r.profile,"undo")==0 and r.event.diamonds_spent==0,"second free undo")
	var third=board(r.profile,4,[cut])
	r=tx.assist(third,req(third,"undo"))
	check(r.ok and r.event.diamonds_spent==1 and T.remaining(r.profile,"undo")==0,"paid undo price restored")
	var paid=board(r.profile,4)
	var demand=req(paid,"hint")
	demand.free_only=true
	check(not tx.assist(paid,demand).ok,"stale grant never debits")
	demand.erase("free_only")
	check(tx.assist(paid,demand).event.diamonds_spent==2,"normal price restored")
	play=board(snapshots[3],3)
	r=tx.assist(play,req(play,"hint"))
	check(r.ok and r.event.diamonds_spent==2,"paid before track")
	p=T.install(tx,r.profile,T.quote(r.profile)).profile
	r=tx.assist(saved(p),req(p,"hint"))
	check(r.ok and T.remaining(r.profile,"hint")==1,"old paid hint takes no grant")
	legacy(normal)
	for id in [13,16,18,19,36,116]:
		fixture(board(snapshots[116],id),"game%d"%id)
	fixture(board(snapshots[35],35,levels[34].trap_path),"loss")
	fixture(board(snapshots[299],300,levels[299].solution.slice(0,-1)),"last")
	await ui()
	print("TRACK PILOT ",checks," checks, ",failures.size()," failures")
	quit(int(not failures.is_empty()))

func legacy(normal: SaveStore) -> void:
	var old=normal.fresh_profile()
	for i in range(1,36): old=E.completion(old,i,levels).profile
	for tier in range(4):
		if tier:
			old=E.command(old,{"type":"purchase","item_id":"press","target_tier":tier},levels).profile
		var p=saved(T.enroll(old))
		var spend=[0,100,300,600][tier]
		check(p.economy.track.invested==spend and p.economy.wallet==3500-spend,"credit "+str(spend))
		check(T.built(p)==(tier>=2) and T.remaining(p,"hint")==int(tier>=2),"one grant")
		if tier==1:
			check(T.quote(p).cost==200 and T.install(tx,p,T.quote(p)).profile.economy.wallet==3200,"partial")
		check(T.enroll(saved(p))==p and p.economy.production==old.economy.production,"retain overpayment")
		check(B.stock(p.economy,"trial")==4 and B.stock(p.economy,"rescue")==3,"legacy stock")
		var next=E.completion(p,36,levels).profile
		for i in range(37,46): next=E.completion(next,i,levels).profile
		check(B.stock(next.economy,"trial")==4 and B.stock(next.economy,"rescue")==3,"only old stock")
	var profile=saved(T.enroll(old))
	var play=board(profile,35)
	var t=tx.trial(play,B.quote(play,"trial",true),levels[34].solution[0])
	check(t.ok and B.trial_paid(t.profile) and t.profile.economy.wallet==play.economy.wallet,"legacy use")
	check(tx.trial(saved(t.profile),{"reuse":B.access(t.profile)},levels[34].solution[0]).profile==t.profile,"repeat paid trial")
	fixture(t.profile,"trial")
	var stuck=board(profile,35,levels[34].trap_path)
	var search=FactoryRescueSearch.new(stuck,levels[34])
	while search.step()=="SEARCHING": pass
	var rescued=tx.rescue(stuck,B.quote(stuck,"rescue",true),search)
	check(rescued.ok and rescued.profile.active.history.size()==1 and B.stock(rescued.profile.economy,"rescue")==2,"legacy rescue")
	fixture(stuck,"legacy_lost")
	for id in ["showroom","bonus","hint_rooms"]:
		var historic=SaveStore.new("res://tests/fixtures/build3/"+id+".json").load_profile(levels)
		var enrolled=saved(T.enroll(historic))
		check(enrolled.economy.wallet==historic.economy.wallet and enrolled.commerce==historic.commerce and enrolled.assists==historic.assists and enrolled.economy.production==historic.economy.production,"keep legacy "+id)
		check(enrolled.economy.track.invested==T.investment(historic.economy),"catalog only "+id)
		if id=="hint_rooms": fixture(enrolled,"legacy")

func ui() -> void:
	var app=load("res://scripts/main.gd").new()
	app.store=store
	root.add_child(app)
	await process_frame
	app.profile=saved(snapshots[3])
	app.show_factory()
	await process_frame
	var screen=app.page.get_child(0)
	screen._ask()
	check(screen.cancel_quote() and app.profile==snapshots[3],"cancel")
	screen._ask()
	screen._commit()
	check(app.profile==snapshots[3] and screen.confirming,"double tap into confirmation rejected")
	# The guard runs on the monotonic clock. SceneTree timers include the
	# previous frame delta, which can be long after synchronous fixture work.
	var deadline=Time.get_ticks_msec()+350
	while Time.get_ticks_msec()<deadline: await process_frame
	check(Time.get_ticks_msec()>=screen.confirm_after_ms,"confirmation guard elapsed")
	screen._commit()
	screen._commit()
	check(T.built(app.profile) and app.profile.economy.wallet==0 and screen.world.driving,"commit first")
	var w=screen.world
	var snapshot=app.profile.duplicate(true)
	for i in 110: w._process(.1)
	var finish=w.ground
	w.lap(false)
	for i in 62: w._process(.1)
	check(not w.driving and w.ground==finish and app.profile==snapshot and saved(snapshot)==snapshot,"replay")
	w.hide()
	check(not w.is_processing(),"hidden world sleeps")
	app.show_home()
	app.show_factory()
	check(app.page.get_child(0).world.installed,"persists through navigation")
	FactoryPalette.configure({"reduced_motion":true})
	app.show_factory()
	w=app.page.get_child(0).world
	w.lap(false)
	check(not w.driving and not w.is_processing() and w.ground==finish,"reduced motion")
	FactoryPalette.configure({})
	app.start_level(4)
	check(app.game.trial_button==null and app.game.hint_button.caption.contains(app.t("pilot_free")),"no crafting")
	app.profile=saved(snapshots[300])
	app.session.setup(levels[-1])
	app._new_page("result")
	FactoryMenus.result(app)
	app.start_level(301)
	check(app.current_screen=="result","UI end")
	app.sound.suspend(true)
	await create_timer(.15).timeout
	app.queue_free()
	await process_frame
	await create_timer(.15).timeout
