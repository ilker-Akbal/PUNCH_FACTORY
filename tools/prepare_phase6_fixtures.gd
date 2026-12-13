extends SceneTree
const Store=preload("res://scripts/services/save_store.gd")
const Economy=preload("res://scripts/core/economy.gd")
const Rules=preload("res://scripts/core/rules.gd")
var directory="res://build/test-fixtures/phase6/"
var levels: Array=[]
var store: SaveStore
var manifest: Array=[]

func _initialize() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	store=Store.new(ProjectSettings.globalize_path(directory+"working.json"))
	store.load_profile(levels)
	var old=store._read_document("res://tests/fixtures/v0.5.0/profiles/all-modes150.json")
	var base=store._sanitize_profile(old)
	base.active={};base.active_signature=""
	base.settings.merge({"language":"en","sound":false,"haptics":false,"text_size":"normal","high_contrast":false,"reduced_motion":false,"effects":"standard"},true)
	write("ready150",base)
	var profile=base.duplicate(true)
	for id in range(151,201):
		if id==199: write("ready199",with_active(profile,199))
		if id==200: write("ready200",with_active(profile,200))
		profile=Economy.completion(profile,id,levels).profile
	write("looks-ready",profile)
	for id in [151,161,171,181,191]: write("order%d"%id,with_active(profile,id))
	for look in Economy.catalog().room_looks:
		profile=Economy.command(profile,{"type":"purchase_room_look","look_id":look.id},levels).profile
	write("performance",profile)
	FileAccess.open(directory+"manifest.json",FileAccess.WRITE).store_string(JSON.stringify(manifest,"\t"))
	print("Prepared ",manifest.size()," isolated production-profile fixtures")
	quit()

func with_active(profile: Dictionary,id: int) -> Dictionary:
	var result=profile.duplicate(true)
	result.active=Rules.new_state(levels[id-1])
	return result

func write(name: String,profile: Dictionary) -> void:
	var target=directory+name+".json"
	store.path=ProjectSettings.globalize_path(target)
	if not store.save_profile(profile):
		printerr("FAIL: fixture ",name,": ",store.last_error);quit(1);return
	manifest.append({"file":name+".json","sha256":FileAccess.get_sha256(target),"completed":profile.completed.size(),"wallet":profile.economy.wallet,"schema":Store.SCHEMA_VERSION})
