extends Node
## Included only in the simulator export, never in the device PCK.
var app
var checks: Array = []
var sequence = 0
var failed = false
var language = ""
var service_events: Array = []
var hint_attempts: Array = []
const STATUS = "user://pf-ios-check.json"
const ACK = "user://pf-ios-next.txt"

func _ready() -> void:
	call_deferred("run")

func service_event(encoded: String) -> void:
	var data = JSON.parse_string(encoded)
	if data is Dictionary and data.get("kind") in ["store", "consent", "ads", "ad"]:
		# Record availability only, never receipts, identifiers or SDK payloads.
		service_events.append([data.kind, data.get("status", "unknown")])

func status(step: String) -> void:
	sequence += 1
	var file = FileAccess.open(STATUS, FileAccess.WRITE)
	file.store_string(JSON.stringify({"step":step,"sequence":sequence,"language":language,
		"checks":checks,"failed":failed,"screen":app.current_screen,
		"diamonds":app.profile.assists.wallet,"music":app.sound.music.playing,
		"store":app.mobile.store_status,"query":app.mobile.query_result,
		"store_prices":app.mobile.prices,"store_callbacks":app.mobile.store_queries,"ads":app.mobile.ad_status,"events":service_events,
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

func capture(step: String) -> void:
	await get_tree().create_timer(0.55).timeout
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

func run() -> void:
	while get_tree().current_scene == null:
		await get_tree().process_frame
	app = get_tree().current_scene
	language = app.profile.settings.language
	if OS.get_name() == "iOS" and app.mobile.native != null:
		app.mobile.native.mobile_event.connect(service_event, CONNECT_DEFERRED)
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
	check("fresh schema 6", app.profile.schema_version == 6 and app.profile.assists.wallet == 8)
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
	check("direct upgrade preview",app.current_screen=="factory" and not app.page.get_child(0).purchase_button.disabled)
	app.show_factory_guide()
	check("guide", app.current_screen == "factory_guide")
	await capture("guide")
	var candidate = app.profile.duplicate(true)
	candidate.assists.factory_intro_seen = true
	check("save guide", app._commit_profile(candidate))
	app.show_factory()
	check("factory", app.current_screen == "factory")
	await capture("factory")
	var workshop=app.page.get_child(0)
	var purchase=workshop.purchase_button
	purchase.activated.emit()
	purchase.activated.emit()
	check("single committed upgrade",app.profile.economy.wallet==0 and app.profile.economy.owned.press==1)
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
	for currency in ["coins","diamonds"]:
		shop.select(currency)
		check(currency+" card count",shop.buttons.size()==3)
		for sku in shop.buttons:
			check(sku+" price guard",FactoryPacks.catalog()[sku].currency==currency and shop.buttons[sku].disabled==(not app.mobile.can_buy(sku)))
		await capture("shop_"+currency)
	# Simulator-only fixture for the reported level. Restore the test profile
	# before the separate earned-currency and cold-relaunch assertions.
	var original=app.profile.duplicate(true)
	var board_profile=original.duplicate(true)
	for n in range(2,35): board_profile=FactoryEconomy.completion(board_profile,n,app.levels).profile
	check("level 35 fixture",app._commit_profile(board_profile))
	app.start_level(35)
	check("press without auto targets",app.current_screen=="game" and app.session.level.id==35 and app.game.board_view.press_tier==1 and not "markers" in app.game.board_view and app.game.board_view.preview_cells.is_empty())
	await capture("level35")
	check("restore level 1 profile",app._commit_profile(original))
	app.show_home()
	if OS.get_name() == "iOS" and app.mobile.config.environment == "official_test_ads":
		# Exercise the native load path with the official unit. Swift enforces UMP.
		app.mobile.load_ad()
	# Reach level 6 through the game's own completion transactions.
	for id in range(2,6):
		app.start_level(id)
		for move in app.levels[id-1].solution:
			await cut(move)
		check("completed " + str(id), app.current_screen == "result")
	check("milestone", app.profile.assists.wallet == 10)
	app.start_level(6)
	check("game diamond balance", app.game.diamond_label.text=="10")
	check("game controls",app.game.find_children("*","FactoryButton",true,false).size()==4)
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
