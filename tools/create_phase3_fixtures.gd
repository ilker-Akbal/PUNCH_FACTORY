extends SceneTree
## Dedicated AVD fixtures only. All balances and ownership come from production
## completion/command rules; nothing reads or writes the player's user:// save.
const Store = preload("res://scripts/services/save_store.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Rules = preload("res://scripts/core/rules.gd")
var levels: Array=[]
var directory:=""
var manifest: Array=[]
var failures: Array[String]=[]

func _initialize() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	directory=ProjectSettings.globalize_path("res://build/fixtures/0.3.0")
	DirAccess.make_dir_recursive_absolute(directory)
	for language in ["en","tr"]:
		_make("fresh-"+language,language,0,"fresh")
		_make("rich-active-"+language,language,150,"active")
		_make("full-catalog-"+language,language,150,"full")
		_make("full-catalog-hidden-"+language,language,150,"hidden")
	_make("blocked19-en","en",19,"fresh")
	_make("poor20-en","en",20,"assembly")
	for kind in ["midway116","completed7"]:
		var source:=ProjectSettings.globalize_path("res://tests/fixtures/v0.2.0/"+kind+".json")
		var filename: String="legacy02-"+str(kind)+".json"
		var destination:=directory.path_join(filename)
		if DirAccess.copy_absolute(source,destination)!=OK or FileAccess.get_sha256(source)!=FileAccess.get_sha256(destination):
			failures.append("Historical fixture copy failed: "+kind)
		else:
			manifest.append({"file":filename,"schema":2,"content_version":"0.2.0","unchanged_historical_capture":true,"sha256":FileAccess.get_sha256(destination)})
			print("PHASE3 FIXTURE COPY: ",filename)
	var file:=FileAccess.open(directory.path_join("manifest.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":"0.3.0","engine":Engine.get_version_info().string,"scope":"Dedicated task AVD test profiles; production Store/Economy completion and purchase commands; no invented funds and no player save","fixtures":manifest,"failures":failures},"\t"))
	file.close()
	for failure in failures: printerr(failure)
	print("PHASE3 FIXTURES: %d files, %d failures"%[manifest.size(),failures.size()])
	quit(0 if failures.is_empty() else 1)

func _make(name: String,language: String,count: int,kind: String) -> void:
	var filename:=name+".json"
	var target:=directory.path_join(filename)
	var store:=Store.new(target)
	store.load_profile(levels)
	var profile:=store.fresh_profile()
	profile.settings.language=language
	for id in range(1,count+1): profile=store.complete_level(profile,id)
	if kind in ["assembly","full","hidden"]:
		for room: Dictionary in Economy.catalog().rooms:
			if kind=="assembly" and str(room.id)!="assembly": continue
			profile=_command(profile,{"type":"unlock_room","room_id":str(room.id)},name)
			for item: Dictionary in Economy.catalog().items:
				if str(item.room)!=str(room.id): continue
				for tier in range(1,4):
					profile=_command(profile,{"type":"purchase","item_id":str(item.id),"target_tier":tier},name)
		if kind=="hidden":
			for item: Dictionary in Economy.catalog().items:
				profile=_command(profile,{"type":"equip","item_id":str(item.id),"tier":0},name)
	if kind=="active":
		var level: Dictionary=levels[115]
		profile.active=Rules.new_state(level)
		for move: Dictionary in level.solution.slice(0,2):
			profile.active=Rules.cut(profile.active,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	var expected_wallet:=200 if kind=="assembly" else (1500 if kind in ["full","hidden"] else count*100)
	if int(profile.economy.wallet)!=expected_wallet:
		failures.append("Unexpected earned/spent balance: "+name)
		return
	if not store.save_profile(profile):
		failures.append("Save failed: "+name+" "+store.last_error)
		return
	var actual:=Store.new(target).load_profile(levels)
	if actual!=store.last_saved_profile or not Economy.validate(actual.economy,actual.completed,levels):
		failures.append("Verified readback mismatch: "+name)
		return
	manifest.append({"file":filename,"schema":Store.SCHEMA_VERSION,"content_version":Store.CONTENT_VERSION,
		"language":language,"completed_count":actual.completed.size(),"wallet":actual.economy.wallet,
		"rooms":actual.economy.rooms,"owned":actual.economy.owned,"equipped":actual.economy.equipped,
		"collection":actual.economy.collection,"active":actual.active,"sha256":FileAccess.get_sha256(target),"verified":true})
	for suffix in [".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(target+suffix): DirAccess.remove_absolute(target+suffix)
	print("PHASE3 FIXTURE PASS: ",filename," wallet=",actual.economy.wallet," active_history=",actual.active.get("history",[]).size())

func _command(profile: Dictionary,action: Dictionary,name: String) -> Dictionary:
	var result:=Economy.command(profile,action,levels)
	if not result.ok:
		failures.append("Command failed in "+name+": "+str(result.error)+" "+JSON.stringify(action))
	return result.profile
