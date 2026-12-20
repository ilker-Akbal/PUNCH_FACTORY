extends TrackWorld
## The original garage launch, moving crane, exhaust, coral car and road geometry.
## Only the surrounding model changes. Both drivers use the same arc-length path.
var tier=0
var partner: Texture2D
var distance_on_track=0.0
var patron=false
var depth_layers=false
var partner_at=Vector2.ZERO

func _plate_path() -> String:
	return "res://assets/circuits/race_%d.png"%tier if tier>1 else super._plate_path()

func _ready() -> void:
	installed=tier>0
	super._ready()
	mouse_filter=MOUSE_FILTER_IGNORE
	if tier>1:
		lap_seconds=4.15
	if tier>=3: partner=load("res://assets/circuits/toy_9.webp")

func _pose(d: float) -> void:
	super._pose(d)
	distance_on_track=d

func _draw() -> void:
	if tier>=3:
		var lead=ground
		var angle=direction
		super._pose(distance_on_track-LENGTH*(.112+.013*sin(TAU*distance_on_track/LENGTH)))
		partner_at=ground
		var j=posmod(roundi(direction*36/TAU),36)
		if tier==4: _lights(ground,direction)
		draw_set_transform(ground+Vector2(2,1),0,Vector2(1,.51))
		for n in 3: draw_circle(Vector2.ZERO,43-n*4,Color(.03,.08,.16,.21),true,-1,true)
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect_region(partner,Rect2(ground-Vector2(59,72),Vector2(118,118)),Rect2(Vector2(j%6,j/6)*184,Vector2.ONE*184))
		ground=lead
		direction=angle
		if tier==4: _lights(lead,angle)
	if patron and driving:
		for i in 5:
			var offset=Vector2(-cos(direction),.6*sin(direction))*(45+i*14)
			draw_circle(ground+offset+Vector2(0,sin(ambient*8+i)*6-8),6-i,Color(1,.8,.2,.85))
	super._draw()
	if depth_layers and tier>=2:
		# The foreground awnings and lights hide the far lane in projection.
		# The near lane is below both masks, so it never loses its tyres.
		_foreground(ground)
		if tier>=3:_foreground(partner_at)

func _foreground(at:Vector2):
	if at.y>390:return
	var pieces=[Rect2(165,333,115,34),Rect2(111,238,65,29),Rect2(140,265,7,36)]
	if tier>=3:
		pieces.append_array([Rect2(440,333,115,34),Rect2(57,249,44,28),Rect2(76,277,7,57),Rect2(619,249,44,28),Rect2(637,277,7,57)])
	for cover in pieces:
		if not cover.intersects(Rect2(at-Vector2(70,84),Vector2(140,145))):continue
		draw_texture_rect_region(plate.texture,cover,Rect2(cover.position*2,cover.size*2))

func _lights(at: Vector2,ang: float) -> void:
	var toward=Vector2(cos(ang),-.6*sin(ang))
	var across=Vector2(sin(ang),.6*cos(ang))
	for sign in [-1,1]:
		var front=at+44*toward+sign*12*across
		for i in 4:
			var end=front+toward*(56-i*8)
			var span=across*(18-i*2)
			draw_colored_polygon(PackedVector2Array([front, end+span,end-span]),Color(1,.87,.48,.078))
