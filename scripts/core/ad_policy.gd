class_name AdPolicy
extends RefCounted
## Pure decisions. No SDK, wallet, network, time source or persisted state here.
## The caller supplies a trusted context for the current profile and screen.
## Commit advance().state with campaign completion, then consume the transient
## trigger on that result screen only. Never queue or reload the trigger.

const STEP := 3
const INTERSTITIAL_GAP := 60
const GAP := 120
const DAILY := 6
const LIMITS := {"coins":1, "diamond":1, "hint":1, "undo":2, "daily_bonus":1}
const BANNER := ["home", "levels", "collection"]

static func _flag(c: Dictionary, key: String, expected: bool = true) -> bool:
	return c.get(key) is bool and c[key] == expected

static func _label(c: Dictionary, key: String) -> String:
	return c[key] if c.get(key) is String else ""

static func _eligible(c: Dictionary) -> bool:
	for key in ["age_checked", "territory_ok", "consent_checked", "can_request",
		"policy_enabled", "online", "foreground", "clear_screen", "config_ok"]:
		if not _flag(c, key):
			return false
	return _label(c, "audience") == "adult" and _label(c, "platform") in ["ios", "android"]

static func can_request(c: Dictionary) -> bool:
	return _eligible(c)

static func banner(c: Dictionary) -> bool:
	return _eligible(c) and _label(c, "screen") in BANNER and _flag(c, "safe_slot") \
		and _flag(c, "no_fullscreen")

static func _ready(c: Dictionary) -> bool:
	var now = c.get("now_s")
	var after = c.get("next_fullscreen_s")
	return _eligible(c) and _flag(c, "loaded") and _flag(c, "no_fullscreen") \
		and now is int and after is int and after >= 0 and now > 0 and now >= after

static func initial(completed_ids: Array) -> Dictionary:
	# Hydration from previously validated campaign data, never retroactive.
	var seen := {}
	for n in completed_ids:
		if n is int and n >= 1 and n <= 300:
			seen[str(n)] = true
	return {"seen":seen, "count":0, "cadence":3, "until":0}

static func advance(state: Dictionary, mode: String, level: int, first_clear: bool) -> Dictionary:
	var result := {"state":state, "trigger":false}
	if mode != "campaign" or level < 1 or level > 300 or not first_clear:
		return result
	if state.seen.has(str(level)):
		return result
	var updated := state.duplicate(true)
	updated.seen[str(level)] = true
	updated.count = int(updated.count) + 1
	result.state = updated
	result.trigger = updated.count % STEP == 0
	return result

static func interstitial(c: Dictionary, trigger: bool) -> bool:
	return trigger and _ready(c) and _label(c, "screen") == "campaign_result" \
		and _label(c, "transition") == "continue" and _flag(c, "result_saved") \
		and _flag(c, "has_next") and _flag(c, "tutorial", false)

static func offer(c: Dictionary, slot: String, quota: Dictionary) -> Dictionary:
	# The authoritative day, used counts (including reservations) and clock
	# are supplied by the server. A closed offer cannot launch a video.
	var blocked := {"left":0, "show":false, "wait_s":0}
	if not LIMITS.has(slot) or not _eligible(c) or not _flag(c, "identity_ok"):
		return blocked
	if slot == "daily_bonus":
		if _label(c, "screen") != "daily_result" or not _flag(c, "earned_day_eligible"):
			return blocked
	elif _label(c, "screen") != "shop":
		return blocked
	var now = c.get("now_s")
	var after = c.get("next_fullscreen_s")
	if not now is int or not after is int or now <= 0 or after < 0:
		return blocked
	if not _flag(quota, "valid") or not quota.get("utc_day") is int or quota.get("utc_day") != floori(now / 86400.0):
		return blocked
	if not quota.get("used") is Dictionary or quota.used.size() != LIMITS.size():
		return blocked
	var used := 0
	for key in LIMITS:
		var count = quota.used.get(key)
		if not count is int or count < 0 or count > LIMITS[key]:
			return blocked
		used += count
	var left := mini(DAILY - used, int(LIMITS[slot]) - int(quota.used[slot]))
	if left <= 0:
		return blocked
	return {"left":left, "show":_ready(c), "wait_s":maxi(0, after - now)}

static func valid(state,completed:Array)->bool:
	if not state is Dictionary or not state.get("count") is int or state.count<0 or state.count>completed.size():return false
	if state.size()!=2 and (state.size()!=4 or state.get("cadence")!=STEP or not state.get("until") is int or state.until<0):return false
	return state.get("seen")==initial(completed).seen

static func territory(config:Dictionary,os:String,version:int,region:String)->bool:
	# Native age signals require a reviewed market, platform and minimum OS.
	# Missing rules, unverified signals or a withdrawn consent fail closed.
	var rule=config.get("markets",{}).get(region,{})
	if not region.length()==2 or not rule is Dictionary or not rule.get(os) is Dictionary:return false
	var r=rule[os]
	return r.get("approved")==true and version>=int(r.get("min_version",999)) and r.get("age_signal")=="not_required"
