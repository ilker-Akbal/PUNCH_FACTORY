extends "res://scripts/main.gd"
## Sandbox scene only. First run sets up a reproducible fixture with game
## transactions. Subsequent launches resume only this example profile.
const W=preload("res://scripts/core/circuit_book.gd")
var example_test_store: SaveStore
func _ready() -> void:
	assert(example_test_store and example_test_store.circuits)
	store=example_test_store
	super._ready()
	if store.last_load_source=="new":
		if FileAccess.file_exists(store.path) or FileAccess.file_exists(store.path+".bak"):
			push_error("Example not initialized over an existing file")
			get_tree().quit(1)
			return
		if not _seed_example():
			push_error("Isolated example setup failed")
			get_tree().quit(1)
			return
	_apply_settings()
	show_factory()
	print("CIRCUIT EXAMPLE ",JSON.stringify([profile.economy.wallet,profile.assists.wallet,W.stock(profile.economy,"hint"),W.stock(profile.economy,"undo"),W.rewards(profile.economy).undo_wait,W.count(profile.economy)]))

func _seed_example() -> bool:
	var p=profile.duplicate(true)
	p.settings.language="tr"
	for n in range(1,16):
		var first=FactoryEconomy.completion(p,n,levels)
		if not first.ok: return false
		p=first.profile
		if n==7:
			p=W.build(p,W.quote(p.economy))
			if p.is_empty(): return false
	var data=levels[15]
	p.active=FactoryRules.new_state(data)
	FactoryAssists.sync(p,levels)
	var ctx=p.assists.attempts.campaign
	var key=FactorySolver.state_key(p.active,data)
	var hint=transactions.assist(p,{"mode":"campaign","type":"hint","attempt":ctx.id,"state_key":key,"serial":ctx.serial,
		"operation":ctx.id+":hint:"+key,"status":"SOLVED","path":data.solution})
	if not hint.ok: return false
	profile=hint.profile
	return true
