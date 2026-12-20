class_name FactoryPacks
extends RefCounted
## Only the verified native callback can initiate delivery. A purchase token is
## needed live for consumption, not for persistence: retain its SHA-256 identity.
const Costs=preload("res://scripts/services/account_costs.gd")
const BUNDLE="com.ilkerakbal.punchfactory"
static var _products: Dictionary={}

static func catalog() -> Dictionary:
	if _products.is_empty():
		var items=JSON.parse_string(FileAccess.get_file_as_string("res://data/store_catalog.json"))
		for item in items.consumables:
			_products[item.id]={"currency":item.currency,"amount":int(item.amount)}
	return _products

static func identity(platform: String,transaction: String) -> String:
	return platform+":"+transaction.sha256_text()

static func total(profile: Dictionary,currency: String) -> int:
	var commerce=profile.get("commerce",{})
	if not commerce is Dictionary: return -1
	var ledger=commerce.get("purchases",{})
	if not ledger is Dictionary: return -1
	var amount=0
	for key in ledger:
		var entry=ledger[key]
		if not entry is Dictionary or entry.get("version")!=1 or entry.get("status")!="delivered": return -1
		if entry.get("platform") not in ["ios","android"] or entry.get("bundle")!=BUNDLE: return -1
		if not entry.get("id") is String or entry.id.length()!=64 or not entry.id.is_valid_hex_number(false): return -1
		if key!=entry.platform+":"+entry.id or entry.id!=entry.id.to_lower(): return -1
		var pack=catalog().get(entry.get("product"))
		if pack==null or pack.amount!=entry.get("amount") or pack.currency!=entry.get("currency"): return -1
		if entry.get("quantity")!=1: return -1
		if currency==pack.currency: amount+=int(pack.amount)
	return amount

static func accounted(profile:Dictionary,currency:String)->int:
	var purchased=total(profile,currency)
	if purchased<0:return -1
	var used=Costs.amount(profile,currency)
	return -1 if used<0 else purchased+used

static func valid(r: Dictionary) -> bool:
	if r.get("platform") not in ["ios","android"] or r.get("bundle")!=BUNDLE: return false
	if r.get("kind")!="consumable" or r.get("revoked")!=false or r.get("quantity")!=1: return false
	if not r.get("product") is String or not catalog().has(r.product): return false
	if not r.get("id") is String or r.id.strip_edges().is_empty() or r.id.length()>4096: return false
	if r.platform=="ios" and (not r.id.is_valid_int() or r.id.begins_with("-") or r.id.begins_with("+")): return false
	return r.get("proof") is String and not r.proof.is_empty() and r.proof.length()<=65536

static func deliver(profile: Dictionary,r: Dictionary) -> Dictionary:
	var result={"ok":false,"profile":profile,"error":"invalid_purchase","event":{}}
	if not valid(r) or total(profile,"coins")<0: return result
	var pack=catalog()[r.product]
	var next=profile.duplicate(true)
	var key=identity(r.platform,r.id)
	if next.commerce.receipts.has(r.platform+":"+r.id): return result
	var entry={"version":1,"platform":r.platform,"id":r.id.sha256_text(),"product":r.product,
		"bundle":BUNDLE,"amount":pack.amount,"quantity":1,"currency":pack.currency,"status":"delivered"}
	if not next.commerce.has("purchases"): next.commerce.purchases={}
	if next.commerce.purchases.has(key):
		if next.commerce.purchases[key]!=entry: return result
		return {"ok":true,"profile":profile,"error":"","event":{"status":"already_processed"}}
	next.commerce.purchases[key]=entry
	if pack.currency=="coins": next.economy.wallet+=pack.amount
	else: next.assists.wallet+=pack.amount
	return {"ok":true,"profile":next,"error":"","event":{"status":"credited","currency":pack.currency,"amount":pack.amount}}
