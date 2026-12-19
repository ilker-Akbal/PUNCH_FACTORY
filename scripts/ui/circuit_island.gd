extends Control
## One visible island. The static environment is baked once in Blender. Each
## moving toy has 36 orthographic poses with matched camera and fixed lighting.
signal swipe(direction: int)
signal finished
const Race=preload("res://scripts/ui/circuit_race.gd")
var race
var has_car=false
var patron=false
var heirloom=false
const VIEW=Vector2(960,800)
static var paths: Array=[]
var route=0
var tier=0
var reduced=false
var low=false
var demo=false
var preview=false
var alive=false
var building=false
var clock=0.0
var mist=0.0
var finger=-1
var origin=Vector2.ZERO
var ground: Texture2D
var former: Texture2D
var actor: Texture2D
var guest: Texture2D
var lap_period=3.75
var golden=false

func setup(i: int,s: int,mini: bool=false,construction: bool=false) -> void:
	route=i
	tier=s
	demo=mini
	reduced=FactoryPalette.reduced_motion
	low=FactoryPalette.low_effects
	if i==0:
		race=Race.new()
		race.owns_car=has_car
		race.tier=s
		race.patron=patron
		race.scale=Vector2.ONE*size.x/720.0
		race.show_behind_parent=true
		add_child(race)
		lap_period=8.87 if s==1 and construction else race.lap_seconds
	else:
		_load_site(i,s)
	mouse_filter=Control.MOUSE_FILTER_IGNORE if mini else Control.MOUSE_FILTER_STOP
	focus_mode=Control.FOCUS_NONE if mini else Control.FOCUS_ALL
	building=construction and not reduced and s>0
	if building:
		if race: race.lap(s==1)
		else: former=_old_texture(i,s)
	alive=building
	clip_contents=true
	set_process(is_visible_in_tree() and alive)
	visibility_changed.connect(func():
		finger=-1
		set_process(is_visible_in_tree() and alive and not reduced))
	queue_redraw()

func _load_site(i:int,s:int):
	if paths.is_empty(): paths=JSON.parse_string(FileAccess.get_file_as_string("res://data/circuit_paths.json"))
	ground=load("res://assets/circuits/land_%d_%d.webp"%[i,s])
	actor=load("res://assets/circuits/toy_%d.webp"%i)
	if s>=3: guest=load("res://assets/circuits/toy_%d.webp"%(0 if i==1 else i))

func _old_texture(i:int,s:int):
	return load("res://assets/circuits/land_%d_%d.webp"%[i,s-1])

func _exit_tree() -> void:
	finger=-1
	set_process(false)
	if race: race.set_process(false)

func replay() -> void:
	if tier<1 or alive or reduced or preview or demo: return
	building=false
	if race:
		race.lap(false)
		lap_period=race.lap_seconds
	alive=true
	clock=0
	set_process(true)
	queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	if demo: return
	if ev.is_action_pressed("ui_accept"):
		replay()
		accept_event()
		return
	var idx=-2
	if ev is InputEventMouseButton:
		if ev.button_index!=MOUSE_BUTTON_LEFT or ev.device==InputEvent.DEVICE_ID_EMULATION: return
	elif ev is InputEventScreenTouch:
		idx=ev.index
	else: return
	if ev.canceled:
		if finger==idx: finger=-1
		return
	if ev.pressed and finger==-1:
		finger=idx
		origin=ev.position
	elif not ev.pressed and finger==idx:
		finger=-1
		var d=ev.position-origin
		if absf(d.x)>65 and absf(d.x)>absf(d.y)*1.4:
			swipe.emit(-1 if d.x>0 else 1)
		elif d.length()<29 and Rect2(Vector2.ZERO,size).has_point(ev.position):
			replay()
	accept_event()

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return

	if alive:
		clock+=dt
		if clock>=lap_period+(1.02 if building and route!=0 else 0.0)+.48:
			alive=false
			building=false
			former=null
			queue_redraw()
			set_process(false)
			finished.emit()
			return
		queue_redraw()
	else: set_process(false)

func _blit(tex: Texture2D,x: float,y: float,w: float,h: float) -> void:
	if w<=0 or h<=0: return
	var r=Rect2(x,y,w,h)
	draw_texture_rect_region(tex,r,r)

func _draw() -> void:
	if size.x<=0 or (ground==null and not race): return
	var k=size.x/VIEW.x
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if race:
		if alive and building and not low and clock<.68:
			for j in 5:
				var u=clampf((clock-.04*j)/.46,0,1)
				if u>0 and u<1:
					var pt=Vector2(760-300*u,48+413*u-132*sin(PI*u))
					draw_circle(pt,16,Color("ba6829"))
					draw_circle(pt-Vector2(0,3),14,Color("ffce46"))
					draw_circle(pt-Vector2(0,3),10,Color("fff6bb"),false,2,true)
	elif building and former and clock<1.02:
		# Set the road in place in tiles, from the left towards the finish.
		draw_texture_rect(former,Rect2(Vector2.ZERO,VIEW),false)
		for j in 10:
			var x=96*j
			var h=800*smoothstep(.16+.053*j,.53+.053*j,clock)
			_blit(ground,x,800-h,96,h)
		if not low:
			for j in 5:
				var u=clampf((clock-.058*j)/.58,0,1)
				if u>0 and u<1:
					var pt=Vector2(640-237*u,40+431*u-117*sin(PI*u))
					draw_circle(pt,17,Color("de8018"))
					draw_circle(pt-Vector2(0,3),15,Color("ffcf4a"))
					draw_circle(pt-Vector2(0,3),10,Color("fff2ad"),false,2,true)
	else:
		draw_texture_rect(ground,Rect2(Vector2.ZERO,VIEW),false)
	var t=clampf((clock-(1.02 if building and route!=0 else 0.0))/lap_period,0,1) if alive else 0.0
	var u=t*t*(3-2*t)*.42+t*.58
	if not race: _draw_toys(t,u)
	if patron or heirloom: _pennants()
	if golden: _cup()
	if alive and t>=1 and not low:
		var f=(clock-lap_period-(1.02 if building and route!=0 else 0.0))/.48
		for j in 18:
			var a=TAU*j/18.0
			var p=Vector2(480,651)+Vector2(cos(a),sin(a))*f*150-Vector2(0,90*f)
			var c=[Color("ffca48"),Color("ff7054"),Color("42d6c1")][j%3]
			c.a=1-clampf(f,0,1)
			draw_rect(Rect2(p,Vector2(10,16)),c)

func _draw_toys(t:float,u:float):
	var paired=tier>=3 and (not building or clock>.98)
	if tier==0 or (building and tier==1 and clock<.7):
		if route==1: _rocket(0)
	elif route==1:
		_rocket(t)
		if paired: _along(guest,u,0,1.0)
	else:
		if paired:
			_along(guest,fposmod(u-.13-.033*sin(t*TAU),1.0),0,.88)
		var d=u
		var lift=(124 if route==4 else 160)*sin(PI*t) if route==4 or route==6 else 0.0
		if route==2 and alive: lift=absf(sin(PI*22.0*t))*8
		_along(actor,d,lift,1)

func _along(tex: Texture2D,p: float,h: float,k: float) -> void:
	var idx=fposmod(p,1.0)*360
	var j=int(idx)%360
	var pt=paths[route][j]
	var nxt=paths[route][(j+1)%360]
	var at=Vector2(pt[0],pt[1]).lerp(Vector2(nxt[0],nxt[1]),fmod(idx,1.0))
	if route in [4,6]: k*=.84
	if route==2: k*=.82
	if patron and alive:
		for i in range(1,7):
			var back=paths[route][posmod(j-3*i,360)]
			draw_circle(Vector2(back[0],back[1]-h-7),8-i,Color("ffdb5c"),true,-1,true)
	if route==7 and p>.5 and p<.78:
		for q in range(10):
			var t=q/10.0
			draw_circle(at+Vector2(75*t,-50-82*sin(PI*t)),4,Color("72dbed"))
	_pose(tex,at,int(pt[2]),k,h)

func _pose(tex: Texture2D,pt: Vector2,j: int,k: float,h: float=0.0) -> void:
	if tex==null: return
	for r in 3:
		var shade=PackedVector2Array()
		for a in 18: shade.append(pt+Vector2(48*cos(TAU*a/18.0),19*sin(TAU*a/18.0))*k*(1+r*.14))
		draw_colored_polygon(shade,Color(.06,.13,.18,.13*(1-h/240.0)))
	var w=195.072*k
	var loc=pt-Vector2(w*.5,w*.5+44.08*k+h)
	draw_texture_rect_region(tex,Rect2(loc,Vector2.ONE*w),Rect2(Vector2(j%6,j/6)*184,Vector2.ONE*184))

func _rocket(t: float) -> void:
	var h=595*pow(sin(PI*t),2)
	var base=Vector2(480,348-h)
	if h>2:
		draw_colored_polygon(PackedVector2Array([base+Vector2(-24,-7),base+Vector2(24,-7),base+Vector2(0,64+8*sin(clock*33))]),Color("ff9133"))
		draw_circle(base,18,Color("fff2a1"))
	draw_texture_rect(actor,Rect2(base-Vector2(151,248),Vector2(302,302)),false)

func _star(pt: Vector2,r: float,c: Color) -> void:
	var vertices=PackedVector2Array()
	for i in 10:
		vertices.append(pt+Vector2.UP.rotated(i*PI/5)*r*(.48 if i%2 else 1.0))
	draw_colored_polygon(vertices,c)

func _pennants() -> void:
	# Legacy purchases are always visible, independent of the spending ladder.
	for side in [-1,1]:
		var base=Vector2(480+side*334,707)
		var gold=Color("ffbc31")
		draw_line(base,base-Vector2(0,119),Color("24394d"),8,true)
		draw_circle(base-Vector2(0,121),10,gold,true,-1,true)
		var flag=base-Vector2(side*31,76)
		draw_style_box(FactoryPalette.box(Color("8e52bb") if patron else Color("0b968d"),8,gold,5),Rect2(flag-Vector2(32,36),Vector2(64,72)))
		_star(flag,23,Color("ffed98"))
	if patron:
		for j in range(-2,3): _star(Vector2(480+j*30,754),13,Color("ffdf65"))

func _cup() -> void:
	var gold=Color("ffba22")
	var shade=Color("b26016")
	var trim=Color("fff2ac")
	var y=740.0
	if alive and building and not low: y+=maxf(0,1-clock*1.8)*115
	var p=Vector2(480,y)
	draw_style_box(FactoryPalette.box(Color("172e48"),12,gold,5),Rect2(p+Vector2(-75,-14),Vector2(150,43)))
	draw_rect(Rect2(p+Vector2(-18,-54),Vector2(36,40)),shade)
	draw_rect(Rect2(p+Vector2(-11,-54),Vector2(16,40)),gold)
	for dir in [-1,1]:
		var grip=p+Vector2(dir*45,-84)
		draw_arc(grip,28,0,TAU,40,shade,15,true)
		draw_arc(grip-Vector2(0,3),28,0,TAU,40,gold,9,true)
		_star(p+Vector2(dir*102,-96),16,trim)
	draw_style_box(FactoryPalette.box(gold,44,shade,5),Rect2(p+Vector2(-53,-126),Vector2(106,93)))
	draw_style_box(FactoryPalette.box(gold,8,shade,4),Rect2(p+Vector2(-60,-130),Vector2(120,22)))
	draw_line(p+Vector2(-52,-123),p+Vector2(49,-123),trim,5,true)
	_star(p-Vector2(0,76),29,shade)
	_star(p-Vector2(0,79),24,trim)
	for i in range(-1,2): _star(p+Vector2(i*32,7),13,gold)
