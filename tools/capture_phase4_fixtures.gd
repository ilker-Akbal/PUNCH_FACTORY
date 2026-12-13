extends SceneTree
func _initialize() -> void:
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var path="res://tests/fixtures/v0.4.0/reference.json"
	var store=SaveStore.new(path)
	store.load_profile(levels)
	var p=store.fresh_profile()
	for id in range(1,151): p=FactoryEconomy.completion(p,id,levels).profile
	for room in FactoryEconomy.catalog().rooms:
		if str(room.id)!="assembly": p=FactoryEconomy.command(p,{"type":"unlock_room","room_id":room.id},levels).profile
	for item in FactoryEconomy.catalog().items:
		for tier in range(1,4): p=FactoryEconomy.command(p,{"type":"purchase","item_id":item.id,"target_tier":tier},levels).profile
	for i in range(3): p=FactoryEconomy.command(p,{"type":"exhibit","slot":i,"product_id":["robot","helicopter","crane"][i]},levels).profile
	p.active=FactoryRules.new_state(levels[115])
	for i in range(2):
		var m: Dictionary=levels[115].solution[i]
		p.active=FactoryRules.cut(p.active,levels[115],m.recipe,Vector2i(m.x,m.y),m.rotation)
	for mode in ["daily","endless","rush"]:
		p=FactoryModes.command(p,{"type":"start","mode":mode,"run_id":"frozen04-"+mode,"seed":"phase5-fixed","day":"2026-12-10"},levels).profile
		var r: Dictionary=p.modes[mode]
		var m: Dictionary=r.level.solution[0]
		p=FactoryModes.command(p,{"type":"cut","mode":mode,"run_id":r.run_id,"order_index":1,"recipe":m.recipe,"x":m.x,"y":m.y,"rotation":m.rotation,"remaining_ms":75000},levels).profile
		r=p.modes[mode]
		p=FactoryModes.command(p,{"type":"pause","mode":mode,"run_id":r.run_id,"order_index":1,"remaining_ms":74000},levels).profile
	p.settings.sound=false
	p.settings.haptics=false
	p.settings.language="en"
	assert(store.save_profile(p))
	print("Frozen schema4 profile wallet=",p.economy.wallet," modes=",p.modes.keys())
	quit()
