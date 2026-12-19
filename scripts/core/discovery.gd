class_name CityDiscovery
extends RefCounted
const SAVE="user://city-51/profile.json"

static func enabled()->bool:
	return OS.has_feature("city_pilot") or (OS.has_feature("editor") and "--sehir" in OS.get_cmdline_user_args())

static func toy_order(levels:Array,i:int)->int:
	for lv in levels:
		if lv.product==TOYS[i]:return int(lv.id)
	return 0

## Read-only projections. A viewed world never changes the construction cursor.
const W=preload("res://scripts/core/circuit_book.gd")
const R=preload("res://scripts/core/rules.gd")
const TOYS=["car","rocket","robot","train","plane","sailboat","helicopter","firetruck","crane"]
const MIXED="mixed_die"
const STACK="two_layers"
const TR=[
	["Pisti kur","Tribün kur","İkinci arabayı ekle","Gece yarışını aç"],
	["Rampayı kur","Yakıt tanklarını kur","Radarı kur","Roketi fırlat"],
	["Atölyeyi kur","Bandı döşe","Robot kollarını tak","Dev robotu çalıştır"],
	["Rayları döşe","Peronu kur","Kemeri inşa et","Ekspresi çalıştır"],
	["Pisti döşe","Kuleyi kur","Hangarı aç","İlk uçuşu başlat"],
	["Kanalı aç","İskeleyi kur","Vinci kur","Feneri yak"],
	["İniş alanı kur","Hangarı kur","Merkezi aç","Kurtarmaya çık"],
	["Garajı kur","Eğitim kulesini kur","Su tanklarını tak","Tatbikatı başlat"],
	["Temeli at","Vinci kur","Katları çık","Altın fabrikayı aç"]]
const EN=[
	["Build circuit","Build grandstand","Add second car","Start night race"],
	["Build launch pad","Add fuel tanks","Install radar","Launch rocket"],
	["Build workshop","Add conveyor","Fit robot arms","Start giant robot"],
	["Lay tracks","Build platform","Build arch","Run the express"],
	["Lay runway","Build tower","Open hangar","Take off"],
	["Open channel","Build pier","Add crane","Light the beacon"],
	["Build helipad","Add hangar","Open rescue base","Launch rescue"],
	["Build garage","Add training tower","Install tanks","Start drill"],
	["Lay foundation","Install crane","Add floors","Open gold factory"]]
const PERKS_TR=["Kurunca 1 ipucu. Her 5 yeni bölümde 1 geri alma.","Her 10 yeni bölümde 1 ipucu.","Her 5 yeni bölümde 25 ek Jeton.","Geri alma aralığı 5 bölümden 4’e iner.","İpucu aralığı 10’dan 8’e iner.","Her 5 yeni bölümde ek Jeton 25’ten 50’ye çıkar.","Geri alma aralığı 4 bölümden 3’e iner.","İpucu aralığı 8’den 6’ya iner.","Finalde altın kupa, 3 ipucu ve 3 geri alma."]
const PERKS_EN=["Get 1 hint on build. 1 undo per 5 new levels.","1 hint per 10 new levels.","25 extra coins per 5 new levels.","Undo interval drops from 5 levels to 4.","Hint interval drops from 10 levels to 8.","Coin bonus goes from 25 to 50 per 5 new levels.","Undo interval drops from 4 levels to 3.","Hint interval drops from 8 levels to 6.","Final prize of 1 gold cup, 3 hints and 3 undos."]

static func skills(level:Dictionary)->Array:
	var out=[]
	for recipe in level.get("recipes",[]):
		var colors={}
		for c in recipe.cells:colors[int(c[2])]=true
		if colors.size()>1:
			out.append(MIXED)
			break
	for row in level.get("board",[]):
		for cell in row:
			if R.layers(cell).size()>1:
				out.append(STACK)
				return out
	return out

static func mastered(levels:Array,completed:Array)->Dictionary:
	var done={}
	for id in completed: done[int(id)]=true
	var seen={}
	for level in levels:
		if done.has(int(level.id)):
			for k in skills(level):seen[k]=true
			if seen.size()==2:break
	return seen

static func pending(level:Dictionary,seen:Dictionary,mode:String,initial:bool)->Array:
	if mode!="campaign" or not initial:return []
	var left=[]
	for k in skills(level):
		if seen.get(k)!=true:left.append(k)
	return left

static func benefit(e:Dictionary,i:int,en:bool)->String:
	# Show the actual cadence on older completed sites. The next site replaces
	# one rate, it never creates a second running countdown.
	var base=(PERKS_EN if en else PERKS_TR)[i]
	if i==8 and W.stage(e,i)==4:
		return "Cup earned · +3 hints and +3 undos" if en else "Kupa alındı · +3 ipucu ve +3 geri alma"
	if i>=8 or W.stage(e,i)==0:return base
	var r=W.rewards(e)
	if i%3==0:
		return ("1 undo per %d new levels." if en else "Her %d yeni bölümde 1 geri alma.")%r.undo_rate
	if i%3==1:
		return ("1 hint per %d new levels." if en else "Her %d yeni bölümde 1 ipucu.")%r.hint_rate
	return ("%d extra coins per 5 new levels." if en else "Her 5 yeni bölümde %d ek Jeton.")%r.coin_rate

static func world(e:Dictionary,i:int,en:bool=false)->Dictionary:
	if i<0 or i>=W.COUNT:return {}
	var k=W.stage(e,i)
	var current=W.active(e)
	var locked=i>current
	var offer=W.quote(e) if i==current and k<W.STEPS else {}
	var total=0
	var credit=W.credit_for(e)
	for row in e.circuits.receipts:credit-=int(row.credit)
	var next=0
	for step in range(W.count(e),(i+1)*W.STEPS):
		var cost=maxi(0,W.price(step)-credit)
		credit=maxi(0,credit-W.price(step))
		if step/4==i:
			total+=cost
			if step%4==k:next=cost
	var can_pay=not offer.is_empty() and W.can_build(e,offer)
	return {"remaining_cost":total,"next_cost":next,"id":i,"stage":k,"locked":locked,"current":current,"first":W.price(i*W.STEPS),"prior":i-1,
		"perk":benefit(e,i,en),"offer":offer,"available":can_pay,"name":(("Golden Factory" if en else "Altın Fabrika") if i==8 and k==4 else W.title(i,en)),
		"action":(EN if en else TR)[i][k] if k<W.STEPS else "","toy":TOYS[i],"made":e.collection.has(TOYS[i]),
		"missing":maxi(0,int(offer.get("cost",0))-int(e.wallet))}

static func level_info(p:Dictionary,level:Dictionary)->Dictionary:
	var id=int(level.id)
	var received=p.economy.rewarded_ids.has(id)
	var gems=0
	if not received and FactoryAssists.REWARD_IDS.has(id) and not p.assists.campaign_ids.has(id):gems=2
	return {"id":id,"toy":level.product,"locked":id>int(p.unlocked),"previous":id-1,
		"coins":0 if received else int(FactoryEconomy.catalog().first_completion_reward),
		"diamonds":gems,"received":received,"skills":skills(level)}

# Training pieces use ordinary FactoryRules, detached from the live board.
# The rotated die starts as triangle/plus and must match plus/triangle.
static func sample(kind:String)->Dictionary:
	var b=[]
	for y in 6:b.append([0,0,0,0,0,0])
	b[5][2]=[1,2] if kind==STACK else [2]
	b[5][3]=[1,2] if kind==STACK else [3]
	var top={"id":"try","quantity":1,"slots":["try"],"rotations":[0,1,2,3],"cells":[[0,0,1],[1,0,1]] if kind==STACK else [[0,0,3],[1,0,2]]}
	var recipes=[top]
	if kind==STACK:recipes.append({"id":"lower","quantity":1,"slots":["lower"],"rotations":[0],"cells":[[0,0,2],[1,0,2]]})
	return {"id":0,"recipes":recipes,"board":b}

static func accepts(p:Dictionary,i:int,displayed:Dictionary)->bool:
	return i>=0 and i<W.COUNT and i==W.active(p.economy) and not displayed.is_empty() and W.can_build(p.economy,displayed) and int(displayed.step)/W.STEPS==i

