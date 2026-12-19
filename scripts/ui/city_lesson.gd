extends Control
## A disposable training board. The real level remains untouched.
const D=preload("res://scripts/core/discovery.gd")
const R=preload("res://scripts/core/rules.gd")
const P=preload("res://scripts/ui/palette.gd")
signal closed(kind:String,success:bool)
var kind:String
var en=false
var level:Dictionary
var sim:Dictionary
var turns=0
var finished=false
var message:Label
var rotate_control
var press_control
var leave_control
var caption:Label
var live=true
signal updated

func phrase(tr_text:String,en_text:String)->String:
	return en_text if en else tr_text

func _ready():
	size=Vector2(720,1280)
	level=D.sample(kind)
	sim=R.new_state(level)
	var mixed=kind==D.MIXED
	P.label(self,phrase("ÜCRETSİZ ALIŞTIRMA","FREE PRACTICE"),Rect2(35,94,650,62),23,Color("1c6d65"),true)
	var title=phrase("İki renk, tek kalıp","Two colors, one die") if mixed else phrase("Üst üste bloklar","Stacked blocks")
	P.label(self,title,Rect2(24,168,672,90),37,P.INK,true)
	message=P.label(self,"",Rect2(60,275,600,139),27,P.INK,true)
	caption=P.label(self,"",Rect2(44,665,632,77),24,P.MUTED,true)
	rotate_control=FactoryButton.create(self,phrase("Döndür","Rotate"),Rect2(53,944,292,112),turn)
	rotate_control.visible=mixed
	press_control=FactoryButton.create(self,phrase("Kes","Cut"),Rect2(363 if mixed else 53,944,304 if mixed else 614,112),cut,true)
	leave_control=FactoryButton.create(self,phrase("Atla","Skip"),Rect2(53,1084,614,104),leave)
	_update()
	if mixed:rotate_control.grab_focus()
	else:press_control.grab_focus()

func turn()->void:
	if not live or finished or kind!=D.MIXED:return
	turns=(turns+1)%4
	_update()

func _recipe_id()->String:
	return "lower" if kind==D.STACK and sim.remaining["try"]==0 else "try"

func _update(wrong=false)->void:
	var ready=not finished and R.can_cut(sim,level,_recipe_id(),Vector2i(2,5),turns)
	caption.text=phrase("Kalıbın","Your die")
	if finished:
		rotate_control.hide()
		press_control.hide()
		caption.text=phrase("Başardın!","You did it!")
		leave_control.caption=phrase("Bölüme geç","Play level")
		leave_control.caption_label.text=leave_control.caption
		leave_control.accessibility_name=leave_control.caption
		leave_control.primary=true
		leave_control.apply_theme()
		leave_control.grab_focus()
		message.text=phrase("Her renk kendi sembolüyle eşleşti.","Every color matched its symbol.") if kind==D.MIXED else phrase("İki katmanı iki ayrı kesimle aldın.","Two cuts cleared both layers.")
	elif kind==D.MIXED:
		if ready:message.text=phrase("Semboller eşleşti. Şimdi kes.","Symbols match. Now cut.")
		elif wrong:message.text=phrase("Sıra uymadı. Kalıbı döndürüp tekrar dene.","Check the order. Rotate and try again.")
		else:message.text=phrase("Kalıbı döndür. Artı ve üçgenin sırası da aynı olmalı.","Rotate the die. Match the plus and triangle in order.")
	elif _recipe_id()=="lower":
		message.text=phrase("Alttaki artılar açıldı. Şimdi onları kes.","The plus signs are visible. Cut them now.")
	else:
		message.text=phrase("Alt şerit bir sonraki katmanı gösterir. Önce daireleri kes.","The stripe shows the next layer. Cut the circles first.")
	updated.emit()
	queue_redraw()

func cut()->void:
	if not live or finished:return
	var id=_recipe_id()
	if not R.can_cut(sim,level,id,Vector2i(2,5),turns):
		_update(true)
		return
	sim=R.transition(sim,level,id,Vector2i(2,5),turns).state
	finished=R.is_complete(sim)
	_update()

func leave():
	if live:
		live=false
		closed.emit(kind,finished)

func _draw():
	draw_style_box(P.box(Color.WHITE,32),Rect2(26,60,668,1152))
	draw_style_box(P.box(P.INK,24),Rect2(142,446,436,208))
	for j in 2:
		var r=Rect2(185+180*j,465,170,164)
		draw_style_box(P.box(Color("2d5060"),13),r)
		P.material(self,r,sim.board[5][j+2])
	if finished:
		draw_polyline(PackedVector2Array([Vector2(302,546),Vector2(346,587),Vector2(418,501)]),Color("72e5af"),16,true)
		draw_polyline(PackedVector2Array([Vector2(317,835),Vector2(350,869),Vector2(401,793)]),Color("1c6d65"),12,true)
	else:
		var cells=R.rotated_cells(R.find_recipe(level,_recipe_id()),turns)
		var across=turns%2==0
		var off=Vector2(274,793) if across else Vector2(318,759)
		for c in cells:
			P.block(self,Rect2(off+Vector2(c[0],c[1])*88,Vector2(82,81)),int(c[2]))
