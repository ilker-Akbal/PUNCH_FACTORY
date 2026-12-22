extends RefCounted
## An account cache records only the cost of effects already applied. Neither
## receipts nor spendable funds can be created by a downloaded snapshot.
static func command(owner:String,key:String)->String:
	return (owner+"|"+key).sha256_text().left(32)

static func remember(p:Dictionary,owner:String,key:String,part:int=0):
	p.commerce.erase("outbox")
	if not p.commerce.has("funded"):
		p.commerce.funded={"owner":owner,"expenses":{}}
	var id=command(owner,key)
	p.commerce.funded.expenses[key]=id if part==0 else {"id":id,"paid":part}

static func amount(profile:Dictionary,currency:String)->int:
	var book=profile.get("commerce",{}).get("funded",{})
	if book is Dictionary and book.is_empty():return 0
	if not book is Dictionary or book.size()!=2 or not book.get("owner") is String or book.owner.length()!=64 or not book.get("expenses") is Dictionary:return -1
	if not profile.get("economy") is Dictionary or not profile.get("assists") is Dictionary:return -1
	var circuits=profile.economy.get("circuits",{})
	if not circuits is Dictionary:return -1
	var receipts=circuits.get("receipts",[])
	var helpers=profile.assists.get("operations",{})
	if not helpers is Dictionary or not receipts is Array:return -1
	var total=0
	for key in book.expenses:
		if not key is String:return -1
		var row_id=book.expenses[key]
		var share=0
		if row_id is Dictionary:
			if row_id.size()!=2 or not row_id.get("paid") is int or row_id.paid<1:return -1
			share=row_id.paid
			row_id=row_id.get("id")
		if row_id!=command(book.owner,key):return -1
		if key.begins_with("city:"):
			var index=key.substr(5).to_int()
			if key!="city:"+str(index) or index<0 or index>=receipts.size():return -1
			var row=receipts[index]
			if not row is Dictionary or row.get("step")!=index or not row.get("credit") is int or row.credit<0 or row.get("cost")!=CircuitBook.price(index)-row.credit or share>row.cost or (not share and row.credit!=0):return -1
			if currency=="coins":total+=share if share>0 else int(row.cost)
		else:
			var op=helpers.get(key)
			if not op is Dictionary or op.get("kind") not in ["hint","undo"]:return -1
			var cost=FactoryAssists.HINT_COST if op.kind=="hint" else FactoryAssists.UNDO_COST
			if op.get("cost")!=cost:return -1
			if share and (share!=1 or cost!=2):return -1
			if currency=="diamonds":total+=share if share>0 else cost
	return total

static func belongs(profile:Dictionary,owner:String)->bool:
	var commerce=profile.get("commerce",{})
	if not commerce is Dictionary:return false
	if commerce.has("outbox"):
		var row=commerce.outbox
		if not row is Dictionary or row.size()!=(3 if row.has("part") else 2):return false
		if row.has("part") and (not row.part is int or row.part<1 or row.part>2700):return false
		if owner=="" or not row.get("id") is String or row.id.length()!=32 or not row.id.is_valid_hex_number(false) or row.get("fund") not in ["coins","diamonds","undo","hint"]:return false
	if not commerce.has("funded"):return true
	return owner!="" and commerce.funded is Dictionary and commerce.funded.get("owner")==owner and amount(profile,"coins")>=0

static func build(profile:Dictionary,owner:String,offer:Dictionary,part:int=0)->Dictionary:
	if owner.is_empty() or offer.is_empty() or offer!=CircuitBook.quote(profile.economy) or (offer.credit!=0 and part==0) or part<0 or part>offer.cost:return {}
	var next=profile.duplicate(true)
	# Cover exactly one confirmed debit. CircuitBook still validates the
	# real asset, campaign eligibility, order, credit and price.
	next.economy.wallet+=part if part else offer.cost
	next=CircuitBook.build(next,offer)
	if not next.is_empty():remember(next,owner,"city:"+str(offer.step),part)
	return next
