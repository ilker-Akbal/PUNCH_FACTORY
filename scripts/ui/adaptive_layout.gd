class_name FactoryLayout
extends RefCounted
## Flow existing logical rows into a scrollable surface; game has its own fixed fit.
const MIN_TARGET=96.0
const GAP=16.0

static func adapt(root: Control) -> void:
	if root.get_node_or_null("AdaptiveScroll")!=null: return
	var entries: Array=[]
	for node in root.get_children():
		if not node is Control: continue
		var original: Rect2=node.get_meta("layout_rect",Rect2(node.position,node.size))
		if node is FactoryButton:
			node.apply_theme()
			var caption_height=node.caption_label.get_minimum_size().y+12
			node.size.y=maxf(maxf(MIN_TARGET,node.size.y),caption_height)
		elif node is Label:
			var font=node.get_theme_font("font")
			var font_size=node.get_theme_font_size("font_size")
			var measured=font.get_multiline_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,node.size.x,font_size)
			node.size.y=maxf(node.size.y,measured.y+10)
		elif node is FactoryProduct:
			node.size=Vector2(280,150)*node.display_scale
			original.size=node.size
		elif node is FactoryRoomView:
			node.size.y=maxf(node.size.y,420)
		entries.append({"node":node,"old":original})
	entries.sort_custom(func(a,b):return a.old.position.y<b.old.position.y)
	var bands: Array=[]
	for entry in entries:
		if bands.is_empty() or entry.old.position.y>=float(bands.back().end)-1:
			bands.append({"start":entry.old.position.y,"end":entry.old.end.y,"items":[entry]})
		else:
			bands.back().end=maxf(bands.back().end,entry.old.end.y)
			bands.back().items.append(entry)
	var cursor=24.0
	for band in bands:
		var height=0.0
		for entry in band.items:
			var offset=entry.old.position.y-float(band.start)
			entry.node.position.y=cursor+offset
			height=maxf(height,offset+entry.node.size.y)
		cursor+=height+GAP
	var scroll=ScrollContainer.new()
	scroll.name="AdaptiveScroll"
	scroll.size=Vector2(720,1280)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter=Control.MOUSE_FILTER_PASS
	var content=Control.new()
	content.mouse_filter=Control.MOUSE_FILTER_PASS
	content.custom_minimum_size=Vector2(704,cursor+24)
	content.size=Vector2(704,cursor+24)
	for entry in entries:
		root.remove_child(entry.node)
		content.add_child(entry.node)
	scroll.add_child(content)
	root.add_child(scroll)
	# Mouse emulation is intentionally disabled for puzzle input. Route native
	# touch directly, including gestures starting on a custom button or room.
	var gesture={"index":-1,"origin":Vector2.ZERO,"scroll":0,"dragged":false}
	scroll.gui_input.connect(_scroll_touch.bind(scroll,gesture))
	scroll.get_v_scroll_bar().value_changed.connect(func(_value):
		var main=root.get_tree().current_scene
		if is_instance_valid(main) and main.get("profile")!=null: main.call_deferred("dump_layout"))

static func _scroll_touch(event: InputEvent,scroll: ScrollContainer,gesture: Dictionary) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and gesture.index==-1:
			gesture.index=event.index
			gesture.origin=event.position
			gesture.scroll=scroll.scroll_vertical
			gesture.dragged=false
		elif not event.pressed and event.index==gesture.index:
			gesture.index=-1
			if gesture.dragged: scroll.propagate_notification(Control.NOTIFICATION_SCROLL_END)
			scroll.accept_event()
	elif event is InputEventScreenDrag and event.index==gesture.index:
		var delta=event.position.y-gesture.origin.y
		if absf(delta)>12 or gesture.dragged:
			if not gesture.dragged:
				gesture.dragged=true
				scroll.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
			scroll.scroll_vertical=roundi(gesture.scroll-delta)
			scroll.accept_event()

static func dump(app) -> void:
	if not OS.is_debug_build() or not is_instance_valid(app.page): return
	var items: Array=[]
	var active=app.mode_controller.cover if app.current_screen=="mode_pause" else app.page
	if is_instance_valid(active): collect(active.get_node("Checkout") if active.has_node("Checkout") else active,items)
	var physical=DisplayServer.screen_get_size()
	var output={"screen":app.current_screen,"pixels":[physical.x,physical.y],"dpi":DisplayServer.screen_get_dpi(),
		"settings":app.profile.settings,"controls":items,"canvas_scale":[app.canvas.scale.x,app.canvas.scale.y]}
	if app.current_screen=="game" and is_instance_valid(app.game):
		var board=screen_rect(app.game.board_view)
		output.board=board
		output.cards=[]
		for card in app.game.cards: output.cards.append({"recipe":card.recipe.id,"rect":screen_rect(card),"rotation":card.orientation,"selected":card.selected})
	var file=FileAccess.open("user://ui-layout.json",FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(output))

static func screen_rect(node: Control) -> Array:
	var transform=node.get_viewport().get_screen_transform()*node.get_global_transform_with_canvas()
	var rect=transform*Rect2(Vector2.ZERO,node.size)
	return [rect.position.x,rect.position.y,rect.size.x,rect.size.y]

static func collect(node: Node, result: Array) -> void:
	if node is CanvasItem and not node.visible: return
	if node is FactoryButton:
		var rect=screen_rect(node)
		if node.hit_extension>0:
			var extra=rect[3]*node.hit_extension/node.size.y
			rect[1]-=extra
			rect[3]+=extra
		var density=maxf(1,DisplayServer.screen_get_dpi()/160.0)
		result.append({"caption":node.caption,"rect":rect,"enabled":not node.disabled,"level_id":node.get_meta("level_id",0),"dp":[rect[2]/density,rect[3]/density],"caption_fits":node.icon=="pause" or node.caption_label.get_minimum_size().y<=node.size.y+1})
	elif node is Label:
		var f=node.get_theme_font("font")
		var font_size=node.get_theme_font_size("font_size")
		var needed=f.get_multiline_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,node.size.x,font_size)
		result.append({"text":node.text,"rect":screen_rect(node),"font":font_size,"kind":"label","needed_height":needed.y,"local_height":node.size.y,"text_fits":needed.y<=node.size.y+2})
	for child in node.get_children(): collect(child,result)
