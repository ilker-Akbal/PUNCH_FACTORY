extends Node
## Included only in the simulator export, never in the device PCK.
var app
var checks: Array = []
var sequence = 0
var failed = false
var language = ""
var service_events: Array = []
var probes = {}
var audience = ""
var hint_attempts: Array = []
const STATUS = "user://pf-ios-check.json"
const ACK = "user://pf-ios-next.txt"

func _ready() -> void:
	call_deferred("run")

func service_event(encoded: String) -> void:
	var data = JSON.parse_string(encoded)
	if data is Dictionary and data.get("kind")=="privacy_probe":
		var counters={}
		for k in data.calls:
			if data.calls[k] is float or data.calls[k] is int:
				counters[k]=0 if data.calls[k]==0 else 1
		probes[data.step]=counters
	if data is Dictionary and data.get("kind") in ["store", "consent", "ads", "ad"]:
		# Record availability only, never receipts, identifiers or SDK payloads.
		service_events.append([data.kind, data.get("status", "unknown")])

func status(step: String) -> void:
	var e=app.profile.economy
	var journal=[]
	for op in e.production.operations:
		journal.append([op.kind,op.cost,op.made,op.used])
	var obsolete=[]
	for button in app.page.find_children("*","FactoryButton",true,false):
		if button.visible and button.caption.strip_edges().to_lower() in ["bilgi","info","more","i","rehber","guide"]:
			obsolete.append(button.caption)
	sequence += 1
	var file = FileAccess.open(STATUS, FileAccess.WRITE)
	file.store_string(JSON.stringify({"step":step,"sequence":sequence,"language":language,
		"checks":checks,"failed":failed,"screen":app.current_screen,
		"coins":e.wallet,"schema":app.profile.schema_version,"completed":app.profile.completed.size(),
		"trial":FactoryProduction.stock(e,"trial"),"rescue":FactoryProduction.stock(e,"rescue"),
		"journal":journal,"belt":FactoryProduction.belt(e.owned),"obsolete":obsolete,
		"large":app.profile.settings.text_size=="large","level":app.profile.active.get("level_id",0),
		"diamonds":app.profile.assists.wallet,"music":app.sound.music.playing,
		"store":app.mobile.store_status,"query":app.mobile.query_result,
		"store_prices":app.mobile.prices,"store_callbacks":app.mobile.store_queries,"ads":app.mobile.ad_status,"events":service_events,
		"audience":app.profile.audience.group,"probes":probes,
		"hint_attempts":hint_attempts,
		"renderer":RenderingServer.get_current_rendering_method(),
		"audio_driver":AudioServer.get_driver_name(),"version":Engine.get_version_info().string}))
	file.close()

func check(label: String, ok: bool) -> void:
	checks.append({"name":label,"passed":ok})
	if not ok:
		failed = true
		status("failed")
		push_error("PF iOS validation failed: " + label)

func check_safe_area() -> void:
	if OS.get_name()!="iOS":return
	var physical=Vector2(DisplayServer.screen_get_size())
	var area=DisplayServer.get_display_safe_area()
	check("reported safe area",physical.x>0 and physical.y>0 and area.size.x>0 and area.size.y>0)
	if failed:return
	var ratio=app.size/physical
	var safe=Rect2(Vector2(area.position)*ratio,Vector2(area.size)*ratio)
	var slot=app.mobile.privacy.banner_height
	safe.size.y-=slot
	var content=Rect2(app.canvas.position,Vector2(720,1280)*app.canvas.scale)
	check("safe canvas "+app.current_screen,safe.grow(1.0).encloses(content))
	check("no banner above board",slot==0 or app.current_screen in AdPolicy.BANNER)

func quiet(step: String) -> void:
	check_safe_area()
	check("protected profile "+step,not app.mobile.sdk_started and not app.mobile.privacy.started and not app.mobile.privacy.consent and not app.mobile.privacy.can_offer())
	if OS.get_name()!="iOS" or failed:return
	app.mobile.privacy.native_call("privacy_probe",{"step":step})
	var deadline=Time.get_ticks_msec()+8000
	while not probes.has(step) and Time.get_ticks_msec()<deadline:await get_tree().process_frame
	check("no SDK starts or requests "+step,probes.get(step,{})=={"consent":0,"adRequest":0,"adsStart":0,"authStart":0})
	for entry in service_events:check("no unexpected callback "+step,entry[0]=="store")

# Simulate an old opt-out save without offering it as a fourth UI action.
# On relaunch the same profile must still be on the age screen.
func legacy_age_session() -> void:
	var first=app.profile.audience.group=="unset"
	check("age prompt before play",app.current_screen=="age")
	if first:
		await quiet("undecided")
		if failed:return
		var legacy=app.profile.duplicate(true)
		legacy.audience.group="unknown"
		legacy.settings.merge({"text_size":"large","high_contrast":true,"reduced_motion":true},true)
		check("save legacy age fixture",app._commit_profile(legacy))
		app._apply_settings()
		app.show_home()
	check("legacy still undecided",app.current_screen=="age" and app.profile.audience.group=="unknown")
	var buttons=app.page.find_children("*","FactoryButton",true,false)
	check("three age groups",buttons.size()==3)
	for button in buttons:
		check("neutral choice",not button.primary and not button.disabled)
	await quiet("required")
	if failed:return
	app.mobile.privacy.choose("unknown")
	app.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check("no skip",app.current_screen=="age" and not app.mobile.privacy.allow_purchase())
	await quiet("blocked")
	app.notification(NOTIFICATION_APPLICATION_PAUSED)
	await quiet("paused")
	app.notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().create_timer(0.9).timeout
	check("no resume bypass",app.current_screen=="age" and app.profile.audience.group=="unknown")
	await quiet("resumed")
	if not failed:status("protected_first" if first else "protected_reopen")

func private_session() -> void:
	var first=app.current_screen=="age"
	if first:
		await quiet("undecided")
		if failed:return
		app.mobile.privacy.choose(audience)
	check("private choice",app.current_screen=="home" and app.profile.audience.group==audience)
	await quiet("home")
	if failed:return
	var large=app.profile.duplicate(true)
	large.settings.merge({"text_size":"large","high_contrast":true,"reduced_motion":true},true)
	check("save accessibility",app._commit_profile(large))
	app._apply_settings()
	app.show_shop()
	check("shop gated",app.current_screen=="choices")
	await quiet("store")
	app.show_home()
	app.notification(NOTIFICATION_APPLICATION_PAUSED)
	await get_tree().create_timer(0.25).timeout
	await quiet("paused")
	app.notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().create_timer(0.9).timeout
	await quiet("resumed")
	if failed:return
	app.start_level(1)
	check("free play",app.current_screen=="game")
	await quiet("game")
	if not failed:status("protected_first" if first else "protected_reopen")

func capture(step: String) -> void:
	await get_tree().create_timer(0.55).timeout
	check_safe_area()
	if failed:return
	status(step)
	while not failed:
		if FileAccess.file_exists(ACK) and FileAccess.get_file_as_string(ACK).strip_edges() == str(sequence):
			break
		await get_tree().create_timer(0.15).timeout

func cut(move: Dictionary) -> void:
	var game = app.game
	for index in range(game.cards.size()):
		if game.cards[index].recipe.id == move.recipe:
			game.select_card(index)
	game.rotations[move.recipe] = int(move.rotation)
	var rev = app.session.revision
	game._request(Vector2i(move.x, move.y))
	check("cut committed", app.session.revision != rev and not app.save_failed)
	if not app.session.closed:
		var index=0
		for i in game.cards.size():
			if game.cards[i].recipe.id==move.recipe: index=i
		for offset in game.cards.size():
			var next=(index+offset)%game.cards.size()
			if app.session.state.remaining[game.cards[next].recipe.id]>0:
				check("automatic selection",game.selected_index==next)
				break
	await get_tree().create_timer(0.82).timeout
	check("action unlocked", not app.session.busy)

func record_hint(answer: Dictionary, _revision: int, _key: String) -> void:
	hint_attempts.append({"status":answer.status, "reason":answer.reason,
		"elapsed_ms":answer.elapsed_ms, "active_ms":answer.active_ms, "expanded":answer.expanded})

func check_paid_hint() -> void:
	# A player can tap only after the new level is visible. Keep the production
	# time budget and record every result, including an explicitly unpaid timeout.
	await get_tree().process_frame
	await get_tree().process_frame
	var board := FactorySolver.state_key(app.session.state, app.session.level)
	app.game.hint_search.result_ready.connect(record_hint)
	for attempt in range(2):
		await get_tree().process_frame
		app.game.request_hint()
		for i in range(250):
			await get_tree().process_frame
			if not app.game.hint_search.busy: break
		check("hint search returned", not app.game.hint_search.busy and hint_attempts.size() == attempt + 1)
		if failed: return
		var answer: Dictionary = hint_attempts.back()
		if answer.status != "UNKNOWN" or answer.reason != "time_budget": break
		check("timeout kept board and balance", app.profile.assists.wallet == 9 and
			app.game.hinted_move.is_empty() and board == FactorySolver.state_key(app.session.state, app.session.level))
		if failed: return
	check("verified hint solution", hint_attempts.back().status == "SOLVED" and hint_attempts.back().reason == "verified")
	check("delivered hint costs two", not app.game.hinted_move.is_empty() and app.profile.assists.wallet == 7)

func extra_screens(original: Dictionary) -> void:
	# Isolate the city purchase and late levels from the first five real wins.
	# The earned balances and stock below go through production transactions.
	var p=original.duplicate(true)
	for n in range(2,300):
		p=FactoryEconomy.completion(p,n,app.levels).profile
		if n not in [15,34,40,80,200,299]: continue
		var snapshot=p.duplicate(true)
		snapshot.ad_progress=AdPolicy.initial(snapshot.completed)
		snapshot.settings.merge({"text_size":"large","high_contrast":true,"reduced_motion":true},true)
		check("late fixture "+str(n),app._commit_profile(snapshot))
		if failed: return
		app._apply_settings()
		if n==15:
			for balance in [1200,900,500,0]:
				var step=app.transactions.build_circuit(app.profile,CircuitBook.quote(app.profile.economy))
				check("single city step "+str(balance),step.ok and step.profile.economy.wallet==balance)
				if failed:return
				app.profile=step.profile
			app.show_factory()
			check("next world unpurchased",CircuitBook.count(app.profile.economy)==4 and CircuitBook.quote(app.profile.economy).step==4)
			var first=app.page.get_node("CircuitHub")
			first.select(0)
			check("night race track",first.index==0 and not first.map_open)
			await capture("night_track")
		elif n in [40,80]:
			app.start_level(n+1)
			check("practice "+str(n+1),app.current_screen=="practice")
			await capture("practice"+str(n+1))
		elif n==34:
			app.show_factory()
			var hub=app.page.get_node("CircuitHub")
			check("city quote without charge",hub.shown_offer.cost==300 and app.profile.economy.wallet==3400 and not hub.shown_button.disabled)
			await capture("city_quote")
			var offer=hub.shown_offer.duplicate(true)
			var ticket=hub.sequence
			hub.purchase(0,offer,ticket)
			hub.purchase(0,offer,ticket)
			check("single paid build",app.profile.economy.wallet==3100 and CircuitBook.count(app.profile.economy)==1)
			await capture("city_upgraded")
		else:
			app.start_level(n+1)
			check("play "+str(n+1),app.current_screen=="game" and app.session.level.id==n+1 and app.profile.unlocked==n+1)
			await capture("level"+str(n+1))
		app.show_home()

func run() -> void:
	while get_tree().current_scene == null:
		await get_tree().process_frame
	app = get_tree().current_scene
	language = app.profile.settings.language
	if OS.get_name() == "iOS" and app.mobile.native != null:
		app.mobile.native.mobile_event.connect(service_event, CONNECT_DEFERRED)
	audience=OS.get_environment("PF_IOS_AUDIENCE")
	if audience=="unknown":
		await legacy_age_session()
		return
	if audience in ["child","teen"]:
		await private_session()
		return
	if app.current_screen=="age":
		check("neutral start",app.profile.audience.group=="unset")
		await quiet("undecided")
		if failed:return
		app.mobile.privacy.choose("adult")
	await get_tree().create_timer(1.5).timeout
	check("home", app.current_screen == "home")
	check("renderer", RenderingServer.get_current_rendering_method() == "gl_compatibility")
	if OS.get_name() == "iOS":
		check("native bridge", app.mobile.native != null and app.mobile.native.get_class() == "PunchFactoryMobile")
		check("test unit", app.mobile.config.ios_rewarded_unit == "ca-app-pub-3940256099942544/1712485313")
		check("six pack identifiers",app.mobile.config.pack_ids.size()==6 and FactoryPacks.catalog().size()==6)
		check("legacy iOS product", app.mobile.config.product_id == "com.ilkerakbal.punchfactory.supporter_pack")
		check("iOS bundle", app.mobile.config.ios_bundle == "com.ilkerakbal.punchfactory")
		check("audio driver", AudioServer.get_driver_name() != "Dummy")
	check("sound bank", app.sound.voices.size() == 6 and app.sound.music.playing)
	if failed: return
	if FileAccess.file_exists("user://pf-ios-relaunch"):
		app.continue_game()
		await get_tree().create_timer(0.7).timeout
		check("paid hint persisted", app.current_screen == "game" and not app.game.hinted_move.is_empty())
		var wallet = int(app.profile.assists.wallet)
		check("persisted wallet", wallet == int(FileAccess.get_file_as_string("user://pf-ios-relaunch")))
		app.game.request_hint()
		check("free reopening", wallet == int(app.profile.assists.wallet))
		await capture("restored")
		status("complete")
		return
	check("fresh schema 7", app.profile.schema_version == 7 and app.profile.assists.wallet == 8)
	check("two corner balances",app.page.get_node("Coins").amount.text=="0" and app.page.get_node("Diamonds").amount.text=="8")
	await capture("home")
	app.start_level(1)
	check("tutorial", app.current_screen == "game" and app.game.status_label.text == app.t("tutorial1"))
	await capture("tutorial")
	for move in app.levels[0].solution:
		await cut(move)
	check("first win", app.current_screen == "result" and app.profile.economy.wallet == 100)
	check("sound played", int(app.sound.emitted.get("press",0)) > 0)
	await capture("result")
	app.show_factory()
	check("factory",app.current_screen=="factory" and app.profile.economy.wallet==100)
	await capture("factory")
	var hub=app.page.get_node("CircuitHub")
	hub.city()
	check("city free",hub.map_open and app.profile.economy.wallet==100)
	await capture("city")
	hub.select(0)
	check("locked quote",hub.shown_button.disabled and hub.shown_offer.cost==300 and app.profile.economy.wallet==100)
	await capture("factory_after")
	app.show_collection()
	check("collection",app.profile.economy.collection.has("robot") and app.page.find_children("*","ScrollContainer",true,false).is_empty())
	await capture("collection")
	app.show_shop()
	if OS.get_name()=="iOS":
		var deadline=Time.get_ticks_msec()+45000
		while app.mobile.store_queries==0 and Time.get_ticks_msec()<deadline:
			await get_tree().create_timer(.2).timeout
		check("StoreKit query completed",app.mobile.query_result in ["returned","failed"])
	var shop=app.page.get_child(0)
	if OS.get_name()=="iOS":
		check("sandbox service ready",app.mobile.config.accounts and app.mobile.config.apple_oauth and app.mobile.privacy.remote.available)
		check("catalog only",app.mobile.store_channel=="catalog" and not OS.has_feature("ios_sandbox_iap"))
	for currency in ["coins","diamonds"]:
		shop.select(currency)
		check(currency+" card count",shop.buttons.size()==3)
		for sku in shop.buttons:
			check(sku+" price guard",FactoryPacks.catalog()[sku].currency==currency and shop.buttons[sku].disabled and not app.mobile.can_buy(sku))
		await capture("shop_"+currency)
	shop.select("remove")
	var remove=shop.get_node("RemoveAds")
	check("separate permanent item in catalog",remove.disabled and not app.mobile.can_buy(app.mobile.REMOVE))
	await capture("shop_remove")
	# Simulator-only fixture for the reported level. Restore the test profile
	# before the separate earned-currency and cold-relaunch assertions.
	var original=app.profile.duplicate(true)
	var board_profile=original.duplicate(true)
	board_profile.economy.erase("circuits")
	for n in range(2,35): board_profile=FactoryEconomy.completion(board_profile,n,app.levels).profile
	CircuitBook.attach(board_profile.economy)
	board_profile.ad_progress=AdPolicy.initial(board_profile.completed)
	check("level 35 fixture",app._commit_profile(board_profile))
	app.start_level(35)
	check("press without auto targets",app.current_screen=="game" and app.session.level.id==35 and app.game.board_view.press_tier==0 and not "markers" in app.game.board_view and app.game.board_view.preview_cells.is_empty())
	await capture("level35")
	var practice=app.levels[34].solution[0]
	var before=app.profile.active.duplicate(true)
	app.game.request_trial()
	app.page.get_node("Checkout").get_child(0).get_child(-1).activated.emit()
	app.game._preview_trial(practice)
	check("tryout",app.profile.active==before and FactoryProduction.trial_paid(app.profile))
	await capture("trial")
	app.game.end_trial()
	for move in app.levels[34].trap_path: await cut(move)
	for i in 300:
		if app.assists.search and app.assists.search.status=="READY": break
		await get_tree().process_frame
	check("rescue proof",app.current_screen=="loss" and app.assists.search and app.assists.search.status=="READY" and app.assists.search.steps==2 and app.assists.search.cursor.produced.size()==1)
	if failed: return
	await capture("rescue")
	app.assists.rescue_button.activated.emit()
	app.page.get_node("Checkout").get_child(0).get_child(-1).activated.emit()
	check("rescue",app.current_screen=="game" and app.session.state.produced.size()==1)
	check("stock rescue only",FactoryProduction.stock(app.profile.economy,"rescue")==2 and app.profile.economy.wallet==3400)
	await capture("rescued")
	app.show_home()
	await extra_screens(original)
	if failed: return
	check("restore level 1 profile",app._commit_profile(original))
	app._apply_settings()
	app.show_home()
	if OS.get_name() == "iOS" and app.mobile.config.environment == "official_test_ads":
		# Exercise the native load path with the official unit. Swift enforces UMP.
		app.mobile.privacy.place(app.mobile.privacy.generation)
	# Reach level 6 through the game's own completion transactions.
	for id in range(2,6):
		app.start_level(id)
		for move in app.levels[id-1].solution:
			await cut(move)
		check("completed " + str(id), app.current_screen == "result")
	check("milestone", app.profile.assists.wallet == 10 and FactoryProduction.stock(app.profile.economy,"trial")==0)
	await capture("milestone")
	app.start_level(6)
	check("game diamond balance", app.game.diamond_label.text=="10")
	check("game controls",app.game.find_children("*","FactoryButton",true,false).size()==4 and not is_instance_valid(app.game.trial_button) and app.game.pause_button.accessibility_name==app.t("pause") and app.game.pause_button.icon=="pause" and not app.game.pause_button.caption_label.visible)
	await capture("puzzle")
	app.show_pause()
	check("compact pause",app.page.find_children("*","FactoryButton",true,false).size()==4)
	await capture("pause")
	app.show_game()
	for move in app.levels[5].trap_path:
		await cut(move)
	check("persisted loss", app.current_screen == "loss" and app.assists.failed())
	await capture("loss")
	check("undo costs one", app.assists.undo() and app.profile.assists.wallet == 9)
	app.restart_level()
	check("restart free", app.session.state.history.is_empty() and app.profile.assists.wallet == 9)
	app.start_level(5)
	await check_paid_hint()
	if failed: return
	check("updated HUD",app.game.diamond_label.text=="7")
	await capture("hint")
	var accessible=app.profile.duplicate(true)
	accessible.settings.merge({"text_size":"large","high_contrast":true,"reduced_motion":true},true)
	check("accessibility settings",app._commit_profile(accessible))
	app._apply_settings()
	app.show_home()
	await capture("accessible")
	var marker = FileAccess.open("user://pf-ios-relaunch", FileAccess.WRITE)
	marker.store_string(str(app.profile.assists.wallet))
	marker.close()
	status("relaunch")
