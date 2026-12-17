extends "res://tools/rebalance.gd"
## Offline import. Reuse the production-rule graph explorer, never its campaign generator.
const DATA="res://data/levels.json"
const DEST="res://build/b4/"
const SHAPE={"D":"domino","I":"line3","L":"L","S":"square","T":"T"}
const FOCUS=["gravity","pins","layers","rotation","mastery"]
# Five decisions per chapter. Use measured board features, never a hint coordinate.
const GOALS=[
	["%d kesimde üst taşları yan yana indir.","Line up the upper tiles as they fall across %d cuts."],
	["%d rengin sırasını bozmadan sütunları kısalt.","Shorten the columns without breaking the order of %d colors."],
	["%d açılıştan hangisi sonraki düşüşe yer bırakır?","Which of %d openings leaves room for the next fall?"],
	["%d katlı kareyi aç. Hangi taşların yerinde kalacağını düşün.","Uncover %d stacks. Which tiles will stay put?"],
	["%d kesimi sırala. Son kalıbın renklerini birlikte indir.","Order %d cuts so the last pattern falls into place."],
	["%d pimin üstünde kalacak taşları önce say.","Count the tiles that will stop above the %d pins."],
	["%d kesimde pimlerin iki yanını aynı hizaya getir.","Align both sides of the pins over %d cuts."],
	["%d pimin böldüğü sütunları ayrı ayrı kısalt.","Shorten each column segment around the %d pins."],
	["%d açılıştan birini seçerken pimin altını da kontrol et.","Compare %d openings. Check below the pin too."],
	["%d rengi eşleştir. Pimin üstündeki son boşluğu gözet.","Match %d colors and watch the last gap above the pin."],
	["%d katlı karede alttaki renge yer aç.","Make room for the lower colors of %d stacks."],
	["%d kesimde üst renkleri alttaki eşlerini gözeterek kaldır.","Plan %d cuts around the colors beneath the top layer."],
	["%d çift katlı kareyi açarken desenleri yan yana getir.","Align patterns as you uncover %d double layers."],
	["%d renkten hangileri ikinci katta yan yana düşer?","Which of the %d colors will land together after a reveal?"],
	["%d açılıştan hangisi bir alt rengi doğru hizada tutar?","Which of %d openings keeps a hidden tile in line?"],
	["%d rengi eşlemek için kalıbın iki ucunu karşılaştır.","Compare both ends of the die to match %d colors."],
	["%d kesim boyunca aynı kalıbı farklı yönlerde düşün.","Check other turns of the same die across %d cuts."],
	["%d açılışı karşılaştır. Döndürünce renk sırası nasıl değişir?","Compare %d openings. How does turning change the pattern?"],
	["%d pimin çevresinde desenin hangi yöne bakacağına karar ver.","Choose the pattern orientation around %d pins."],
	["%d katlı kare açılınca dönüş seçeneklerini yeniden say.","Recheck rotations after revealing %d stacks."],
	["%d kesimde düşüşü, alt rengi ve yönü birlikte planla.","Plan drops, lower colors and turns across %d cuts."],
	["%d pimin iki yanındaki düşüşleri ayrı ayrı hesapla.","Predict drops on either side of the %d pins."],
	["%d çift katlı kareyi açmadan son kalıbın yerini düşün.","Plan space for the last die before opening %d stacks."],
	["%d açılışı kıyasla. Son renge kadar manevra alanı bırak.","Weigh %d openings. Keep room to turn until the final color."],
	["%d kesimle bitir. Son düşüş için gereken renkleri ayır.","Finish in %d cuts. Set aside the colors for the last drop."]]
const FACTS=["cuts","board_colors","distinct_openings","layers","cuts",
	"pins","cuts","pins","distinct_openings","board_colors",
	"layers","cuts","layers","board_colors","distinct_openings",
	"board_colors","cuts","distinct_openings","pins","layers",
	"cuts","pins","layers","distinct_openings","cuts"]
func decode_moves(src: String,id: int) -> Array:
	var moves=[]
	if src.length()%4!=0 or not src.is_valid_int(): return []
	for i in range(0,src.length(),4):
		moves.append({"recipe":"l%d_r%d"%[id,1+int(src[i])],"rotation":int(src[i+1]),"x":int(src[i+2]),"y":int(src[i+3])})
	return moves

func decode(fields: PackedStringArray,names: PackedStringArray,slots: Array) -> Dictionary:
	var id=int(fields[0])
	var band=(id-201)/20
	var d={"id":id,"product":fields[1],"content_version":"1.0.0","board":[],"pins":[],"recipes":[],
		"title_key":"level_"+str(id),"title_tr":names[0],"title_en":names[1],"mechanic":FOCUS[band],
		"design_group":id-(id-1)%5,"design_target":FOCUS[band],"solution":decode_moves(fields[6],id),"trap_path":decode_moves(fields[7],id)}
	d.recovery_undo_count=d.trap_path.size()
	for i in 36:
		if i%6==0: d.board.append([])
		var v="0123456789abcdefghijklmnop".find(fields[2][i])
		if v==25: d.pins.append([i%6,i/6])
		d.board.back().append([] if v in [0,25] else ([v] if v<5 else [v%5,v/5]))
	var count=0
	for i in 3:
		var src=fields[3+i]
		var shape=SHAPE[src[0]]
		var recipe={"id":"l%d_r%d"%[id,i+1],"shape":shape,"quantity":int(src[1]),"slots":[],"rotations":[],"cells":[]}
		for j in Validator.FOOTPRINTS[shape].size():
			var xy=Validator.FOOTPRINTS[shape][j]
			recipe.cells.append([xy[0],xy[1],int(src[j+2])])
		var seen=[]
		for turn in 4:
			var pattern=R.rotated_cells(recipe,turn)
			pattern.sort()
			if not seen.has(pattern):
				seen.append(pattern)
				recipe.rotations.append(turn)
		for j in recipe.quantity:
			recipe.slots.append(slots[count].id)
			count+=1
		d.recipes.append(recipe)
	d.mechanics=["gravity","layers","rotation","multicolor"]
	if not d.pins.is_empty(): d.mechanics.append("pins")
	return d

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	var input=FileAccess.get_file_as_string("res://tools/pf4_orders.txt").replace("\r","").trim_suffix("\n")
	var names=FileAccess.get_file_as_string("res://tools/pf4_names.txt").replace("\r","").split("\n",false)
	var hash32=2166136261
	for b in input.to_utf8_buffer(): hash32=((hash32^b)*16777619)&0xffffffff
	var lines=input.split("\n")
	if hash32!=0xe682dbcf or input.length()!=10891 or names.size()!=100 or lines.size()!=100: return reject("Input checksum or length")
	var text=FileAccess.get_file_as_string(DATA)
	var campaign=JSON.parse_string(text)
	var frozen=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/build3/fingerprints.json"))
	var store=SaveStore.new(DEST+"unused.json")
	if campaign.size() not in [200,300]: return reject("Expected Build 3 or Build 4 campaign")
	for i in 200:
		if [store._level_signature(campaign[i]),FactorySolver.context_key(campaign[i])]!=frozen[i]: return reject("Build 3 drift "+str(i+1))
	var products=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	var by_id={}
	for toy in products: by_id[toy.id]=toy
	var extra=[]
	var hints=[]
	for i in 100:
		var f=lines[i].split(" ")
		if f.size()!=8 or int(f[0])!=i+201 or f[2].length()!=36 or not by_id.has(f[1]): return reject("Record "+str(201+i))
		level=decode(f,names[i].split("|"),by_id[f[1]].slots)
		var start=R.new_state(level)
		if not FactorySolver.verify_path(start,level,level.solution): return reject("Bad witness "+str(level.id))
		var answer=FactorySolver.solve(start,level)
		if answer.status!="SOLVED" or not FactorySolver.verify_path(start,level,answer.path): return reject("Hint "+str(level.id))
		hints.append({"id":level.id,"path":answer.path})
		graph.clear()
		overflow=false
		var stats=explore(start)
		if overflow or not stats.wins: return reject("Graph "+str(level.id))
		level.design_metrics=measure(start,stats)
		level.design_evidence=evidence(level)
		var goal=(i/20)*5+i%5
		var amount=level.design_metrics[FACTS[goal]]
		level.objective_tr=GOALS[goal][0]%amount
		level.objective_en=GOALS[goal][1]%amount
		extra.append(level)
	FileAccess.open(DEST+"candidates.json",FileAccess.WRITE).store_string(JSON.stringify(extra,"\t"))
	var report=Validator.validate(campaign.slice(0,200)+extra,products,300)
	report.hints=hints
	report.frozen_pairs=200
	report.fnv1a="%08x"%hash32
	FileAccess.open(DEST+"candidate-check.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	if not report.failures.is_empty(): return reject(str(report.failures.slice(0,6)))
	if campaign.size()==300:
		# JSON numeric fields deserialize as floats. Compare the two serialized forms after identical decoding.
		if campaign.slice(200)!=JSON.parse_string(JSON.stringify(extra)): return reject("Published content differs")
	elif OS.get_cmdline_user_args().has("--append"):
		var tail=JSON.stringify(extra,"\t").trim_prefix("[")
		FileAccess.open(DATA,FileAccess.WRITE).store_string(text.strip_edges().trim_suffix("]").strip_edges()+","+tail+"\n")
	print("Build 4 verified ",report.solutions_verified," paths, ",report.traps_verified," traps, ",hints.size()," new hints")
	quit(0)

func reject(reason: String) -> void:
	printerr(reason)
	quit(1)
