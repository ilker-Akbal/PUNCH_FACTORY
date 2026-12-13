extends SceneTree
## Deterministic, offline reverse construction. Every accepted board is replayed
## through FactoryRules; this tool is not a second forward game implementation.
## Run with -- --write to rebuild 31..150. The frozen first30 are copied verbatim.

const Rules = preload("res://scripts/core/rules.gd")
const SHAPES = {"domino":[[0,0],[1,0]],"line3":[[0,0],[1,0],[2,0]],
	"L":[[0,0],[0,1],[1,1]],"square":[[0,0],[1,0],[0,1],[1,1]],"T":[[0,0],[1,0],[2,0],[1,1]]}
const FAMILIES = ["train","plane","sailboat","helicopter","firetruck","crane"]
const COMBINATIONS = [["domino","L","line3"],["square","domino","T"],["L","line3","domino"],
	["T","L","domino"],["line3","square","domino"],["domino","T","L"],
	["square","L","line3"],["L","domino","square"],["T","line3","domino"],
	["line3","L","square"],["domino","square","L"],["L","T","line3"]]
var rng = RandomNumberGenerator.new()
var products: Dictionary = {}
var seen: Dictionary = {}
var failures: Array = []

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--write"):
		print("Offline authoring: pass -- --write to regenerate levels31..150 deterministically. Legacy1..30 are immutable fixtures.")
		quit(0)
		return
	for p: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")): products[p.id]=p
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v0.1.0/levels.json"))
	for level: Dictionary in levels: seen[structure_key(level)]=int(level.id)
	for id in range(31,151):
		var level=make_level(id)
		if level.is_empty():
			printerr("AUTHOR FAIL ",id)
			quit(1)
			return
		levels.append(level)
		seen[structure_key(level)]=id
		print("AUTHORED %03d cuts=%d pins=%d layers=%d trap=%s"%[id,level.solution.size(),level.pins.size(),layer_count(level.board),not level.get("trap_path",[]).is_empty()])
	var file=FileAccess.open("res://data/levels.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(levels,"\t"))
	file.close()
	print("AUTHOR RESULT: 150 levels, original30 unchanged; all new solutions replayed through FactoryRules.")
	quit(0)

func empty_board() -> Array:
	var result: Array=[]
	for _y in range(6):
		var row: Array=[]
		for _x in range(6): row.append([])
		result.append(row)
	return result

func pins_enabled(id: int) -> bool:
	return (id>=46 and id<=80) or id>=116

func layers_enabled(id: int) -> bool:
	return id>=81

func patterned(id: int) -> bool:
	return id<46 or (id>=61 and id<=80) or id>=96

func make_level(id: int) -> Dictionary:
	var base=plan(id)
	if id==46: return pin_lesson(base)
	if id==81: return layer_lesson(base)
	var best: Dictionary={}
	var best_score=-1e9
	for attempt in range(220):
		rng.seed=9937163+id*13007+attempt*811
		var candidate=build_candidate(base)
		if candidate.is_empty() or seen.has(structure_key(candidate)): continue
		var metrics=mechanic_metrics(candidate)
		if pins_enabled(id) and (metrics.pin_support==0 or metrics.pin_segment_cuts==0): continue
		if layers_enabled(id) and (metrics.double_cells<2 or metrics.distinct_underlayers<1): continue
		if id>=96 and metrics.mixed_cuts==0: continue
		var trap: Array=find_trap(candidate,8)
		var initial_moves=Rules.valid_moves(Rules.new_state(candidate),candidate).size()
		var score=float(mini(initial_moves,12))+metrics.fall_distance*0.8+metrics.mixed_cuts*2+metrics.pin_segment_cuts
		if not trap.is_empty():
			score+=24
			candidate.trap_path=trap
			candidate.recovery_undo_count=trap.size()
		if layers_enabled(id): score+=mini(metrics.double_cells,8)*1.0
		if id in range(47,51) or id in range(82,86): score-=maxi(0,initial_moves-5)*2
		if score>best_score:
			best_score=score
			best=candidate
			best.design_metrics=metrics
			best.design_metrics.initial_legal_moves=initial_moves
			best.design_metrics.has_trap=not trap.is_empty()
		if not trap.is_empty() and initial_moves>=2 and metrics.fall_distance>=3: break
	if not best.is_empty(): describe(best)
	return best

func plan(id: int) -> Dictionary:
	var product_id: String=FAMILIES[(id-31)%FAMILIES.size()]
	var shapes: Array=COMBINATIONS[(id-31)%COMBINATIONS.size()]
	var count=4+(id%3)
	if id>=141: count=6+(id%3)
	elif id>=116: count=5+(id%3)
	elif id>=96: count=4+(id%4)
	elif id>=81: count=3+(id%3)
	elif id>=46 and id<=60: count=3+(id%2)
	var quantities=[1,1,1]
	for i in range(count-3): quantities[(i+id)%3]+=1
	var recipes: Array=[]
	var cursor=0
	for ri in range(3):
		var cells: Array=[]
		var coordinates: Array=SHAPES[shapes[ri]]
		for ci in range(coordinates.size()):
			var color=1+(ri+id)%4
			if patterned(id): color=1+(ci+ri+id+(ci/2))%(2+id%3)
			cells.append([coordinates[ci][0],coordinates[ci][1],color])
		var slots: Array=[]
		for _q in range(quantities[ri]):
			slots.append(str(products[product_id].slots[cursor].id))
			cursor+=1
		recipes.append({"id":"l%03d_r%d"%[id,ri+1],"shape":shapes[ri],"cells":cells,
			"quantity":quantities[ri],"rotations":[0,1,2,3],"slots":slots})
	var mechanics=["gravity","rotation","order"]
	if patterned(id): mechanics.append("multicolor")
	if pins_enabled(id): mechanics.append("pins")
	if layers_enabled(id): mechanics.append("layers")
	return {"id":id,"content_version":"0.2.0","product":product_id,"title_key":"level_%02d"%id,
		"title_tr":"","title_en":"","objective_tr":"","objective_en":"","mechanic":"_".join(mechanics),
		"mechanics":mechanics,"recipes":recipes,"pins":[]}

func build_candidate(base: Dictionary) -> Dictionary:
	var level=base.duplicate(true)
	var id=int(level.id)
	if pins_enabled(id):
		var count=1 if id<=50 else (2 if id<=60 else 2+id%3)
		if id>=141: count=3+id%2
		var used: Dictionary={}
		for _i in range(count):
			var p=Vector2i(rng.randi_range(0,5),rng.randi_range(2,4))
			if not used.has(p): level.pins.append([p.x,p.y]); used[p]=true
	var board=empty_board()
	# Small fixed surplus is authored once; there is no runtime material generator.
	for x in range(6):
		if rng.randf()<0.18:
			board[5][x]=[rng.randi_range(1,4)]
	var pending: Array=[]
	for recipe: Dictionary in level.recipes:
		for _q in range(int(recipe.quantity)): pending.append(recipe)
	for i in range(pending.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var temp=pending[i]; pending[i]=pending[j]; pending[j]=temp
	var reverse_moves: Array=[]
	for recipe: Dictionary in pending:
		var options: Array=[]
		for rotation in recipe.rotations:
			var cells=Rules.rotated_cells(recipe,int(rotation))
			for y in range(6):
				for x in range(6):
					for mode in range(2 if layers_enabled(id) else 1):
						var inserted=insert_piece(board,level.pins,cells,Vector2i(x,y),mode==1)
						if not inserted.is_empty(): options.append({"board":inserted,"move":{"recipe":recipe.id,"x":x,"y":y,"rotation":rotation}})
		if options.is_empty(): return {}
		var chosen: Dictionary=options[rng.randi_range(0,options.size()-1)]
		board=chosen.board
		reverse_moves.append(chosen.move)
	reverse_moves.reverse()
	level.board=board
	level.solution=reverse_moves
	return level if replay_ok(level) else {}

func insert_piece(board: Array,pins: Array,cells: Array,anchor: Vector2i,overlay: bool) -> Array:
	var added: Dictionary={}
	for cell: Array in cells:
		var p=anchor+Vector2i(int(cell[0]),int(cell[1]))
		if p.x<0 or p.x>=6 or p.y<0 or p.y>=6 or is_pin(pins,p): return []
		added[p]=int(cell[2])
	var result=board.duplicate(true)
	for x in range(6):
		var segment_top=0
		for boundary in range(7):
			if boundary<6 and not is_pin(pins,Vector2i(x,boundary)): continue
			var bottom=boundary-1
			var target_rows: Array=[]
			for y in range(segment_top,bottom+1):
				if added.has(Vector2i(x,y)): target_rows.append(y)
			if not target_rows.is_empty():
				var existing: Array=[]
				for y in range(segment_top,bottom+1):
					if not board[y][x].is_empty(): existing.append(board[y][x].duplicate())
				# Enumerate which footprint cells are newly inserted, and which are
				# overlays on existing single-layer cells. Test against production replay.
				var possibilities: Array=[]
				var limit=1<<target_rows.size()
				for mask in range(limit):
					if not overlay and mask!=limit-1: continue
					var new_count=0
					for i in range(target_rows.size()):
						if mask&(1<<i): new_count+=1
					var total=existing.size()+new_count
					var first=bottom-total+1
					if first<segment_top or int(target_rows[0])<first: continue
					var values: Dictionary={}
					var cursor=0
					var good=true
					for y in range(first,bottom+1):
						var index=target_rows.find(y)
						if index>=0 and mask&(1<<index): values[y]=[added[Vector2i(x,y)]]
						else:
							if cursor>=existing.size(): good=false; break
							var stack: Array=existing[cursor].duplicate()
							cursor+=1
							if index>=0:
								if stack.size()!=1: good=false; break
								stack.push_front(added[Vector2i(x,y)])
							values[y]=stack
					if good and cursor==existing.size(): possibilities.append({"first":first,"values":values,"overlay_count":target_rows.size()-new_count})
				if possibilities.is_empty(): return []
				var selected: Dictionary=possibilities[rng.randi_range(0,possibilities.size()-1)]
				if overlay:
					for choice: Dictionary in possibilities:
						if choice.overlay_count>selected.overlay_count and rng.randf()<0.8: selected=choice
				for y in range(segment_top,bottom+1): result[y][x]=selected.values.get(y,[])
			segment_top=boundary+1
	return result

func is_pin(pins: Array,p: Vector2i) -> bool:
	for pin: Array in pins:
		if int(pin[0])==p.x and int(pin[1])==p.y: return true
	return false

func replay_ok(level: Dictionary) -> bool:
	var state=Rules.new_state(level)
	for move: Dictionary in level.solution:
		if not Rules.can_cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation)): return false
		state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	return Rules.is_complete(state)

func find_trap(level: Dictionary,attempts: int) -> Array:
	for _try in range(attempts):
		var state=Rules.new_state(level)
		var path: Array=[]
		while not Rules.is_complete(state):
			var moves=Rules.valid_moves(state,level)
			if moves.is_empty(): return path
			var move: Dictionary=moves[rng.randi_range(0,moves.size()-1)]
			path.append(move)
			state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	return []

func layer_count(board: Array) -> int:
	var count=0
	for row: Array in board:
		for cell in row:
			if Rules.layers(cell).size()==2: count+=1
	return count

func structure_key(level: Dictionary) -> String:
	var palette: Dictionary={}
	var rows: Array=[]
	for row: Array in level.board:
		var out: Array=[]
		for raw in row:
			var stack: Array=[]
			for color in Rules.layers(raw):
				if not palette.has(int(color)): palette[int(color)]=palette.size()+1
				stack.append(palette[int(color)])
			out.append(stack)
		rows.append(out)
	var pins: Array=level.get("pins",[]).duplicate(true)
	pins.sort_custom(func(a,b): return int(a[1])*6+int(a[0])<int(b[1])*6+int(b[0]))
	return JSON.stringify([rows,pins])

func mechanic_metrics(level: Dictionary) -> Dictionary:
	var out={"double_cells":layer_count(level.board),"distinct_underlayers":0,"mixed_cuts":0,"fall_distance":0,"pin_support":0,"pin_segment_cuts":0}
	for row: Array in level.board:
		for cell in row:
			var stack=Rules.layers(cell)
			if stack.size()==2 and int(stack[0])!=int(stack[1]): out.distinct_underlayers+=1
	for pin: Array in level.pins:
		for y in range(int(pin[1])):
			if not level.board[y][int(pin[0])].is_empty(): out.pin_support+=1
	var state=Rules.new_state(level)
	for move: Dictionary in level.solution:
		var cells=Rules.rotated_cells(Rules.find_recipe(level,str(move.recipe)),int(move.rotation))
		var singles=0
		var doubles=0
		var removed: Dictionary={}
		for cell: Array in cells:
			var p=Vector2i(int(move.x)+int(cell[0]),int(move.y)+int(cell[1]))
			if state.board[p.y][p.x].size()==2: doubles+=1
			else: singles+=1; removed[p]=true
			for pin: Array in level.pins:
				if int(pin[0])==p.x and int(pin[1])>p.y: out.pin_segment_cuts+=1
		if singles>0 and doubles>0: out.mixed_cuts+=1
		for x in range(6):
			var holes=0
			for y in range(5,-1,-1):
				if is_pin(level.pins,Vector2i(x,y)): holes=0
				elif removed.has(Vector2i(x,y)): holes+=1
				elif not state.board[y][x].is_empty(): out.fall_distance+=holes
		state=Rules.cut(state,level,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation))
	return out

func lesson_recipe(id: int,index: int,shape: String,color: int,slot: String) -> Dictionary:
	var cells: Array=[]
	for xy: Array in SHAPES[shape]: cells.append([xy[0],xy[1],color])
	return {"id":"l%03d_r%d"%[id,index],"shape":shape,"cells":cells,"quantity":1,"rotations":[0,1,2,3],"slots":[slot]}

func pin_lesson(level: Dictionary) -> Dictionary:
	var slots: Array=products[level.product].slots
	level.recipes=[lesson_recipe(46,1,"L",1,slots[0].id),lesson_recipe(46,2,"domino",2,slots[1].id),lesson_recipe(46,3,"domino",3,slots[2].id)]
	level.board=empty_board()
	level.pins=[[3,4]]
	for p in [[2,4],[2,5],[3,5]]: level.board[p[1]][p[0]]=[1]
	level.board[2][3]=[2]; level.board[3][3]=[2]
	level.board[5][0]=[3]; level.board[5][1]=[3]
	level.solution=[{"recipe":"l046_r1","x":2,"y":4,"rotation":0},{"recipe":"l046_r2","x":3,"y":2,"rotation":1},{"recipe":"l046_r3","x":0,"y":5,"rotation":0}]
	level.title_tr="Sabit destek"; level.title_en="Fixed support"
	level.objective_tr="L'nin boş köşesindeki pime dokunmadan kes; üstteki mavi çift pimin üzerinde kalır."
	level.objective_en="Cut around the pin in the L's empty corner; the blue pair stays supported above it."
	level.design_metrics=mechanic_metrics(level)
	return level if replay_ok(level) else {}

func layer_lesson(level: Dictionary) -> Dictionary:
	var slots: Array=products[level.product].slots
	level.recipes=[lesson_recipe(81,1,"domino",1,slots[0].id),lesson_recipe(81,2,"domino",2,slots[1].id),lesson_recipe(81,3,"L",3,slots[2].id)]
	level.board=empty_board()
	level.board[5][2]=[1,2]; level.board[5][3]=[1,2]
	for p in [[4,4],[4,5],[5,5]]: level.board[p[1]][p[0]]=[3]
	level.solution=[{"recipe":"l081_r1","x":2,"y":5,"rotation":0},{"recipe":"l081_r2","x":2,"y":5,"rotation":0},{"recipe":"l081_r3","x":4,"y":4,"rotation":0}]
	level.title_tr="Altındaki renk"; level.title_en="Color underneath"
	level.objective_tr="Turuncu üst çifti kes; şeritte görünen mavi katman aynı yerde açılır ve ikinci parçayı verir."
	level.objective_en="Cut the orange pair; the blue layer shown on its edge appears in place for the second piece."
	level.design_metrics=mechanic_metrics(level)
	return level if replay_ok(level) else {}

func describe(level: Dictionary) -> void:
	var id=int(level.id)
	var tr_names={"domino":"ikili","line3":"üçlü","L":"köşe","square":"kare","T":"T"}
	var en_names={"domino":"pair","line3":"triple","L":"corner","square":"square","T":"T"}
	var first: Dictionary=Rules.find_recipe(level,str(level.solution[0].recipe))
	var shape_tr=str(tr_names[first.shape]); var shape_en=str(en_names[first.shape])
	var variant=(id-31)%5
	var tr_titles=["Ortak destek","Dar geçit","Sonraki şekil","Çapraz sıra","Saklı bağlantı"]
	var en_titles=["Shared support","Narrow passage","Next shape","Crossed order","Hidden connection"]
	var prefix_tr=""; var prefix_en=""
	var goal_tr=""; var goal_en=""
	if id<46:
		goal_tr=["%s kalıbının iki konumunu karşılaştır; alttaki parçayı koruyacak sırayı seç.","%s kesimiyle farklı yükseklikteki sütunları hizala.","%s parçasından sonra gereken deseni önceden düşün.","Aynı sütunu paylaşan %s ve diğer tarifleri sırala.","%s kalıbını döndürerek komşu malzemeyi yerinde bırak."][variant]%shape_tr
		goal_en=["Compare two positions of the %s die and preserve the lower piece.","Use the %s cut to align columns of different heights.","Plan the pattern needed after the %s piece.","Order the %s and the other recipes sharing its columns.","Rotate the %s die to leave its neighboring material in place."][variant]%shape_en
	elif id<=80:
		prefix_tr="Pimli "; prefix_en="Pinned "
		goal_tr=["%s kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez.","%s kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle.","Pimin ayırdığı bölmelerde %s deseninin yönünü ayrı ayrı değerlendir.","%s parçasını alırken pimin üstündeki sonraki parçayı koru.","%s için iki konumu karşılaştır; pimden geçen bir düşüş bekleme."][variant]%shape_tr
		goal_en=["Make the %s cut above the pin; the lower compartment keeps its order.","Place the %s without touching a pin and watch the supported column stop.","Reconsider the %s pattern orientation separately in the pin compartments.","Take the %s piece while preserving the next shape above the pin.","Compare two %s positions; material cannot fall through a pin."][variant]%shape_en
	elif id<=115:
		prefix_tr="Katmanlı "; prefix_en="Layered "
		goal_tr=["%s kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir.","Tek ve çift katmanları aynı %s kesiminde kullan; kalan hücrelerin düşüşünü izle.","%s desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler.","%s parçasını çıkarırken diğer tarifin alt katmanlarını erken açma.","%s için renk şeritlerini okuyarak iki kesim sonrasını planla."][variant]%shape_tr
		goal_en=["Match the layer revealed by the %s cut to the next recipe.","Mix single and double layers in one %s cut and follow the remaining cells.","Build the %s from top colors; lower colors determine the next piece.","Remove the %s without exposing the other recipe's lower layers too early.","Read the edge colors of the %s and plan two cuts ahead."][variant]%shape_en
	else:
		prefix_tr="Birleşik "; prefix_en="Combined "
		goal_tr=["%s kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir.","%s için hem pimi hem iki katmanlı desteği hesaba kat.","%s sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer.","%s sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir.","%s kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla."][variant]%shape_tr
		goal_en=["Rejoin the lower colors revealed by the %s within the same pin compartment.","Account for both the pin and the layered support when placing the %s.","Colors revealed after the %s fall only inside their pin compartments.","Consider how changing the %s order can break the next patterned die.","Plan the %s orientation, revealed colors and fixed support together."][variant]%shape_en
	level.title_tr=prefix_tr+tr_titles[variant]+" %d"%((id-31)/5+1)
	level.title_en=prefix_en+en_titles[variant]+" %d"%((id-31)/5+1)
	level.objective_tr=goal_tr
	level.objective_en=goal_en
