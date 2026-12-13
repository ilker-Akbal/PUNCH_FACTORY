extends SceneTree
## Production mode transitions, actual witnessed cuts, and isolated profiles only.
const Modes = preload("res://scripts/core/mode_rules.gd")
const Generator = preload("res://scripts/core/order_generator.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Rules = preload("res://scripts/core/rules.gd")
const Store = preload("res://scripts/services/save_store.gd")
const Clock = preload("res://scripts/services/rush_clock.gd")
var levels: Array = []
var failures: Array[String] = []
var checks := 0
var serial := 0
var tick := 0
var last_event: Dictionary = {}
var validation_store: SaveStore
var economic_results: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	levels = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	validation_store = Store.new("res://build/test-data/mode-domain/unused.json")
	_access_and_isolation()
	_daily()
	_endless()
	_rush()
	_validation()
	_economy_simulation()
	var report := {"result":"PASS" if failures.is_empty() else "FAIL", "checks":checks, "failures":failures,
		"economy":economic_results, "scope":"FactoryModes, FactoryRules, FactoryEconomy and injected RushClock; no real player or device timing claims"}
	DirAccess.make_dir_recursive_absolute("res://build/test-results")
	var file := FileAccess.open("res://build/test-results/modes.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t",true))
	file.close()
	print("MODES RESULT: ",checks," checks; ",failures.size()," failures; economy ",economic_results)
	quit(0 if failures.is_empty() else 1)

func _profile(count: int = 30) -> Dictionary:
	var profile := validation_store.fresh_profile()
	for id in range(1,count+1): profile = Economy.completion(profile,id,levels).profile
	return profile

func _start(profile: Dictionary, mode: String, day: String = "2026-12-10", seed: String = "stable-test-seed", extra: Dictionary = {}) -> Dictionary:
	serial += 1
	var command := {"type":"start", "mode":mode, "run_id":"test-run-%d"%serial, "seed":seed, "day":day}
	command.merge(extra,true)
	return _apply(profile,command)

func _action(profile: Dictionary, mode: String, kind: String, extra: Dictionary = {}) -> Dictionary:
	var run: Dictionary = profile.modes[mode]
	var command := {"type":kind, "mode":mode, "run_id":run.run_id, "order_index":run.order_index}
	command.merge(extra,true)
	return _apply(profile,command)

func _apply(profile: Dictionary, command: Dictionary) -> Dictionary:
	var result := Modes.command(profile,command,levels)
	if not result.ok:
		_expect(false,"Command failed: %s / %s"%[str(command),str(result.error)])
		last_event = {}
		return profile
	last_event = result.event
	return result.profile

func _cut(profile: Dictionary, mode: String, move: Dictionary, remaining: int = 80000) -> Dictionary:
	var data := move.duplicate(true)
	if mode == "rush": data.remaining_ms = mini(remaining,int(profile.modes.rush.remaining_ms))
	return _action(profile,mode,"cut",data)

func _order(profile: Dictionary, mode: String, remaining: int = 80000) -> Dictionary:
	var run: Dictionary = profile.modes[mode]
	var moves: Array = run.level.solution.duplicate(true)
	var from: int = run.active.history.size()
	for index in range(from,moves.size()): profile = _cut(profile,mode,moves[index],remaining)
	return profile

func _daily_series(profile: Dictionary, day: String) -> Dictionary:
	profile = _start(profile,"daily",day)
	for _index in range(3): profile = _order(profile,"daily")
	return profile

func _valid(profile: Dictionary) -> bool:
	return Modes.validate(profile.modes,Callable(validation_store,"validate_active")).ok and Economy.validate(profile.economy,profile.completed,levels)

func _access_and_isolation() -> void:
	var locked := _profile(29)
	for mode in Modes.MODES:
		var result := Modes.command(locked,{"type":"start","mode":mode,"run_id":"locked","seed":"seed","day":"2026-12-10"},levels)
		_expect(not result.ok and result.error == "mode_locked" and result.profile == locked,"29 unique campaign completions lock " + mode)
	locked.completed.append(1)
	_expect(not Modes.unlocked(locked),"Duplicate completed IDs cannot satisfy 30 unique unlock requirement")
	var base := _profile()
	base.active = Rules.new_state(levels[30])
	var immutable := base.duplicate(true)
	var profile := _start(base,"daily")
	var frozen_daily: Dictionary = profile.modes.daily.duplicate(true)
	profile = _start(profile,"endless")
	profile = _start(profile,"rush")
	_expect(base == immutable,"Starting a mode never mutates the supplied profile")
	_expect(profile.active == base.active and profile.completed == base.completed and profile.unlocked == base.unlocked and profile.economy == base.economy,"Mode entries preserve campaign active state, unlocks and all economy fields")
	_expect(profile.modes.daily == frozen_daily and not profile.modes.endless.is_empty() and not profile.modes.rush.is_empty(),"Each mode retains its own independent active run")
	_expect(_valid(profile),"All three concurrent mode runs form a validated snapshot")
	var denied := Modes.command(profile,{"type":"start","mode":"daily","run_id":"replacement","seed":"seed","day":"2026-12-11"},levels)
	_expect(not denied.ok and denied.error == "active_run_exists","An old daily series requires explicit replacement instead of midnight deletion")
	profile = _start(profile,"daily","2026-12-11","seed",{"replace":true})
	_expect(profile.modes.daily.day == "2026-12-11" and profile.active == base.active,"Explicitly confirmed daily replacement changes only the daily run")

func _daily() -> void:
	_expect(Modes.utc_day(1796947199) == "2026-12-10" and Modes.utc_day(1796947200) == "2026-12-11","UTC day boundary is injectable and independent of local timezone")
	_expect(Modes.valid_day("2028-02-29") and not Modes.valid_day("2026-02-29") and not Modes.valid_day("2026-13-01"),"Day keys enforce calendar dates")
	var base := _profile()
	var profile := _start(base,"daily")
	var localized := base.duplicate(true)
	localized.settings.language = "en" if base.settings.language == "tr" else "tr"
	localized = _start(localized,"daily")
	_expect(profile.modes.daily.orders == localized.modes.daily.orders,"Same UTC day/content produces the same full orders in TR and EN profiles")
	var run: Dictionary = profile.modes.daily
	_expect(run.orders.size() == 3 and run.orders[0].difficulty_group == "easy" and run.orders[1].difficulty_group == "medium" and run.orders[2].difficulty_group == "advanced","Daily sequence contains three ordered difficulty groups")
	_expect(run.orders[0].template_id != run.orders[1].template_id and run.orders[0].template_id != run.orders[2].template_id and run.orders[1].template_id != run.orders[2].template_id,"Daily templates are distinct")
	var saved_level: Dictionary = run.level.duplicate(true)
	profile = _cut(profile,"daily",run.level.solution[0])
	profile = _action(profile,"daily","restart")
	_expect(profile.modes.daily.level == saved_level and profile.modes.daily.active == Rules.new_state(saved_level),"Daily restart keeps the exact frozen order")
	profile = _order(profile,"daily")
	_expect(profile.modes.daily.order_index == 2 and profile.economy.wallet == base.economy.wallet and last_event.coins == 0,"First daily order advances atomically and grants no currency")
	var past_undo := Modes.command(profile,{"type":"undo","mode":"daily","run_id":profile.modes.daily.run_id,"order_index":2},levels)
	_expect(not past_undo.ok and past_undo.error == "nothing_to_undo","Completed daily orders cannot be undone across order boundary")
	profile = _action(profile,"daily","pause")
	var frozen: Dictionary = profile.modes.daily.duplicate(true)
	profile = _action(profile,"daily","resume",{"day":"2026-12-11"})
	_expect(profile.modes.daily.orders == frozen.orders and profile.modes.daily.day == "2026-12-10","Resume after UTC midnight retains original day and every frozen starting order")
	profile = _order(profile,"daily")
	_expect(profile.economy.wallet == base.economy.wallet,"Second daily order also grants zero")
	profile = _order(profile,"daily")
	_expect(profile.modes.daily.status == "COMPLETE" and profile.economy.wallet == base.economy.wallet+100 and profile.economy.daily_rewarded_ids == ["daily:2026-12-10"],"Third order atomically completes original-day reward once")
	_expect(profile.completed == base.completed and profile.economy.collection == base.economy.collection and profile.economy.rooms == base.economy.rooms,"Daily completion does not unlock campaign, rooms or collection")
	_expect(_valid(profile),"Completed daily state and reward form a coherent profile")
	var reward_wallet: int = profile.economy.wallet
	profile = _start(profile,"daily","2026-12-10","seed",{"content_version":"0.4.0-modes.changed"})
	for _index in range(3): profile = _order(profile,"daily")
	_expect(profile.economy.wallet == reward_wallet and last_event.coins == 0 and profile.economy.daily_rewarded_ids.size() == 1,"Content version change and repeated completed day cannot duplicate reward")
	profile = _daily_series(profile,"2026-12-11")
	profile = _daily_series(profile,"2026-12-10")
	_expect(profile.economy.wallet == reward_wallet+100 and profile.economy.daily_rewarded_ids.size() == 2,"Rewinding an injected date never restores an already claimed reward")
	profile = _start(profile,"daily","2026-12-12")
	for order: Dictionary in profile.modes.daily.orders: order.content_version = "pinned-older-content"
	profile.modes.daily.content_version = "pinned-older-content"
	profile.modes.daily.level = profile.modes.daily.orders[0].duplicate(true)
	_expect(_valid(profile),"Valid frozen starts are accepted independently of current content version")
	profile = _order(profile,"daily")
	_expect(profile.modes.daily.level.content_version == "pinned-older-content","Next daily order comes from saved series rather than current generator content")

func _endless() -> void:
	var base := _profile()
	var profile := _start(base,"endless")
	var first: Dictionary = profile.modes.endless.duplicate(true)
	profile = _action(profile,"endless","hint",{"status":"UNKNOWN"})
	profile = _action(profile,"endless","hint",{"status":"UNSOLVABLE"})
	_expect(not profile.modes.endless.assisted and not profile.modes.endless.order_assisted,"Unknown or unsolvable hint results do not count as shown help")
	profile = _order(profile,"endless")
	_expect(profile.modes.endless.total_completed == 1 and profile.modes.endless.clean_streak == 1 and profile.modes.endless.best_clean == 1,"Clean order increments total and clean streak once")
	var duplicate := Modes.command(profile,{"type":"cut","mode":"endless","run_id":first.run_id,"order_index":1,"recipe":first.level.solution[0].recipe,"x":0,"y":0,"rotation":0},levels)
	_expect(not duplicate.ok and duplicate.error == "stale_command" and duplicate.profile == profile,"Previous order callbacks cannot complete or cut the new order")
	profile = _action(profile,"endless","hint",{"status":"SOLVED"})
	profile = _action(profile,"endless","pause")
	profile = _action(profile,"endless","resume")
	_expect(profile.modes.endless.order_assisted and profile.modes.endless.assisted,"A shown solved hint remains assisted through pause/resume")
	profile = _order(profile,"endless")
	_expect(profile.modes.endless.total_completed == 2 and profile.modes.endless.clean_streak == 0 and profile.modes.endless.best_clean == 1 and not profile.modes.endless.order_assisted,"Assisted completion increases total, resets clean streak, and starts next order unassisted")
	var level: Dictionary = profile.modes.endless.level.duplicate(true)
	profile = _cut(profile,"endless",level.solution[0])
	profile = _action(profile,"endless","undo")
	_expect(profile.modes.endless.order_assisted and profile.modes.endless.active == Rules.new_state(level),"Applied undo restores puzzle only and leaves sticky help marking")
	profile = _action(profile,"endless","restart")
	_expect(profile.modes.endless.level == level and profile.modes.endless.order_index == 3 and profile.modes.endless.order_assisted,"Restart keeps same order/index and assisted flag")
	profile = _order(profile,"endless")
	for _index in range(14): profile = _order(profile,"endless")
	_expect(profile.modes.endless.total_completed == 17 and profile.modes.endless.order_index == 18 and profile.modes.endless.clean_streak == 14 and profile.modes.endless.best_clean == 14,"Long run progresses through early, medium and later groups without counter rollback")
	_expect(profile.modes.endless.template_history.size() <= Modes.HISTORY_LIMIT and profile.modes.endless.template_history.back() == profile.modes.endless.level.template_id,"Anti-repeat history is bounded and persisted with current template")
	profile = _action(profile,"endless","pause")
	var frozen: Dictionary = profile.modes.endless.duplicate(true)
	profile = _action(profile,"endless","resume")
	_expect(profile.modes.endless.level == frozen.level and profile.modes.endless.active == frozen.active and profile.modes.endless.seed == frozen.seed,"Endless resume preserves actual start data, partial state and seed")
	profile = _action(profile,"endless","finish")
	var record: Dictionary = profile.modes.records[Generator.RULES_VERSION].duplicate(true)
	_expect(profile.modes.endless.status == "FINISHED" and record.endless_total == 17 and record.endless_clean == 14,"Finish stores max total and clean-streak records under rules version")
	profile = _action(profile,"endless","finish")
	profile = _start(profile,"endless","2026-12-10","new-seed")
	_expect(profile.modes.endless.total_completed == 0 and profile.modes.records[Generator.RULES_VERSION] == record,"Repeated result presentation and new series preserve records without additive totals")
	_expect(profile.economy == base.economy and profile.completed == base.completed and _valid(profile),"Endless entire lifecycle grants no coins/collection/campaign progress")

func _rush() -> void:
	var base := _profile()
	var profile := _start(base,"rush")
	_expect(profile.modes.rush.remaining_ms == 90000 and profile.modes.rush.score == 0,"Rush starts with 90 seconds and independent zero score")
	var level: Dictionary = profile.modes.rush.level.duplicate(true)
	profile = _cut(profile,"rush",level.solution[0],89000)
	_expect(profile.modes.rush.score == 0,"A partial Rush product awards zero score")
	profile = _action(profile,"rush","undo",{"remaining_ms":88000})
	profile = _action(profile,"rush","restart",{"remaining_ms":87000})
	_expect(profile.modes.rush.remaining_ms == 87000 and profile.modes.rush.assisted and profile.modes.rush.level == level,"Undo/restart never restore time or reroll and mark entire run assisted")
	profile = _action(profile,"rush","pause",{"remaining_ms":86000})
	var paused: Dictionary = profile.duplicate(true)
	var paused_cut := Modes.command(profile,{"type":"cut","mode":"rush","run_id":profile.modes.rush.run_id,"order_index":1,"remaining_ms":86000,"recipe":level.solution[0].recipe,"x":level.solution[0].x,"y":level.solution[0].y,"rotation":level.solution[0].rotation},levels)
	_expect(not paused_cut.ok and paused_cut.error == "run_paused","Paused run refuses logical moves")
	_expect(Modes.interrupt_active(paused) == paused,"Clean paused process restart remains resumable with exact saved remainder")
	profile = _action(profile,"rush","resume")
	profile = _order(profile,"rush",85000)
	_expect(profile.modes.rush.score == 100 and profile.modes.rush.credited_order_ids == [str(profile.modes.rush.run_id)+":1"],"A complete product grants exactly100 for run/order credit identity")
	var live := profile.duplicate(true)
	var interrupted := Modes.interrupt_active(profile)
	_expect(profile == live and interrupted.modes.rush.status == "INTERRUPTED" and interrupted.modes.rush.remaining_ms == 0 and interrupted.modes.rush.score == 100,"Unclean active restart closes a copy using only durable score, with no old time restore")
	_expect(interrupted.modes.records[Generator.RULES_VERSION].rush_best == 100 and interrupted.modes.records[Generator.RULES_VERSION].rush_unassisted == 0,"Assisted interrupted run updates overall score only")
	var seed: String = interrupted.modes.rush.seed
	profile = _start(interrupted,"rush","2026-12-10",seed)
	_expect(profile.modes.rush.level == level and profile.modes.rush.run_id != live.modes.rush.run_id and profile.modes.rush.score == 0 and profile.modes.rush.remaining_ms == 90000,"Retry uses identical seed/first order with new run identity and reset time/score")
	profile = _order(profile,"rush",100)
	_expect(profile.modes.records[Generator.RULES_VERSION].rush_unassisted == 0,"Unassisted record waits for entire run to finish")
	profile = _action(profile,"rush","hint",{"status":"SOLVED","remaining_ms":90})
	profile = _action(profile,"rush","expire",{"remaining_ms":0})
	_expect(profile.modes.records[Generator.RULES_VERSION].rush_unassisted == 0 and profile.modes.rush.status == "FINISHED","Later hint disqualifies whole run from unassisted record")
	profile = _start(profile,"rush","2026-12-10",seed)
	var moves: Array = profile.modes.rush.level.solution.duplicate(true)
	for index in range(moves.size()-1): profile = _cut(profile,"rush",moves[index],1)
	tick = 0
	var clock := Clock.new()
	clock.configure(1, Callable(self,"_now"))
	clock.start()
	var accepted := clock.checkpoint()
	_expect(clock.can_cut() and accepted == 1,"Clock accepts final logical cut with one millisecond left")
	tick = 500 # Rendering finishes after deadline; acceptance remains the authority.
	profile = _cut(profile,"rush",moves.back(),accepted)
	_expect(profile.modes.rush.score == 100 and clock.checkpoint() == 0,"Final product accepted before zero scores despite later animation deadline")
	profile = _action(profile,"rush","expire",{"remaining_ms":0})
	var terminal: Dictionary = profile.duplicate(true)
	profile = _action(profile,"rush","expire",{"remaining_ms":0})
	_expect(profile == terminal and profile.modes.records[Generator.RULES_VERSION].rush_unassisted == 100,"Repeated expiration is idempotent and unassisted finished record is retained")
	profile = _start(profile,"rush","2026-12-10",seed)
	var move: Dictionary = profile.modes.rush.level.solution[0].duplicate(true)
	move.merge({"type":"cut","mode":"rush","run_id":profile.modes.rush.run_id,"order_index":1,"remaining_ms":0},true)
	var late := Modes.command(profile,move,levels)
	_expect(not late.ok and late.error == "timer_expired" and late.profile == profile,"Cut accepted at zero or after deadline is rejected without score/state mutation")
	var added := Modes.command(profile,{"type":"checkpoint","mode":"rush","run_id":profile.modes.rush.run_id,"order_index":1,"remaining_ms":90001},levels)
	_expect(not added.ok and added.error == "invalid_remaining_time","Checkpoint cannot increase persisted Rush time")
	_expect(profile.economy == base.economy and profile.completed == base.completed and _valid(profile),"Rush score and mode records remain separate from all campaign/economy entitlements")

func _validation() -> void:
	var profile := _start(_profile(),"endless")
	var corrupt := profile.duplicate(true)
	corrupt.modes.endless.level.board = [[1]]
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Malformed frozen board is rejected before Rules replay")
	corrupt = profile.duplicate(true)
	corrupt.modes.endless.active.remaining[corrupt.modes.endless.level.recipes[0].id] = 0
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Unwitnessed partial active state is rejected")
	corrupt = profile.duplicate(true)
	corrupt.modes.endless.order_index = 2
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Order index/counter/start-data mismatch is rejected as whole snapshot")
	corrupt = profile.duplicate(true)
	corrupt.modes.endless.seed = "different-seed"
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Run seed must agree with its frozen generated starting order")
	corrupt = _start(_profile(),"daily")
	corrupt.modes.daily.orders[1].erase("mode")
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Missing generated metadata in a later daily order rejects safely")
	corrupt = _start(_profile(),"daily")
	corrupt.modes.daily.orders[1].generation_seed = "wrong-day"
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Every frozen daily order is bound to the original day seed")
	corrupt = _start(_profile(),"rush")
	corrupt.modes.rush.level.allowed_modes = ["daily", "endless"]
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Saved Rush order must explicitly allow the Rush mode")
	corrupt = profile.duplicate(true)
	corrupt.modes.records[Generator.RULES_VERSION].rush_unassisted = 100
	_expect(not Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Unassisted record cannot exceed overall score record")
	corrupt = profile.duplicate(true)
	corrupt.modes.records["old-rules-version"] = {"endless_total":50,"endless_clean":7,"rush_best":600,"rush_unassisted":200}
	_expect(Modes.validate(corrupt.modes,Callable(validation_store,"validate_active")).ok,"Historical rules-version records coexist without being recomputed")
	var retained := _start(_profile(),"rush","2026-12-10","retry-seed",{"content_version":"retained-content-version"})
	var retained_level: Dictionary = retained.modes.rush.level.duplicate(true)
	retained = _action(retained,"rush","finish")
	retained = _start(retained,"rush","2026-12-10","retry-seed",{"content_version":"retained-content-version"})
	_expect(retained.modes.rush.level == retained_level and retained.modes.rush.content_version == "retained-content-version" and _valid(retained),"Retry can explicitly preserve the prior content version and deterministic seeded first order")

func _economy_simulation() -> void:
	var profile := _profile(150)
	var campaign_collection: Array = profile.economy.collection.duplicate()
	_expect(profile.economy.wallet == 15000,"Actual150 campaign completion transactions yield15000 coins")
	for date in range(1,8): profile = _daily_series(profile,"2026-11-%02d"%date)
	economic_results["campaign_plus_7_days"] = profile.economy.wallet
	_expect(profile.economy.wallet == 15700,"Seven distinct fully played daily series bring earned coins to15700")
	for room: Dictionary in Economy.catalog().rooms:
		if room.id == "assembly": continue
		var unlock := Economy.command(profile,{"type":"unlock_room","room_id":room.id},levels)
		_expect(unlock.ok,"Simulation unlocks actual paid room " + str(room.id))
		profile = unlock.profile
	for item: Dictionary in Economy.catalog().items:
		for tier in range(1,item.prices.size()+1):
			var purchase := Economy.command(profile,{"type":"purchase","item_id":item.id,"target_tier":tier},levels)
			if not purchase.ok: _expect(false,"Simulation catalog purchase failed " + str(item.id))
			profile = purchase.profile
	economic_results["catalog_spent"] = 15700 - int(profile.economy.wallet)
	economic_results["after_catalog_7_days"] = profile.economy.wallet
	_expect(profile.economy.wallet == 2200,"Actual13500 catalog purchases after7 daily days leave2200 coins")
	for date in range(8,31): profile = _daily_series(profile,"2026-11-%02d"%date)
	economic_results["campaign_plus_30_days"] = int(profile.economy.wallet) + 13500
	economic_results["after_catalog_30_days"] = profile.economy.wallet
	_expect(profile.economy.wallet == 4500 and profile.economy.daily_rewarded_ids.size() == 30,"Thirty distinct daily completions earn18000 and leave4500 after same catalog")
	profile = _daily_series(profile,"2026-11-01")
	profile = _start(profile,"endless")
	profile = _order(profile,"endless")
	profile = _action(profile,"endless","finish")
	profile = _start(profile,"rush")
	profile = _order(profile,"rush")
	profile = _action(profile,"rush","finish",{"remaining_ms":79000})
	_expect(profile.economy.wallet == 4500 and profile.economy.collection == campaign_collection and profile.completed.size() == 150 and _valid(profile),"Repeated daily date, Endless and Rush add no extra coins or campaign/collection entitlements")

func _now() -> int:
	return tick

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
