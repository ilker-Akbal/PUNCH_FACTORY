class_name FactoryObjectArt
extends Control

func _notification(what: int) -> void:
	if what==NOTIFICATION_VISIBILITY_CHANGED:
		set_process(is_instance_valid(motion) and is_visible_in_tree())
## One drawing source for room objects and their purchase/appearance previews.

var object_id := "press"
var tier := 0
var skin=""
var animate := true
var phase := 0.0
var redraw_elapsed := 0.0
var motion: Node2D

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var moving=animate and tier==3 and not FactoryPalette.reduced_motion
	if moving:
		motion=Node2D.new()
		add_child(motion)
		motion.draw.connect(func(): render_motion(motion,object_id,tier,Rect2(Vector2.ZERO,size),phase))
	set_process(moving)

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not get_viewport_rect().intersects(get_global_rect()): return
	phase+=delta
	redraw_elapsed+=delta
	if redraw_elapsed>=1.0/(15.0 if FactoryPalette.low_effects else 30.0):
		redraw_elapsed=0
		motion.queue_redraw()

func _draw() -> void:
	render(self,object_id,tier,Rect2(Vector2.ZERO,size),phase,not is_instance_valid(motion),skin)

static func panel(c: CanvasItem,rect: Rect2,color: Color,radius: int=5,border: Color=Color.TRANSPARENT,width: int=0) -> void:
	c.draw_style_box(FactoryPalette.box(color,radius,border,width),rect)

static func line(c: CanvasItem,a: Vector2,b: Vector2,color: Color,width: float=3.0) -> void:
	c.draw_line(a,b,color,width,true)

static func render(c: CanvasItem,id: String,level: int,rect: Rect2,time: float=0.0,include_motion: bool=true,skin_id: String="") -> void:
	c.draw_set_transform(rect.position,0,rect.size/Vector2(180,160))
	var ink=FactoryPalette.INK
	var metal=Color("839e9e")
	var pale=Color("dce9df")
	var aqua=Color("67c9d2")
	var coral=FactoryPalette.ACCENT
	var gold=Color("e6bb67")
	var navy=Color("335a67")
	var special=FactoryCommerce.LOOKS.values().has(skin_id)
	if special:
		navy=Color("5b3967") if skin_id!="retro_dispatch" else Color("214a53")
		metal=Color("db8194") if skin_id!="retro_dispatch" else Color("c46a40")
		pale=Color("ffecbb")
		aqua=Color("66e3cd")
		coral=Color("c64170")
		gold=Color("ffd35e")
		if level==0:
			# Decorative casing never changes the equipped functional tier.
			panel(c,Rect2(14,104,152,42),navy,18)
			panel(c,Rect2(30,60,120,58),metal,25,pale,5)
			for x in [48,90,132]: c.draw_circle(Vector2(x,87),10,gold)
			line(c,Vector2(90,60),Vector2(90,34),navy,6)
			c.draw_circle(Vector2(90,28),11,aqua)
			c.draw_set_transform(Vector2.ZERO)
			return
	if level<=0:
		panel(c,Rect2(14,128,152,17),Color("c8d8ce"),6)
		c.draw_rect(Rect2(26,27,128,111),Color("93aaa5"),false,2)
		for x in [30,146]:
			c.draw_circle(Vector2(x,134),4,metal,true,-1,true)
		var center=Vector2(90,79)
		match id:
			"press":
				line(c,Vector2(55,42),Vector2(125,42),metal,6)
				line(c,Vector2(55,42),Vector2(55,114),metal,4)
				line(c,Vector2(125,42),Vector2(125,114),metal,4)
				panel(c,Rect2(73,67,34,18),Color("b6cac3"),3)
			"material_rack","box_rack","showcase":
				for y in [51,80,109]: line(c,Vector2(44,y),Vector2(136,y),metal,4)
			"work_light","ceiling_light":
				c.draw_circle(center,25,metal,false,3,true)
				line(c,Vector2(90,30),Vector2(90,54),metal,3)
			"carrier":
				for x in [48,70,92,114,136]: c.draw_circle(Vector2(x,89),8,metal,false,2,true)
			_:
				line(c,Vector2(42,84),Vector2(138,84),metal,6)
				line(c,Vector2(56,85),Vector2(56,119),metal,4)
				line(c,Vector2(124,85),Vector2(124,119),metal,4)
		c.draw_set_transform(Vector2.ZERO)
		return
	match id:
		"press":
			panel(c,Rect2(14,137,152,13),navy,5)
			panel(c,Rect2(25,119,130,20),metal,5)
			panel(c,Rect2(31,28,21,96),navy,5)
			panel(c,Rect2(128,28,21,96),navy,5)
			panel(c,Rect2(25,20,130,25),aqua if level>=2 else pale,6)
			panel(c,Rect2(79,43,22,37),metal,3)
			panel(c,Rect2(60,77,60,15),coral,4)
			panel(c,Rect2(60,105,61,11),gold,3)
			if level>=2:
				panel(c,Rect2(137,62,28,39),pale,5)
				c.draw_circle(Vector2(151,74),6,ink,true,-1,true)
				line(c,Vector2(151,74),Vector2(154,69),coral,2)
				panel(c,Rect2(60,126,60,6),navy,2)
			if level>=3:
				panel(c,Rect2(24,10,132,12),gold,4)
				for x in [42,138]: c.draw_circle(Vector2(x,24),4,pale,true,-1,true)
				line(c,Vector2(15,53),Vector2(15,112),coral,6)
		"material_rack","box_rack":
			var packing=id=="box_rack"
			panel(c,Rect2(22,19,12,131),navy,3)
			panel(c,Rect2(146,19,12,131),navy,3)
			var rows=[116] if level==1 else [72,116]
			if level>=3: rows=[31,72,116]
			for y in rows:
				panel(c,Rect2(24,y+23,132,8),metal,2)
				for i in range(3):
					var x=37+i*36
					if packing:
						panel(c,Rect2(x,y,30,23),Color("d6af7b"),3,Color("b08b5b"),1)
						line(c,Vector2(x+15,y),Vector2(x+15,y+23),pale,3)
						line(c,Vector2(x+5,y+16),Vector2(x+11,y+16),ink,2)
					else:
						panel(c,Rect2(x,y+4,28,19),FactoryPalette.COLORS[i+1],3)
						FactoryPalette.symbol(c,Vector2(x+14,y+13),4,i+1)
			if level>=2:
				line(c,Vector2(34,26),Vector2(145,130),Color("a8bdb4"),3)
			if level>=3:
				panel(c,Rect2(17,7,146,13),coral if packing else gold,4)
				for x in [28,152]: c.draw_circle(Vector2(x,150),5,ink,true,-1,true)
		"work_light":
			panel(c,Rect2(42,140,96,12),navy,6)
			line(c,Vector2(90,140),Vector2(90,72),metal,10)
			line(c,Vector2(90,75),Vector2(63,42),navy,8)
			line(c,Vector2(63,42),Vector2(104,28),navy,8)
			c.draw_circle(Vector2(63,42),7,coral,true,-1,true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(100,22),Vector2(129,26),Vector2(143,54),Vector2(95,54)]),aqua)
			panel(c,Rect2(97,53,44,5),gold,3)
			if level>=2:
				c.draw_colored_polygon(PackedVector2Array([Vector2(98,59),Vector2(140,59),Vector2(163,132),Vector2(80,132)]),Color(1,.9,.5,.17))
				panel(c,Rect2(68,110,44,17),pale,4)
				c.draw_circle(Vector2(100,118),4,coral,true,-1,true)
			if level>=3:
				line(c,Vector2(89,88),Vector2(41,80),navy,6)
				panel(c,Rect2(19,68,42,18),gold,5)
		"showcase":
			panel(c,Rect2(13,138,154,15),navy,5)
			panel(c,Rect2(21,30,138,110),Color(.8,.94,.94,.18),7,metal,3)
			panel(c,Rect2(17,23,146,12),aqua if level>=2 else pale,4)
			line(c,Vector2(31,39),Vector2(31,127),Color(1,1,1,.7),3)
			if level>=2:
				line(c,Vector2(90,34),Vector2(90,138),metal,3)
				panel(c,Rect2(28,112,124,7),pale,2)
				panel(c,Rect2(71,143,38,6),gold,2)
			if level>=3:
				panel(c,Rect2(17,12,146,11),gold,4)
				for x in [21,159]: line(c,Vector2(x,37),Vector2(x,135),gold,3)
		"pedestal":
			panel(c,Rect2(31,126,118,25),navy,6)
			panel(c,Rect2(47,70,86,62),pale,5)
			panel(c,Rect2(25,60,130,17),metal,5)
			if level>=2:
				panel(c,Rect2(53,82,74,27),aqua,3)
				panel(c,Rect2(19,148,142,8),metal,4)
				for x in [40,140]: c.draw_circle(Vector2(x,69),3,gold,true,-1,true)
			if level>=3:
				panel(c,Rect2(21,50,138,12),gold,5)
				panel(c,Rect2(66,91,48,9),navy,3)
		"ceiling_light":
			line(c,Vector2(90,0),Vector2(90,39),navy,4)
			panel(c,Rect2(53,35,74,22),pale,7)
			panel(c,Rect2(58,55,64,6),gold,3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(62,64),Vector2(118,64),Vector2(158,153),Vector2(22,153)]),Color(1,.93,.64,.12))
			if level>=2:
				line(c,Vector2(26,23),Vector2(154,23),metal,7)
				for x in [30,150]:
					line(c,Vector2(x,24),Vector2(x,59),navy,3)
					panel(c,Rect2(x-14,57,28,17),aqua,4)
			if level>=3:
				panel(c,Rect2(51,32,78,10),gold,4)
		"packing_table":
			for x in [35,135]: panel(c,Rect2(x,90,12,59),navy,3)
			panel(c,Rect2(22,77,136,17),metal,5)
			panel(c,Rect2(56,40,66,38),Color("d6af7b"),4)
			line(c,Vector2(88,40),Vector2(88,78),pale,7)
			if level>=2:
				panel(c,Rect2(46,111,88,26),pale,5)
				for x in [66,108]: line(c,Vector2(x,121),Vector2(x+12,121),navy,3)
				panel(c,Rect2(128,51,23,26),aqua,4)
			if level>=3:
				line(c,Vector2(29,78),Vector2(29,16),navy,5)
				line(c,Vector2(29,17),Vector2(138,17),navy,5)
				panel(c,Rect2(53,14,64,9),gold,3)
				panel(c,Rect2(14,85,9,45),coral,3)
		"carrier":
			for x in [35,133]: panel(c,Rect2(x,100,12,45),navy,3)
			panel(c,Rect2(13,82,154,25),metal,6)
			for x in [27,48,69,90,111,132,153]:
				c.draw_circle(Vector2(x,94),7,navy,true,-1,true)
				if level<3: line(c,Vector2(x,94)-Vector2.from_angle(.4)*4,Vector2(x,94)+Vector2.from_angle(.4)*4,pale,2)
			panel(c,Rect2(64,48,43,33),Color("d6af7b"),4)
			line(c,Vector2(85,49),Vector2(85,80),pale,5)
			if level>=2:
				line(c,Vector2(20,66),Vector2(160,66),aqua,4)
				for x in [20,160]: line(c,Vector2(x,64),Vector2(x,84),navy,3)
				panel(c,Rect2(117,117,33,16),navy,4)
			if level>=3:
				panel(c,Rect2(6,72,15,36),coral,4)
				panel(c,Rect2(159,72,15,36),coral,4)
				line(c,Vector2(122,109),Vector2(122,26),navy,4)
				panel(c,Rect2(112,19,20,13),gold,4)
				c.draw_circle(Vector2(122,25),3,Color("c4e780"),true,-1,true)
	if special:
		for x in [19,161]:
			panel(c,Rect2(x-7,15,14,130),navy,7)
			for y in [25,50,75,100,125]: c.draw_circle(Vector2(x,y),4,gold)
		if skin_id=="pastel_workshop":
			for x in range(36,150,20):
				c.draw_circle(Vector2(x,24),12,metal if x%40==16 else pale)
		elif skin_id=="retro_dispatch":
			for x in range(25,152,22): line(c,Vector2(x,144),Vector2(x+10,133),gold,6)
		else:
			for x in [46,90,134]: c.draw_colored_polygon(PackedVector2Array([Vector2(x-16,18),Vector2(x,3),Vector2(x+16,18),Vector2(x,33)]),aqua)
	c.draw_set_transform(Vector2.ZERO)
	if include_motion: render_motion(c,id,level,rect,time)

static func render_motion(c: CanvasItem,id: String,level: int,rect: Rect2,time: float) -> void:
	if level<3: return
	# Only these few marks change; the static object's retained geometry stays intact.
	c.draw_set_transform(rect.position,0,rect.size/Vector2(180,160))
	match id:
		"press":
			var glow=Color("c4e780"); glow.a=.5+.25*sin(time*2.0)
			c.draw_circle(Vector2(151,90),4,glow,true,-1,true)
		"work_light":
			c.draw_colored_polygon(PackedVector2Array([Vector2(23,88),Vector2(57,88),Vector2(69,132),Vector2(8,132)]),Color(1,.9,.5,.12+.04*sin(time*1.5)))
		"showcase": line(c,Vector2(23,38),Vector2(156,38),Color(1,.95,.6,.6+.15*sin(time*1.7)),3)
		"pedestal": line(c,Vector2(36,129),Vector2(145,129),Color(.7,1,.9,.5+.15*sin(time)),3)
		"ceiling_light":
			for x in [30,150]: c.draw_circle(Vector2(x,81),12,Color(1,.95,.7,.16+.04*sin(time*1.5)),true,-1,true)
		"carrier":
			for x in [27,48,69,90,111,132,153]:
				line(c,Vector2(x,94)-Vector2.from_angle(time*.5)*4,Vector2(x,94)+Vector2.from_angle(time*.5)*4,Color("dce9df"),2)
	c.draw_set_transform(Vector2.ZERO)
