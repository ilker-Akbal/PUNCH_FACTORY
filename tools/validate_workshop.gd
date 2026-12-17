extends SceneTree
## Whole-profile and real UI checks with a monotonic test clock and private files.
class FaultStore extends SaveStore:
	var fail=false
	func _replace_primary(path_to_write: String) -> Error:
		return ERR_CANT_CREATE if fail else super._replace_primary(path_to_write)

var app
var tick=5000
var errors=[]
var checks=0
var snapshots=[]
var geometry=[]
var path: String
const E=preload("res://scripts/core/economy.gd")

func _initialize() -> void: call_deferred("run")

func expect(ok: bool,what: String) -> void:
	checks+=1
	if not ok:
		errors.append(what)
		printerr("FAIL: ",what)

func open() -> void:
	app=load("res://scenes/main.tscn").instantiate()
	app.store=FaultStore.new(path)
	root.add_child(app)
	app.set_process(false)
	app.sound.configure({"sound":false,"haptics":false})
	app.session.now_provider=func(): return tick
	app.mode_controller.now_provider=func(): return tick
	app.mode_controller.utc_provider=func(): return 1797033600
	app.assists.now_provider=func(): return tick

func run() -> void:
	path=OS.get_cache_dir().path_join("workshop-%d.json"%OS.get_process_id())
	open()
	curve()
	await gameplay()
	await economy()
	await layout()
	app.sound.configure({"sound":false,"haptics":false})
	app.queue_free()
	await process_frame
	# Let the dummy audio driver release any playback references after node teardown.
	await create_timer(.25).timeout
	var result={"checks":checks,"failures":errors,"economy":snapshots,"geometry":geometry}
	FileAccess.open("res://build/test-results/workshop.json",FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("Workshop checks ",checks," errors ",errors.size())
	quit(0 if errors.is_empty() else 1)

func curve() -> void:
	for i in 300:
		var d=app.levels[i]
		var cap=1 if i<40 else (2 if i<100 else (3 if i<140 else 4))
		expect(int(d.id)==i+1 and FactorySolver.verify_path(FactoryRules.new_state(d),d,d.solution),"Witness "+str(i+1))
		for r in d.recipes:
			var colors={}
			for cell in r.cells: colors[cell[2]]=true
			expect(colors.size()<=cap,"Recipe color band "+r.id)
		if d.get("content_version")=="1.0.0":
			var stats=d.design_metrics
			expect(stats.winning_openings>0 and stats.winning_openings<=stats.distinct_openings and stats.distinct_solution_paths>=stats.winning_openings,"Paths "+str(d.id))
			expect(stats.initial_legal_moves==FactoryRules.valid_moves(FactoryRules.new_state(d),d).size(),"Openers "+str(d.id))
			if i>=40 and i<100: expect(int(stats.board_colors) in [2,3],"Middle palette "+str(d.id))
			if i>=100: expect(int(stats.board_colors) in [3,4],"Advanced palette "+str(d.id))
	expect(app.levels[40].design_metrics.die_colors==2 and app.levels[100].design_metrics.die_colors==3 and app.levels[141].design_metrics.die_colors==4,"Pattern introductions")

func play(step: Dictionary) -> void:
	var screen=app.game
	var index=0
	for i in screen.cards.size():
		if screen.cards[i].recipe.id==step.recipe: index=i
	screen.select_card(index)
	screen.rotations[step.recipe]=int(step.rotation)
	screen._request(Vector2i(step.x,step.y))
	var mode=app.session.mode
	await process_frame
	if not app.session.closed and app.current_screen=="game":
		var expected=index
		while int(app.session.state.remaining[screen.cards[expected].recipe.id])==0:
			expected=(expected+1)%screen.cards.size()
		expect(screen.selected_index==expected and not app.save_failed,mode+" committed selection")
		expect(screen.router.pointer==-1,mode+" cancelled stale pointer")
		var before=app.session.state.duplicate(true)
		tick+=649
		await process_frame
		expect(app.session.busy and app.session.state==before,mode+" lock")
		tick+=1
	else: tick+=650
	for n in 4: await process_frame
	expect(not app.session.busy,mode+" released")

func gameplay() -> void:
	var p=app.store.fresh_profile()
	for i in range(1,41): p=E.completion(p,i,app.levels).profile
	expect(app._commit_profile(p),"Setup")
	app.start_level(5)
	var screen=app.game
	var initial=app.session.state.duplicate(true)
	var step=app.session.level.solution[0]
	var index=0
	for i in screen.cards.size():
		if screen.cards[i].recipe.id==step.recipe: index=i
	screen.select_card(index)
	screen._request(Vector2i(-1,-1))
	expect(screen.selected_index==index and app.session.state==initial,"Illegal cut cannot switch")
	app.store.fail=true
	screen.rotations[step.recipe]=int(step.rotation)
	screen._request(Vector2i(step.x,step.y))
	expect(app.save_failed and screen.selected_index==index and app.session.state==initial,"Failed save cannot switch")
	app.store.fail=false
	await play(step)
	var after=screen.selected_index
	app.queue_free()
	await process_frame
	open()
	app.continue_game()
	expect(app.game.selected_index==after and app.session.state.history.size()==1,"Cold reopen ignores exhausted die")
	var before=app.profile.assists.wallet
	app.game._undo()
	expect(app.session.state==initial and app.profile.assists.wallet==before-1 and app.game.diamond_label.text==str(before-1),"Undo updates persisted balance")
	app.start_level(11)
	screen=app.game
	var m=app.session.level.solution[0]
	var other=1 if screen.cards[0].recipe.id==m.recipe else 0
	screen.select_card(other)
	screen.rotate()
	var other_id=screen.cards[other].recipe.id
	var angle=screen.rotations[other_id]
	await play(m)
	app.continue_game()
	expect(angle==1 and app.game.rotations[other_id]==angle,"Per-die angle survives commit and resume")
	var touch=InputEventScreenTouch.new()
	touch.pressed=true
	touch.index=1
	app.game.router.feed(touch,Vector2(200,600))
	app.game.request_hint()
	touch.pressed=false
	var history=app.session.state.history.size()
	app.game.router.feed(touch,Vector2(200,600))
	expect(app.game.router.pointer==-1 and app.session.state.history.size()==history,"Hint cancels pointer")
	app.start_level(5)
	for pos in 3:
		var ids=app.session.level.recipes
		for mask in range(1,8):
			for j in 3: app.session.state.remaining[ids[j].id]=1 if mask&(1<<j) else 0
			var wanted=pos
			while not mask&(1<<wanted): wanted=(wanted+1)%3
			expect(app.game.next_available(pos)==wanted,"Right, skip, single and wrap")
	app.start_level(5)
	for move in app.session.level.solution: await play(move)
	expect(app.current_screen=="result" and app.profile.active.is_empty(),"Completion has no extra cut")
	for mode in ["daily","endless","rush"]:
		var ctl=app.mode_controller
		ctl.open(mode)
		ctl.start()
		var wallet=app.profile.assists.wallet
		for move in app.session.level.solution.slice(0,-1): await play(move)
		ctl.pause()
		var saved=app.profile.modes[mode].duplicate(true)
		tick+=20000
		ctl.restart_paused()
		expect(app.current_screen=="game" and saved.level==app.session.level and app.session.state.history.is_empty() and app.profile.assists.wallet==wallet,mode+" free pause restart")
		if mode=="rush": expect(ctl.clock.checkpoint()==saved.remaining_ms and app.profile.modes.rush.assisted,"Rush restart cannot reset clock or clean flag")
		ctl.pause()
		ctl.leave("home")

func economy() -> void:
	var p=app.store.fresh_profile()
	expect(not E.command(p,{"type":"purchase","item_id":"press","target_tier":1},app.levels).ok,"Insufficient funds")
	var spent=0
	var bonus=0
	var bought=0
	for id in range(1,301):
		var completion=E.completion(p,id,app.levels)
		if bonus==0 and completion.event.machine_bonus>0:
			expect(app._commit_profile(p),"Prepare automatic bonus")
			app.store.fail=true
			var failed=app.transactions.complete(p,id)
			expect(not failed.ok and failed.profile==p and failed.event.is_empty(),"Failed save cannot grant bonus")
			app.store.fail=false
			expect(app.transactions.complete(p,id).profile==completion.profile,"Retry pays once")
		bonus+=completion.event.machine_bonus
		p=completion.profile
		for room in E.catalog().rooms:
			expect(p.economy.rooms.has(room.id),"Free "+room.id)
			for item in room.items:
				var tier=p.economy.owned[item]+1
				if tier<=3:
					var cmd={"type":"purchase","item_id":item,"target_tier":tier}
					var purchase=E.command(p,cmd,app.levels)
					if purchase.ok:
						bought+=1
						spent+=E.price(item,tier)
						p=purchase.profile
						expect(E.command(p,cmd,app.levels).profile==p,"Duplicate "+item+str(tier))
						expect(p.economy.equipped[item]==tier,"Installed "+item)
						bonus+=purchase.event.machine_bonus
				for t in range(1,int(p.economy.owned[item])+1):
					var contract=E.contract(item,t)
					if contract.is_empty(): continue
					expect(p.economy.deliveries.has(contract.key)==(id>=contract.goal),"Automatic "+contract.key)
					expect(not E.command(p,{"type":"deliver","item_id":item,"key":contract.key},app.levels).ok,"Manual duplicate blocked")
			var look=E.look_for_room(room.id)
			if id>=look.required_completed and not p.economy.room_looks_owned.has(look.id):
				var buy=E.command(p,{"type":"purchase_room_look","look_id":look.id},app.levels)
				if buy.ok:
					p=buy.profile
					spent+=int(look.price)
		expect(E.validate(p.economy,p.completed,app.levels) and p.economy.wallet==id*100+bonus-spent,"Balanced "+str(id))
		if id in [1,3,10,20,30,60,100,150,180,200,300]:
			snapshots.append({"level":id,"tiers":bought,"earned":id*100,"bonus":bonus,"spent":spent,"balance":p.economy.wallet})
			if id in [10,20]: expect(bought>=3,"Early choices")
	expect(bought==27 and spent==17100 and bonus==1800 and p.economy.wallet==14700,"No-ad completion")
	expect(app._commit_profile(p) and app._save(),"Save all tiers and bonuses")
	var bad=p.duplicate(true)
	bad.economy.deliveries.append(bad.economy.deliveries[0])
	bad.economy.wallet+=100
	expect(not app._commit_profile(bad),"Reject duplicate reward even with extra balance")
	FileAccess.open(path,FileAccess.WRITE).store_string("broken")
	var store=SaveStore.new(path)
	expect(store.load_profile(app.levels).economy==p.economy and store.last_load_source=="backup","Backup with new claims")
	app._save()
	app.start_level(23)
	for tier in 4:
		for item in ["press","material_rack","work_light"]:
			expect(app.economy_command({"type":"equip","item_id":item,"tier":tier}).ok,"Switch tool "+item)
		app.show_game()
		var game=app.game
		var move=app.session.level.solution[0]
		for i in game.cards.size():
			if game.cards[i].recipe.id==move.recipe: game.select_card(i)
		game.rotations[move.recipe]=int(move.rotation)
		game.refresh()
		expect(game.board_view.press_tier==tier and not "markers" in game.board_view,"Press changes only cut art")
		for i in 3: expect((game.cards[i].places>=0)==(i<tier),"Rack count on each unlocked card")
		var turn_card=game.cards[1]
		game.select_card(1)
		expect(turn_card.turns.size()==mini(tier,turn_card.recipe.rotations.size()-1),"Lamp checks legal rotations")
		expect(app.session.state.history.is_empty(),"No automated move")

func inspect(node: Node,scope: String) -> void:
	if node is Control and not node.visible: return
	if node is Label and not node.text.is_empty() and not node.get_parent() is FactoryButton:
		var planned: Rect2=node.get_meta("layout_rect")
		var needed=node.get_minimum_size().y
		if needed>planned.size.y+1:
			var row=[scope,node.text,needed,planned.size.y]
			if not geometry.has(row): geometry.append(row)
	elif node is FactoryButton:
		if node.caption_label.visible and node.caption_label.get_minimum_size().y>node.size.y+1: geometry.append([scope,node.caption,"caption"])
		expect(node.size.x*node.get_global_transform().get_scale().x>=95 and (node.size.y+node.hit_extension)*node.get_global_transform().get_scale().y>=95,scope+" touch size "+node.caption)
		var rect=node.get_global_rect()
		expect((scope=="settings" and rect.position.x>=0 and rect.end.x<=720 and rect.end.y<=app.page.get_node("AdaptiveScroll").get_child(0).size.y) or Rect2(-1,-1,722,1282).encloses(rect),scope+" viewport "+node.caption)
	for child in node.get_children(): inspect(child,scope)

func audit() -> void:
	await process_frame
	await process_frame
	expect(app.page.find_children("*","ScrollContainer",true,false).size()==(1 if app.current_screen=="settings" else 0),"Scroll only in settings "+app.current_screen)
	inspect(app.page,app.current_screen)

func layout() -> void:
	root.size=Vector2i(720,1280)
	app.size=Vector2(720,1280)
	app._layout()
	for language in ["tr","en"]:
		for large in [true,false]:
			app.profile.settings.merge({"language":language,"text_size":"large" if large else "normal","reduced_motion":large,"high_contrast":large},true)
			app._apply_settings()
			app.show_home()
			await audit()
			expect(app.page.get_node("Coins").position.x<100 and app.page.get_node("Diamonds").position.x>450,"Corner HUD")
			for safe in [Rect2(12,78,696,1360),Rect2(0,88,720,1140),Rect2(34,76,994,1200)]:
				app._fit_canvas(safe)
				expect(safe.grow(1).encloses(app.canvas.get_global_rect()),"Safe area encloses full canvas")
				for chip in ["Coins","Diamonds"]:
					expect(safe.encloses(app.page.get_node(chip).get_global_rect()),"Notch clear of "+chip)
			app._layout()
			app.show_settings("home")
			await audit()
			FactoryMenus.licenses(app,"home")
			await audit()
			app.show_game()
			await audit()
			expect(app.game.diamond_label.get_parent().position.x>360 and app.game.pause_button.icon=="pause" and not app.game.pause_button.caption_label.visible and app.game.find_children("*","FactoryButton",true,false).size()==5,"Play controls")
			app.show_pause()
			await audit()
			expect(app.page.find_children("*","FactoryButton",true,false).size()==4,"Pause controls")
			app.show_collection()
			await audit()
			app.show_collection(1)
			await audit()
			app.show_factory()
			await audit()
			app.show_modes()
			await audit()
			for mode in ["rush","daily","endless"]:
				app.mode_controller.open(mode)
				await audit()
			for room in E.catalog().rooms:
				app.show_customize(room.id)
				var f=app.page.get_child(0)
				for id in room.items:
					f._select_item(id)
					await audit()
				f._tab("skins")
				await audit()
				f._tab("look")
				await audit()
				f._tab("supporter")
				await audit()
			app.show_shop()
			for currency in ["coins","diamonds"]:
				var shop=app.page.get_child(0)
				shop.select(currency)
				expect(shop.buttons.size()==3,"Three separate packs per tab")
				await audit()
			app.completion_event={"coins":100,"diamonds":2}
			app._new_page("result")
			FactoryMenus.result(app)
			await audit()
			expect(app.page.find_children("*","FactoryButton",true,false).size()==3,"Only next, replay and home")
			app.show_collection()
			await audit()
			app.assists.show_loss()
			await audit()
	expect(geometry.is_empty(),"No label grows beyond its planned bounds "+JSON.stringify(geometry.slice(0,7)))
