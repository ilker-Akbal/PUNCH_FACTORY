extends SceneTree
var failures: Array=[]
var records: Array=[]

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var locale=FactoryLocale.new()
	var levels: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/levels.json"))
	var products: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/products.json"))
	var sound=FactorySound.new()
	root.add_child(sound)
	sound.configure({"sound":false,"haptics":false})
	for language in ["tr","en"]:
		locale.language=language
		for large in [false,true]:
			FactoryPalette.configure({"text_size":"large" if large else "normal"})
			for level in levels:
				var session=FactorySession.new()
				session.setup(level)
				var game=FactoryGameScreen.new()
				game.session=session
				game.locale=locale
				game.sound=sound
				game.balance_query=func(): return 100
				for product in products:
					if product.id==level.product: game.product_data=product
				root.add_child(game)
				await process_frame
				await process_frame
				if int(level.id)==1:
					if game.diamond_label.size.y>76 or game.diamond_label.text!="100": failures.append({"language":language,"large":large,"wallet_caption_fits":false})
					for button in [game.hint_button,game.undo_button,game.rotate_button,game.pause_button]:
						if button.caption_label.get_minimum_size().y>button.size.y+1:
							failures.append({"language":language,"large":large,"caption":button.caption,"helper_caption_fits":false})
				var limit=game.board_view.position.y-8
				var bottom=game.status_label.position.y+game.status_label.size.y
				if bottom>limit: failures.append({"level":level.id,"language":language,"large":large,"bottom":bottom,"limit":limit})
				if int(level.id)==116:
					for key in ["stuck","invalid","ready","valid_preview","invalid_preview","cutting","hint_searching","hint_ready","hint_unsolvable","hint_unknown","pin_collision"]:
						game.status_label.text=locale.text(key)
						game.status_label.size=Vector2(636,88)
						await process_frame
						await process_frame
						bottom=game.status_label.position.y+game.status_label.size.y
						records.append({"key":key,"language":language,"large":large,"bottom":bottom,"limit":limit})
						if bottom>limit: failures.append(records.back())
				game.queue_free()
				await process_frame
	sound.queue_free()
	await process_frame
	var file=FileAccess.open("res://build/test-results/game-text.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels":200,"configurations":4,"status_cases":records,"failures":failures},"\t"))
	print("PASS: TR/EN normal/large initial 200 levels and all status strings" if failures.is_empty() else "FAIL: "+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
