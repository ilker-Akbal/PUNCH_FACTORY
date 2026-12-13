class_name FactoryProductShapes
extends RefCounted
## Six distinct toy silhouettes. Slot overlays remain driven by product data.

static func draw_new(c: CanvasItem,id: String,base: Color,outline: Color) -> bool:
	match id:
		"train":
			panel(c,Rect2(28,48,224,58),base,outline,10)
			panel(c,Rect2(28,12,60,86),base,outline,8)
			panel(c,Rect2(90,12,162,80),base,outline,16)
			c.draw_rect(Rect2(24,6,68,8),outline)
			c.draw_rect(Rect2(208,0,18,16),outline)
			for x in [50,106,164,222]: wheel(c,Vector2(x,116),19,outline)
			c.draw_line(Vector2(50,117),Vector2(222,117),Color("97aaa5"),4,true)
		"plane":
			c.draw_colored_polygon(PackedVector2Array([Vector2(18,12),Vector2(262,12),Vector2(232,56),Vector2(48,56)]),outline)
			panel(c,Rect2(28,14,224,40),base,outline,8)
			panel(c,Rect2(118,0,44,138),base,outline,20)
			c.draw_circle(Vector2(140,72),11,Color("b4d8df"))
			c.draw_colored_polygon(PackedVector2Array([Vector2(24,84),Vector2(256,84),Vector2(224,126),Vector2(56,126)]),outline)
			panel(c,Rect2(30,86,220,37),base,outline,7)
			for x in [74,206]: panel(c,Rect2(x-9,54,18,27),Color("8fb6be"),outline,8)
		"sailboat":
			c.draw_line(Vector2(140,0),Vector2(140,104),FactoryPalette.INK,5,true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(28,8),Vector2(134,16),Vector2(134,76),Vector2(28,66)]),base)
			c.draw_colored_polygon(PackedVector2Array([Vector2(146,16),Vector2(252,8),Vector2(252,66),Vector2(146,76)]),base)
			c.draw_line(Vector2(28,8),Vector2(134,16),outline,3,true)
			c.draw_line(Vector2(146,16),Vector2(252,8),outline,3,true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(18,80),Vector2(262,80),Vector2(232,132),Vector2(48,132)]),outline)
			panel(c,Rect2(28,84,224,40),base,outline,8)
			c.draw_line(Vector2(38,136),Vector2(242,136),Color("8acbd4"),3,true)
		"helicopter":
			panel(c,Rect2(94,42,92,82),base,outline,34)
			c.draw_circle(Vector2(140,72),19,Color("b4d8df"))
			c.draw_line(Vector2(140,8),Vector2(140,50),FactoryPalette.INK,6,true)
			panel(c,Rect2(26,12,228,40),base,outline,8)
			c.draw_circle(Vector2(140,32),9,outline)
			for x in [60,220]: c.draw_line(Vector2(x,74),Vector2(x,124),outline,5,true)
			panel(c,Rect2(30,86,220,38),base,outline,10)
			c.draw_line(Vector2(22,130),Vector2(258,130),FactoryPalette.INK,5,true)
		"firetruck":
			panel(c,Rect2(28,12,224,96),base,outline,9)
			c.draw_line(Vector2(196,12),Vector2(196,106),outline,3,true)
			c.draw_rect(Rect2(205,54,37,22),Color("b4d8df"))
			c.draw_rect(Rect2(32,2,174,8),outline)
			for x in range(38,200,18): c.draw_line(Vector2(x,0),Vector2(x,13),FactoryPalette.INK,2,true)
			c.draw_circle(Vector2(226,7),6,FactoryPalette.ACCENT)
			for x in [56,110,222]: wheel(c,Vector2(x,117),18,outline)
			panel(c,Rect2(30,84,220,38),base,outline,6)
		"crane":
			panel(c,Rect2(28,84,224,42),base,outline,9)
			c.draw_line(Vector2(112,86),Vector2(112,10),outline,12,true)
			panel(c,Rect2(28,12,224,40),base,outline,6)
			c.draw_line(Vector2(244,50),Vector2(244,76),FactoryPalette.INK,3,true)
			c.draw_arc(Vector2(238,75),6,0,PI,12,FactoryPalette.INK,3,true)
			c.draw_line(Vector2(112,54),Vector2(48,84),outline,4,true)
			c.draw_line(Vector2(112,54),Vector2(176,84),outline,4,true)
			c.draw_line(Vector2(32,132),Vector2(248,132),FactoryPalette.INK,8,true)
		_:
			return false
	return true

static func panel(c: CanvasItem,rect: Rect2,color: Color,outline: Color,radius: int) -> void:
	c.draw_style_box(FactoryPalette.box(color,radius,outline,2),rect)

static func wheel(c: CanvasItem,center: Vector2,radius: float,outline: Color) -> void:
	c.draw_circle(center,radius,FactoryPalette.INK,true,-1,true)
	c.draw_circle(center,radius*.45,outline,true,-1,true)
