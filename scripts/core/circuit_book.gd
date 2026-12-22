class_name CircuitBook
extends RefCounted
const SAVE="user://pistler-v2/profile.json"

static func enabled() -> bool:
	return OS.has_feature("circuit_pilot") or (OS.has_feature("editor") and "--pistler" in OS.get_cmdline_user_args())

static func present(p: Dictionary) -> bool:
	return p.get("economy",{}).has("circuits")

## Fixed order, exact integer quotes. No independent wallet, local clock or
## claim button. 'at' counts unique first wins before the purchase.
const COUNT = 9
const STEPS = 4
const LIMIT = COUNT * STEPS
const TR = ["Yarış Pisti","Uzay Üssü","Robot Atölyesi","Tren İstasyonu","Havalimanı","Oyuncak Limanı","Helikopter Pisti","İtfaiye İstasyonu","İnşaat Sahası"]
const EN = ["Race Circuit","Spaceport","Robot Works","Railway Station","Airfield","Toy Harbour","Helipad","Fire Station","Construction Site"]
const ZONES_TR = ["Oyuncak Adası","Yolculuk Koyu","Şehir Ekibi"]
const ZONES_EN = ["Toy Island","Travel Bay","City Crew"]
const ACTION_TR = ["Arabayı yarıştır","Roketi fırlat","Robotu çalıştır","Treni kaldır","Uçağı uçur","Denize açıl","Helikopteri uçur","İtfaiyeyi çağır","Vinci çalıştır"]
const ACTION_EN = ["Race the car","Launch rocket","Start robot","Run train","Fly plane","Set sail","Fly helicopter","Call fire engine","Move crane"]
const FIRST_TR = ["Pisti kur","Üssü kur","Atölyeyi kur","İstasyonu kur","Havalimanını kur","Limanı kur","Pisti kur","İstasyonu kur","Şantiyeyi kur"]
const FIRST_EN = ["Build track","Build spaceport","Build workshop","Build station","Build airfield","Build harbour","Build helipad","Build fire station","Build yard"]
const PAIR_TR = ["İkinci yarış arabası","Destek aracı","İkinci robot","İkinci lokomotif","Gösteri uçağı","İkinci yelkenli","İkinci helikopter","İkinci itfaiye aracı","İkinci vinç"]
const PAIR_EN = ["Second race car","Support vehicle","Second robot","Second engine","Aerobatic plane","Second sailboat","Second helicopter","Second fire engine","Second crane"]
const NIGHTS_TR = ["Gece yarışı","Yıldızlı fırlatma","Gece vardiyası","Gece ekspresi","Gece uçuşu","Fener festivali","Gece devriyesi","Gece nöbeti","Altın fabrika"]
const NIGHTS_EN = ["Night race","Starlight launch","Night shift","Night express","Night flight","Lantern festival","Night patrol","Night watch","Golden factory"]

static func title(i: int,en: bool) -> String:
	return EN[i] if en else TR[i]

static func zone(i: int,en: bool) -> String:
	return ZONES_EN[i/3] if en else ZONES_TR[i/3]

static func name_for(step: int,en: bool) -> String:
	var i=step/STEPS
	match step%STEPS:
		0: return FIRST_EN[i] if en else FIRST_TR[i]
		1: return "Stand & start lights" if en else "Tribün ve ışıklar"
		2: return PAIR_EN[i] if en else PAIR_TR[i]
		_: return NIGHTS_EN[i] if en else NIGHTS_TR[i]

static func perk(i: int,en: bool) -> String:
	var tr=["+1 ipucu · 5 yeni bölümde bir geri al","10 yeni bölümde bir ipucu","5 yeni bölümde +25 Jeton","4 yeni bölümde bir geri al","8 yeni bölümde bir ipucu","5 yeni bölümde +50 Jeton","3 yeni bölümde bir geri al","6 yeni bölümde bir ipucu","Finalde kupa · +3 ipucu ve +3 geri al"]
	var eng=["+1 hint · 1 undo every 5 new clears","1 hint every 10 new clears","25 coins every 5 new clears","1 undo every 4 new clears","1 hint every 8 new clears","50 coins every 5 new clears","1 undo every 3 new clears","1 hint every 6 new clears","Final prize · Cup, +3 hints and +3 undos"]
	return eng[i] if en else tr[i]

static func price(step: int) -> int:
	var i=step/STEPS
	return [300*(i+1),300+50*(i/2),400+50*((i+1)/2),500+50*i][step%STEPS]

static func attach(e: Dictionary) -> void:
	if e.has("circuits") or e.has("track"): return
	# The old catalog already accounts for these coins. Redeem once, in
	# order, via the credit column. Consumables and refunds never qualify.
	e.circuits={"v":1,"receipts":[],"uses":{},"entered":e.rewarded_ids.size(),
		"old_ops":e.production.operations.size(),"carried":false}

static func credit_for(e: Dictionary) -> int:
	var credit=0
	for entry in FactoryEconomy.catalog().items:
		for j in int(e.owned[entry.id]): credit+=int(entry.prices[j])
	for look in e.get("room_looks_owned",[]): credit+=int(FactoryEconomy.room_look(look).price)
	return credit

static func count(e: Dictionary) -> int:
	return e.circuits.receipts.size() if e.has("circuits") else 0

static func active(e: Dictionary) -> int:
	return mini(COUNT-1,count(e)/STEPS)

static func stage(e: Dictionary,i: int) -> int:
	return clampi(count(e)-i*STEPS,0,STEPS)

static func quote(e: Dictionary) -> Dictionary:
	if not e.has("circuits") or count(e)>=LIMIT: return {}
	var s=count(e)
	var left=credit_for(e)
	for item in e.circuits.receipts: left-=int(item.credit)
	var used=mini(price(s),left)
	return {"step":s,"at":e.rewarded_ids.size(),"credit":used,"cost":price(s)-used}

static func can_build(e: Dictionary, offer: Dictionary) -> bool:
	return not offer.is_empty() and offer==quote(e) and e.wallet>=offer.cost and e.collection.has("car")

# Pure candidate. Only ProfileTransactions.commit may publish a result.
static func build(p: Dictionary, offer: Dictionary) -> Dictionary:
	if not can_build(p.economy,offer): return {}
	var after=p.duplicate(true)
	var e=after.economy
	e.circuits.receipts.append(offer.duplicate(true))
	e.wallet-=int(offer.cost)
	return after

static func _empty() -> Dictionary:
	return {"undo":0,"hint":0,"coins":0,"undo_wait":0,"hint_wait":0,"coin_wait":0,"undo_rate":0,"hint_rate":0,"coin_rate":0}

# A faster factory shortens a running countdown without erasing earned
# progress. The new rate first applies on the NEXT first win. No payout
# is caused by exchanging currency or revisiting a complete diorama.
static func _advance(r: Dictionary,n: int) -> void:
	for kind in ["undo","hint","coin"]:
		var rate=int(r[kind+"_rate"])
		if not rate or n<=0: continue
		var wait=int(r[kind+"_wait"])-n
		if wait<=0:
			var ticks=1+(-wait)/(5 if kind=="coin" else rate)
			wait+=ticks*(5 if kind=="coin" else rate)
			if kind=="coin": r.coins+=rate*ticks
			else: r[kind]+=ticks
		r[kind+"_wait"]=wait

static func _rate(r: Dictionary,kind: String,n: int) -> void:
	var timer=kind+"_wait"
	var old=int(r[kind+"_rate"])
	r[kind+"_rate"]=n
	if kind=="coin":
		if not old: r[timer]=5
	else:
		r[timer]=maxi(1,n-(old-int(r[timer])))

static func gross(receipts: Array,wins: int,limit: int=LIMIT) -> Dictionary:
	var r=_empty()
	var last=0
	for i in mini(receipts.size(),limit):
		var at=int(receipts[i].at)
		_advance(r,at-last)
		last=at
		match i:
			0:
				r.hint+=1
				_rate(r,"undo",5)
			4: _rate(r,"hint",10)
			8: _rate(r,"coin",25)
			12: _rate(r,"undo",4)
			16: _rate(r,"hint",8)
			20: _rate(r,"coin",50)
			24: _rate(r,"undo",3)
			28: _rate(r,"hint",6)
			35:
				r.hint+=3
				r.undo+=3
	_advance(r,wins-last)
	return r

static func rewards(e: Dictionary) -> Dictionary:
	if not e.has("circuits"): return _empty()
	var r=gross(e.circuits.receipts,e.rewarded_ids.size())
	for op in e.circuits.uses.values(): r[op.kind]-=1
	return r

static func stock(e: Dictionary,kind: String) -> int:
	var amount=rewards(e)[kind]
	if e.has("ad_trial"):amount+=preload("res://scripts/core/trial_ads.gd").totals(e)[kind]
	return amount

static func mark_free(e: Dictionary,kind: String,id: String) -> bool:
	if not e.has("circuits") or kind not in ["hint","undo"] or e.circuits.uses.has(id) or stock(e,kind)<=0: return false
	if e.has("ad_trial"):
		if e.ad_trial.uses.has(id):return false
		if rewards(e)[kind]==0:
			e.ad_trial.uses[id]={"kind":kind}
			return true
	e.circuits.uses[id]={"kind":kind,"at":e.rewarded_ids.size(),"step":count(e)}
	return true

# Called once inside FactoryEconomy.completion, before the same profile save.
static func first_win(e: Dictionary,event: Dictionary) -> void:
	if not e.has("circuits") or not event.get("first_completion",false): return
	var rows=e.circuits.receipts
	var n=e.rewarded_ids.size()
	var now=gross(rows,n)
	var prev=gross(rows,n-1)
	for key in ["hint","undo","coins"]: event["world_"+key]=now[key]-prev[key]
	e.wallet+=event.world_coins
	event.coins+=event.world_coins
	event.erase("shipment")
	event.erase("boxes")

static func _num(a: Variant) -> bool:
	return (a is int or a is float) and is_finite(float(a)) and int(a)==a and a>=0 and a<=1000000

static func audit(e: Dictionary,n: int) -> Dictionary:
	if not e.has("circuits"): return {"spent":0,"coins":0}
	var w=e.circuits
	if e.has("track") or not w is Dictionary or w.size()!=6 or w.get("v")!=1 or not _num(w.get("entered")) or w.entered>n: return {}
	if not w.get("carried") is bool or not _num(w.get("old_ops")) or w.old_ops>e.production.operations.size(): return {}
	for i in e.production.operations.size():
		var op=e.production.operations[i]
		if i<w.old_ops:
			if op.count>w.entered: return {}
		elif op.count<w.entered or op.cost!=0 or op.used!=1 or op.made!=0: return {}
	if not w.get("receipts") is Array or w.receipts.size()>LIMIT or not w.get("uses") is Dictionary: return {}
	if w.carried and w.receipts.is_empty(): return {}
	if w.receipts.size()>0 and (not e.collection.has("car") or not e.rewarded_ids.has(2)): return {}
	var prev=w.entered
	var credit=credit_for(e)
	var spent=0
	for j in w.receipts.size():
		var row=w.receipts[j]
		if not row is Dictionary or not _num(row.get("at")) or row.at<prev or row.at>n: return {}
		var used=mini(credit,price(j))
		# The original pilot credited only machines. Keep its actual debit.
		# Paid rooms and remaining machine value count on the next quote.
		if j==0 and w.carried:
			var original=TrackPilot.investment(e)
			used=mini(price(0),original)
			if original>=price(0) and row.at!=w.entered: return {}
		if row!={"at":row.at,"step":j,"cost":price(j)-used,"credit":used}: return {}
		spent+=int(row.cost)
		credit-=used
		prev=row.at
	var ordered=[]
	for id in w.uses:
		var use=w.uses[id]
		if not id is String or id.is_empty() or id.length()>256 or not use is Dictionary or use.get("kind") not in ["hint","undo"]: return {}
		if not _num(use.get("at")) or use.at>n or not _num(use.get("step")) or use.step<1 or use.step>w.receipts.size(): return {}
		if use.size()!=3 or use.at<w.receipts[int(use.step)-1].at or (use.step<w.receipts.size() and use.at>w.receipts[int(use.step)].at): return {}
		ordered.append(use)
	ordered.sort_custom(func(a,b): return a.at<b.at or (a.at==b.at and a.step<b.step))
	var consumed={"hint":0,"undo":0}
	for use in ordered:
		consumed[use.kind]+=1
		if consumed[use.kind]>gross(w.receipts,int(use.at),int(use.step))[use.kind]: return {}
	return {"spent":spent,"coins":gross(w.receipts,n).coins}

static func free_receipts_match(p: Dictionary) -> bool:
	if not p.economy.get("circuits",{}) is Dictionary: return false
	var uses=p.economy.get("circuits",{}).get("uses",{})
	if not uses is Dictionary: return false
	if p.economy.has("ad_trial"):
		uses=uses.duplicate()
		for id in p.economy.ad_trial.uses:
			if uses.has(id):return false
			uses[id]=p.economy.ad_trial.uses[id]
	for id in p.assists.operations:
		var entry=p.assists.operations[id]
		if not entry is Dictionary or entry.has("track_at") or (entry.get("cost")==0)!=uses.has(id): return false
	for id in uses:
		var op=p.assists.operations.get(id,{})
		if not op is Dictionary or not uses[id] is Dictionary or op.get("cost")!=0 or op.get("kind")!=uses[id].get("kind"): return false
		if not id is String or not op.get("attempt") is String or op.attempt.length()!=32 or not op.get("state_key") is String or op.state_key.length()!=64: return false
		if not id.begins_with(op.attempt+":"+str(op.kind)+":"): return false
		if op.kind=="hint" and id!=op.attempt+":hint:"+op.state_key: return false
		if op.kind=="undo" and (id.count(":")!=2 or not id.get_slice(":",2).is_valid_int() or int(id.get_slice(":",2))<1): return false
	return true
