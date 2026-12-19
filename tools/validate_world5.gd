extends SceneTree
const W=preload("res://scripts/core/circuit_book.gd")
const E=preload("res://scripts/core/economy.gd")
const R=preload("res://scripts/core/rules.gd")
class Broken extends SaveStore:
	func _replace_primary(_tmp: String) -> Error: return ERR_CANT_CREATE
var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
var tmp="user://qa-circuit-"+str(Time.get_ticks_usec())+"/"
var store=SaveStore.new(tmp+"profile.json",true,true)
var tx=ProfileTransactions.new(store,levels)
var errors=[]
var checks=0
var series=[]
var prices=[]
var checkpoints={}
var ui_count=0

func _initialize() -> void:
	call_deferred("run")

func verify(ok: bool,key: String):
	checks+=1
	if not ok:
		if errors.size()<35: printerr("FAIL ",key)
		errors.append(key)

func first(p,n):
	var res=E.completion(p,n,levels)
	verify(res.ok,"first win %d"%n)
	return res.profile

func reset():
	var p=store.fresh_profile()
	return p

func req(p: Dictionary,kind: String) -> Dictionary:
	var ctx=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,levels[int(p.active.level_id)-1])
	return {"mode":"campaign","type":kind,"attempt":ctx.id,"state_key":key,"serial":ctx.serial,"operation":ctx.id+":"+kind+":"+(key if kind=="hint" else str(ctx.serial))}

func controls():
	var p=reset()
	for n in range(1,4): p=first(p,n)
	var q=W.quote(p.economy)
	var bad=Broken.new(tmp+"blocked.json",true,true)
	bad.load_profile(levels)
	var fault=ProfileTransactions.new(bad,levels)
	var blocked=fault.build_circuit(p,q)
	verify(not blocked.ok and blocked.profile==p and blocked.error=="save_failed","disk failure")
	var built=tx.build_circuit(p,q)
	verify(built.ok and built.profile.economy.wallet==0 and W.stock(built.profile.economy,"hint")==1,"new track")
	p=built.profile
	verify(not tx.build_circuit(p,q).ok,"repeat receipt")
	verify(not tx.build_circuit(p,{}).ok,"empty receipt")
	verify(store.load_profile(levels)==p,"load installed")
	verify(FactoryEconomy.completion(p,3,levels).profile.economy==p.economy,"replay")
	var daily=E.daily_completion(p,"2026-12-18",levels)
	verify(daily.ok and W.rewards(daily.profile.economy)==W.rewards(p.economy),"daily excluded")
	var data=levels[3]
	p.active=R.new_state(data)
	FactoryAssists.sync(p,levels)
	var get_hint=req(p,"hint")
	get_hint.status="UNKNOWN"
	verify(not tx.assist(p,get_hint).ok,"no charge for unknown")
	get_hint.path=data.solution
	get_hint.status="SOLVED"
	var before=p.duplicate(true)
	verify(not fault.assist(p,get_hint).ok and p==before,"failed hint")
	var a=tx.assist(p,get_hint)
	verify(a.ok and a.profile.assists.wallet==8 and W.stock(a.profile.economy,"hint")==0,"free hint")
	p=a.profile
	verify(tx.assist(p,get_hint).profile==p,"cached free hint")
	for n in range(4,16):
		p=first(p,n)
		FactoryAssists.sync(p,levels)
		var r=W.rewards(p.economy)
		verify(r.undo==(n-3)/5 and r.undo_wait==5-(n-3)%5,"undo cadence %d"%n)
	data=levels[15]
	p.active=R.new_state(data)
	var m=data.solution[0]
	p.active=R.cut(p.active,data,m.recipe,Vector2i(m.x,m.y),m.rotation)
	FactoryAssists.sync(p,levels)
	var undo=req(p,"undo")
	var undid=tx.assist(p,undo)
	verify(undid.ok and undid.profile.assists.wallet==14 and undid.profile.active.history.size()==0,"stock undo")
	p=undid.profile
	var r=W.rewards(p.economy)
	verify(r.undo==1 and r.hint==0 and r.undo_wait==3 and p.economy.wallet==1200,"third level installation, two earned, one spent")
	verify(store.load_profile(levels)==p,"reopen helper")
	var repeat=tx.assist(p,undo)
	verify(repeat.ok and not repeat.changed and repeat.profile==p,"retry undo")
	var paid=req(p,"hint")
	paid.status="SOLVED"
	paid.path=data.solution
	var paid_res=tx.assist(p,paid)
	verify(paid_res.ok and paid_res.profile.assists.wallet==12,"back to diamonds")
	verify(tx.assist(paid_res.profile,paid).profile==paid_res.profile,"paid replay")
	var forged=p.duplicate(true)
	forged.economy.circuits.uses.clear()
	verify(not store.save_profile(forged),"forged assist")
	var rejected=p.duplicate(true)
	rejected.economy.circuits.receipts[0].cost=0
	verify(not store.save_profile(rejected),"forged cost")
	for broken in [null,"bad",[],{"v":1,"entered":"1","receipts":[],"uses":{}}]:
		var invalid=p.duplicate(true)
		invalid.economy.circuits=broken
		verify(not store.save_profile(invalid),"malformed or partial circuit")
	for n in 3:
		var upgrade=W.quote(p.economy)
		var b=tx.build_circuit(p,upgrade)
		verify(b.ok and b.profile.economy.wallet==[900,500,0][n],"upgrade paid %d"%n)
		p=b.profile
		verify(W.active(p.economy)==int(n==2),"gate %d"%n)
		verify(p.assists.wallet==14 and W.stock(p.economy,"undo")==1 and p.active==undid.profile.active,"untouched")
	verify(W.quote(p.economy).cost==600,"second price")
	verify(store.load_profile(levels)==p,"reopen after track")
	verify(not tx.build_circuit(p,W.quote(p.economy)).ok,"insufficient")
	verify(store.confirm_delivery(p),"mirror")
	var file=FileAccess.open(store.path,FileAccess.WRITE)
	file.store_string("incomplete")
	file.close()
	verify(store.load_profile(levels)==p and store.last_load_source=="backup","recover without double award")

func simulate():
	var p=reset()
	var spent=0
	var bonuses=0
	var r={}
	var eligible=[]
	for n in range(1,301):
		var earned=E.completion(p,n,levels)
		verify(earned.ok,"earn %d"%n)
		p=earned.profile
		bonuses+=earned.event.get("world_coins",0)
		while W.can_build(p.economy,W.quote(p.economy)):
			var q=W.quote(p.economy)
			if q.step%4==0: eligible.append(n)
			prices.append(q.cost)
			var receipt=tx.build_circuit(p,q)
			verify(receipt.ok,"buy "+str(q.step))
			if not receipt.ok: return
			p=receipt.profile
			var step=W.count(p.economy)
			checkpoints[step]=p.duplicate(true)
			spent+=q.cost
			series.append([n,step,q.cost,p.economy.wallet])
			verify(store.load_profile(levels)==p,"reopen "+str(step))
			verify(not tx.build_circuit(p,q).ok,"reject stale "+str(step))
		verify(p.economy.wallet==n*100+bonuses-spent,"balanced "+str(n))
		verify(p.completed.size()==n and p.unlocked==mini(n+1,300),"campaign progress")
		verify(FactoryProduction.stock(p.economy,"trial")==0 and FactoryProduction.stock(p.economy,"rescue")==0,"old grants off")
		var again=E.completion(p,n,levels)
		verify(again.ok and p==again.profile,"no double rewards")
	r=W.rewards(p.economy)
	verify(W.count(p.economy)==36 and spent==27900 and W.quote(p.economy).is_empty(),"total")
	verify(E.campaign_complete(p.completed,levels) and p.assists.wallet==128 and W.active(p.economy)==8,"end")
	print("300 levels / spent=",spent," / bonuses=",bonuses," / coins=",p.economy.wallet," / gems=",p.assists.wallet," / undo=",r.undo," / hint=",r.hint," / build levels=",eligible)
	print("PURCHASES ",JSON.stringify(series))
	verify(bonuses==2125 and p.economy.wallet==4225 and series[35][0]==262,"reference totals")
	verify(not tx.complete(p,301).ok and not tx.build_circuit(p,{}).ok,"hard end")
	for i in 5: verify(series[i][0]==[3,6,10,15,21][i],"earliest "+str(i))
	var penultimate=W.rewards(checkpoints[35].economy)
	var final_before=W.gross(checkpoints[35].economy.circuits.receipts,checkpoints[36].completed.size())
	var final=W.rewards(checkpoints[36].economy)
	verify(final.hint==final_before.hint+3 and final.undo==final_before.undo+3,"cup bonus")
	var final_offer=checkpoints[35].duplicate(true)
	for i in range(final_offer.completed.size()+1,263): final_offer=first(final_offer,i)
	verify(W.can_build(final_offer.economy,W.quote(final_offer.economy)) and final_offer.economy.wallet==925,"funded final preview")
	export_fixture(final_offer,"last")
	export_fixture(checkpoints[36],"gold")
	var skip=reset()
	export_fixture(skip,"fresh")
	for i in range(1,301):
		skip=first(skip,i)
		if i in [1,2,3,299,300]: export_fixture(skip,"p%d"%i)
	verify(skip.economy.wallet==30000 and W.count(skip.economy)==0 and skip.assists.wallet==128,"optional world")
	checkpoints[0]=skip

func prior():
	for id in ["partial","showroom","hint_rooms","bonus","progress200"]:
		var fixture="res://tests/fixtures/build3/"+id+".json"
		verify(FileAccess.file_exists(fixture),"required historical fixture "+id)
		if not FileAccess.file_exists(fixture): continue
		var p=SaveStore.new(fixture).load_profile(levels)
		var old=p.duplicate(true)
		var paid=W.credit_for(p.economy)
		W.attach(p.economy)
		verify(E.validate(p.economy,p.completed,levels,FactoryPacks.total(p,"coins")),"old validates "+id)
		var amount=0
		while W.can_build(p.economy,W.quote(p.economy)):
			var offer=W.quote(p.economy)
			if offer.cost>0: break
			p=tx.build_circuit(p,offer).profile
			amount+=offer.credit
		W.attach(p.economy)
		verify(amount+W.quote(p.economy).get("credit",0)<=paid,"single credit "+id)
		verify(p.economy.wallet==old.economy.wallet and p.commerce==old.commerce and p.assists==old.assists and p.active==old.active,"preserve "+id)
		verify(store.save_profile(p) and store.load_profile(levels)==p,"old roundtrip")
	for size in [299,300,301]:
		var e=reset().economy
		e.collection.append("car")
		e.wallet=size
		verify(W.can_build(e,W.quote(e))==(size>=300),"cost boundary")

func run():
	store.load_profile(levels)
	controls()
	simulate()
	prior()
	await screen_tests()
	print("WORLD CHECKS ",checks," failures=",errors.size())
	quit(int(errors.size()>0))

func screenshot():
	# Same UI values can occur after installation at 7 and eight new clears.
	var p=reset()
	for n in range(1,8): p=first(p,n)
	p=tx.build_circuit(p,W.quote(p.economy)).profile
	for n in range(8,16): p=first(p,n)
	var data=levels[15]
	p.active=R.new_state(data)
	FactoryAssists.sync(p,levels)
	var command=req(p,"hint")
	command.status="SOLVED"
	command.path=data.solution
	p=tx.assist(p,command).profile
	var stock=W.rewards(p.economy)
	verify([p.economy.wallet,p.assists.wallet,stock.hint,stock.undo,stock.undo_wait]==[1200,14,0,1,2],"photo-equivalent synthetic record")
	return p

func has_text(node: Node,text: String) -> bool:
	if node is Label and node.text.contains(text): return true
	for c in node.get_children():
		if has_text(c,text): return true
	return false

func inspect_controls(node: Node,tag: String):
	if node is Label and node.visible:
		var f=node.get_theme_font("font")
		var pt=node.get_theme_font_size("font_size")
		var rect=node.get_meta("layout_rect",Rect2())
		var available=node.size
		if node.get_parent() is FactoryButton: available=node.get_parent().size-Vector2(24,0)
		elif rect.size.x>0: available=rect.size
		var required=f.get_multiline_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,available.x,pt)
		verify(required.y<=available.y+2,tag+" label '"+node.text+"' "+str(required)+" / "+str(available))
	if node is FactoryButton:
		verify(node.size.y>=96 and node.caption not in ["Özelleştir","Eski görünümler","Customize","Customise","Montaj","Sevkiyat","Sergi","Dekor","Destekçi Paketi","Stages"],tag+" retired or small "+node.caption)
	for child in node.get_children(): inspect_controls(child,tag)

func screen_tests():
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(tmp+"app.json",true,true)
	root.add_child(app)
	await process_frame
	app.show_customize()
	verify(app.current_screen!="customize","no legacy navigation")
	app.show_settings()
	await process_frame
	verify(app.current_screen=="settings","restore in settings")
	app.show_home()
	verify(app.profile.economy.has("circuits") and app.mobile.native==null,"safe pilot")
	var p=screenshot()
	export_fixture(p,"example")
	check_bridge(p)
	app.profile=p
	app.profile.settings.language="tr"
	app._apply_settings()
	app.show_factory()
	var hub=app.page.get_node("CircuitHub")
	verify(hub.index==0 and hub.art.tier==1,"pilot screen")
	var q=W.quote(app.profile.economy)
	hub.preview(q)
	verify(hub.art.tier==2 and app.profile==p,"no debit preview")
	verify(hub.cancel_preview() and hub.art.tier==1 and app.profile==p,"back cancels")
	for j in range(3):
		var btn=hub.pane.find_child("Preview",true,false)
		btn.activated.emit()
		var pay=hub.pane.find_child("Confirm",true,false)
		verify(not pay.disabled,"can confirm")
		var before=app.profile.duplicate(true)
		pay.activated.emit()
		verify(app.profile==before and not hub.proposal.is_empty(),"suppress accidental double tap")
		hub.confirm_after=0
		pay.activated.emit()
		hub.confirm()
		verify(app.profile.economy.wallet==[900,500,0][j],"UI debit")
		if j==2:
			hub.art._process(5.4)
			verify(hub.index==1 and hub.art.tier==0,"automatic next")
			hub.browse(-1)
			verify(hub.index==0 and hub.art.tier==4,"return previous")
			var tap=InputEventMouseButton.new()
			tap.button_index=MOUSE_BUTTON_LEFT
			tap.position=Vector2(330,240)
			tap.pressed=true
			hub.art._gui_input(tap)
			tap.pressed=false
			hub.art._gui_input(tap)
			verify(hub.art.alive,"mouse starts replay")
			hub.art._process(5)
			verify(app.profile.economy.wallet==0 and W.count(app.profile.economy)==4,"replay free")
			hub.browse(1)
			hub.preview(W.quote(app.profile.economy))
			verify(hub.pane.find_child("Confirm",true,false).disabled,"shortfall")
			verify(has_text(hub,"600 Jeton eksik"),"preview shows actual shortfall")
			hub.cancel_preview()
			verify(has_text(hub,"600 Jeton eksik"),"card shows actual shortfall")
	app.continue_game()
	verify(app.current_screen=="game" and app.game.trial_button==null,"no old inventory on new run")
	verify(app.game.undo_button.caption.contains("Ücretsiz"),"free undo caption")
	app.show_home()
	var atlas={}
	for i in 9:
		for n in 5:
			var path="res://assets/circuits/land_%d_%d.webp"%[i,n]
			if i==0:
				path="res://assets/circuits/race_%d.png"%n if n>1 else ("res://assets/track/site.png" if n==0 else "res://assets/track/circuit.png")
			var tex=load(path)
			verify(tex!=null and tex.get_size()==(Vector2(1440,1204) if i==0 else Vector2(960,800)),"asset")
		var toy=load("res://assets/circuits/toy_%d.webp"%i)
		verify(toy!=null and toy.get_width()==(336 if i==1 else 1104),"toy")
	for lang in ["tr","en"]:
		for large in [false,true]:
			for j in range(37):
				app.profile=checkpoints[j].duplicate(true)
				app.profile.settings.language=lang
				app.profile.settings.text_size="large" if large else "normal"
				app.profile.settings.high_contrast=large
				app.profile.settings.reduced_motion=large
				app._apply_settings()
				app.show_factory()
				hub=app.page.get_node("CircuitHub")
				await process_frame
				var tag=lang+" "+str(large)+" "+str(j)
				verify(hub.art.tier==W.stage(app.profile.economy,W.active(app.profile.economy)),tag+" stage")
				inspect_controls(hub,tag)
				ui_count+=1
				if j<36:
					hub.preview(W.quote(app.profile.economy))
					await process_frame
					inspect_controls(hub,tag+" preview")
					ui_count+=1
					hub.cancel_preview()
				if j%4==0:
					app.show_home()
					await process_frame
					inspect_controls(app.page,tag+" home")
					ui_count+=1
					if j>0:
						app.show_factory()
						hub=app.page.get_node("CircuitHub")
						hub.browse(-1)
						await process_frame
						inspect_controls(hub,tag+" historic")
						ui_count+=1
	print("UI states ",ui_count)
	# A player leaving during the night lap must resume on the next empty island.
	var funded=checkpoints[3].duplicate(true)
	for id in range(11,16): funded=first(funded,id)
	verify(funded.economy.wallet==500 and W.count(funded.economy)==3 and app.store.save_profile(funded),"fund last stage before exit")
	app.profile=funded.duplicate(true)
	app.profile.settings.reduced_motion=false
	app._apply_settings()
	app.show_factory()
	hub=app.page.get_node("CircuitHub")
	hub.preview(W.quote(app.profile.economy))
	hub.confirm_after=0
	hub.confirm()
	verify(hub.jumping and hub.art.alive,"night celebration")
	var current=hub.art
	app.show_home()
	verify(not current.is_processing(),"removed scene sleeps")
	verify(app.store.load_profile(levels)==app.profile and W.count(app.profile.economy)==4,"early exit saved")
	app.show_factory()
	hub=app.page.get_node("CircuitHub")
	verify(hub.index==1 and hub.art.tier==0,"early exit reopens next")
	app.profile=funded.duplicate(true)
	app.profile.settings.reduced_motion=true
	app._apply_settings()
	app.show_factory()
	hub=app.page.get_node("CircuitHub")
	hub.preview(W.quote(app.profile.economy))
	hub.confirm_after=0
	hub.confirm()
	verify(hub.index==1 and not hub.art.alive and not hub.art.is_processing(),"no motion delay")
	app.sound.suspend(true)
	app.queue_free()
	await process_frame
	await create_timer(.25).timeout

func export_fixture(p: Dictionary,key: String):
	var folder="res://build/b51/regression/pistler/" if OS.has_environment("PF_REAL_APPDATA") else "res://build/b5-pistler/fixtures/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var target=SaveStore.new(folder+key+".json",true,true)
	target.load_profile(levels)
	verify(target.save_profile(p) and target.load_profile(levels)==target.last_saved_profile,"fixture "+key)

func check_bridge(p: Dictionary):
	# Build a real one-track test account from the original code, including
	# a consumed hint and a consumed undo. Never load the installed pilot.
	var bridge=preload("res://tools/circuit_import.gd")
	var old=SaveStore.new(tmp+"v1.json",true)
	var base=old.load_profile(levels)
	var old_tx=ProfileTransactions.new(old,levels)
	for i in range(1,8): base=first(base,i)
	var v1=old_tx.commit(base,base).profile
	v1=TrackPilot.install(old_tx,v1,TrackPilot.quote(v1)).profile
	for i in range(8,16): v1=first(v1,i)
	v1.active=R.new_state(levels[15])
	FactoryAssists.sync(v1,levels)
	var demand=req(v1,"hint")
	demand.status="SOLVED"
	demand.path=levels[15].solution
	v1=old_tx.assist(v1,demand).profile
	var before=v1.duplicate(true)
	var converted=bridge.candidate(v1,levels)
	verify(not converted.is_empty() and v1==before,"prior validated before in-memory conversion")
	if converted.is_empty(): return
	verify(W.rewards(converted.economy)==W.rewards(p.economy) and converted.economy.wallet==1200,"no repeated install, no reset")
	verify(converted.assists.wallet==14 and converted.active==v1.active and converted.assists.attempts==v1.assists.attempts,"unchanged board, attempts, gems")
	verify(converted.economy.circuits.uses.has(demand.operation) and tx.assist(converted,demand).profile==converted,"consumed hint id and cached hint")
	verify(bridge.candidate(converted,levels).is_empty(),"cannot reimport")
	var m=levels[15].solution[0]
	v1.active=R.cut(v1.active,levels[15],m.recipe,Vector2i(m.x,m.y),m.rotation)
	FactoryAssists.sync(v1,levels)
	var undo=req(v1,"undo")
	v1=old_tx.assist(v1,undo).profile
	var both=bridge.candidate(v1,levels)
	verify(not both.is_empty() and W.rewards(both.economy).undo==0 and both.economy.circuits.uses.has(undo.operation),"consumed undo carried")
	for key in ["at","id","hints","credit","cost"]:
		var bad=v1.duplicate(true)
		bad.economy.track.receipt.erase(key)
		verify(bridge.candidate(bad,levels).is_empty(),"missing "+key)
	for key in ["joined","invested","old_ops","receipt"]:
		var bad=v1.duplicate(true)
		bad.economy.track.erase(key)
		verify(bridge.candidate(bad,levels).is_empty(),"missing "+key)
	for key in ["attempt","kind","track_at","state_key","cost"]:
		var bad=v1.duplicate(true)
		bad.assists.operations[undo.operation].erase(key)
		verify(bridge.candidate(bad,levels).is_empty(),"missing op "+key)
	var unsafe=v1.duplicate(true)
	unsafe.economy.wallet+=1
	verify(bridge.candidate(unsafe,levels).is_empty(),"wrong wallet")
	var store2=SaveStore.new(tmp+"adapter.json",true,true)
	store2.load_profile(levels)
	verify(store2.save_profile(both) and store2.load_profile(levels)==both,"reload normalized install")
	verify(not old.save_profile(both) and not store2.save_profile(v1),"V1 and V2 reject one another")
	var normal=SaveStore.new(tmp+"legacy.json")
	var paid=normal.load_profile(levels)
	for n in range(1,106): paid=first(paid,n)
	paid=E.command(paid,{"type":"purchase_room_look","look_id":"copper_workshop"},levels).profile
	paid=FactoryCommerce.receipt(paid,{"platform":"ios","id":"77","product":FactoryCommerce.product_id("ios"),"bundle":FactoryPacks.BUNDLE,"proof":"old-verified-test","revoked":false}).profile
	paid=FactoryPacks.deliver(paid,{"platform":"ios","kind":"consumable","product":FactoryPacks.BUNDLE+".coins_500","quantity":1,"id":"12555","proof":"test","bundle":FactoryPacks.BUNDLE,"revoked":false}).profile
	for tier in [1,2,3]:
		paid=E.command(paid,{"type":"purchase","item_id":"press","target_tier":tier},levels).profile
		var source=TrackPilot.enroll(paid)
		if tier==1:
			source=TrackPilot.install(old_tx,source,TrackPilot.quote(source)).profile
		var upgrade=bridge.candidate(source,levels)
		verify(not upgrade.is_empty(),"carry tier "+str(tier))
		if upgrade.is_empty(): continue
		var e=upgrade.economy
		var spend=[0,100,300,600][tier]
		verify(W.credit_for(e)==spend+1500 and e.wallet==source.economy.wallet and FactoryPacks.total(upgrade,"coins")==500,"true investment only")
		verify(e.circuits.receipts[0].credit==mini(spend,300) and upgrade.commerce==source.commerce and FactoryCommerce.owns(upgrade),"conserve legacy rights")
		verify(W.stock(e,"hint")==1 and e.production==source.economy.production,"single first reward")
		if tier==1: export_fixture(upgrade,"supporter")
		var spent=0
		while W.count(upgrade.economy)<6:
			var offer=W.quote(upgrade.economy)
			var added=tx.build_circuit(upgrade,offer)
			verify(added.ok,"redeem remaining credit")
			if not added.ok: break
			upgrade=added.profile
		for receipt in upgrade.economy.circuits.receipts: spent+=receipt.credit
		verify(spent==spend+1500 and W.quote(upgrade.economy).credit==0,"no double credit")
	var stock=bridge.candidate(paid,levels)
	verify(FactoryProduction.stock(stock.economy,"trial")==11 and FactoryProduction.stock(stock.economy,"rescue")==10,"original stock retained")
	var on_board=stock.duplicate(true)
	on_board.active=R.new_state(levels[34])
	FactoryAssists.sync(on_board,levels)
	var trial=tx.trial(on_board,FactoryProduction.quote(on_board,"trial",true),levels[34].solution[0])
	verify(trial.ok and FactoryProduction.stock(trial.profile.economy,"trial")==10 and trial.profile.economy.wallet==stock.economy.wallet,"legacy trial")
	var lost=stock.duplicate(true)
	lost.active=R.new_state(levels[34])
	for step in levels[34].trap_path:
		lost.active=R.cut(lost.active,levels[34],step.recipe,Vector2i(step.x,step.y),step.rotation)
	FactoryAssists.sync(lost,levels)
	var search=FactoryRescueSearch.new(lost,levels[34])
	while search.step()=="SEARCHING": pass
	var rescued=tx.rescue(lost,FactoryProduction.quote(lost,"rescue",true),search)
	verify(rescued.ok and FactoryProduction.stock(rescued.profile.economy,"rescue")==9 and rescued.profile.economy.wallet==stock.economy.wallet,"legacy rescue")
	verify(not tx.produce(stock,{}).ok and not E.command(stock,{"type":"purchase","item_id":"press","target_tier":1},levels).ok,"retired sales")
