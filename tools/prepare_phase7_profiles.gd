extends SceneTree
const C=preload("res://scripts/core/commerce.gd")
const M=preload("res://scripts/core/mode_rules.gd")
var levels: Array
func _initialize() -> void:
	levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var base_path="res://tests/fixtures/v0.6.0/profiles/upgrade-active116.json"
	var source=SaveStore.new(base_path)
	var p=source.load_profile(levels)
	save("earned",p)
	p=C.receipt(p,{"platform":"android","id":"fixture-only-verified-provider","product":C.product_id(),"bundle":"com.ilkerakbal.punchfactory","proof":"AUTOMATED_TEST_FIXTURE_NOT_STORE_PURCHASE","revoked":false}).profile
	for room in C.LOOKS: p=C.equip(p,room,true).profile
	save("premium",p)
	var daily=M.command(p,{"type":"start","mode":"daily","run_id":"phase7-fixture-daily","seed":"phase7-daily","day":"2026-12-12","replace":true},levels).profile
	for order in range(3):
		var moves=daily.modes.daily.level.solution.duplicate(true)
		for move in moves:
			var cmd=move.duplicate(true)
			cmd.merge({"type":"cut","mode":"daily","run_id":daily.modes.daily.run_id,"order_index":daily.modes.daily.order_index},true)
			daily=M.command(daily,cmd,levels).profile
	save("daily-complete",daily)
	p.settings.sound=true;p.settings.music_volume=.35;p.settings.sfx_volume=.65
	p.settings.text_size="normal";p.settings.high_contrast=false;p.settings.reduced_motion=false;p.settings.effects="standard"
	save("performance",p)
	print("Phase7 isolated fixtures created. Premium receipt is a test fixture, not a sandbox purchase.")
	quit()
func save(name: String,p: Dictionary) -> void:
	var store=SaveStore.new("res://build/test-fixtures/phase7/"+name+".json")
	store.load_profile(levels)
	if not store.save_profile(p): push_error(store.last_error);quit(1)
