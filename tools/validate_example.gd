extends SceneTree
## Exercise the 1,200-coin setup using the actual Godot input path, twice.
var path="user://circuit-input-qa-%s-%s/profile.json"%[OS.get_process_id(),Time.get_ticks_usec()]
var app
var checks=0
var failures=0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL ",what)
		failures+=1

func start():
	app=load("res://tools/circuit_example.gd").new()
	app.example_test_store=SaveStore.new(path,true,true)
	root.add_child(app)
	await process_frame
	await process_frame
	check(app.current_screen=="factory" and app.mobile.native==null,"starts isolated")
	check(app.profile.assists.wallet==14,"no currency substitution")

func finish():
	app.sound.suspend(true)
	app.queue_free()
	await process_frame
	await create_timer(.27).timeout

func tap(b,mouse: bool=false):
	var pos=b.get_global_transform_with_canvas()*(b.size*.5)
	for down in [true,false]:
		var e
		if mouse:
			e=InputEventMouseButton.new()
			e.button_index=MOUSE_BUTTON_LEFT
		else:
			e=InputEventScreenTouch.new()
			e.index=0
		e.position=pos
		e.pressed=down
		root.push_input(e,true)
	await process_frame

func run():
	await start()
	var hub=app.page.get_node("CircuitHub")
	var p=app.profile.duplicate(true)
	var rights=CircuitBook.rewards(p.economy)
	check([rights.hint,rights.undo,rights.undo_wait]==[0,1,2],"anchored at seven clears")
	check(p.economy.wallet==1200 and hub.art.tier==1,"starting track and wallet")
	for i in 3:
		var btn=hub.pane.find_child("Preview",true,false)
		if not btn:
			check(false,"missing preview")
			break
		var amount=app.profile.economy.wallet
		await tap(btn,i==0)
		if hub.proposal.is_empty():
			check(false,"pointer should open preview")
			break
		check(hub.art.tier==i+2 and app.profile.economy.wallet==amount,"preview "+str(i))
		var ok=hub.pane.find_child("Confirm",true,false)
		while Time.get_ticks_msec()<hub.confirm_after: await process_frame
		await tap(ok,i==0)
		check(hub.proposal.is_empty() and app.profile.economy.wallet==[900,500,0][i],"actual charge "+str(i))
		if i==2:
			var deadline=Time.get_ticks_msec()+10000
			while Time.get_ticks_msec()<deadline and hub.index==0: await process_frame
			check(hub.index==1 and hub.art.tier==0,"next project without purchase")
			check(app.profile.economy.wallet==0 and app.profile.assists==p.assists,"original tokens and zero coins")
	await finish()
	await start()
	hub=app.page.get_node("CircuitHub")
	check(hub.index==1 and hub.art.tier==0 and app.profile.economy.wallet==0,"resume on next track")
	hub.browse(-1)
	check(hub.art.tier==4 and hub.index==0,"completed track retained")
	check(app.profile.assists==p.assists and CircuitBook.rewards(app.profile.economy)==rights,"reopen preserves history")
	hub.browse(1)
	await tap(hub.pane.find_child("Preview",true,false))
	var pay=hub.pane.find_child("Confirm",true,false)
	check(pay.disabled and hub.proposal.cost==600,"spaceport requires separate funding and approval")
	await tap(pay)
	check(app.profile.economy.wallet==0 and CircuitBook.count(app.profile.economy)==4,"no automatic debit")
	app.last_back_request_ms=-10000
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(hub.proposal.is_empty() and hub.art.tier==0,"Android back cancels preview")
	await finish()
	print("EXAMPLE CHECKS ",checks," failures=",failures)
	quit(int(failures>0))
