extends Control
## A read-only level card. No game session or transaction is created.
const D=preload("res://scripts/core/discovery.gd")
const P=preload("res://scripts/ui/palette.gd")
var item:Dictionary
var app
var owner_grid
var data:Dictionary
var en=false
var sprite:Texture2D
var toy:int
var closing=false
var offset=0

func _ready():
	size=Vector2(720,1280)
	offset=owner_grid.scroll.scroll_vertical
	data=D.level_info(app.profile,item)
	en=app.locale.language=="en"
	toy=D.TOYS.find(str(data.toy))
	if toy>=0:sprite=load("res://assets/circuits/toy_%d.webp"%toy)
	P.label(self,("LOCKED   •   LEVEL %d" if en else "KİLİTLİ   •   BÖLÜM %d")%data.id,Rect2(48,93,624,62),26,Color("19655b"),true)
	P.label(self,str(item.title_en if en else item.title_tr),Rect2(57,160,606,114),32,P.INK,true)
	P.label(self,app.t("product_"+str(item.product)),Rect2(48,557,624,64),30,P.INK,true)
	P.label(self,"First clear" if en else "İlk bitiriş ödülü",Rect2(48,659,624,65),24,P.MUTED,true)
	var reward=("+%d coins" if en else "+%d Jeton")%data.coins
	if data.diamonds>0:reward+=("   ·   +%d gems" if en else "   ·   +%d Elmas")%data.diamonds
	P.label(self,reward,Rect2(42,729,636,86),31,Color("165e53"),true)
	P.label(self,("Complete level %d to unlock." if en else "%d. bölümü tamamlayınca açılır.")%data.previous,Rect2(56,855,608,110),26,P.INK,true)
	var peek=FactoryBoard.new()
	peek.board=FactoryRules.normalize_board(item.board)
	peek.pins=FactoryRules.normalize_pins(item.get("pins",[]))
	peek.position=Vector2(89,298)
	peek.size=Vector2(576,576)
	peek.scale=Vector2(.405,.405)
	add_child(peek)
	var close=FactoryButton.create(self,"Back to levels" if en else "Bölümlere dön",Rect2(60,1012,600,112),cancel,true)
	close.grab_focus()

func cancel():
	if closing:return
	closing=true
	if is_instance_valid(owner_grid):
		hide()
		owner_grid.show()
		owner_grid.scroll.scroll_vertical=offset
		for tile in owner_grid.tiles:
			if tile.visible and tile.get_meta("level_id",0)==data.id:tile.grab_focus()
		owner_grid.scroll.set_deferred("scroll_vertical",offset)
		app.call_deferred("dump_layout")
	queue_free()

func _draw():
	draw_style_box(P.box(Color.WHITE,32),Rect2(26,52,668,1140))
	draw_circle(Vector2(511,416),126,Color("e0f3eb"))
	if sprite:
		var j=20 if toy==0 or toy==5 else 34
		var src=Rect2(Vector2.ZERO,sprite.get_size()) if toy==1 else Rect2((j%6)*184,(j/6)*184,184,184)
		draw_texture_rect_region(sprite,Rect2(386,291,250,250),src)
