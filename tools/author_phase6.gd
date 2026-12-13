extends "res://tools/author_levels.gd"
## Appends fifty authored orders; the first 150 objects are immutable inputs.
## Reverse construction is inherited, forward validation always uses FactoryRules.

func _initialize() -> void:
	var refresh_only=OS.get_cmdline_user_args().has("--refresh-evidence")
	if not OS.get_cmdline_user_args().has("--write") and not refresh_only:
		print("Pass -- --write to author only levels 151..200.")
		quit(0)
		return
	for product in JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")): products[product.id]=product
	var frozen: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.5.0/source/data/levels.json"))
	var current: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	if frozen.size()!=150 or current.slice(0,150)!=frozen:
		printerr("First 150 levels differ from preserved Phase 5 content")
		quit(1)
		return
	var levels=frozen.duplicate(true)
	for level in levels: seen[structure_key(level)]=level.id
	for id in range(151,201):
		var level=current[id-1].duplicate(true) if refresh_only and current.size()==200 else make_level(id)
		if refresh_only: describe(level)
		if level.is_empty():
			printerr("PHASE6 AUTHOR FAIL ",id)
			quit(1)
			return
		levels.append(level)
		seen[structure_key(level)]=id
		print("PHASE6 AUTHORED ",id," cuts=",level.solution.size()," choices=",level.design_metrics.initial_legal_moves," target=",level.design_target)
	for level in levels:
		if not replay_ok(level):
			printerr("Full replay failed for ",level.id)
			quit(1)
			return
	var output=FileAccess.open("res://data/levels.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(levels,"\t"))
	output.close()
	print("PHASE6 AUTHOR RESULT: 200/200 full solutions; first 150 unchanged.")
	quit(0)

func pins_enabled(id: int) -> bool:
	return id>=161

func layers_enabled(_id: int) -> bool:
	return true

func patterned(id: int) -> bool:
	return id>=171 or id%2==0

func plan(id: int) -> Dictionary:
	var local=id-151
	var focused=local%2==0
	var product_id: String=FAMILIES[local%FAMILIES.size()]
	var shapes: Array=COMBINATIONS[(local*5+local/10)%COMBINATIONS.size()]
	var count=5+(local/2)%2 if focused else 6+(local/2)%3
	if id==200: count=8;product_id="crane";shapes=["T","L","line3"]
	var quantities=[1,1,1]
	for i in range(count-3): quantities[(i+local)%3]+=1
	var recipes: Array=[]
	var cursor=0
	for ri in range(3):
		var cells: Array=[]
		for ci in range(SHAPES[shapes[ri]].size()):
			var xy=SHAPES[shapes[ri]][ci]
			var color=1+(ri+local)%4
			if patterned(id): color=1+(ci+ri+local+ci/2)%(3+local%2)
			cells.append([xy[0],xy[1],color])
		var slots: Array=[]
		for _q in range(quantities[ri]):
			slots.append(products[product_id].slots[cursor].id)
			cursor+=1
		recipes.append({"id":"l%03d_r%d"%[id,ri+1],"shape":shapes[ri],"cells":cells,"quantity":quantities[ri],"rotations":[0,1,2,3],"slots":slots})
	var mechanics=["gravity","rotation","layers","order"]
	if pins_enabled(id): mechanics.append("pins")
	if patterned(id): mechanics.append("multicolor")
	if id>=181: mechanics.append("position_choice")
	return {"id":id,"content_version":"0.6.0","product":product_id,"title_key":"level_%02d"%id,
		"recipes":recipes,"pins":[],"mechanics":mechanics,"mechanic":"_".join(mechanics),
		"design_group":151+10*(local/10),"design_target":"focused" if focused else "combined_choices"}

func make_level(id: int) -> Dictionary:
	var base=plan(id)
	var best: Dictionary={}
	var best_score=-1e9
	for attempt in range(140):
		rng.seed=607151+id*13007+attempt*811
		var candidate=build_candidate(base)
		if candidate.is_empty() or seen.has(structure_key(candidate)): continue
		var metrics=mechanic_metrics(candidate)
		if metrics.double_cells<2 or metrics.distinct_underlayers<1 or metrics.mixed_cuts<1: continue
		if pins_enabled(id) and (metrics.pin_support==0 or metrics.pin_segment_cuts==0): continue
		var moves=Rules.valid_moves(Rules.new_state(candidate),candidate)
		var anchors: Dictionary={}
		for move in moves: anchors[Vector2i(move.x,move.y)]=true
		if id>=181 and anchors.size()<2: continue
		var rotated=0
		for move in candidate.solution:
			if int(move.rotation)!=0: rotated+=1
		if id>=171 and rotated<2: continue
		var trap=find_trap(candidate,6)
		if not trap.is_empty():
			candidate.trap_path=trap
			candidate.recovery_undo_count=trap.size()
		var focused=base.design_target=="focused"
		var score=-absf(moves.size()-3)*3.0 if focused else mini(moves.size(),9)*2.0
		score+=mini(metrics.fall_distance,8)+metrics.distinct_underlayers
		if not trap.is_empty(): score+=8
		if score>best_score:
			best_score=score;best=candidate
			best.design_metrics=metrics
			best.design_metrics.initial_legal_moves=moves.size()
			best.design_metrics.initial_anchor_count=anchors.size()
			best.design_metrics.rotated_steps=rotated
			best.design_metrics.has_trap=not trap.is_empty()
			best.author_seed=607151+id*13007+attempt*811
		if not trap.is_empty() and moves.size()>=2 and metrics.fall_distance>=3:
			if focused and moves.size()<=5: break
			if not focused and moves.size()>=3: break
	if not best.is_empty(): describe(best)
	return best

func describe(level: Dictionary) -> void:
	var id=int(level.id)
	var group=(id-151)/10
	var ordinal=(id-151)%10+1
	var titles_tr=["Katman sırası","Pim bölmeleri","Dönen desen","Konum seçimi","Birleşik sipariş"]
	var titles_en=["Layer order","Pin compartments","Turning pattern","Position choice","Combined order"]
	level.title_tr=titles_tr[group]+" %d"%ordinal
	level.title_en=titles_en[group]+" %d"%ordinal
	var state=Rules.new_state(level)
	var reveal: Dictionary={}
	var rotation: Dictionary={}
	var steps: Array=[]
	for index in range(level.solution.size()):
		var move: Dictionary=level.solution[index]
		var change=Rules.transition(state,level,move.recipe,Vector2i(move.x,move.y),int(move.rotation))
		var falling=0
		for movement in change.movements:
			if movement.from_y!=movement.to_y: falling+=1
		var step={"step":index+1,"move":move,"exposed_cells":change.exposed,"falling_cells":falling}
		steps.append(step)
		if reveal.is_empty() and not change.exposed.is_empty(): reveal=step
		if rotation.is_empty() and int(move.rotation)!=0: rotation=step
		state=change.state
	var supported_pin: Array=[]
	for pin in level.pins:
		for y in range(int(pin[1])):
			if not Rules.layers(level.board[y][int(pin[0])]).is_empty(): supported_pin=pin;break
		if not supported_pin.is_empty(): break
	var initial=Rules.new_state(level)
	var alternatives: Array=[]
	for move in Rules.valid_moves(initial,level):
		var next=Rules.cut(initial,level,move.recipe,Vector2i(move.x,move.y),int(move.rotation))
		alternatives.append({"move":move,"snapshot_key":JSON.stringify(Rules.snapshot(next),"",true).sha256_text()})
	level.design_evidence={"witness_steps":steps,"first_reveal":reveal,"first_rotation":rotation,
		"supported_pin":supported_pin,"initial_alternatives":alternatives,
		"interpretation":"Technical teaching intention and verified transitions; not measured human difficulty."}
	var column=int(reveal.exposed_cells[0][0])+1
	if group==0:
		level.objective_tr="%d. sütundaki üst katman açılınca kalan şeklin düşüşünü planla."%column
		level.objective_en="Plan the remaining shape's fall after revealing column %d's lower layer."%column
	elif group==1:
		column=int(supported_pin[0])+1
		level.objective_tr="%d. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla."%column
		level.objective_en="The pin in column %d holds the upper compartment; plan the lower cut separately."%column
	elif group==2:
		level.objective_tr="Dönen renk desenini %d. sütunda açılan alt katmanla birlikte planla."%column
		level.objective_en="Plan the rotated color pattern together with the layer revealed in column %d."%column
	elif group==3:
		level.objective_tr="%d yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle."%int(level.design_metrics.initial_anchor_count)
		level.objective_en="Compare %d legal starting positions and follow the layer alignment after each cut."%int(level.design_metrics.initial_anchor_count)
	else:
		column=int(supported_pin[0])+1
		level.objective_tr="%d. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala."%column
		level.objective_en="Order the support in column %d, revealed layers and three rotating recipes together."%column
	if id==200:
		level.title_tr="Usta Üretim Siparişi"
		level.title_en="Master Production Order"
