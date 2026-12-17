extends SceneTree
const E=preload("res://scripts/core/economy.gd")
const B=preload("res://scripts/core/production.gd")
const R=preload("res://scripts/core/rules.gd")
const OLD="res://tests/fixtures/build3/"
const QA="res://build/test-fixtures/b4/"
var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
var store=SaveStore.new("user://b4-test/progress.json")
var tx=ProfileTransactions.new(store,levels)
var failures=[]
var count=0
class Broken extends SaveStore:
	func _replace_primary(_temporary: String) -> Error: return ERR_CANT_CREATE

func check(ok: bool,label: String) -> void:
	count+=1
	if not ok:
		failures.append(label)
		printerr("FAIL: ",label)

func fixture(name: String) -> Dictionary:
	return SaveStore.new(OLD+name+".json").load_profile(levels)

func reopen(p: Dictionary) -> Dictionary:
	check(store.save_profile(p),"commit "+store.last_error)
	return store.load_profile(levels)

func board(p: Dictionary,id: int, moves: Array=[]) -> Dictionary:
	var data=levels[id-1]
	var q=p.duplicate(true)
	q.active=R.new_state(data)
	for m in moves: q.active=R.cut(q.active,data,m.recipe,Vector2i(m.x,m.y),m.rotation)
	FactoryAssists.sync(q,levels,"campaign")
	return reopen(q)

func qa_seed(p: Dictionary,name: String) -> void:
	check(store._write_document(QA+name+".json",reopen(p)),"QA "+name)

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(QA))
	store.load_profile(levels)
	var signatures=JSON.parse_string(FileAccess.get_file_as_string(OLD+"fingerprints.json"))
	for i in 200:
		check([store._level_signature(levels[i]),FactorySolver.context_key(levels[i])]==signatures[i],"Build 3 fingerprints "+str(i+1))
	migration()
	simulation()
	boosts()
	FileAccess.open("res://build/test-results/build4.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":count,"failures":failures}))
	print("Build 4 checks ",count," failures ",failures.size())
	quit(int(not failures.is_empty()))

func migration() -> void:
	for n in [0,1,4,5,9,10,35,60,65,199,200]:
		var p=fixture("progress"+str(n))
		check(p.schema_version==7 and p.content_version=="1.0.0" and p.completed.size()==n and p.unlocked==n+1,"actual schema 6 → 7 "+str(n))
		check(p.economy.wallet==n*100 and B.stock(p.economy,"trial")==floori((n+5)/10.0) and B.stock(p.economy,"rescue")==floori(n/10.0),"free stock "+str(n))
		check(reopen(p)==p,"idempotent "+str(n))
	for name in ["hint_rooms","partial","bonus","showroom"]:
		var old=store._read_document(ProjectSettings.globalize_path(OLD+name+".json"))
		var p=fixture(name)
		for k in ["commerce","settings","completed","active","active_signature","modes","assists"]:
			check(p[k]==old[k],"preserve "+name+" "+k)
		for k in ["owned","equipped","room_looks_owned","exhibits","room_looks_equipped","collection"]:
			check(p.economy[k]==old.economy[k],"keep "+name+" "+k)
		var refund={"hint_rooms":900,"partial":0,"bonus":600,"showroom":300}[name]
		check(p.economy.production.room_refund==refund and p.economy.wallet==old.economy.wallet+refund+(200 if name=="bonus" else 0),"room refund and separate bonus "+name)
		refund_recovery(name,p)
		if name=="showroom":
			check(p.economy.wallet==13500 and p.economy.exhibits.slice(0,2)==["car","robot"] and p.economy.room_looks_equipped.showroom=="modern_gallery","retained display")
			check(not p.modes.daily.is_empty() and not p.modes.endless.is_empty() and p.modes.rush.status=="PAUSED" and p.modes.rush.remaining_ms==73456,"three live modes preserved")
		if name=="hint_rooms":
			check(p.commerce.purchases.size()==2 and not p.commerce.receipts.is_empty() and not p.active.history.is_empty() and p.economy.wallet==5200 and p.assists.wallet==42,"purchased currencies, spending and cut history")
			check(B.belt(p.economy.owned)==3 and not FactoryAssists.paid_hint(p,"campaign",levels).is_empty(),"hint and full line")
			qa_seed(p,name)
		if name=="partial":
			var offer=B.quote(p,"upgrade")
			check(offer.parts==["work_light"] and offer.cost==100,"only missing part")
			var r=tx.produce(p,offer)
			check(r.ok and r.profile.economy.equipped==p.economy.equipped and B.belt(r.profile.economy.owned)==1,"disabled tools remain disabled")
		if name=="bonus": check(p.economy.deliveries==["carrier/1","carrier/2"],"old receipt skipped")
		check(reopen(p)==p,"no second refund "+name)
	var forged=store._read_document(ProjectSettings.globalize_path(OLD+"progress200.json"))
	forged.completed.append(201)
	forged.economy.rewarded_ids.append(201)
	forged.economy.wallet+=100
	check(not store._current_economy_valid(forged),"no schema 6 extra income")
	var forged6=store._read_document(ProjectSettings.globalize_path(OLD+"hint_rooms.json"))
	forged6.economy.wallet+=900
	check(not store._current_economy_valid(forged6),"no paying twice or new room prices before migration")

func refund_recovery(name: String,expected: Dictionary) -> void:
	# Each run starts with a frozen Build 3 file in the isolated test directory.
	var path=ProjectSettings.globalize_path("user://b4-test/migrate-"+name+".json")
	var broken=Broken.new(path)
	var source=ProjectSettings.globalize_path(OLD+name+".json")
	check(DirAccess.copy_absolute(source,path)==OK,"copy legacy "+name)
	check(broken.load_profile(levels)==expected,"first read "+name)
	check(not broken.save_profile(expected) and broken.last_error!="" and FileAccess.get_sha256(path)==FileAccess.get_sha256(source),"failed replacement keeps old bytes "+name)
	var normal=SaveStore.new(path)
	check(normal.load_profile(levels)==expected and normal.save_profile(expected),"retry once "+name)
	# Restore from an unconverted backup, then from its schema 7 successor.
	for schema in [6,7]:
		check(normal._read_document(path+".bak").schema_version==schema,"backup schema "+str(schema))
		var corrupt=FileAccess.open(path,FileAccess.WRITE)
		corrupt.store_string("broken")
		corrupt.close()
		var recovered=SaveStore.new(path)
		var p=recovered.load_profile(levels)
		check(recovered.last_load_source=="backup" and p==expected,"backup preserves wallet "+name)
		check(recovered.save_profile(p) and recovered.save_profile(p),"restore and rotate "+name)
		for i in 3:
			check(SaveStore.new(path).load_profile(levels)==expected,"no duplicate on reopen "+name)

func simulation() -> void:
	var p=store.fresh_profile()
	var cheap=store.fresh_profile()
	for n in range(1,301):
		var result=E.completion(p,n,levels)
		p=result.profile
		check(result.ok and p.unlocked==mini(n+1,300) and result.event.coins==100 and result.event.diamonds==(2 if n%5==0 else 0),"first "+str(n))
		check(result.event.shipment==(("trial" if n%10==5 else "rescue") if n%5==0 else ""),"shipment "+str(n))
		check(E.completion(p,n,levels).profile==p,"repeat "+str(n))
		if n<=18:
			cheap=E.completion(cheap,n,levels).profile
			var offer=B.quote(cheap,"upgrade")
			if n in [3,9,18]:
				var r=tx.produce(cheap,offer)
				cheap=r.profile
				check(r.ok and cheap.economy.wallet==0 and not tx.produce(cheap,offer).ok,"zero balance + duplicate upgrade "+str(n))
			else: check(offer.cost>cheap.economy.wallet,"no early tier "+str(n))
		if n==299:
			qa_seed(board(p,300,levels[299].solution.slice(0,-1)),"last")
		if n in [199,200,201,299,300]: check(reopen(p)==p,"boundary "+str(n))
	check(p.economy.wallet==30000 and p.assists.wallet==128 and B.stock(p.economy,"trial")==30 and B.stock(p.economy,"rescue")==30,"no spend 300")
	qa_seed(p,"all")
	var costs=0
	var bonuses=0
	for i in 3:
		var op=B.quote(p,"upgrade")
		costs+=op.cost
		p=tx.produce(p,op).profile
	for item in E.catalog().items:
		if item.id in B.PARTS: continue
		for tier in [1,2,3]:
			var r=E.command(p,{"type":"purchase","item_id":item.id,"target_tier":tier},levels)
			p=r.profile
			costs-=r.event.coins
			bonuses+=r.event.machine_bonus
	for look in E.catalog().room_looks:
		var r=E.command(p,{"type":"purchase_room_look","look_id":look.id},levels)
		costs-=r.event.coins
		p=r.profile
	check(costs==17100 and bonuses==1800 and p.economy.wallet==14700 and p.economy.deliveries.size()==9 and reopen(p)==p,"all permanent purchases and bonuses")
	print("300 first clears · 30000 / 128 / 30 / 30 · catalog ",costs," bonuses ",bonuses," remaining ",p.economy.wallet)

func boosts() -> void:
	var p=board(fixture("progress4"),5)
	var sparse=store.fresh_profile()
	for id in [1,5,8,9,11]: sparse=E.completion(sparse,id,levels).profile
	check(B.stock(sparse.economy,"trial")==1 and sparse.assists.campaign_ids==[5],"boxes count is independent of milestone IDs")
	var daily=E.daily_completion(sparse,"2026-12-16",levels)
	check(daily.ok and B.stock(daily.profile.economy,"trial")==1 and daily.profile.economy.production==sparse.economy.production,"daily no box")
	for tier in 4:
		check(B.price("trial",tier)==[200,175,150,125][tier] and B.price("rescue",tier)==[300,275,250,225][tier],"prices "+str(tier))
	qa_seed(p,"four")
	var m=levels[4].solution[0]
	var q=B.quote(p,"trial",true)
	var broken=Broken.new("user://b4-test/broken.json")
	broken.load_profile(levels)
	var fail=ProfileTransactions.new(broken,levels)
	check(not fail.trial(p,q,m).ok and not fail.produce(p,B.quote(p,"upgrade")).ok,"failed preview and upgrade")
	check(not tx.trial(p,q,{}).ok and not tx.trial(p,q,{"recipe":m.recipe,"rotation":0,"x":5,"y":5}).ok,"invalid free")
	var result=tx.trial(p,q,m)
	check(result.ok and result.profile.economy.wallet==200 and result.profile.active==p.active and result.profile.assists.attempts.campaign.assisted,"direct purchase")
	p=store.load_profile(levels)
	check(not tx.trial(p,q,m).ok and B.trial_paid(p),"paid on reopen, stale quote rejected")
	var again=tx.trial(p,{"reuse":B.access(p)},m)
	check(again.ok and not again.changed and again.profile==p,"free retry")
	var after=p.duplicate(true)
	after.active=result.event.trace.state
	FactoryAssists.sync(after,levels)
	check(not B.trial_paid(after),"real move clears access")
	var back=after.duplicate(true)
	back.active=R.undo(back.active)
	FactoryAssists.sync(back,levels)
	check(not B.trial_paid(back) and back.active==p.active and not tx.trial(back,{"reuse":B.access(p)},m).ok,"undo never revives free trial")
	var removed=p.duplicate(true)
	removed.assists.attempts.campaign.erase("trial")
	check(not store.save_profile(removed),"dropped activation rejected")
	var stale=B.quote(after,"trial",true)
	check(not tx.trial(back,stale,m).ok,"source binding checks board and serial")
	check(not B.trial_paid(board(p,5)),"restart clears access")
	var poor=board(fixture("progress1"),2)
	check(not tx.trial(poor,B.quote(poor,"trial",true),levels[1].solution[0]).ok,"insufficient free")
	p=board(fixture("progress35"),35)
	qa_seed(p,"practice")
	var op=B.quote(p,"trial")
	var made=tx.produce(p,op)
	check(made.ok and not tx.produce(made.profile,op).ok and B.stock(made.profile.economy,"trial")==5,"produce once")
	var fp=made.profile
	for i in 5:
		fp=board(fp,35)
		var trial=tx.trial(fp,B.quote(fp,"trial",true),levels[34].solution[0])
		check(trial.ok and trial.event.cost==0,"stock only "+str(i))
		fp=trial.profile
	check(B.stock(reopen(fp).economy,"trial")==0 and fp.economy.wallet==3300,"stock not refilled")
	var bad=fp.duplicate(true)
	bad.economy.production.operations[0].cost-=1
	check(not store.save_profile(bad),"price tamper")
	bad=fp.duplicate(true)
	bad.assists.attempts.campaign.trial=1
	check(not store.save_profile(bad),"wrong serial")
	check(store.save_profile(fp),"mirror")
	var out=FileAccess.open(store.path,FileAccess.WRITE)
	out.store_string("broken")
	out.close()
	check(store.load_profile(levels)==fp and store.last_load_source=="backup","backup after spent")
	for id in [35,36]:
		var data=levels[id-1]
		var lost=board(p,id,data.trap_path)
		qa_seed(lost,"lost"+str(id))
		var offer=B.quote(lost,"rescue",true)
		var timeout=FactoryRescueSearch.new(lost,data,{"time_budget_ms":0})
		check(timeout.step()=="UNKNOWN" and not tx.rescue(lost,offer,timeout).ok,"unknown never sells")
		var search=FactoryRescueSearch.new(lost,data)
		while search.step()=="SEARCHING": pass
		if id==35:
			check(search.status=="READY" and search.steps==2 and search.cursor.produced.size()==1,"35 two back, keep one")
			check(not fail.rescue(lost,offer,search).ok,"rescue write failed")
			var rescued=tx.rescue(lost,offer,search)
			check(rescued.ok and rescued.profile.active==search.cursor and B.stock(rescued.profile.economy,"rescue")==2 and rescued.profile.economy.wallet==lost.economy.wallet and rescued.profile.assists.attempts.campaign.assisted,"verified nearest rescue")
			check(not tx.rescue(rescued.profile,offer,search).ok,"no duplicate recovery")
			search.cancel()
			check(not tx.rescue(lost,offer,search).ok,"cancelled proof")
		else: check(search.status=="RESTART" and not tx.rescue(lost,offer,search).ok,"36 only restart")

	# Exhaust all free recoveries, then spend exactly one discounted price.
	var frequent=tx.produce(p,B.quote(p,"upgrade")).profile
	for attempt in 4:
		var stuck=board(frequent,35,levels[34].trap_path)
		var solver=FactoryRescueSearch.new(stuck,levels[34])
		while solver.step()=="SEARCHING": pass
		var ask=B.quote(stuck,"rescue",true)
		if attempt==3: qa_seed(stuck,"direct")
		check(ask.cost==(275 if attempt==3 else 0),"stock before coins")
		var restored=tx.rescue(stuck,ask,solver)
		check(restored.ok and restored.profile.economy.wallet==stuck.economy.wallet-ask.cost,"consume or craft")
		frequent=restored.profile
	check(B.stock(reopen(frequent).economy,"rescue")==0 and frequent.economy.wallet==2925,"4 rescues and 1 purchase")
	var empty=store.fresh_profile()
	for n in range(1,4): empty=E.completion(empty,n,levels).profile
	empty=tx.produce(empty,B.quote(empty,"upgrade")).profile
	empty=board(empty,4)
	check(empty.economy.wallet==0 and FactorySolver.verify_path(empty.active,levels[3],levels[3].solution),"free play at zero")
	var next=tx.complete(empty,4)
	check(next.ok and next.profile.economy.wallet==100 and next.profile.unlocked==5,"zero wallet continues")
	var single=false
	for data in levels:
		if data.get("trap_path",[]).is_empty() or data.id>35: continue
		var dead=board(p,data.id,data.trap_path)
		var job=FactoryRescueSearch.new(dead,data)
		while job.step()=="SEARCHING": pass
		if job.status=="UNDO":
			single=not tx.rescue(dead,B.quote(dead,"rescue",true),job).ok
			break
	check(single,"one move only offers ordinary undo")
