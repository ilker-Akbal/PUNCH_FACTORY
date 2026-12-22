class_name FactoryBalance
extends Control

var diamond=false
var amount: Label

static func create(parent: Node,gems: bool,value: int,rect: Rect2) -> FactoryBalance:
	var chip=FactoryBalance.new()
	chip.diamond=gems
	chip.name="Diamonds" if gems else "Coins"
	chip.position=rect.position
	chip.size=rect.size
	chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	chip.add_to_group("balances")
	parent.add_child(chip)
	chip.amount=FactoryPalette.label(chip,str(value),Rect2(62,0,rect.size.x-78,rect.size.y),30,Color.WHITE,true)
	return chip

static func visible_amount(app,gems:bool)->int:
	var local=int(app.profile.assists.wallet if gems else app.profile.economy.wallet)
	if app.mobile and app.mobile.privacy and app.mobile.privacy.connected_cache() and not app.mobile.privacy.offline_account:
		return local+int(app.mobile.privacy.wallet.get("diamonds" if gems else "coins",0))
	return local

static func refresh(app):
	for chip in app.get_tree().get_nodes_in_group("balances"):
		if chip.is_visible_in_tree():chip.amount.text=str(visible_amount(app,chip.diamond))

static func pair(app) -> void:
	create(app.page,false,FactoryBalance.visible_amount(app,false),Rect2(32,26,236,76))
	create(app.page,true,FactoryBalance.visible_amount(app,true),Rect2(484,26,204,76))

func _draw() -> void:
	var center=Vector2(37,size.y/2)
	draw_style_box(FactoryPalette.box(FactoryPalette.INK,36,Color.WHITE,3),Rect2(Vector2.ZERO,size))
	if diamond:
		var top=center+Vector2(0,-15)
		var tip=center+Vector2(0,21)
		var a=center+Vector2(-22,-3)
		var b=center+Vector2(22,-3)
		draw_colored_polygon(PackedVector2Array([a,top-Vector2(11,0),top+Vector2(11,0),b,tip]),Color("76ece8"))
		draw_colored_polygon(PackedVector2Array([a,center+Vector2(7,-3),tip]),Color("479ec6"))
		draw_polyline(PackedVector2Array([a,top+Vector2(-10,0),top+Vector2(10,0),b,a]),Color.WHITE,3,true)
		draw_line(top,tip,Color("c0fbff"),3,true)
	else:
		draw_circle(center+Vector2(0,3),22,Color("bf6c2e"),true,-1,true)
		draw_circle(center,21,Color("ffce58"),true,-1,true)
		draw_circle(center,16,Color("fff4a8"),false,3,true)
		draw_line(center-Vector2(0,8),center+Vector2(0,8),Color("ac5416"),6,true)
