class_name FactoryRoomView
extends Control
## Cosmetic room scene. Its animation never changes profile or puzzle state.

signal object_selected(item_id: String)
signal exhibit_selected(slot: int)
var room_id := "assembly"
var economy: Dictionary = {}
var selected_item := "press"
var app: Control
var phase := 0.0
var redraw_elapsed := 0.0
var room_open := true
var motion: Node2D
var touch_scrolled := false

func _notification(what: int) -> void:
	if what==NOTIFICATION_SCROLL_BEGIN: touch_scrolled=true
	if what==NOTIFICATION_VISIBILITY_CHANGED:
		set_process(is_instance_valid(motion) and is_visible_in_tree())

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_PASS
	room_open=economy.get("rooms",[]).has(room_id)
	if room_id=="showroom" and room_open:
		for slot in range(3):
			var x=20+202*slot
			var product_id=str(economy.get("exhibits",["","",""])[slot])
			if not product_id.is_empty():
				var product=app.make_product(product_id,Vector2(x+10,208),.59,true)
				add_child(product)
			var button=FactoryButton.create(self,str(slot+1)+"  +" if product_id.is_empty() else str(slot+1)+"  "+app.t("f_change"),Rect2(x+9,315,172,47),func(): exhibit_selected.emit(slot))
			button.apply_theme()
			button.modulate=Color.WHITE
	elif room_open:
		var ids: Array=FactoryEconomy.room(room_id).items
		for index in range(3):
			var target=Control.new()
			target.mouse_filter=Control.MOUSE_FILTER_PASS
			target.position=Vector2(10+208*index,100)
			target.size=Vector2(196,250)
			target.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
			var id=str(ids[index])
			target.gui_input.connect(func(event: InputEvent):
				if event is InputEventScreenTouch:
					if event.pressed: touch_scrolled=false
					elif not event.canceled and not touch_scrolled and Rect2(Vector2.ZERO,target.size).has_point(event.position): object_selected.emit(id)
				elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and event.device!=InputEvent.DEVICE_ID_EMULATION: object_selected.emit(id))
			add_child(target)
	var animated=false
	for id in FactoryEconomy.room(room_id).items:
		if int(economy.get("equipped",{}).get(id,0))==3: animated=true
	if animated and not FactoryPalette.reduced_motion:
		motion=Node2D.new()
		add_child(motion)
		motion.draw.connect(_draw_motion)
	set_process(is_instance_valid(motion))

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not get_viewport_rect().intersects(get_global_rect()): return
	phase+=delta
	redraw_elapsed+=delta
	if redraw_elapsed>=1.0/(15.0 if FactoryPalette.low_effects else 30.0):
		redraw_elapsed=0
		motion.queue_redraw()

func _draw() -> void:
	var wall=Color("dce8df")
	var floor_color=Color("bdcec2")
	if room_id=="showroom":
		wall=Color("efe4cf")
		floor_color=Color("d7c8ae")
	elif room_id=="shipping":
		wall=Color("d8e6eb")
		floor_color=Color("b4c8cf")
	var look=str(economy.get("room_looks_equipped",{}).get(room_id,""))
	if look=="copper_workshop": wall=Color("edd9c3");floor_color=Color("d6b38f")
	elif look=="modern_gallery": wall=Color("e2e8e9");floor_color=Color("c0cdce")
	elif look=="night_dispatch": wall=Color("859fb7");floor_color=Color("b6c8d6")
	if not look.is_empty() and FactoryPalette.high_contrast:
		wall=Color("f1eee7");floor_color=Color("c8d3dc")
	draw_style_box(FactoryPalette.box(wall,23),Rect2(Vector2.ZERO,size))
	draw_style_box(FactoryPalette.box(floor_color,18),Rect2(0,292,size.x,size.y-292))
	draw_line(Vector2(0,294),Vector2(size.x,294),Color("93aaa4"),3,true)
	for x in range(-120,760,80): draw_line(Vector2(x,380),Vector2(x+70,296),Color(1,1,1,.18),2,true)
	if look=="copper_workshop":
		for y in [16,270]:
			draw_line(Vector2(14,y),Vector2(618,y),Color("724d35"),7,true)
			for x in [22,206,414,610]: draw_circle(Vector2(x,y),4,Color("f9efce"),true,-1,true)
	elif look=="modern_gallery":
		draw_rect(Rect2(12,12,608,9),FactoryPalette.INK)
		for x in [12,214,416,618]: draw_line(Vector2(x,18),Vector2(x,274),Color.WHITE,4,true)
	elif look=="night_dispatch":
		draw_style_box(FactoryPalette.box(Color("243b55"),8,Color("f2e7b8"),3),Rect2(460,70,146,90))
		for point in [Vector2(483,92),Vector2(536,113),Vector2(584,88),Vector2(566,142)]: draw_circle(point,3,Color("f2e7b8"),true,-1,true)
		draw_circle(Vector2(495,132),12,Color("f2e7b8"),true,-1,true)
	if room_id=="assembly":
		draw_style_box(FactoryPalette.box(Color("eef5e8"),10,Color("9eb9ad"),5),Rect2(32,29,156,99))
		draw_line(Vector2(110,31),Vector2(110,126),Color("9eb9ad"),5,true)
		draw_line(Vector2(35,77),Vector2(186,77),Color("9eb9ad"),5,true)
		draw_circle(Vector2(152,56),17,Color("e6d390"),true,-1,true)
		draw_style_box(FactoryPalette.box(Color("c8d7ca"),7),Rect2(235,34,150,91))
		for x in range(248,380,18):
			for y in range(45,120,18): draw_circle(Vector2(x,y),2,Color("a7bdb0"),true,-1,true)
	elif room_id=="shipping":
		draw_style_box(FactoryPalette.box(Color("abc1c7"),8,Color("6f909a"),4),Rect2(213,25,214,175))
		for y in range(39,201,23): draw_line(Vector2(218,y),Vector2(422,y),Color("8ca9b2"),3,true)
		draw_rect(Rect2(263,93,114,8),Color("698c96"))
		for i in range(5):
			draw_colored_polygon(PackedVector2Array([Vector2(476+i*22,28),Vector2(490+i*22,28),Vector2(476+i*22,55),Vector2(462+i*22,55)]),Color("dfba6d"))
		draw_style_box(FactoryPalette.box(Color("f2f0de"),4),Rect2(48,36,105,80))
		for y in [54,72,90]: draw_line(Vector2(61,y),Vector2(138,y),Color("b6c6ba"),4,true)
	else:
		for x in [19,221,423]:
			draw_style_box(FactoryPalette.box(Color("f8f3e4"),48,Color("ddcda9"),3),Rect2(x,33,188,255))
		var showcase=int(economy.get("equipped",{}).get("showcase",0))
		var pedestal=int(economy.get("equipped",{}).get("pedestal",0))
		var lighting=int(economy.get("equipped",{}).get("ceiling_light",0))
		for slot in range(3):
			var x=20+202*slot
			if lighting>0: FactoryObjectArt.render(self,"ceiling_light",lighting,Rect2(x,-4,186,180),phase,not is_instance_valid(motion))
			if pedestal>0: FactoryObjectArt.render(self,"pedestal",pedestal,Rect2(x,218,186,128),phase,not is_instance_valid(motion))
			else: draw_style_box(FactoryPalette.box(Color("b4aaa0"),4),Rect2(x+17,291,152,15))
			if showcase>0: FactoryObjectArt.render(self,"showcase",showcase,Rect2(x,124,186,184),phase,not is_instance_valid(motion))
			else: draw_style_box(FactoryPalette.box(Color(1,1,1,.16),12,Color("d1c2aa"),2),Rect2(x+10,162,174,132))
		if not room_open: draw_rect(Rect2(Vector2.ZERO,size),Color(.96,.95,.91,.3))
		return
	var ids: Array=FactoryEconomy.room(room_id).items
	for index in range(3):
		var id=str(ids[index])
		if id==selected_item and room_open:
			draw_style_box(FactoryPalette.box(Color(1,1,1,.26),16,FactoryPalette.ACCENT,3),Rect2(10+208*index,100,196,250))
		FactoryObjectArt.render(self,id,int(economy.get("equipped",{}).get(id,0)),Rect2(14+208*index,119,186,231),phase,not is_instance_valid(motion))
	if not room_open: draw_rect(Rect2(Vector2.ZERO,size),Color(.96,.95,.91,.3))

func _draw_motion() -> void:
	if room_id=="showroom":
		for slot in range(3):
			var x=20+202*slot
			for item in [{"id":"ceiling_light","rect":Rect2(x,-4,186,180)},{"id":"pedestal","rect":Rect2(x,218,186,128)},{"id":"showcase","rect":Rect2(x,124,186,184)}]:
				FactoryObjectArt.render_motion(motion,item.id,int(economy.get("equipped",{}).get(item.id,0)),item.rect,phase)
	else:
		var ids: Array=FactoryEconomy.room(room_id).items
		for index in range(3):
			var id=str(ids[index])
			FactoryObjectArt.render_motion(motion,id,int(economy.get("equipped",{}).get(id,0)),Rect2(14+208*index,119,186,231),phase)
