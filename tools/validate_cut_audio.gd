extends SceneTree
## Real cut, animation, sound bank and completion paths driven by a controlled session clock.
const CUES = ["press", "separate", "fall", "assembly"]

class ObservedSound extends FactorySound:
	var calls: Array = []
	func play(cue: String) -> void:
		calls.append(cue)
		super.play(cue)

var tick := 0
var level: Dictionary
var product: Dictionary
var game: FactoryGameScreen
var bank: ObservedSound
var session: FactorySession
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label, " at ", tick, " ms, calls=", bank.calls)

func setup() -> void:
	tick = 0
	bank = ObservedSound.new()
	root.add_child(bank)
	bank.configure({"sound":true,"music_volume":0.0,"haptics":false})
	session = FactorySession.new()
	session.now_provider = func(): return tick
	session.setup(level)
	game = FactoryGameScreen.new()
	game.session = session
	game.locale = FactoryLocale.new()
	game.sound = bank
	game.product_data = product
	root.add_child(game)

func close() -> void:
	game.free()
	bank.suspend(true)
	# Give the mixer time to retire this case's stopped playbacks.
	await create_timer(0.12).timeout
	bank.free()

func cut(index: int = 0, first_draw_delay: int = 0) -> void:
	var move: Dictionary = level.solution[index]
	var anchor := Vector2i(move.x, move.y)
	var before := session.state
	check(session.request_cut(move.recipe, anchor, move.rotation), "accepted cut")
	tick += first_draw_delay
	game.animate_cut(before, session.state, move.recipe, anchor, move.rotation)

func draw_at(ms: int, count: int) -> void:
	tick = ms
	game._process(0)
	game._process(0)
	check(bank.calls == CUES.slice(0, count), "expected ordered prefix of length %d" % count)

func completed_once() -> void:
	game.finish_presentation(true)
	game.finish_presentation(true)
	game._process(0)
	check(bank.calls == CUES, "exactly one sequence")
	for cue in CUES:
		check(bank.emitted.get(cue, 0) == 1, "real sound bank emitted " + cue)

func exercise() -> void:
	setup()
	cut()
	for point in [[0,0],[99,0],[160,2],[390,3],[649,3],[650,4]]:
		draw_at(point[0],point[1])
		session.release_animation(session.revision)
		check(session.busy == (tick < 650), "650 ms lock")
	completed_once()
	await close()

	setup()
	cut()
	for point in [[100,1],[159,1],[160,2],[389,2],[390,3],[650,4]]:
		draw_at(point[0],point[1])
	completed_once()
	await close()

	setup()
	cut()
	draw_at(700,4)
	completed_once()
	await close()

	setup()
	cut(0,700)
	check(bank.calls == CUES, "late first draw")
	completed_once()
	await close()

	for last_frame in [0,100,160,390]:
		setup()
		cut()
		tick = last_frame
		game._process(0)
		tick = 650
		game.finish_presentation(true)
		completed_once()
		await close()

	for why in ["abort","cancel","exit"]:
		setup()
		cut()
		draw_at(100,1)
		match why:
			"abort": game.finish_presentation(false)
			"cancel": game.cancel_interaction()
			"exit": root.remove_child(game)
		tick = 700
		game.finish_presentation(true)
		game._process(0)
		check(bank.calls == ["press"], "discard pending cues on " + why)
		if why != "exit":
			session.release_animation(session.revision)
			cut(1)
			tick += 700
			game._process(0)
			game.finish_presentation(true)
			check(bank.calls == ["press"] + CUES, "new cut starts independently")
		await close()

func run() -> void:
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	level = levels[115]
	for item in JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json")):
		if item.id == level.product: product = item
	for preferences in [{},{"reduced_motion":true},{"effects":"low"},{"reduced_motion":true,"effects":"low"}]:
		FactoryPalette.configure(preferences)
		await exercise()
		await process_frame
	# Let the audio thread release stopped voices before closing the engine.
	await create_timer(0.2).timeout
	print("CUT AUDIO: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
