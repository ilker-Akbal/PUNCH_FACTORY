extends Control
## One atlas of paths, nine free destinations. Never instantiates live game screens.
signal picked(id:int)
const W=preload("res://scripts/core/circuit_book.gd")
const D=preload("res://scripts/core/discovery.gd")
const P=preload("res://scripts/ui/palette.gd")
const ORDER=[0,1,2,7,8,3,6,5,4]
var e:Dictionary
var en=false
var small=false
var stations:Array=[]
var train_at=0.0
var celebration=false
var animating=false

# One 320 px mip per site. Loading the nine full-size Blender plates here
# would block the first map frame and upload unused detail to the GPU.
static func icon(i:int,n:int):
	return load("res://assets/city_tiles/site_%d_%d.webp"%[i,n])

func _ready():
	var step=Vector2(size.x/3,size.y/3)
	var now=W.active(e)
	var grade=W.count(e)
	celebration=grade==W.LIMIT
	for p in 9:
		var i=ORDER[p]
		var n=W.stage(e,i)
		var tile=Button.new()
		var left=Vector2(p%3,p/3)*step
		tile.flat=true
		tile.name="Site%d"%(i+1)
		tile.set_meta("map_id",i)
		tile.size=step-Vector2(4,4)
		tile.position=left+Vector2(2,2)
		tile.accessibility_name=W.title(i,en)+" · "+("Locked" if en else "Kilitli") if i>now else W.title(i,en)+" %d/4"%n
		tile.focus_mode=Control.FOCUS_NONE if small else Control.FOCUS_ALL
		tile.disabled=small
		tile.pressed.connect(func():
			if is_inside_tree() and is_visible_in_tree() and not small:picked.emit(i))
		add_child(tile)
		var art=TextureRect.new()
		art.texture=icon(i,4 if i>now else n)
		art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.size=Vector2(step.x*.87,step.y*.76)
		art.position=Vector2(step.x*.056,step.y*.026)
		art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if i>now:art.modulate=Color(.6,.68,.76,.67)
		tile.add_child(art)
		var mid=left+Vector2(step.x*.5,step.y*.49)
		stations.append(mid)
		if not small:
			var color=Color("1c7669") if i==now or n==4 else P.INK
			var note=("%d · "%(i+1)) + (("Locked" if en else "Kilitli") if i>now else ("✓" if n==4 else "%d/4"%n))
			var bar=Panel.new()
			if i>now:
				bar.draw.connect(func():
					bar.draw_rect(Rect2(14,23,15,12),Color("fbd76e"))
					bar.draw_arc(Vector2(21.5,23),5,PI,TAU,14,Color("fbd76e"),3,true))
			bar.add_theme_stylebox_override("panel",P.box(color,20))
			bar.position=Vector2((tile.size.x-188)/2,step.y*.74)
			bar.size=Vector2(188,50)
			bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
			tile.add_child(bar)
			var left_pad=29 if i>now else 0
			P.label(bar,note,Rect2(left_pad,0,188-left_pad,50),22,Color.WHITE,true)
	animating=W.stage(e,3)>0 and not P.low_effects and not P.reduced_motion
	set_process(animating and is_visible_in_tree())
	visibility_changed.connect(func():set_process(animating and is_visible_in_tree()))
	queue_redraw()

func _process(dt:float):
	if not is_visible_in_tree():return
	var old=int(train_at*16)
	train_at=fposmod(train_at+dt,12.0)
	if int(train_at*16)!=old:queue_redraw()

func _draw():
	draw_style_box(P.box(Color("d7ebe5"),33),Rect2(Vector2.ZERO,size))
	for n in 6:
		var a=Vector2(size.x*(1+n%2)/3.0,size.y*(1+n/2)/3.0-16)
		for k in 3:
			var q=a+Vector2((k-1)*12,-13 if k==1 else 0)
			draw_circle(q,9,Color("72b697"),true,-1,true)
			draw_circle(q-Vector2(1,3),8,Color("97cc93"),true,-1,true)
	if stations.size()!=9:return
	for j in 8:
		var a=stations[ORDER.find(j)]
		var b=stations[ORDER.find(j+1)]
		var done=W.stage(e,j)==4
		draw_line(a,b,Color("f7f7e4"),26 if small else 38,true)
		draw_line(a,b,Color("266760") if done else Color("a4bbb6"),20 if small else 30,true)
		draw_dashed_line(a,b,Color("ffdf81") if done else Color("f7f4d1"),5 if done else 3,10)
	if is_processing():
		var k=train_at/12*mini(8,maxi(1,W.count(e)/4))
		var j=int(k)
		var pt=stations[ORDER.find(j)].lerp(stations[ORDER.find(j+1)],k-j)
		for q in range(2):draw_circle(pt-Vector2(14*q,0),8,Color("fe7748") if q else Color("ffd54e"))

