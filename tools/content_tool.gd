extends SceneTree
## Read-only campaign CLI. No gameplay debug menu and no access to player saves
## unless a state path is explicitly supplied. See -- help for operations.
const Rules=preload("res://scripts/core/rules.gd")
const Solver=preload("res://scripts/core/solver.gd")
const Validator=preload("res://tools/validate_content.gd")
const Store=preload("res://scripts/services/save_store.gd")

func _initialize() -> void:
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or args[0] in ["help","--help","-h"]:
		print("PUNCH FACTORY content tools\n  list [--level N]\n  validate\n  replay --level N [--steps N] [--output result.json]\n  solve --level N [--state raw-state-or-save.json] [--nodes 50000] [--time-ms 1500] [--output result.json]\nAll operations are read-only except explicit --output.\nAuthoring: --script res://tools/author_levels.gd -- --write")
		quit(0); return
	var command=str(args[0])
	var options: Dictionary={}
	var index=1
	while index<args.size():
		if not str(args[index]).begins_with("--") or index+1>=args.size(): fail("Expected an option and value: "+str(args[index])); return
		options[str(args[index]).trim_prefix("--")]=str(args[index+1])
		index+=2
	var levels=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var products=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	if not levels is Array or not products is Array: fail("Invalid data root"); return
	if command=="validate":
		var report=Validator.validate(levels,products)
		if not emit(report,options): return
		quit(0 if report.result=="PASS" else 1); return
	var id=int(options.get("level","0"))
	if command=="list":
		var rows: Array=[]
		for level: Dictionary in levels:
			if id>0 and int(level.id)!=id: continue
			var replay=Validator.replay_solution(level,level.solution)
			rows.append({"id":int(level.id),"product":level.product,"mechanic":level.get("mechanic",""),
				"solution":"VERIFIED" if replay.ok else "INVALID","cuts":level.solution.size(),"objective_tr":level.objective_tr,"objective_en":level.objective_en})
		if not emit(rows,options): return
		quit(0); return
	var selected: Dictionary={}
	for level: Dictionary in levels:
		if int(level.id)==id: selected=level; break
	if selected.is_empty(): fail("Unknown --level; choose1..200"); return
	var product_map: Dictionary={}
	for product: Dictionary in products: product_map[product.id]=product
	var errors=Validator.schema_errors(selected,product_map)
	if not errors.is_empty(): fail("Invalid level schema: "+str(errors)); return
	if command=="replay":
		var steps=clampi(int(options.get("steps",str(selected.solution.size()))),0,selected.solution.size())
		var result=Validator.replay_moves(Rules.new_state(selected),selected,selected.solution.slice(0,steps))
		if not emit({"level":id,"completed":Rules.is_complete(result.state),"legal":result.ok,"steps":result.step,"state":result.state},options): return
		quit(0 if result.ok else 1); return
	if command!="solve": fail("Unknown operation: "+command); return
	var state=Rules.new_state(selected)
	if options.has("state"):
		var path=str(options.state)
		if not FileAccess.file_exists(path): fail("State file not found: "+path); return
		var parsed=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary: fail("State file must contain a JSON object"); return
		if parsed.has("payload"):
			if not parsed.get("payload") is String or not parsed.get("sha256") is String or parsed.payload.sha256_text()!=parsed.sha256: fail("Save envelope checksum mismatch"); return
			parsed=JSON.parse_string(parsed.payload)
			if not parsed is Dictionary: fail("Malformed save payload"); return
		if parsed.has("active"): parsed=parsed.active
		elif parsed.has("state"): parsed=parsed.state
		if not parsed is Dictionary or parsed.is_empty(): fail("State file has no active order"); return
		if not Store.new("res://build/unused-content-tool-save.json").validate_active(parsed,selected): fail("State/history does not match the requested level"); return
		state=Rules.normalize_state(parsed)
	var answer=Solver.solve(state,selected,{"node_budget":int(options.get("nodes","50000")),"time_budget_ms":float(options.get("time-ms","1500"))})
	answer.level=id
	answer.path_verified=answer.status=="SOLVED" and Solver.verify_path(state,selected,answer.path)
	answer.measurement_note="Search cost on this machine, not measured player difficulty."
	if not emit(answer,options): return
	quit(0 if answer.status in ["SOLVED","UNSOLVABLE"] else 2)

func emit(value: Variant,options: Dictionary) -> bool:
	var output=JSON.stringify(value,"\t")
	if options.has("output"):
		var path=str(options.output)
		if path.begins_with("user://"): fail("Output must not target player user:// storage"); return false
		var absolute=ProjectSettings.globalize_path(path)
		DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
		var file=FileAccess.open(absolute,FileAccess.WRITE)
		if file==null: fail("Cannot write explicit output file"); return false
		file.store_string(output)
		file.close()
	print(output)
	return true

func fail(message: String) -> void:
	printerr("CONTENT TOOL: ",message)
	quit(1)
