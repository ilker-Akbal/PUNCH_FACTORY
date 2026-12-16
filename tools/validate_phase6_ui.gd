extends SceneTree
var failures: Array=[]
var checks=0
func _initialize() -> void: call_deferred("run")
func expect(label: String,ok: bool) -> void:
	checks+=1
	if not ok: failures.append(label);printerr("FAIL: ",label)
func run() -> void:
	var target=OS.get_cache_dir().path_join("punch-phase6-ui-%d.json"%OS.get_process_id())
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(target)
	root.add_child(app)
	var raw=app.store._sanitize_profile(app.store._read_document("res://tests/fixtures/v0.5.0/profiles/all-modes150.json"))
	for id in range(151,201): raw=FactoryEconomy.completion(raw,id,app.levels).profile
	raw.assists.factory_intro_seen=true
	expect("Real full campaign UI fixture commits",app._commit_profile(raw))
	app._apply_settings()
	for language in ["tr","en"]:
		app.profile.settings.language=language
		app.profile.settings.text_size="large"
		app.profile.settings.high_contrast=true
		app._apply_settings()
		app.show_levels()
		await process_frame;await process_frame
		var selector=app.page.get_child(0)
		expect("Completed reward tiles fit at large text "+language,selector.tiles.all(func(tile): return tile.caption_label.get_minimum_size().y<=tile.size.y+1))
		var instances=selector.tiles.map(func(tile):return tile.get_instance_id())
		for id in [1,151,161,181,199,200]:
			selector.scroll_to_level(id)
			await process_frame
			expect("Fixed selector pool "+language+str(id),selector.tiles.size()==50 and selector.tiles.map(func(tile):return tile.get_instance_id())==instances)
			var found=false
			for tile in selector.tiles:
				if tile.visible and int(tile.get_meta("level_id"))==id:
					found=true
					expect("Selector ID caption maps "+str(id),tile.caption.begins_with("%03d"%id) and not tile.disabled)
			expect("Selector binds target "+str(id),found)
		selector.scroll_to_level(200)
		for tile in selector.tiles:
			if int(tile.get_meta("level_id"))==200:
				tile.activated.emit();break
		expect("Pooled last tile launches actual200",app.session.level.id==200 and app.profile.active.level_id==200)
	for room in FactoryEconomy.catalog().rooms:
		app.show_factory(room.id)
		var screen=app.page.get_child(0)
		screen._tab("look")
		var look=FactoryEconomy.look_for_room(room.id)
		var balance=app.profile.economy.wallet
		expect("Appearance purchase visible "+room.id,is_instance_valid(screen.room_look_purchase_button) and not screen.room_look_purchase_button.disabled)
		var button=screen.room_look_purchase_button
		button.activated.emit()
		# The original control may have been freed by a refresh; re-entering uses ownership.
		expect("Appearance UI publishes committed purchase "+room.id,app.profile.economy.room_looks_owned.has(look.id) and app.profile.economy.wallet==balance-1500)
		var duplicate=app.economy_command({"type":"purchase_room_look","look_id":look.id})
		expect("UI duplicate costs zero "+room.id,duplicate.ok and app.profile.economy.wallet==balance-1500)
		screen.room_look_buttons[""].activated.emit()
		expect("Default selection free "+room.id,app.profile.economy.room_looks_equipped[room.id]=="" and app.profile.economy.wallet==balance-1500)
		screen.room_look_buttons[look.id].activated.emit()
	for room in ["assembly","showroom","shipping"]: app.show_factory(room)
	await process_frame
	var pages={}
	for room in ["assembly","showroom","shipping"]:
		app.show_factory(room);pages[room]=app.page.get_instance_id()
	for index in range(12):
		var room=["assembly","showroom","shipping"][index%3]
		app.show_factory(room)
		expect("Unchanged cached page reused%d"%index,app.page.get_instance_id()==pages[room] and app.factory_pages.size()==3)
	app.show_home()
	for page in app.factory_pages.values(): expect("Cached factory hidden",not page.visible)
	var reopened=SaveStore.new(target).load_profile(app.levels)
	expect("All appearances and campaign active survive UI reopen",reopened.economy.room_looks_owned.size()==3 and reopened.economy.wallet==2000 and reopened.active==app.profile.active)
	app.queue_free();await process_frame
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(target+suffix): DirAccess.remove_absolute(target+suffix)
	FileAccess.open("res://build/test-results/phase6-ui.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"scope":"Headless actual UI/transaction integration; native touch and screenshots checked separately."},"\t"))
	print("PHASE6 UI: ",checks," checks; ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)
