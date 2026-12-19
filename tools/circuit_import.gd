extends RefCounted
## Isolated tests only. The adapter accepts a validated in-memory snapshot.
## It has no file input, player lookup, purchase, save or auto-enrol path.
const W=preload("res://scripts/core/circuit_book.gd")

static func valid_snapshot(p: Dictionary, levels: Array, single: bool, multi: bool) -> bool:
	if p.get("schema_version")!=SaveStore.SCHEMA_VERSION or p.get("content_version")!=SaveStore.CONTENT_VERSION: return false
	for field in ["economy","assists","commerce","active","settings","modes"]:
		if not p.get(field) is Dictionary: return false
	if not p.get("completed") is Array or not FactoryAssists.natural(p.get("unlocked")) or p.unlocked<1 or p.unlocked>levels.size(): return false
	if not p.get("active_signature") is String or not p.assists.get("operations") is Dictionary: return false
	if TrackPilot.active(p)!=single or W.present(p)!=multi: return false
	var v=SaveStore.new("user://pistler-validation-only/check.json",single or multi,multi)
	v._levels=levels
	for level in levels: v._level_by_id[int(level.id)]=level
	if not v._current_economy_valid(p) or not v._current_modes_valid(p) or not FactoryCommerce.validate(p) or not v._current_assists_valid(p): return false
	if not p.active.is_empty():
		if not FactoryAssists.natural(p.active.get("level_id")) or p.active.level_id<1 or p.active.level_id>p.unlocked: return false
		var level=levels[int(p.active.level_id)-1]
		if p.active_signature!=v._level_signature(level) or not v._valid_active(p.active,level): return false
	return true

static func candidate(source: Dictionary, levels: Array) -> Dictionary:
	if not source.get("economy") is Dictionary: return {}
	var single=TrackPilot.active(source)
	if not valid_snapshot(source,levels,single,false): return {}
	var p=source.duplicate(true)
	var e=p.economy
	var prior=e.get("track",{})
	e.erase("track")
	W.attach(e)
	var w=e.circuits
	if single:
		w.entered=prior.joined
		w.old_ops=prior.old_ops
		if not prior.receipt.is_empty():
			var r=prior.receipt
			w.carried=true
			w.receipts.append({"step":0,"at":r.at,"credit":r.credit,"cost":r.cost})
			for id in p.assists.operations:
				var op=p.assists.operations[id]
				if not op.has("track_at"): continue
				w.uses[id]={"kind":op.kind,"at":op.track_at,"step":1}
				op.erase("track_at")
			if not W.free_receipts_match(p): return {}
			var rights=W.rewards(e)
			if rights.undo_wait!=5-(p.completed.size()-r.at)%5: return {}
			for kind in ["hint","undo"]:
				if rights[kind]!=TrackPilot.remaining(source,kind): return {}
	return p if valid_snapshot(p,levels,false,true) else {}
