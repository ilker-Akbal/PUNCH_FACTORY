extends SceneTree
## Integration through the live controls, including invalid gestures and failed commits.
const D=preload("res://scripts/core/discovery.gd")
const W=preload("res://scripts/core/circuit_book.gd")
class Fault extends SaveStore:
	var reject=false
	func _replace_primary(file:String)->Error:
		return ERR_CANT_CREATE if reject else super._replace_primary(file)

var store=Fault.new("user://isolated-city-%d-%d/profile.json"%[OS.get_process_id(),Time.get_ticks_usec()],true,true,true)
var checks=0
var failures=0
var app
var hub

func _initialize():call_deferred("run")
func check(condition:bool,label:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL ",label)

func touch(b,down:bool,index=0,cancel=false,dx=0.0):
	var e=InputEventScreenTouch.new()
	e.position=b.get_global_transform_with_canvas()*(b.size*.5+Vector2(dx,0))
	e.index=index
	e.pressed=down
	e.canceled=cancel
	root.push_input(e,true)

func tap(b,mouse=false):
	for down in [true,false]:
		if mouse:
			var e=InputEventMouseButton.new()
			e.button_index=MOUSE_BUTTON_LEFT
			e.position=b.get_global_transform_with_canvas()*(b.size*.5)
			e.pressed=down
			root.push_input(e,true)
		else: touch(b,down)
	await process_frame

func open():
	app=load("res://scenes/main.tscn").instantiate()
	app.store=store
	root.add_child(app)
	app.sound.configure({"sound":false})
	await process_frame
	app.show_factory()
	hub=app.page.get_node("CircuitHub")
	await process_frame

func close():
	app.sound.suspend(true)
	app.queue_free()
	await process_frame
	await create_timer(.25).timeout

func ready_button():
	while Time.get_ticks_msec()<app.next_build_after:await process_frame
	return hub.shown_button

func run():
	await open()
	var levels=app.levels
	var fresh=app.profile.duplicate(true)
	var old=SaveStore.new(store.path+".old",true,true)
	old.load_profile(levels)
	var p=old.fresh_profile()
	for i in range(1,8):p=FactoryEconomy.completion(p,i,levels).profile
	var tx=ProfileTransactions.new(old,levels)
	p=tx.build_circuit(p,W.quote(p.economy)).profile
	for i in range(8,16):p=FactoryEconomy.completion(p,i,levels).profile
	p.active=FactoryRules.new_state(levels[15])
	FactoryAssists.sync(p,levels)
	var ctx=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,levels[15])
	p=tx.assist(p,{"mode":"campaign","type":"hint","attempt":ctx.id,"state_key":key,"serial":ctx.serial,"operation":ctx.id+":hint:"+key,"status":"SOLVED","path":levels[15].solution}).profile
	check(not p.has("lessons") and old.load_profile(levels)==p,"synthetic Pistler")
	check(store.save_profile(p),"optional training fields")
	app.profile=store.load_profile(levels)
	var snapshot=app.profile.duplicate(true)
	check(app.profile.lessons=={} and app.profile.economy==p.economy and app.profile.active==p.active and app.profile.assists==p.assists,"Pistler snapshot with board and previous grants")
	hub.refresh()
	await process_frame
	var stock=W.rewards(p.economy)
	check([p.economy.wallet,p.assists.wallet,stock.hint,stock.undo,stock.undo_wait]==[1200,14,0,1,2],"wallet and rights")
	var b=hub.shown_button
	touch(b,true)
	touch(b,false,0,true)
	check(app.profile==snapshot,"cancel")
	touch(b,true)
	touch(b,true,1)
	touch(b,false,1)
	touch(b,false)
	check(app.profile==snapshot,"second finger")
	touch(b,true)
	var drag=InputEventScreenDrag.new()
	drag.index=0
	drag.position=b.get_global_transform_with_canvas()*(b.size*.5+Vector2(47,0))
	root.push_input(drag,true)
	touch(b,false)
	check(app.profile==snapshot,"drag then return")
	touch(b,true)
	b.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	touch(b,false)
	check(app.profile==snapshot,"background")
	touch(b,true)
	touch(b,false,0,false,380)
	check(app.profile==snapshot,"outside")
	var ticket=hub.sequence
	var quote=hub.shown_offer.duplicate(true)
	touch(b,true)
	hub.refresh()
	touch(hub.shown_button,false)
	b.activated.emit()
	hub.purchase(0,quote,ticket)
	check(app.profile==snapshot,"replacement and old activation")
	b=hub.shown_button
	app.profile.economy.wallet+=1
	await tap(b)
	app.profile.economy.wallet-=1
	check(app.profile==snapshot,"balance changed")
	hub.blocked=true
	await tap(b)
	hub.blocked=false
	check(app.profile==snapshot,"pending")
	store.reject=true
	await tap(b)
	check(app.save_failed and app.profile==snapshot and hub.art.tier==1 and store.load_profile(levels)==snapshot,"write failure")
	store.reject=false
	for n in 3:
		b=await ready_button()
		if n==0:
			touch(b,true)
			await create_timer(.81).timeout
			check(app.profile==snapshot,"hold does not buy")
			touch(b,false)
			await process_frame
		else:await tap(b,n==1)
		if n<2:await tap(hub.shown_button)
		check(app.profile.economy.wallet==[900,500,0][n] and W.count(app.profile.economy)==2+n,"single debit "+str(n))
		check(app.profile.active==p.active and app.profile.assists==p.assists and W.rewards(app.profile.economy)==stock,"same rights "+str(n))
	await process_frame
	var archived=app.profile.duplicate(true)
	app.show_home()
	await create_timer(.15).timeout
	check(app.current_screen=="home" and app.profile==archived,"leave before automatic advance")
	await close()
	await open()
	check(app.profile==archived and hub.index==1 and hub.shown_button.disabled and hub.art.tier==0,"reopen second lot")
	hub.browse(-1)
	check(hub.index==0 and hub.art.tier==4 and app.profile==archived,"free revisit")
	hub.city()
	check(hub.pane.get_node("CityMap").ORDER==[0,1,2,7,8,3,6,5,4],"city order")
	hub.select(8)
	check(not is_instance_valid(hub.shown_button) and app.profile==archived,"locked world")
	app.show_levels()
	await process_frame
	var grid=app.page.get_child(0)
	grid.scroll_to_level(300)
	await process_frame
	var y=grid.scroll.scroll_vertical
	var stamp=FileAccess.get_sha256(store.path)
	grid.tiles.back().activated.emit()
	var view=app.page.get_node("LockedInfo")
	check(view.data.id==300 and view.data.previous==299 and view.data.diamonds==2 and view.data.coins==100,"last card")
	view.cancel()
	await process_frame
	check(grid.scroll.scroll_vertical==y and grid.tiles.back().has_focus() and FileAccess.get_sha256(store.path)==stamp,"same card and no write")
	for id in range(1,41):fresh=FactoryEconomy.completion(fresh,id,levels).profile
	app.profile=fresh
	app.start_level(41)
	var ex=app.page.get_node("Practice")
	var unchanged=app.profile.duplicate(true)
	store.reject=true
	ex.leave()
	check(app.current_screen=="game" and app.save_failed and app.profile==unchanged and not store.load_profile(levels).lessons.has(D.MIXED),"failed lesson")
	store.reject=false
	app.restart_level()
	check(app.current_screen=="game" and app.profile.lessons.is_empty(),"failed lesson no session loop")
	await close()
	await open()
	app.continue_game()
	check(app.current_screen=="practice","retry on new app")
	app.page.get_node("Practice").leave()
	check(store.load_profile(levels).lessons.get(D.MIXED,false),"skip once")
	for id in range(41,84):fresh=FactoryEconomy.completion(fresh,id,levels).profile
	app.profile=fresh
	app.start_level(84)
	check(app.current_screen=="game","mastered in old orders")
	app.start_level(41)
	check(app.current_screen=="game","replay")
	await close()
	print("CITY ACTIONS ",checks," failures=",failures)
	quit(int(failures!=0))
