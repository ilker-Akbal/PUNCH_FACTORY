class_name TrackPilot
extends RefCounted
## An opt-in, local-only campaign project. This class never reads a player file.
const PRICE = 300
const SAVE = "user://track-pilot-v1/profile.json"

static func enabled() -> bool:
	return OS.has_feature("factory_pilot") or (OS.has_feature("editor") and "--factory-pilot" in OS.get_cmdline_user_args())

static func active(p: Dictionary) -> bool:
	return p.get("economy",{}).has("track")

static func isolated(p: Dictionary) -> bool:
	return active(p) or CircuitBook.present(p)

static func built(p: Dictionary) -> bool:
	if not active(p) or not p.economy.track is Dictionary: return false
	var r=p.economy.track.get("receipt")
	return r is Dictionary and r.get("id")=="track-v1" and FactoryAssists.natural(r.get("at"))

static func investment(e: Dictionary) -> int:
	var total=0
	for item in FactoryEconomy.catalog().items:
		for i in int(e.owned[item.id]):
			total+=int(item.prices[i])
	return total

static func receipt(at: int,credit: int) -> Dictionary:
	return {"id":"track-v1","at":at,"credit":credit,"cost":PRICE-credit,"hints":1}

# Only called with fresh pilot data or explicit isolated test fixtures.
static func enroll(source: Dictionary) -> Dictionary:
	var p=source.duplicate(true)
	if active(p): return p
	var at=p.completed.size()
	var old=investment(p.economy)
	p.economy.track={"joined":at,"invested":old,"old_ops":p.economy.production.operations.size(),
		"receipt":receipt(at,PRICE) if old>=PRICE else {}}
	return p

static func quote(p: Dictionary) -> Dictionary:
	if not active(p) or built(p): return {}
	var t=p.economy.track
	var cost=PRICE-int(t.invested)
	return {"cost":cost,"at":p.completed.size(),"short":maxi(0,cost-p.economy.wallet),
		"car":p.completed.has(2) and p.economy.collection.has("car"),"late":300-p.completed.size()<5}

static func install(store_tx, p: Dictionary, offer: Dictionary) -> Dictionary:
	if not store_tx.store.pilot or offer.is_empty() or quote(p)!=offer or not offer.car or offer.short>0:
		return {"ok":false,"error":"stale_helper","profile":p}
	var candidate=p.duplicate(true)
	candidate.economy.wallet-=offer.cost
	candidate.economy.track.receipt=receipt(offer.at,PRICE-offer.cost)
	return store_tx.commit(p,candidate)

static func audited_cost(e: Dictionary, count: int) -> int:
	if not e.has("track"): return 0
	var t=e.track
	if not t is Dictionary or t.size()!=4 or not t.get("receipt") is Dictionary: return -1
	for key in ["joined","invested","old_ops"]:
		if not FactoryAssists.natural(t.get(key)): return -1
	if t.joined>count or t.invested!=investment(e) or t.old_ops>e.production.operations.size(): return -1
	for i in e.production.operations.size():
		var op=e.production.operations[i]
		if i<t.old_ops:
			if op.count>t.joined: return -1
		elif op.count<t.joined or op.cost!=0 or op.used!=1 or op.made!=0:
			return -1
	if t.receipt.is_empty(): return 0 if t.invested<PRICE else -1
	var at=t.receipt.get("at")
	if not FactoryAssists.natural(at) or at<t.joined or at>count: return -1
	if t.invested>=PRICE:
		if at!=t.joined: return -1
	elif not e.rewarded_ids.has(2) or not e.collection.has("car"): return -1
	var expected=receipt(at,mini(t.invested,PRICE))
	return expected.cost if expected==t.receipt else -1

static func awarded(p: Dictionary, kind: String, count: int) -> int:
	if not built(p) or count<p.economy.track.receipt.at: return 0
	if kind=="hint": return 1
	return floori((count-p.economy.track.receipt.at)/5.0) if kind=="undo" else 0

static func remaining(p: Dictionary, kind: String) -> int:
	if CircuitBook.present(p): return CircuitBook.stock(p.economy,kind)
	if not built(p): return 0
	var stock=awarded(p,kind,p.completed.size())
	for op in p.assists.operations.values():
		if op.kind==kind and op.has("track_at"): stock-=1
	return stock

static func legacy(p: Dictionary, kind: String) -> bool:
	if not isolated(p): return true
	return FactoryProduction.stock(p.economy,kind)>0 or (kind=="trial" and FactoryProduction.trial_paid(p))

static func validate_free(p: Dictionary, used: Dictionary, id: String, op: Dictionary) -> bool:
	if not built(p) or op.cost!=0 or not FactoryAssists.natural(op.get("track_at")): return false
	var count=int(op.track_at)
	if count>p.completed.size() or not id.begins_with(op.attempt+":"+op.kind+":"): return false
	if op.attempt.length()!=32 or op.state_key.length()!=64: return false
	if op.kind=="hint" and id!=op.attempt+":hint:"+op.state_key: return false
	if op.kind=="undo" and not id.get_slice(":",2).is_valid_int(): return false
	used[op.kind].append(count)
	return true
