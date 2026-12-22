class_name ProfileTransactions
extends RefCounted
## Economy commands publish only a successfully persisted whole-profile candidate.
const Economy = preload("res://scripts/core/economy.gd")
const Modes = preload("res://scripts/core/mode_rules.gd")
var store: SaveStore
var levels: Array

func _init(persistence: SaveStore, campaign: Array) -> void:
	store=persistence
	levels=campaign

func complete(profile: Dictionary,level_id: int) -> Dictionary:
	var result=Economy.completion(profile,level_id,levels)
	if store.release_city and result.ok:
		var outcome=AdPolicy.advance(profile.ad_progress,"campaign",level_id,result.event.get("first_completion",false))
		result.profile.ad_progress=outcome.state
		result.event.interstitial=outcome.trigger
	return _commit_result(profile,result)

func command(profile: Dictionary,command_data: Dictionary) -> Dictionary:
	var result=Economy.command(profile,command_data,levels)
	if result.ok and command_data.get("type")=="equip_room_look":
		result.profile.commerce.premium_equipped[str(command_data.room_id)]=""
		result.changed=result.profile!=profile
	return _commit_result(profile,result)

func mode(profile: Dictionary,command_data: Dictionary) -> Dictionary:
	var result=Modes.command(profile,command_data,levels)
	if result.ok:
		var mode_id=str(command_data.mode)
		if command_data.get("type") in ["restart","restart_paused"]:
			FactoryAssists.sync(result.profile,levels,mode_id)
		elif command_data.get("type")=="cut" and command_data.has("rotations") and not result.event.order_completed:
			FactoryAssists.sync(result.profile,levels)
			result.profile.assists.attempts[mode_id].rotations=command_data.rotations.duplicate()
	return _commit_result(profile,result)

func assist(profile: Dictionary,command_data: Dictionary,online_command:String="") -> Dictionary:
	var mode=str(command_data.get("mode",""))
	var kind=str(command_data.get("type",""))
	if mode not in FactoryAssists.MODES or kind not in ["undo","hint"]: return _reject(profile,"invalid_helper")
	var active=FactoryAssists.state(profile,mode)
	var data=FactoryAssists.level(profile,mode,levels)
	var ctx: Dictionary=profile.assists.attempts.get(mode,{})
	if active.is_empty() or ctx.is_empty() or command_data.get("attempt")!=ctx.id: return _reject(profile,"stale_helper")
	var key=FactorySolver.state_key(active,data)
	var operation=str(command_data.get("operation",""))
	if operation.is_empty(): return _reject(profile,"invalid_helper")
	if profile.assists.operations.has(operation):
		var prior: Dictionary=profile.assists.operations[operation]
		if prior.kind!=kind or prior.attempt!=ctx.id or prior.state_key!=command_data.get("state_key"): return _reject(profile,"stale_helper")
		if kind=="hint":
			if prior.state_key!=key: return _reject(profile,"stale_helper")
			if mode!="campaign" and (profile.modes[mode].status!="ACTIVE" or (mode=="rush" and int(command_data.get("remaining_ms",0))<=0)): return _reject(profile,"run_closed")
		return {"ok":true,"changed":false,"profile":profile.duplicate(true),"event":{"replayed":true,"move":ctx.paid_hints.get(key,{}) if kind=="hint" else {}},"error":""}
	if command_data.get("state_key")!=key or int(command_data.get("serial",-1))!=int(ctx.serial): return _reject(profile,"stale_helper")
	if FactoryRules.is_complete(active): return _reject(profile,"run_closed")
	if kind=="undo" and active.history.is_empty(): return _reject(profile,"nothing_to_undo")
	var already_paid=kind=="hint" and ctx.paid_hints.has(key)
	if kind=="hint" and not already_paid and (command_data.get("status")!="SOLVED" or not command_data.get("path") is Array or not FactoryAssists.proof_valid(active,data,command_data.path)):
		return _reject(profile,"hint_not_deliverable")
	var grant=mode=="campaign" and not already_paid and TrackPilot.remaining(profile,kind)>0
	if command_data.get("free_only",false) and not already_paid and not grant: return _reject(profile,"stale_helper")
	var cost=0 if already_paid or grant else (FactoryAssists.UNDO_COST if kind=="undo" else FactoryAssists.HINT_COST)
	var funded=not online_command.is_empty()
	if funded:
		if store.account_owner=="" or mode!="campaign" or cost==0 or online_command!=FactoryPacks.Costs.command(store.account_owner,operation):return _reject(profile,"stale_helper")
	elif int(profile.assists.wallet)<cost: return _reject(profile,"not_enough_diamonds")
	var candidate=profile.duplicate(true)
	if mode!="campaign":
		var run: Dictionary=profile.modes[mode]
		var action={"type":kind,"mode":mode,"run_id":run.run_id,"order_index":run.order_index,"status":"SOLVED"}
		if mode=="rush":
			if not command_data.has("remaining_ms"): return _reject(profile,"timer_expired")
			action.remaining_ms=command_data.remaining_ms
		var result=Modes.command(profile,action,levels)
		if not result.ok: return result
		candidate=result.profile
	elif kind=="undo": candidate.active=FactoryRules.undo(active)
	var move: Dictionary={}
	if kind=="hint":
		move=ctx.paid_hints[key].duplicate(true) if already_paid else command_data.path[0].duplicate(true)
		if not FactoryRules.can_cut(active,data,str(move.recipe),Vector2i(int(move.x),int(move.y)),int(move.rotation)): return _reject(profile,"hint_not_deliverable")
		if operation!=ctx.id+":hint:"+key: return _reject(profile,"invalid_helper")
		candidate.assists.attempts[mode].paid_hints[key]=move
	elif operation!=ctx.id+":undo:"+str(ctx.serial): return _reject(profile,"invalid_helper")
	if cost>0 or grant:
		if funded:
			var bill=profile.commerce.get("outbox",{})
			var part=bill.get("part",0)
			if bill.get("id")!=online_command:return _reject(profile,"stale_helper")
			if part:
				if part!=1 or cost!=2 or bill.fund!="diamonds" or candidate.assists.wallet<1:return _reject(profile,"stale_helper")
				candidate.assists.wallet-=1
			FactoryPacks.Costs.remember(candidate,store.account_owner,operation,part)
		else:candidate.assists.wallet-=cost
		candidate.assists.operations[operation]={"kind":kind,"attempt":ctx.id,"state_key":key,"cost":cost}
		if grant:
			if CircuitBook.present(profile):
				if not CircuitBook.mark_free(candidate.economy,kind,operation): return _reject(profile,"stale_helper")
			else: candidate.assists.operations[operation].track_at=profile.completed.size()
	candidate.assists.attempts[mode].assisted=true
	return _commit_result(profile,{"ok":true,"changed":candidate!=profile,"profile":candidate,"event":{"diamonds_spent":cost,"move":move,"reused":already_paid},"error":""})

func build_circuit(p: Dictionary, offer: Dictionary) -> Dictionary:
	if not store.circuits or not CircuitBook.present(p): return _reject(p,"stale_helper")
	var candidate=CircuitBook.build(p,offer)
	if candidate.is_empty(): return _reject(p,"stale_helper")
	return commit(p,candidate)

func produce(p: Dictionary, offer: Dictionary) -> Dictionary:
	var kind=offer.get("kind","")
	if TrackPilot.isolated(p) or kind not in ["upgrade","trial","rescue"] or offer!=FactoryProduction.quote(p,kind): return _reject(p,"stale_helper")
	return _settle(p,offer,p.duplicate(true),{})

func trial(p: Dictionary, offer: Dictionary, move: Dictionary) -> Dictionary:
	var data=FactoryAssists.level(p,"campaign",levels)
	if data.is_empty() or not FactoryAssists.valid_move_shape(move): return _reject(p,"invalid")
	var anchor=Vector2i(move.x,move.y)
	if not FactoryRules.can_cut(p.active,data,move.recipe,anchor,move.rotation): return _reject(p,"invalid")
	var trace=FactoryRules.transition(p.active.duplicate(true),data,move.recipe,anchor,move.rotation)
	if FactoryProduction.trial_paid(p):
		if offer.get("reuse")!=FactoryProduction.access(p): return _reject(p,"stale_helper")
		return {"ok":true,"changed":false,"profile":p,"event":{"trace":trace},"error":""}
	if offer.is_empty() or offer!=FactoryProduction.quote(p,"trial",true): return _reject(p,"stale_helper")
	var candidate=p.duplicate(true)
	candidate.assists.attempts.campaign.trial=offer.seq
	return _settle(p,offer,candidate,{"trace":trace})

func rescue(p: Dictionary, offer: Dictionary, search: FactoryRescueSearch) -> Dictionary:
	if not search or offer.is_empty() or offer!=FactoryProduction.quote(p,"rescue",true): return _reject(p,"stale_helper")
	var destination=search.destination(p,FactoryAssists.level(p,"campaign",levels))
	if destination.is_empty(): return _reject(p,"stale_helper")
	var candidate=p.duplicate(true)
	candidate.active=destination
	return _settle(p,offer,candidate,{"steps":search.steps})

func _settle(p: Dictionary,offer: Dictionary,candidate: Dictionary,event: Dictionary) -> Dictionary:
	if p.economy.wallet<offer.cost: return _reject(p,"insufficient_funds")
	FactoryProduction.apply(candidate.economy,offer)
	if offer.used: candidate.assists.attempts.campaign.assisted=true
	event.cost=offer.cost
	return _commit_result(p,{"ok":true,"changed":true,"profile":candidate,"event":event,"error":""})

func _reject(profile: Dictionary,error: String) -> Dictionary:
	return {"ok":false,"changed":false,"profile":profile.duplicate(true),"event":{},"error":error}

func commit(profile: Dictionary,candidate: Dictionary) -> Dictionary:
	return _commit_result(profile,{"ok":true,"changed":candidate!=profile,"profile":candidate.duplicate(true),"event":{},"error":""})

func commerce(profile: Dictionary,result: Dictionary) -> Dictionary:
	result.changed=result.profile!=profile
	return _commit_result(profile,result)

func _commit_result(original: Dictionary,result: Dictionary) -> Dictionary:
	if not bool(result.get("ok",false)):
		result.profile=original.duplicate(true)
		return result
	if not bool(result.get("changed",false)):
		return result
	FactoryAssists.sync(result.profile,levels)
	if not store.save_profile(result.profile):
		return {"ok":false,"changed":false,"profile":original.duplicate(true),"event":{},"error":"save_failed","save_error":store.last_error}
	result.profile=store.last_saved_profile.duplicate(true)
	result.committed=true
	return result
