class_name SaveStore
extends RefCounted
## A save is a checksummed document. A logical cut is persisted before it animates.
## The temporary and backup files live beside the primary, on the same volume.

const Rules = preload("res://scripts/core/rules.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Modes = preload("res://scripts/core/mode_rules.gd")
const Commerce = preload("res://scripts/core/commerce.gd")
const SCHEMA_VERSION := 7
const CONTENT_VERSION := "1.0.0"
const LEVEL_COUNT := 300
const Presentation = preload("res://scripts/services/presentation_settings.gd")

var pilot=false
var circuits=false
var city=false
var release_city=false
var account_owner=""
var sandbox_source: SaveStore
# An account may earn local test rewards, but must never clone the guest file.
var trial_parent: SaveStore
var sandbox_blocked=false
var path: String
var last_load_source := "new"
var last_recovery := ""
var last_error := ""
var last_saved_profile: Dictionary = {}
var _levels: Array = []
var _validated_modes: Dictionary = {}
var _validated_active: Dictionary = {}
var _read_cache: Dictionary = {}
var _level_by_id: Dictionary = {}
var _validated_economy: Dictionary = {}
var _validated_assists: Dictionary = {}

func _init(save_path: String = "user://progress.json", is_pilot: bool=false, use_circuits: bool=false,use_city: bool=false,production:bool=false) -> void:
	release_city=production
	if production:
		assert(not is_pilot and not use_circuits and not use_city and save_path not in [TrackPilot.SAVE,CircuitBook.SAVE,CityDiscovery.SAVE])
		path=ProjectSettings.globalize_path(save_path)
		city=true
		circuits=true
		return
	city=use_city
	circuits=use_circuits or city
	if city and save_path in ["user://progress.json",TrackPilot.SAVE,CircuitBook.SAVE]: save_path=CityDiscovery.SAVE
	pilot=is_pilot or circuits
	if circuits and save_path in ["user://progress.json",TrackPilot.SAVE]: save_path=CircuitBook.SAVE
	if pilot and save_path=="user://progress.json": save_path=TrackPilot.SAVE
	path = ProjectSettings.globalize_path(save_path)

# TestFlight starts with the last valid guest snapshot. Neither migration nor
# future saves, purchases or city spending may write back to the original slot.
func sandbox_copy(destination: String="user://testflight/sandbox-v1.json") -> SaveStore:
	var separate=SaveStore.new(destination,false,false,false,true)
	assert(release_city and not pilot and sandbox_source==null and path!=separate.path)
	separate.sandbox_source=self
	return separate

func fresh_profile() -> Dictionary:
	var value={
		"schema_version": SCHEMA_VERSION,
		"content_version": CONTENT_VERSION,
		"completed": [], "unlocked": 1, "active": {}, "active_signature": "",
		"economy": Economy.fresh(),
		"modes": Modes.fresh(),
		"commerce": Commerce.fresh(),
		"assists": FactoryAssists.fresh(),
		"settings": Presentation.normalize({"language":"tr" if OS.get_locale_language()=="tr" else "en"})
	}
	if release_city:
		value.audience={"version":1,"group":"unset"}
		value.ad_progress=AdPolicy.initial([])
	if city: value.lessons={}
	if circuits:
		CircuitBook.attach(value.economy)
		return value
	return TrackPilot.enroll(value) if pilot else value

func load_profile(levels: Array) -> Dictionary:
	_levels = levels
	_level_by_id.clear()
	for level in levels: _level_by_id[int(level.id)]=level
	_validated_economy.clear()
	_validated_modes.clear()
	_validated_active.clear()
	_validated_assists.clear()
	last_error = ""
	last_recovery = ""
	sandbox_blocked=false
	var raw := _read_usable_document(path)
	last_load_source = "primary"
	if raw.is_empty():
		raw = _read_usable_document(path + ".bak")
		last_load_source = "backup"
	if raw.is_empty():
		last_load_source = "new"
		if sandbox_source!=null:
			var seed=sandbox_source.load_profile(levels)
			# Never overwrite an unreadable test ledger or treat a damaged source
			# as a clean installation. The player can still play offline.
			sandbox_blocked=FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak") or (
				sandbox_source.last_load_source=="new" and (FileAccess.file_exists(sandbox_source.path) or FileAccess.file_exists(sandbox_source.path+".bak")))
			if not sandbox_blocked:
				last_recovery="sandbox_import"
				return seed
		return fresh_profile()
	var result := _sanitize_profile(raw)
	if release_city and not raw.has("ad_progress"):last_recovery="city_migrated"
	# An ACTIVE Rush checkpoint belongs to the previous process. It cannot
	# resume stale time; clean PAUSED snapshots retain exactly their remainder.
	var interrupted := Modes.interrupt_active(result)
	if interrupted != result:
		result = interrupted
		last_recovery = "rush_interrupted"
	var active: Dictionary = result.active
	var legacy := _is_phase1(raw)
	var phase2 := _is_phase2(raw)
	var phase3 := _is_phase3(raw)
	if legacy or phase2 or phase3 or _is_schema4(raw) or _is_schema5(raw) or _is_schema6(raw):
		last_recovery = "legacy_migrated"
	if active.is_empty():
		return result
	var level := _find_level(int(active.get("level_id", 0)))
	if level.is_empty():
		result.active = {}
		result.active_signature = ""
		last_recovery = "active_level_missing"
		return result
	var compatible := int(raw.get("schema_version", 0)) == SCHEMA_VERSION
	# Campaign expansion does not invalidate an unchanged level fingerprint.
	compatible = compatible and str(raw.get("active_signature", "")) == _level_signature(level)
	if (phase2 or phase3 or _is_schema4(raw) or _is_schema5(raw) or _is_schema6(raw)) and str(raw.get("active_signature","")) == _level_signature(level):
		compatible = true
	var legacy_signature := _legacy_signature(level) if legacy else ""
	if legacy and not legacy_signature.is_empty() and legacy_signature == str(raw.get("active_signature","")) and _legacy_state_shape(active):
		active = Rules.normalize_state(active)
		result.active = active
		result.active_signature = _level_signature(level)
		compatible = true
	if not compatible or not _valid_active(active, level):
		result.active = Rules.new_state(level)
		result.active_signature = _level_signature(level)
		FactoryAssists.sync(result,levels,"campaign")
		result.assists.restarted_id=int(level.id)
		last_recovery = "active_level_restarted"
	elif Rules.is_complete(active):
		# Accept older interrupted completion documents without duplicating rewards/progress.
		result = complete_level(result, int(level.id))
		last_recovery = "completion_reconciled"
	return result

func save_profile(profile: Dictionary) -> bool:
	if not FactoryPacks.Costs.belongs(profile,account_owner):
		last_saved_profile={}
		last_error="wrong_owner"
		return false
	last_error = ""
	last_saved_profile = {}
	if sandbox_blocked:
		last_error="sandbox_recovery_required"
		return false
	if release_city and (not CircuitBook.present(profile) or not _privacy_valid(profile)):
		last_error="invalid_release_state"
		return false
	if not _current_assists_valid(profile):
		last_error = "invalid_assists_snapshot"
		return false
	if not Commerce.validate(profile):
		last_error = "invalid_commerce_snapshot"
		return false
	if profile.get("content_version")!=CONTENT_VERSION or int(profile.get("schema_version",0)) != SCHEMA_VERSION or not _current_economy_valid(profile):
		last_error = "invalid_economy_snapshot"
		return false
	if not _current_modes_valid(profile):
		last_error = "invalid_modes_snapshot"
		return false
	var document := _sanitize_profile(profile)
	if not document.active.is_empty():
		var level := _find_level(int(document.active.get("level_id", 0)))
		if level.is_empty() or not _valid_active(document.active, level):
			last_error = "invalid_active_state"
			return false
		document.active_signature = _level_signature(level)
	else:
		document.active_signature = ""
	var directory := path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		last_error = "save_directory_unavailable"
		return false
	var temporary := path + ".tmp"
	if not _write_document(temporary, document):
		last_error = "temporary_write_failed"
		return false
	# Verify the exact bytes before making them the primary save.
	if _read_document(temporary) != document:
		last_error = "temporary_verification_failed"
		return false
	# A corrupt primary must never replace the last healthy backup.
	var backup_verified_and_replaced := false
	if not _read_usable_document(path).is_empty():
		if DirAccess.copy_absolute(path, path + ".bak.tmp") != OK:
			last_error = "backup_copy_failed"
			return false
		if _read_usable_document(path + ".bak.tmp").is_empty():
			last_error = "backup_verification_failed"
			return false
		if DirAccess.rename_absolute(path + ".bak.tmp", path + ".bak") != OK:
			last_error = "backup_replace_failed"
			return false
		backup_verified_and_replaced = true
	# Godot's rename replaces an existing destination on the same filesystem.
	# If replacement fails, the old primary and/or verified backup remain readable.
	if _replace_primary(temporary) != OK:
		last_error = "primary_replace_failed"
		return false
	# Never publish an uncommitted first transaction through its backup. The
	# primary replacement above is the commit point; recovery copies follow it.
	# The verified backup bytes above were already atomically renamed. Avoid
	# reading/parsing/validating that same snapshot a fourth time. Recovery still
	# verifies an existing backup whenever the primary was absent or corrupt.
	if not backup_verified_and_replaced and _read_usable_document(path + ".bak").is_empty():
		if DirAccess.copy_absolute(path,path+".bak.tmp") == OK and not _read_usable_document(path+".bak.tmp").is_empty():
			DirAccess.rename_absolute(path+".bak.tmp",path+".bak")
	# The primary is already committed. Mirror pilot receipts before presenting
	# the project so recovery cannot normally revert a purchase or spent use.
	if (pilot or release_city) and not confirm_delivery(document):
		push_warning("Pilot primary committed, backup refresh unavailable")
	last_saved_profile = document.duplicate(true)
	return true

# Before finish/consume, both recovery paths must know this delivery. A crash
# between the first commit and the mirror leaves a recoverable unfinished item.
func confirm_delivery(profile: Dictionary) -> bool:
	var current=_read_usable_document(path)
	if current.is_empty() or current!=profile: return false
	if _read_usable_document(path+".bak")==current: return true
	var tmp=path+".bak.tmp"
	if DirAccess.copy_absolute(path,tmp)!=OK or _read_usable_document(tmp)!=current: return false
	return DirAccess.rename_absolute(tmp,path+".bak")==OK and _read_usable_document(path+".bak")==current

func _replace_primary(temporary: String) -> Error:
	return DirAccess.rename_absolute(temporary,path)

func complete_level(profile: Dictionary, level_id: int) -> Dictionary:
	var result: Dictionary = Economy.completion(_sanitize_profile(profile),level_id,_levels)
	return result.profile

func _sanitize_profile(raw: Dictionary) -> Dictionary:
	var result := fresh_profile()
	if city and raw.get("lessons") is Dictionary:
		for key in [CityDiscovery.MIXED,CityDiscovery.STACK]:
			if raw.lessons.get(key) is bool and raw.lessons[key]: result.lessons[key]=true
	if raw.get("settings") is Dictionary:
		result.settings = Presentation.normalize(raw.settings)
		var preferences: Dictionary = raw.settings
		if preferences.get("language") in ["tr", "en"]:
			result.settings.language = preferences.language
		for key in ["sound", "haptics"]:
			if preferences.get(key) is bool:
				result.settings[key] = preferences[key]
	result.completed = _valid_completed(raw.get("completed",[]))
	# Legacy entitlement is limited to IDs that existed in its source release.
	# Expansion must never turn a formerly invalid legacy ID into free income.
	var legacy_limit=_campaign_limit(raw)
	result.completed=result.completed.filter(func(id): return int(id)<=legacy_limit)
	if _is_integer(raw.get("unlocked")):
		result.unlocked = clampi(int(raw.unlocked), 1, mini(legacy_limit,_level_count()))
	for level_id in result.completed:
		result.unlocked = maxi(result.unlocked, mini(_level_count(), int(level_id) + 1))
	if raw.get("active") is Dictionary:
		result.active = _normalize_numbers(raw.active)
	result.active_signature = str(raw.get("active_signature", ""))
	if raw.get("economy") is Dictionary and (int(raw.get("schema_version",0)) == SCHEMA_VERSION or _is_schema6(raw) or _is_schema4(raw) or _is_schema5(raw)):
		result.economy = Economy.with_room_look_defaults(_normalize_numbers(raw.economy))
		if not result.economy.has("rewarded_daily_bonus_ids"): result.economy.rewarded_daily_bonus_ids=[]
		if raw.get("modes") is Dictionary:
			result.modes = _normalize_numbers(raw.modes)
		if (int(raw.get("schema_version",0)) == SCHEMA_VERSION or _is_schema6(raw) or _is_schema5(raw)) and raw.get("commerce") is Dictionary:
			result.commerce=_normalize_numbers(raw.commerce)
	elif _is_phase3(raw) and raw.get("economy") is Dictionary:
		result.economy = Economy.with_room_look_defaults(Economy.migrate_phase3(_normalize_numbers(raw.economy)))
		result.economy.rewarded_daily_bonus_ids=[]
	elif _is_phase1(raw) or _is_phase2(raw):
		result.economy = Economy.migrate(result.completed,_levels)
	if _is_phase3(raw) or _is_schema4(raw) or _is_schema5(raw) or _is_schema6(raw):
		Economy.migrate_factory(result.economy)
	if (int(raw.get("schema_version",0))==SCHEMA_VERSION or _is_schema6(raw)) and raw.get("assists") is Dictionary:
		result.assists=_normalize_numbers(raw.assists)
	elif _is_phase1(raw) or _is_phase2(raw) or _is_phase3(raw) or _is_schema4(raw) or _is_schema5(raw):
		result.assists=FactoryAssists.migrate(result)
	if release_city:
		CircuitBook.attach(result.economy)
		result.ad_progress=_normalize_numbers(raw.get("ad_progress",AdPolicy.initial(result.completed)))
		if result.ad_progress.get("cadence")!=AdPolicy.STEP:result.ad_progress=AdPolicy.initial(result.completed)
		result.audience=_normalize_numbers(raw.get("audience",result.audience))
	return result

func _privacy_valid(p:Dictionary)->bool:
	var a=p.get("audience")
	return a is Dictionary and a.size()==2 and a.get("version") in [1,2] and a.get("group") in ["unset","child","teen","unknown","adult"] and p.get("completed") is Array and AdPolicy.valid(p.get("ad_progress"),p.completed)

func _campaign_limit(raw: Dictionary) -> int:
	if _is_phase1(raw): return 30
	if _is_phase2(raw) or _is_phase3(raw) or (_is_schema4(raw) and raw.content_version!="0.6.0"): return 150
	if _is_schema4(raw) or _is_schema5(raw) or _is_schema6(raw): return 200
	return LEVEL_COUNT

func _is_schema6(raw: Dictionary) -> bool:
	return raw.get("schema_version")==6 and raw.get("content_version")=="0.6.0"

func _is_schema5(raw: Dictionary) -> bool:
	return int(raw.get("schema_version",0))==5 and str(raw.get("content_version",""))=="0.6.0"

const TrialAds=preload("res://scripts/core/trial_ads.gd")

func _trial_valid(raw):
	if not raw.economy.has("ad_trial"):return true
	if not release_city or raw.get("schema_version")!=SCHEMA_VERSION or not TrialAds.valid(raw.economy):return false
	var internal=OS.has_feature("internal_ads") and OS.has_feature("ios_sandbox_iap") and not OS.has_feature("ios_production_iap")
	var distribution=OS.has_feature("store_distribution") and OS.has_feature("ios_production_iap") and not OS.has_feature("ios_sandbox_iap")
	if not (internal or distribution) or raw.economy.ad_trial.get("owner","")!=account_owner:return false
	if account_owner=="":return sandbox_source!=null and sandbox_source.path!=path
	return sandbox_source==null and trial_parent!=null and trial_parent.sandbox_source!=null \
		and not trial_parent.sandbox_blocked and trial_parent.path!=trial_parent.sandbox_source.path \
		and path==trial_parent.path+"."+account_owner+".account"

func _current_assists_valid(raw: Dictionary) -> bool:
	if not raw.get("economy") is Dictionary or not raw.get("active") is Dictionary: return false
	if not _trial_valid(raw):return false
	var key=JSON.stringify([raw.economy.get("ad_trial"),raw.get("schema_version"),raw.get("active"),raw.economy.get("production"),raw.economy.get("track"),raw.economy.get("circuits"),FactoryPacks.accounted(raw,"diamonds"),raw.get("assists"),raw.get("completed"),raw.get("economy",{}).get("daily_rewarded_ids")],"",true).sha256_text()
	if _validated_assists.has(key): return true
	var valid=FactoryAssists.validate(raw)
	if valid: _remember_valid(_validated_assists,key)
	return valid

func _is_schema4(raw: Dictionary) -> bool:
	return int(raw.get("schema_version",0))==4 and str(raw.get("content_version","")) in ["0.4.0","0.5.0","0.6.0"]

func _valid_completed(values: Variant) -> Array:
	var ids: Array=[]
	var seen: Dictionary={}
	if values is Array:
		for value in values:
			if _is_integer(value) and not _find_level(int(value)).is_empty() and not seen.has(int(value)):
				ids.append(int(value))
				seen[int(value)]=true
	ids.sort()
	return ids

func _is_phase1(raw: Dictionary) -> bool:
	return int(raw.get("schema_version",0))==1 and str(raw.get("content_version",""))=="0.1.0"

func _is_phase2(raw: Dictionary) -> bool:
	return int(raw.get("schema_version",0))==2 and str(raw.get("content_version",""))=="0.2.0"

func _is_phase3(raw: Dictionary) -> bool:
	return int(raw.get("schema_version",0))==3 and str(raw.get("content_version",""))=="0.3.0"

func _current_modes_valid(raw: Dictionary) -> bool:
	var key=JSON.stringify([raw.get("modes"),raw.get("economy",{}).get("daily_rewarded_ids")],"",true).sha256_text()
	if _validated_modes.has(key): return true
	var validation: Dictionary = Modes.validate(raw.get("modes"), Callable(self, "validate_active"))
	if not bool(validation.get("ok", false)): return false
	var daily: Dictionary = raw.modes.daily
	# Completion and its daily reward are one transaction, never independently
	# repairable pieces of the account snapshot.
	if not daily.is_empty() and daily.status == "COMPLETE":
		if not raw.get("economy") is Dictionary or not raw.economy.get("daily_rewarded_ids") is Array: return false
		if not raw.economy.daily_rewarded_ids.has("daily:" + str(daily.day)): return false
	_remember_valid(_validated_modes,key)
	return true

func _remember_valid(cache: Dictionary,key: String) -> void:
	# Exact canonical content keys: mutations and altered history always miss.
	# Bounded to avoid retaining every order played during a long session.
	if cache.size()>=64: cache.erase(cache.keys()[0])
	cache[key]=true

func _current_economy_valid(raw: Dictionary) -> bool:
	if not raw.get("economy") is Dictionary or not raw.get("completed") is Array: return false
	if TrackPilot.active(raw)!=(pilot and not circuits):return false
	if not release_city and CircuitBook.present(raw)!=circuits:return false
	if not _trial_valid(raw):return false
	var purchased=FactoryPacks.accounted(raw,"coins")
	var key=JSON.stringify([raw.schema_version,raw.content_version,raw.completed,raw.economy,purchased],"",true).sha256_text()
	if _validated_economy.has(key): return true
	var completed := _valid_completed(raw.completed)
	# New profiles are coherent snapshots, not separately repairable account fields.
	if _normalize_numbers(raw.completed) != completed: return false
	var valid=Economy.validate(raw.economy,completed,_levels,purchased,0 if raw.schema_version==SCHEMA_VERSION else _campaign_limit(raw))
	if valid: _remember_valid(_validated_economy,key)
	return valid

func _read_usable_document(source: String) -> Dictionary:
	var raw := _read_document(source)
	if raw.is_empty() or not FactoryPacks.Costs.belongs(raw,account_owner):return {}
	if release_city:
		if CircuitBook.present(raw) or raw.has("audience") or raw.has("ad_progress"):
			if not CircuitBook.present(raw) or not _privacy_valid(_normalize_numbers(raw)):return {}
	if pilot and (raw.get("schema_version")!=SCHEMA_VERSION or not raw.get("economy") is Dictionary or not TrackPilot.isolated(raw)): return {}
	if raw.get("economy") is Dictionary and not _trial_valid(raw):return {}
	if _is_phase1(raw) or _is_phase2(raw): return raw
	if not raw.get("economy") is Dictionary or not raw.get("completed") is Array: return {}
	if _is_schema6(raw) or raw.schema_version==SCHEMA_VERSION:
		if not _is_integer(raw.get("unlocked")) or raw.unlocked<1 or raw.unlocked>_campaign_limit(raw): return {}
		if not raw.get("active") is Dictionary: return {}
		if not raw.active.is_empty() and (not _is_integer(raw.active.get("level_id")) or raw.active.level_id>_campaign_limit(raw)): return {}
	if _is_phase3(raw):
		if not raw.get("economy") is Dictionary or _normalize_numbers(raw.completed) != _valid_completed(raw.completed): return {}
		return raw if Economy.validate_phase3(raw.economy, raw.completed, _levels) else {}
	if _is_schema4(raw) and not raw.get("economy",{}).has("rewarded_daily_bonus_ids") and _current_economy_valid(raw) and _current_modes_valid(raw): return raw
	if _is_schema5(raw) and _current_economy_valid(raw) and _current_modes_valid(raw) and Commerce.validate(raw): return raw
	if (_is_schema6(raw) or (raw.schema_version==SCHEMA_VERSION and raw.get("content_version") is String)) and _current_economy_valid(raw) and _current_modes_valid(raw) and Commerce.validate(raw) and _current_assists_valid(raw): return raw
	return {}

func _level_signature(level: Dictionary) -> String:
	var initial := Rules.new_state(level)
	return JSON.stringify({"board": initial.board, "pins":initial.pins,"recipes": level.recipes,
		"product": level.get("product", ""),
		"version": level.get("content_version", "0.6.0")}, "", true).sha256_text()

func _legacy_signature(level: Dictionary) -> String:
	# Exact 0.1.0 fingerprint. Never accept new mechanics as legacy content.
	if int(level.id)>30 or not level.get("pins",[]).is_empty(): return ""
	for row in level.board:
		for cell in row:
			if not _is_integer(cell): return ""
	return JSON.stringify({"board":level.board,"recipes":level.recipes,
		"product":level.get("product",""),"version":level.get("content_version","0.1.0")},"",true).sha256_text()

func _level_count() -> int:
	var count := 0
	for level in _levels: count=maxi(count,int(level.id))
	# Isolated rule tests can supply a subset; the shipping campaign fixes the cap.
	return maxi(LEVEL_COUNT,count)

func _legacy_state_shape(active: Dictionary) -> bool:
	if not active.get("history") is Array: return false
	var snapshots: Array=active.history.duplicate()
	snapshots.append(active)
	for snapshot in snapshots:
		if not snapshot is Dictionary or not snapshot.get("board") is Array or snapshot.board.size()!=6: return false
		if not snapshot.get("pins",[]) is Array or not snapshot.get("pins",[]).is_empty(): return false
		for row in snapshot.board:
			if not row is Array or row.size()!=6: return false
			for color in row:
				if not _is_integer(color) or int(color)<0 or int(color)>4: return false
	return true

func _find_level(level_id: int) -> Dictionary:
	if _level_by_id.has(level_id): return _level_by_id[level_id]
	for level in _levels:
		if int(level.id) == level_id:
			return level
	return {}

func validate_active(active: Dictionary,level: Dictionary) -> bool:
	# Read-only tools use this gate: invalid states are rejected, never repaired.
	# Strictly checked legacy integer snapshots can be interpreted as single layers.
	if _valid_active(active,level): return true
	if _legacy_state_shape(active): return _valid_active(Rules.normalize_state(active),level)
	return false

func _valid_active(active: Dictionary, level: Dictionary) -> bool:
	var key=JSON.stringify([active,level],"",true).sha256_text()
	if _validated_active.has(key): return true
	var valid=_replay_active(active,level)
	if valid: _remember_valid(_validated_active,key)
	return valid

func _replay_active(active: Dictionary, level: Dictionary) -> bool:
	if not _valid_snapshot(active, level) or not active.get("history") is Array:
		return false
	var history: Array = active.history
	var total_parts := 0
	for recipe in level.recipes: total_parts+=int(recipe.quantity)
	if history.size() > total_parts:
		return false
	for snapshot in history:
		if not snapshot is Dictionary or not _valid_snapshot(snapshot, level):
			return false
	var previous: Dictionary = Rules.new_state(level)
	# Replay every recorded transition using the production rules. This catches
	# partial commits, duplicated mounts and invalid undo states without a second solver.
	for index in range(history.size()):
		if not _same_snapshot(previous, history[index]):
			return false
		var target: Dictionary = active if index == history.size() - 1 else history[index + 1]
		if not _valid_snapshot(target, level):
			return false
		var successor: Dictionary = {}
		for move in Rules.valid_moves(previous, level):
			var candidate: Dictionary = Rules.cut(previous, level, str(move.recipe),
				Vector2i(int(move.x), int(move.y)), int(move.rotation))
			if _same_snapshot(candidate, target):
				successor = candidate
				break
		if successor.is_empty():
			return false
		previous = successor
	return _same_snapshot(previous, active)

func _valid_snapshot(snapshot: Dictionary, level: Dictionary) -> bool:
	if not _is_integer(snapshot.get("level_id")) or int(snapshot.level_id) != int(level.id):
		return false
	if not snapshot.get("board") is Array or snapshot.board.size() != 6:
		return false
	for row in snapshot.board:
		if not row is Array or row.size() != 6:
			return false
		for layers in row:
			if not layers is Array or layers.size()>2: return false
			for color in layers:
				if not _is_integer(color) or int(color)<1 or int(color)>4: return false
	if not snapshot.get("pins") is Array: return false
	var initial := Rules.new_state(level)
	if _normalize_numbers(snapshot.pins) != initial.pins: return false
	for pin in snapshot.pins:
		if not snapshot.board[int(pin[1])][int(pin[0])].is_empty(): return false
	if not snapshot.get("remaining") is Dictionary or not snapshot.get("produced") is Array:
		return false
	if snapshot.remaining.size() != level.recipes.size():
		return false
	var expected: Array = []
	for recipe in level.recipes:
		var remaining = snapshot.remaining.get(str(recipe.id))
		if not _is_integer(remaining) or int(remaining) < 0 or int(remaining) > int(recipe.quantity):
			return false
		for index in range(int(recipe.quantity) - int(remaining)):
			expected.append(str(recipe.slots[index]))
	if expected.size() != snapshot.produced.size():
		return false
	var actual: Array = snapshot.produced.duplicate()
	for slot_id in actual:
		if not slot_id is String:
			return false
	expected.sort()
	actual.sort()
	return actual == expected

func _same_snapshot(a: Dictionary, b: Dictionary) -> bool:
	for key in ["level_id", "board", "pins", "remaining", "produced"]:
		if _normalize_numbers(a.get(key)) != _normalize_numbers(b.get(key)):
			return false
	return true

func _normalize_numbers(value: Variant) -> Variant:
	# JSON represents numbers as floats; the simulation uses integer cells and ids.
	if value is float and _is_integer(value):
		return int(value)
	if value is Array:
		var array: Array = []
		for element in value:
			array.append(_normalize_numbers(element))
		return array
	if value is Dictionary:
		var dictionary: Dictionary = {}
		for key in value:
			dictionary[key] = _normalize_numbers(value[key])
		return dictionary
	return value

func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value))

func _write_document(target: String, profile: Dictionary) -> bool:
	var payload := JSON.stringify(profile, "", true)
	var envelope := JSON.stringify({"payload": payload, "sha256": payload.sha256_text()}, "", true)
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(envelope)
	file.flush()
	var success := file.get_error() == OK
	file.close()
	return success

func _read_document(source: String) -> Dictionary:
	if not FileAccess.file_exists(source):
		return {}
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024:
		return {}
	var text := file.get_as_text()
	file.close()
	var bytes_key=text.sha256_text()
	if _read_cache.has(bytes_key): return _read_cache[bytes_key].duplicate(true)
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return {}
	var envelope: Dictionary = parser.data
	if not envelope.get("payload") is String or not envelope.get("sha256") is String:
		return {}
	if envelope.payload.sha256_text() != envelope.sha256:
		return {}
	if parser.parse(envelope.payload) != OK or not parser.data is Dictionary:
		return {}
	var result: Dictionary = parser.data
	if not _is_integer(result.get("schema_version")) or not result.get("settings") is Dictionary:
		return {}
	if not result.get("completed") is Array or not result.get("active") is Dictionary:
		return {}
	var normalized: Dictionary=_normalize_numbers(result)
	# Presentation volumes are real numbers, including 0.0 and 1.0. Preserve
	# their JSON numeric representation during read-back verification.
	for key in ["music_volume","sfx_volume"]:
		if result.settings.get(key) is float or result.settings.get(key) is int:
			normalized.settings[key]=float(result.settings[key])
	if _read_cache.size()>=8: _read_cache.erase(_read_cache.keys()[0])
	_read_cache[bytes_key]=normalized.duplicate(true)
	return normalized
