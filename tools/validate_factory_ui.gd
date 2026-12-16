extends SceneTree
## Actual menu/transaction integration with isolated storage. No visual claims.

var checks: Array=[]
var failures: Array=[]

func _initialize() -> void:
	call_deferred("run")

func check(label: String,passed: bool) -> void:
	checks.append({"check":label,"pass":passed})
	print(("PASS: " if passed else "FAIL: ")+label)
	if not passed: failures.append(label)

func run() -> void:
	var path=OS.get_cache_dir().path_join("punch-factory-ui-%d.json"%OS.get_process_id())
	var app=load("res://scenes/main.tscn").instantiate()
	app.store=SaveStore.new(path)
	root.add_child(app)
	app.sound.configure({"sound":false,"haptics":false})
	app.sound.haptics=false
	var rich=app.profile.duplicate(true)
	for id in range(1,151): rich=app.store.complete_level(rich,id)
	check("Rich UI fixture is a coherent 150-clear profile",app._commit_profile(rich) and int(app.profile.economy.wallet)==15000)
	app.show_factory("assembly")
	FactoryGuide.acknowledge(app,{"room":"assembly"})
	var screen: FactoryFactoryScreen=app.page.get_child(0)
	var original_button=screen.purchase_button
	original_button.activated.emit()
	var first_guidance=screen.feedback==app.t("f_first_upgrade_done")
	original_button.activated.emit()
	check("Two activations capture the same target despite enough coins for every tier",int(app.profile.economy.owned.press)==1 and int(app.profile.economy.wallet)==14900 and screen.target_tier==1 and screen.purchase_button.disabled)
	check("First upgrade guidance comes from the committed event",first_guidance and bool(app.profile.economy.seen.first_upgrade))
	screen.preview_next_button.activated.emit()
	check("Advancing to another target requires explicit next-preview action",screen.target_tier==2 and not screen.purchase_button.disabled)
	screen.purchase_button.activated.emit()
	screen._tab("skins")
	screen.appearance_buttons[1].activated.emit()
	var reopened=SaveStore.new(path).load_profile(app.levels)
	check("Choosing an older appearance is free and survives reload with higher ownership",int(reopened.economy.owned.press)==2 and int(reopened.economy.equipped.press)==1 and int(reopened.economy.wallet)==14700)
	var controls: Array=[]
	FactoryLayout.collect(screen,controls)
	var labels=controls.filter(func(c):return c.has("text")).map(func(c):return c.text)
	check("Owned tier and equipped tier remain separately labeled with next preview available",labels.has(app.t("f_owned_tier",[2])) and labels.has(app.t("f_tier_installed",[1])) and not screen.appearance_buttons[2].disabled)
	screen._tab("upgrade")
	check("Next preview retains next target",screen.target_tier==2 and is_instance_valid(screen.preview_next_button))
	app.show_factory("showroom")
	screen=app.page.get_child(0)
	check("Eligible locked room shows a real fixed-fee action",is_instance_valid(screen.room_unlock_button) and not screen.room_unlock_button.disabled)
	screen.room_unlock_button.activated.emit()
	check("Room opening updates the scene only after the saved purchase",app.profile.economy.rooms.has("showroom") and int(app.profile.economy.wallet)==14400 and not is_instance_valid(screen.room_unlock_button))
	app.show_collection(0)
	var collection: FactoryCollectionScreen=app.page.get_child(0)
	collection._place("robot")
	app.show_collection(1)
	collection=app.page.get_child(0)
	collection._place("car")
	app.show_collection(1)
	collection=app.page.get_child(0)
	collection._place("robot")
	reopened=SaveStore.new(path).load_profile(app.levels)
	check("Collection placement returns to showroom and moves an existing exhibit by swapping",app.current_screen=="factory" and app.factory_room=="showroom" and reopened.economy.exhibits==["car","robot",""] and reopened.economy.collection.size()==9 and int(reopened.economy.wallet)==14400)
	# Exercise the same render nodes and catalog targets used by the three rooms.
	# This detects runtime drawing/script failures but does not assess appearance.
	var art=FactoryObjectArt.new()
	art.position=Vector2(40,40)
	art.size=Vector2(180,160)
	app.page.add_child(art)
	var render_states=0
	for item in FactoryEconomy.catalog().items:
		for tier in range(4):
			art.object_id=str(item.id)
			art.tier=tier
			art.phase=.7
			art.queue_redraw()
			await process_frame
			render_states+=1
	check("All nine objects support uninstalled and three tier drawing states",render_states==36)
	app.show_factory("shipping")
	screen=app.page.get_child(0)
	screen.room_unlock_button.activated.emit()
	check("Third room can open independently of lower-room upgrade purchases",app.profile.economy.rooms.has("shipping") and int(app.profile.economy.wallet)==13800)
	for room in FactoryEconomy.catalog().rooms:
		app.show_factory(str(room.id))
		screen=app.page.get_child(0)
		for id in room.items:
			screen._select_item(str(id))
			await process_frame
	check("Three rooms expose their catalog objects without changing the wallet",int(app.profile.economy.wallet)==13800 and not app.save_failed)
	app.queue_free()
	await process_frame
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	var file=FileAccess.open("res://build/test-results/factory-ui.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"scope":"Isolated actual Godot UI, economy and SaveStore integration; headless, not screenshot/input/performance evidence"},"\t"))
	file.close()
	call_deferred("quit",0 if failures.is_empty() else 1)
