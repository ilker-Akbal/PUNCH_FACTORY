class_name TrackWorld
extends Control
## Orthographic projection of tools/render_track.py, in logical pixels.
const R=2.56
const HALF=2.65
const LENGTH=4*HALF+TAU*R
const CIRCUIT_TIME=5.3
const GATE=Vector2(292.55,288)
var installed=false
var owns_car=false
var driving=false
var lap_seconds=CIRCUIT_TIME
var inaugural=false
var elapsed=0.0
var ambient=0.0
var ground=Vector2.ZERO
var direction=PI
var frames: Array[Texture2D]=[]
var plate: TextureRect
var tapped=-1
var low=false
var still=false

func _ready() -> void:
	size=Vector2(720,602)
	low=FactoryPalette.low_effects
	still=FactoryPalette.reduced_motion
	plate=TextureRect.new()
	plate.size=size
	plate.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plate.show_behind_parent=true
	add_child(plate)
	if owns_car or installed:
		for i in 48: frames.append(load("res://assets/track/car%02d.png"%i))
	visibility_changed.connect(_activity)
	refresh(installed,false)

func _plate_path() -> String:
	return "res://assets/track/circuit.png" if installed else "res://assets/track/site.png"

func refresh(built: bool, launch: bool) -> void:
	installed=built
	plate.texture=load(_plate_path())
	mouse_filter=MOUSE_FILTER_STOP if installed and not still else MOUSE_FILTER_IGNORE
	if installed: _pose(0)
	else:
		ground=Vector2(290,300)
		direction=-.76
	if launch: lap(true)
	_activity()
	queue_redraw()

func _activity() -> void:
	set_process(is_visible_in_tree() and not still and (driving or not low))
	if not is_visible_in_tree(): tapped=-1

func _gui_input(event: InputEvent) -> void:
	if driving or not installed or still: return
	var pointer=-2
	if event is InputEventScreenTouch:
		pointer=event.index
		if event.canceled:
			tapped=-1
			return
	elif not (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT): return
	var on_car=Rect2(ground-Vector2(67,83),Vector2(134,128)).has_point(event.position)
	if event.pressed:
		if tapped==-1 and on_car: tapped=pointer
	elif tapped==pointer:
		tapped=-1
		if on_car: lap(false)

func lap(first: bool) -> void:
	if driving or still or not installed: return
	driving=true
	inaugural=first
	elapsed=0.0
	if first:
		ground=GATE
		direction=-PI*.5
	_activity()

# The car follows a stadium curve at a continuous heading. The launch lane
# joins the back straight tangentially. Only a tap at rest can start another lap.
func _pose(distance: float) -> void:
	var s=fposmod(distance+HALF,LENGTH)
	var p=Vector2.ZERO
	if s<2*HALF:
		p=Vector2(HALF-s,-R)
		direction=PI
	elif s<2*HALF+PI*R:
		var a=(s-2*HALF)/R
		p=Vector2(-HALF-R*sin(a),-R*cos(a))
		direction=PI-a
	elif s<4*HALF+PI*R:
		p=Vector2(s-3*HALF-PI*R,R)
		direction=0
	else:
		var a=(s-4*HALF-PI*R)/R
		p=Vector2(HALF+R*sin(a),R*cos(a))
		direction=-a
	ground=Vector2(360+p.x*50,354-(p.y-1.8)*30-2)

func _process(delta: float) -> void:
	ambient+=delta
	if driving:
		elapsed+=delta
		if inaugural and elapsed<.92:
			var v=pow(elapsed/.92,1.4)
			ground=GATE.bezier_interpolate(Vector2(292.55,324),Vector2(304,329.2),Vector2(360,329.2),v)
			direction=lerpf(-PI*.5,0,smoothstep(0.0,.87,v))
		else:
			var start=LENGTH*.5 if inaugural else 0.0
			var progress=(elapsed-(.92 if inaugural else 0.0))/(lap_seconds*(1.5 if inaugural else 1.0))
			if progress>=1:
				_pose(0)
				driving=false
				_activity()
			else:
				# Smooth braking into the finish and acceleration on replay.
				var u=clampf(progress,0,1)
				var distance=u-sin(TAU*u)*.095
				if inaugural: distance=u+.075*sin(PI*u)
				_pose(start+distance*(2*LENGTH-start if inaugural else LENGTH))
	queue_redraw()

func _draw() -> void:
	# Only small, moving foreground details are redrawn.
	if not low and not still:
		for i in 4:
			var t=fposmod(ambient*.39+i*.25,1.0)
			var at=Vector2(167+38*t,23-42*t)
			draw_circle(at+Vector2(0,2),6+8*t,Color(.43,.69,.72,.49*(1-t)),true,-1,true)
			draw_circle(at,6+8*t,Color(1,1,1,.95*(1-t)),true,-1,true)
	var hook=Vector2(442,61)
	var swing=sin(ambient*1.73) if not low else 0.0
	var box_at=hook+Vector2(8*swing,71+16*sin(ambient*1.12))
	for dx in [-5,5]: draw_line(hook+Vector2(dx,0),box_at+Vector2(dx,-13),FactoryPalette.INK,2,true)
	draw_set_transform(box_at,swing*.067)
	draw_style_box(FactoryPalette.box(Color("c36b31"),5,Color("884621"),1),Rect2(-18,-13,36,34))
	draw_style_box(FactoryPalette.box(Color("ffb44d"),4),Rect2(-17,-9,34,28))
	draw_style_box(FactoryPalette.box(Color("ffdd8f"),4),Rect2(-17,-15,34,11))
	draw_rect(Rect2(-5,-14,10,23),Color("fff2ca"))
	draw_rect(Rect2(-14,10,10,4),Color.WHITE)
	draw_set_transform(Vector2.ZERO)
	if frames.is_empty(): return
	var heading=posmod(roundi(direction*48/TAU),48)
	var axis=Vector2(cos(direction),-.6*sin(direction))
	draw_set_transform(ground+Vector2(3,1),axis.angle(),Vector2(axis.length(),.56/axis.length()))
	for i in 3: draw_circle(Vector2.ZERO,52-i*5,Color(.04,.105,.16,.17),true,-1,true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(frames[heading],Rect2(ground-Vector2(62.5,76.5),Vector2(125,125)),false)
