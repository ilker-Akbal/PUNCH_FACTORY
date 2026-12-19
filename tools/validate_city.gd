extends "res://tools/validate_world5.gd"

# Share the full ledger, migration, recovery and campaign tests with Pistler.
func export_fixture(p:Dictionary,key:String):
	var dest=SaveStore.new("res://build/b51/fixtures/"+key+".json",true,true,true)
	dest.load_profile(levels)
	var profile=p.duplicate(true)
	profile.lessons=profile.get("lessons",{})
	verify(dest.save_profile(profile) and dest.load_profile(levels)==dest.last_saved_profile,"city fixture "+key)

const D=preload("res://scripts/core/discovery.gd")
func screen_tests():
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(tmp+"screen.json",true,true,true)
	root.add_child(app)
	app.set_process(false)
	app.sound.configure({"sound":false})
	var example=screenshot()
	check_bridge(example)
	export_fixture(example,"example")
	for site in 9:
		for stage in 5:
			var icon=preload("res://scripts/ui/city_map.gd").icon(site,stage)
			verify(icon!=null and icon.get_width()==320 and icon.get_height()>=266,"map texture %d %d"%[site,stage])
	var fresh=app.profile.duplicate(true)
	var after=checkpoints[0].duplicate(true)
	for n in 36:
		after=W.build(after,W.quote(after.economy))
		if (n+1)%4==0:export_fixture(after,"full"+str(n+1))
	verify(after.economy.wallet==2100 and W.count(after.economy)==36,"build only after campaign")
	verify(D.skills(levels[1]).is_empty() and D.skills(levels[17]).is_empty(),"no false introduction")
	verify(D.pending(levels[83],{D.MIXED:true},"campaign",true)==[D.STACK] and D.pending(levels[83],{D.MIXED:true,D.STACK:true},"campaign",true).is_empty(),"combined level")
	var seen={}
	var firsts={}
	var both=0
	for lv in levels:
		var id=int(lv.id)
		var kinds=D.skills(lv)
		for k in kinds:
			if not firsts.has(k):firsts[k]=id
		if kinds.size()==2 and not both:both=id
		for mode in ["rush","daily","endless"]:
			verify(D.pending(lv,{},mode,true).is_empty(),"no mode tutorial")
		verify(D.pending(lv,{}, "campaign",false).is_empty(),"resumed board")
		var info=D.level_info(fresh,lv)
		verify(info.locked==(id>1) and info.coins==100 and info.diamonds==(2 if id%5==0 else 0),"preview rewards %d"%id)
		var late=D.level_info(checkpoints[0],lv)
		verify(late.coins==0 and late.diamonds==0 and not late.locked,"no repeat")
		for k in D.pending(lv,seen,"campaign",true):
			seen[k]=true
			verify(id==firsts[k],"one time")
	verify(firsts=={"mixed_die":41,"two_layers":81} and both==84,"data driven firsts")
	print("CONTENT ",firsts," first both ",both)
	for z in range(8):
		var expected=["3","6","50"][z%3]
		verify(D.world(checkpoints[36].economy,z).perk.contains(expected),"only the actual benefit after upgrades")
	verify(D.world(checkpoints[36].economy,8).name=="Altın Fabrika","final name")
	verify(D.mastered(levels,checkpoints[0].completed).size()==2,"old profile")
	app.show_levels()
	await process_frame
	var grid=app.page.get_child(0)
	var snap=app.profile.duplicate(true)
	grid.tiles[4].activated.emit()
	var info=app.page.get_node("LockedInfo")
	verify(info.data.id==5 and info.data.diamonds==2 and info.data.coins==100 and app.profile==snap and not grid.visible,"inspect 5")
	info.cancel()
	await process_frame
	verify(app.profile==snap and grid.visible,"safe return")
	grid.scroll_to_level(300)
	await process_frame
	grid.tiles.back().activated.emit()
	verify(app.page.get_node("LockedInfo").data.id==300 and app.page.get_node("LockedInfo").data.toy=="helicopter","last pooled card")
	app.page.get_node("LockedInfo").cancel()
	app.start_level(300)
	verify(app.profile==snap and app.current_screen=="levels","locked guard")
	var checkpoint=fresh
	for i in range(1,81):
		checkpoint=first(checkpoint,i)
		if i in [40,80]:
			app.profile=checkpoint.duplicate(true)
			var label=D.STACK if i==80 else D.MIXED
			export_fixture(app.profile,"p"+str(i))
			app.start_level(i+1)
			var before=app.profile.duplicate(true)
			var ex=app.page.get_node("Practice")
			verify(ex.kind==label and app.current_screen=="practice","opened "+label)
			if i==40:
				ex.cut()
				verify(ex.sim.produced.is_empty(),"reject colours reversed")
				ex.turn()
				ex.cut()
				verify(ex.sim.produced.is_empty(),"reject wrong orientation")
				ex.turn()
				ex.cut()
			else:
				ex.cut()
				verify(ex.sim.board[5][2]==[2] and ex.sim.board[5][3]==[2] and not ex.finished,"revealed lower")
				ex.cut()
			verify(ex.finished and app.profile==before,"detached "+label)
			ex.leave()
			verify(app.current_screen=="game" and app.profile.lessons[label],"return to real game")
			for key in ["assists","active","economy","modes","commerce","completed","active_signature"]:
				verify(before[key]==app.profile[key],"preserve "+key)
			app.restart_level()
			verify(app.current_screen=="game","no restart prompt")
			var read=app.store.load_profile(levels)
			verify(read.lessons[label],"save lesson after "+label)
			app.start_level(i+1)
			verify(app.current_screen=="game","no repeat")
	app.profile=checkpoint.duplicate(true)
	app.start_level(81)
	app.page.get_node("Practice").leave()
	verify(app.current_screen=="game" and app.profile.lessons[D.STACK],"skip inside level")
	var old=app.profile.duplicate(true)
	app.show_factory()
	var hub=app.page.get_child(0)
	for i in 9:
		hub.select(i)
		if i>0:
			var lock=D.world(app.profile.economy,i)
			verify(lock.locked and not lock.available and lock.offer.is_empty(),"read-only world")
			hub.purchase(i,W.quote(app.profile.economy),hub.sequence)
			verify(app.profile==old,"cannot use active quote in locked world")
	hub.city()
	await process_frame
	verify(hub.map_open and app.profile==old,"city has no side effects")
	hub.cancel_quote()
	hub.select(0)
	var offer=W.quote(app.profile.economy)
	var ticket=hub.sequence
	hub.pane.find_child("WorldAction",true,false).activated.emit()
	hub.purchase(0,offer,ticket)
	hub.pane.find_child("WorldAction",true,false).activated.emit()
	verify(W.count(app.profile.economy)==1 and app.profile.economy.wallet==7700,"one purchase and guard against two taps")
	verify(app.profile.active==old.active and old.assists==app.profile.assists,"no board cost")
	hub.select(4)
	hub._advance(ticket)
	verify(hub.index==4,"no stale timer")
	for lang in ["tr","en"]:
		for large in [false,true]:
			app.locale.language=lang
			app.profile.settings.text_size="large" if large else "normal"
			FactoryPalette.configure(app.profile.settings)
			hub.en=lang=="en"
			for step in range(37):
				app.profile=checkpoints[step].duplicate(true)
				var e=app.profile.economy
				for j in 9:
					var view=D.world(e,j,hub.en)
					verify(not view.perk.is_empty() and view.stage==clampi(step-j*4,0,4),"catalog and UI state")
					verify(view.locked==(j>W.active(e)),"only current builds")
					if view.available:
						verify(view.offer==W.quote(e) and D.accepts(app.profile,j,view.offer),"latest quote")
				hub.select(clampi((step-1)/4,0,8))
				await process_frame
				for caption in hub.pane.find_children("*","Label",true,false):
					if not caption.is_visible_in_tree():continue
					var wanted=caption.get_meta("layout_rect",Rect2()).size
					if wanted.y==0:continue
					verify(caption.size.y<=wanted.y+5,"label height %s %s > %s"%[caption.text,caption.size,wanted])
			hub.city()
			await process_frame
	for i in 9:
		hub.select(i)
		hub.art.replay()
		hub.art._process(1.4)
		hub.art._process(5.6)
		verify(not hub.art.alive,"replay ends")
	app.show_home()
	await process_frame
	app.sound.music.stop()
	for voice in app.sound.voices:voice.stop()
	app.queue_free()
	for j in 5:await process_frame

