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
	return _commit_result(profile,Economy.completion(profile,level_id,levels))

func command(profile: Dictionary,command_data: Dictionary) -> Dictionary:
	var result=Economy.command(profile,command_data,levels)
	if result.ok and command_data.get("type")=="equip_room_look":
		result.profile.commerce.premium_equipped[str(command_data.room_id)]=""
		result.changed=result.profile!=profile
	return _commit_result(profile,result)

func mode(profile: Dictionary,command_data: Dictionary) -> Dictionary:
	return _commit_result(profile,Modes.command(profile,command_data,levels))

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
	if not store.save_profile(result.profile):
		return {"ok":false,"changed":false,"profile":original.duplicate(true),"event":{},"error":"save_failed","save_error":store.last_error}
	result.profile=store.last_saved_profile.duplicate(true)
	result.committed=true
	return result
