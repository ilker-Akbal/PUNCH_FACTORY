extends "res://scripts/ui/circuit_island.gd"
## The workshop, car, launch and timing remain those of the local pilot.
## Train, arch, and other moving props share the Blender camera coordinates.
static var rail:Array=[]
var front:Texture2D
var produced=true
var cover:TextureRect
var payload:Texture2D

func setup(i:int,s:int,mini:bool=false,construction:bool=false)->void:
	super.setup(i,s,mini,construction)
	if i==0 and race:
		race.depth_layers=true
		if building and s>1:
			cover=TextureRect.new()
			cover.texture=load("res://assets/track/circuit.png" if s==2 else "res://assets/circuits/race_%d.png"%(s-1))
			cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			cover.size=race.plate.size
			cover.mouse_filter=Control.MOUSE_FILTER_IGNORE
			race.plate.add_child(cover)

func _process(delta:float)->void:
	if is_instance_valid(cover) and is_visible_in_tree():
		cover.modulate.a=1-smoothstep(.06,.54,clock)
		if clock>=.54:
			cover.queue_free()
			cover=null
	super._process(delta)


func _load_site(i:int,s:int):
	ground=load("res://assets/city/land_%d_%d.webp"%[i,s])
	actor=load("res://assets/circuits/toy_%d.webp"%i)
	if i==6:payload=load("res://assets/circuits/toy_0.webp")
	if i==3:
		if rail.is_empty():rail=JSON.parse_string(FileAccess.get_file_as_string("res://data/city_rail.json"))
		if s>=3:front=load("res://assets/city/front_3_%d.webp"%s)

func _old_texture(i:int,s:int):
	return load("res://assets/city/land_%d_%d.webp"%[i,s-1])

func _draw_toys(t:float,u:float):
	if tier==0 or (building and tier==1 and clock<.72):return
	if produced or preview or (route==8 and tier==4):_perform(t,u)

func _rail(u:float):
	var idx=fposmod(u,1.0)*rail.size()
	var j=int(idx)
	var pt=rail[j]
	var nxt=rail[(j+1)%rail.size()]
	var at=Vector2(pt[0],pt[1]).lerp(Vector2(nxt[0],nxt[1]),idx-j)
	_pose(actor,at,int(pt[2]),.92)
	if front!=null and at.x<281 and at.y<617 and (not building or clock>.66):
		draw_texture_rect(front,Rect2(Vector2.ZERO,VIEW),false)

func _perform(t:float,u:float):
	var wave=pow(maxf(0.0,sin(PI*t)),2.0)
	match route:
		1:
			var a=wave if tier==4 else wave*.13
			var k=1-.62*a
			var pos=Vector2(480,433-295*a)
			if a>.008:
				draw_colored_polygon(PackedVector2Array([pos+Vector2(-22,0)*k,pos+Vector2(22,0)*k,pos+Vector2(0,77)*k]),Color("ff9339"))
				draw_circle(pos,16*k,Color("ffe68d"))
				if not low:
					for j in 8:
						var z=fmod(t*5+j*.125,1)
						draw_circle(pos+Vector2(sin(j*3.0+z)*z*62,46*k+z*116),7+z*20,Color(1,.99,.86,.63*(1-z)))
			draw_texture_rect(actor,Rect2(pos-Vector2(151,248)*k,Vector2(302,302)*k),false)
		2:
			if tier==4:
				_giant(t)
				return
			if tier>=2:_pose(actor,Vector2(272+312*wave,545),0,.92,absf(sin(16*PI*t))*6)
			else:_pose(actor,Vector2(325+46*wave,586),0,1.05,absf(sin(12*PI*t))*8)
			if tier>=3 and wave>.59:
				for j in 6:
					var v=Vector2.from_angle(t*7+TAU*j/6)
					draw_line(Vector2(552,473)+v*23,Vector2(552,473)+v*42,Color("ffef73"),5,true)
		3:
			_rail(u)
			if tier==4 and t>.01 and t<.99 and not low:
				var a=rail[int(u*359)]
				for j in 4:
					var z=fmod(t*6.0+j*.25,1.0)
					draw_circle(Vector2(a[0]-23*z,a[1]-70-z*66),6+z*13,Color(.96,1,1,.8*(1-z)))
		4:
			# Oval with continuous tangents. Camera projects depth to half height.
			var a=TAU*t
			var k=(1.0-cos(a))*.5
			var pt=Vector2(474+283*sin(a),607-136*k)
			var heading=atan2(136*sin(a),283*cos(a))
			var lift=163*pow(sin(PI*t),2)
			if tier<4:
				pt=Vector2(212+144*wave,604)
				heading=PI*(smoothstep(.42,.58,t)+smoothstep(.90,1,t))
				lift=0
			var bank=.25*sin(2*a)*sin(PI*t) if tier==4 else 0.0
			var c=pt-Vector2(0,45+lift)
			draw_set_transform(Vector2.ZERO,0,Vector2.ONE*(size.x/VIEW.x))
			for ring in 3:
				var p=PackedVector2Array()
				for n in 20:p.append(pt+Vector2(lift*.16,0)+Vector2.from_angle(n*TAU/20)*Vector2(71,25)*(1+ring*.13-lift*.001))
				draw_colored_polygon(p,Color(.06,.13,.18,.15-lift*.00054))
			draw_set_transform(c*(size.x/VIEW.x),bank,Vector2.ONE*(size.x/VIEW.x))
			var frame=posmod(roundi(heading*36/TAU),36)
			draw_texture_rect_region(actor,Rect2(-106,-106,212,212),Rect2(Vector2(frame%6,frame/6)*184,Vector2.ONE*184))
			draw_set_transform(Vector2.ZERO,0,Vector2.ONE*(size.x/VIEW.x))
		5:
			var hull=Vector2(480-227*sin(TAU*t),595-28*wave)
			var heading=atan2(28*sin(TAU*t),-227*cos(TAU*t))
			if alive and not low:
				for j in 2:
					var drift=Vector2(67*cos(heading),-17*sin(heading))
					draw_line(hull-drift*.5,hull-drift*1.7+Vector2(0,14 if j else -14),Color(.94,1,1,.70),4,true)
			_pose(actor,hull,posmod(roundi(heading*36/TAU),36),1.20,4*sin(t*TAU*4))
			if tier==4 and not low:
				var aim=Vector2.from_angle(.44+.344*sin(TAU*t))
				draw_colored_polygon(PackedVector2Array([Vector2(229,145),Vector2(229,145)+aim.rotated(.1)*523,Vector2(229,145)+aim.rotated(-.1)*523]),Color(1,.95,.59,.17))
		6:
			var travel=smoothstep(.16,.5,t)-smoothstep(.69,.97,t)
			var p=Vector2(308,576).lerp(Vector2(678,563),travel)
			var h=159*(smoothstep(.01,.19,t)-smoothstep(.94,1,t))
			if tier==4:
				var hold=smoothstep(.14,.26,t)-smoothstep(.49,.57,t)
				var from=Vector2(308,576)
				var to=Vector2(678,563)
				var origin=p-Vector2(0,h+12)
				var item=from.lerp(to,travel)-Vector2(0,73*hold)
				var end=item-Vector2(0,34)
				if t>.57:end=origin+Vector2(0,135*(1-smoothstep(.57,.67,t)))
				if t<.14:end=origin+Vector2(0,clampf(h-22,0,140))
				draw_line(origin,end,Color("263d51"),5,true)
				draw_arc(end+Vector2(0,7),9,-PI*.5,PI*.94,14,Color("ffb328"),6,true)
				draw_arc(to,61,0,TAU,36,Color("fff2b9"),6,true)
				draw_texture_rect_region(payload,Rect2(item-Vector2(59,76),Vector2(118,118)),Rect2(0,0,184,184))
			_pose(actor,p,posmod(roundi(18*(smoothstep(.53,.69,t)+smoothstep(.89,.995,t))),36),1.18,h)
			var c=p-Vector2(0,h+85)
			var v=Vector2(cos(t*96)*94,sin(t*96)*30)
			draw_line(c-v,c+v,Color("19364d"),6,true)
		7:
			var p=Vector2(317+82*wave,470+126*wave)
			_pose(actor,p,0,1.24)
			if tier==4 and t>0:
				var pulse=.5+.5*sin(42*t)
				draw_circle(p+Vector2(37,-94),18,Color(1,.28,.11,.26+.35*pulse))
				draw_circle(p+Vector2(37,-94),10,Color("ff4132").lerp(Color.WHITE,pulse))
				var flame=Vector2(684,310)
				var heat=smoothstep(0,.12,t)*(1-smoothstep(.42,.72,t))
				for j in 5:
					var o=flame+Vector2((j-2)*14,sin(42*t+j)*12)*heat
					draw_circle(o,26*heat,Color("ff5938"))
					draw_circle(o+Vector2(0,8),16*heat,Color("ffcd42"))
				if t>.23 and t<.79:
					for j in 33:
						var f=(j+fmod(t*75,1))/33.0
						var a=(p-Vector2(27,96)).lerp(flame+Vector2(11*sin(28*t),0),f)
						draw_circle(a-Vector2(0,sin(f*PI)*147),7-2*f,Color("61dafa"))
		8:
			if tier<4:_pose(actor,Vector2(292+204*wave,644),roundi(18*smoothstep(.4,.62,t)*(1-smoothstep(.88,1,t))),1.18)
			else:
				for j in 2:
					var a=Vector2(287+j*385,31)
					for k in 4:
						var g=fmod(t*2+.25*k,1)
						draw_circle(a+Vector2(21*g,-35*g),8+8*g,Color(.82,.96,1,.55*(1-g)))
				if not low and wave>.05:
					for j in 18:
						var v=Vector2.from_angle(TAU*j/18.0)
						for x in [176,787]:
							var c=Vector2(x,226)
							draw_line(c+v*59*wave,c+v*106*wave,Color("ffcb40") if j%2 else Color("fff8dd"),5,true)


func _giant(t:float):
	var k=size.x/VIEW.x
	var at=Vector2(496,529)
	var v=t if alive else 1.0
	var scale_px=2.72
	var base=Vector2(3,4)*184
	# The robot faces the camera in pose 27. The crate stays in its right hand.
	var parts=[Rect2(65,121,54,23),Rect2(65,99,54,22),Rect2(53,40,77,59),Rect2(119,99,39,45),Rect2(130,87,28,12)]
	for j in parts.size():
		var delay=[0.0,.08,.16,.20,.20][j]
		var arrived=smoothstep(delay,delay+.24,v)
		var offset=[Vector2(0,69),Vector2(-132,0),Vector2(0,-163),Vector2(156,0),Vector2(156,0)][j]*(1-arrived)
		var rect=parts[j]
		draw_set_transform((at+offset)*k,0,Vector2.ONE*scale_px*k)
		draw_texture_rect_region(actor,Rect2(rect.position-Vector2(92,127),rect.size),Rect2(base+rect.position,rect.size))
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	var shoulder=at+Vector2(-30*scale_px-153*(1-smoothstep(.18,.43,v)),-30*scale_px)
	var raised=smoothstep(.43,.57,v)-smoothstep(.86,1.0,v)
	var elbow=shoulder+Vector2.from_angle(1.79+1.36*raised)*39
	var angle=1.76+(2.58+.45*sin(TAU*6*v))*raised
	var palm=elbow+Vector2.from_angle(angle)*45
	for pair in [[shoulder,elbow],[elbow,palm]]:
		draw_line(pair[0],pair[1],Color("0d636c"),32,true)
		draw_line(pair[0]-Vector2(2,3),pair[1]-Vector2(2,3),Color("16b4a6"),24,true)
		draw_line(pair[0]-Vector2(4,5),pair[1]-Vector2(4,5),Color("58dac1"),6,true)
		draw_circle(pair[0],17,Color("17465b"))
		draw_circle(pair[0]-Vector2(2,3),11,Color("ef983c"))
	for j in [-1,0,1]:
		var end=palm+Vector2.from_angle(angle+.46*j)*(25 if j==0 else 21)
		draw_line(palm,end,Color("203f58"),10,true)
		draw_circle(end,5,Color("ffe09c"))
	draw_circle(palm,15,Color("17465b"))
	draw_circle(palm-Vector2(2,2),10,Color("ffbd42"))
	if v>.40:
		for x in [-12.5,12.5]:
			var eye=at+Vector2(x,-39)*scale_px
			draw_circle(eye,14,Color(.3,1,.95,.23))
			draw_circle(eye,8,Color("a5fff8"))
			draw_circle(eye-Vector2(2,3),3,Color.WHITE)
