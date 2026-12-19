extends SceneTree
## Fault injection at the native boundary only. No StoreKit/Play credentials.
class FaultStore extends SaveStore:
	var fail=false
	var mirror_fail=false
	func _replace_primary(temp: String) -> Error:
		return ERR_CANT_CREATE if fail else super._replace_primary(temp)
	func confirm_delivery(profile: Dictionary) -> bool:
		return not mirror_fail and super.confirm_delivery(profile)

class Provider extends RefCounted:
	var finishes=[]
	var orders=[]
	func purchase(sku: String) -> void: orders.append(sku)
	func finish(id: String) -> void: finishes.append(id)
	func reconcile() -> void: pass

var app
var provider=Provider.new()
var path: String
var failures=[]
var checks=0
var tick=4000
const C=preload("res://scripts/core/purchases.gd")
const E=preload("res://scripts/core/economy.gd")

func _initialize() -> void: call_deferred("run")

func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("FAIL: ",label)

func launch() -> void:
	app=load("res://scenes/main.tscn").instantiate()
	app.store=FaultStore.new(path)
	root.add_child(app)
	app.set_process(false)
	app.session.now_provider=func(): return tick
	app.assists.now_provider=func(): return tick
	app.mobile.native=provider
	# configure_ios_export.py supplies this verified ID to the actual iOS build.
	app.mobile.config.ios_bundle=C.BUNDLE

func event(kind: String,status: String,fields: Dictionary={}) -> void:
	app.mobile._native_event(JSON.stringify(fields.merged({"kind":kind,"status":status})))

func purchase(sku: String,id: int,platform: String="ios") -> Dictionary:
	return {"kind":"consumable","platform":platform,"product":sku,"bundle":C.BUNDLE,
		"proof":"test-only","quantity":1,"id":str(id),"revoked":false}

func verify(r: Dictionary,requested: String="") -> void:
	event("receipt","verified",{"receipt":r,"requested":requested})

func run() -> void:
	path=OS.get_cache_dir().path_join("pf-packs-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()])
	launch()
	var old=app.store.fresh_profile()
	var legacy={"platform":"ios","id":"77","product":FactoryCommerce.product_id("ios"),
		"bundle":C.BUNDLE,"proof":"old-verified-test","revoked":false}
	old=FactoryCommerce.receipt(old,legacy).profile
	old=FactoryCommerce.equip(old,"assembly",true).profile
	expect(not old.commerce.has("purchases") and app._commit_profile(old),"Pre-IAP schema 6")
	app.profile=app.store.load_profile(app.levels)
	expect(FactoryCommerce.effective_look(app.profile,"assembly")=="pastel_workshop","Old cosmetic intact")
	app.show_shop()
	var shop=app.page.get_child(0)
	var sku=C.BUNDLE+".coins_500"
	var gems=C.BUNDLE+".diamonds_10"
	event("store","ready",{"prices":{},"query":"returned"})
	expect(app.mobile.prices.is_empty() and not app.mobile.can_buy(sku),"Empty first query cannot buy")
	app.mobile.refresh_store()
	expect(app.mobile.store_status=="loading" and app.mobile.prices.is_empty(),"Reconnection clears prices")
	var six={}
	for product in FactoryPacks.catalog():six[product]="€1,99"
	event("store","ready",{"prices":six,"query":"returned"})
	expect(app.mobile.prices.size()==6,"Six synthetic prices after reconnect")
	var prices={sku:"€1,99",legacy.product:"x"}
	event("store","ready",{"prices":prices})
	expect(app.mobile.prices.size()==1 and not shop.buttons[sku].disabled,"Only fetched SKU can be ordered")
	expect(shop.buttons[C.BUNDLE+".coins_1500"].disabled,"Missing price disabled")
	var start=app.profile.duplicate(true)
	for status in ["pending","cancelled","unverified","failed","interrupted","unavailable"]:
		app.mobile.purchase(sku)
		event("purchase",status,{"product":sku})
		expect(app.profile==start and not app.mobile.overlay and provider.finishes.is_empty(),"No grant "+status)
		if status=="pending": expect(shop.buttons[sku].disabled,"Pending double tap")
	var wrong=purchase(sku,101)
	event("receipt","unverified",{"receipt":wrong})
	verify(wrong,gems)
	verify(purchase(sku,77))
	for patch in [{"product":"other"},{"bundle":"other"},{"id":""},{"proof":""},{"quantity":2},{"kind":"legacy"},{"revoked":true},{"platform":"other"}]:
		verify(wrong.merged(patch,true))
	expect(app.profile==start and provider.finishes.is_empty(),"No unverified, mismatched or cross-kind credits")
	var id=200
	var coins=0
	var diamonds=8
	for currency in ["coins","diamonds"]:
		shop.select(currency)
		var amounts=[500,1500,4500] if currency=="coins" else [10,30,80]
		for amount in amounts:
			id+=1
			var product=C.BUNDLE+"."+currency+"_"+str(amount)
			event("store","ready",{"prices":{product:"€1,99"}})
			shop.buttons[product].activated.emit()
			expect(provider.orders.back()==product,"Correct product "+str(id))
			var r=purchase(product,id,"ios" if id%2==1 else "android")
			verify(r,product)
			if currency=="coins": coins+=amount
			else: diamonds+=amount
			var disk=SaveStore.new(path).load_profile(app.levels)
			expect(not provider.finishes.is_empty() and provider.finishes.back()==r.id and disk==app.profile,"Saved before settlement "+str(id))
			expect(disk.assists.wallet==diamonds and disk.economy.wallet==coins,"Both wallets "+str(id))
			expect(shop.get_node("Coins").amount.text==str(coins) and shop.get_node("Diamonds").amount.text==str(diamonds),"Live HUD")
			verify(r)
			expect(app.mobile.note=="already_processed" and app.profile==disk,"Duplicate "+str(id))
			var count=provider.finishes.size()
			verify(r.merged({"product":sku if currency=="diamonds" else gems},true))
			expect(provider.finishes.size()==count and app.profile==disk,"Wrong SKU replay")
	var r=purchase(sku,300)
	var count=provider.finishes.size()
	app.store.fail=true
	verify(r)
	expect(app.profile.economy.wallet==coins and provider.finishes.size()==count and app.mobile.note=="save_failed","Failed commit")
	app.queue_free()
	await process_frame
	launch()
	app.store.mirror_fail=true
	verify(r)
	expect(provider.finishes.size()==count and not app.mobile.receipt_retries.is_empty(),"No settlement if backup fails")
	app.store.mirror_fail=false
	app.mobile.retry_save()
	expect(provider.finishes.size()==count+1 and app.profile.economy.wallet==coins+500,"Retry after forced close")
	FileAccess.open(path,FileAccess.WRITE).store_string("corrupt")
	app.queue_free()
	await process_frame
	launch()
	expect(app.store.last_load_source=="backup" and app.profile.economy.wallet==coins+500,"Backup includes last payment")
	verify(r)
	event("finish","retry")
	verify(r)
	expect(app.profile.economy.wallet==coins+500 and app.profile.commerce.purchases.size()==7,"Recovery and reconnect are idempotent")
	expect(FactoryCommerce.owns(app.profile) and FactoryCommerce.effective_look(app.profile,"assembly")=="pastel_workshop","Legacy rights survive")
	var bad=app.profile.duplicate(true)
	if not bad.commerce.get("purchases",{}).has(C.identity("ios",r.id)):
		quit(1)
		return
	bad.commerce.purchases[C.identity("ios",r.id)].amount+=10
	bad.economy.wallet+=10
	expect(not app._commit_profile(bad),"Tampered credit and wallet")
	bad=app.profile.duplicate(true)
	bad.assists.wallet+=1
	expect(not app._commit_profile(bad),"Invalid Diamond balance")
	expect(app.economy_command({"type":"purchase","item_id":"press","target_tier":1}).ok and app.profile.economy.wallet==coins+400,"Spend purchased currency")
	await board_checks()
	# The controlled clock can finish all four sounds in a single tick.
	# Let the real audio driver release those voices before tearing down.
	app.sound.suspend(true)
	await create_timer(.15).timeout
	app.queue_free()
	await process_frame
	await create_timer(.15).timeout
	var results_dir := ProjectSettings.globalize_path("res://build/test-results")
	if DirAccess.make_dir_recursive_absolute(results_dir) != OK:
		printerr("FAIL: Could not create the pack test results directory")
		quit(1)
		return
	var output := FileAccess.open(results_dir.path_join("packs.json"),FileAccess.WRITE)
	if output == null:
		printerr("FAIL: Could not open the pack test results file")
		quit(1)
		return
	output.store_string(JSON.stringify({"checks":checks,"failures":failures,"provider":"isolated callbacks"}, "\t"))
	output.flush()
	var write_error := output.get_error()
	output.close()
	if write_error != OK:
		printerr("FAIL: Could not save pack test results")
		quit(1)
		return
	print("PACKS ",checks," checks, ",failures.size()," failures")
	quit(0 if failures.is_empty() else 1)

func board_checks() -> void:
	var base=app.profile.duplicate(true)
	for id in range(1,41): base=E.completion(base,id,app.levels).profile
	for tier in [2,3]: base=E.command(base,{"type":"purchase","item_id":"press","target_tier":tier},app.levels).profile
	for level in [5,35,40]:
		for reduced in [false,true]:
			for tier in 4:
				var p=E.command(base,{"type":"equip","item_id":"press","tier":tier},app.levels).profile
				p.settings.reduced_motion=reduced
				expect(app._commit_profile(p),"Board fixture")
				app._apply_settings()
				app.start_level(level)
				if level==35 and tier==3 and not reduced:
					var dir=ProjectSettings.globalize_path("res://build/test-fixtures/b4/iap")
					DirAccess.make_dir_recursive_absolute(dir)
					expect(DirAccess.copy_absolute(path,dir.path_join("level35.json"))==OK,"Save isolated Android fixture")
				var g=app.game
				var b=g.board_view
				var tag="%d/%d/%s"%[level,tier,reduced]
				expect(b.press_tier==tier and not "markers" in b and b.preview_cells.is_empty() and not b.show_press,"Clean board "+tag)
				var move=app.session.level.solution[0]
				for i in g.cards.size():
					if g.cards[i].recipe.id==move.recipe: g.select_card(i)
				g.rotations[move.recipe]=int(move.rotation)
				g._preview(Vector2i(-2,-2),true)
				expect(not b.preview_valid,"Invalid preview "+tag)
				var origin=Vector2i(move.x,move.y)
				g._preview(origin,true)
				expect(b.preview_valid and not b.preview_cells.is_empty(),"Valid preview "+tag)
				g._preview(origin,false)
				var wallet=app.profile.assists.wallet
				g._hint_result({"status":"SOLVED","path":app.session.level.solution},app.session.revision,FactorySolver.state_key(app.session.state,app.session.level))
				expect(not g.hinted_move.is_empty() and b.preview_valid and app.profile.assists.wallet==wallet-2,"Paid hint "+tag)
				g._request(origin)
				await process_frame
				tick+=650
				for frame in 4: await process_frame
				expect(app.assists.undo() and app.profile.assists.wallet==wallet-3,"Undo "+tag)
				app.profile=app.store.load_profile(app.levels)
				app.continue_game()
				await process_frame
				expect(app.game.board_view.press_tier==tier and not "markers" in app.game.board_view and app.profile.assists.wallet==wallet-3,"Reopen "+tag)
