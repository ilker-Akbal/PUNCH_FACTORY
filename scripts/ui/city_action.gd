extends FactoryButton
## Only the quoted in-game coin action uses this stricter pointer contract.
## There is no auto-repeat. A slip, second finger or app switch disarms it.
var origin=Vector2.ZERO
var blocked_until=0
var keyboard=false

func _ready():
	super._ready()
	mouse_filter=Control.MOUSE_FILTER_STOP

func disarm():
	held=false
	keyboard=false
	touch_id=-1
	queue_redraw()

func _notification(what:int):
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_FOCUS_EXIT,NOTIFICATION_EXIT_TREE]:
		disarm()

func _input(ev:InputEvent):
	if not held:return
	if ev is InputEventScreenTouch and (ev.canceled or ev.index!=touch_id):disarm()

func _on_gui_input(ev:InputEvent):
	if disabled or not is_visible_in_tree() or not is_inside_tree():return
	if ev is InputEventScreenDrag or ev is InputEventMouseMotion:
		if held and not keyboard and (ev.position.distance_to(origin)>16 or not _has_point(ev.position)):
			disarm()
		return
	if ev is InputEventKey or ev is InputEventJoypadButton:
		if ev.is_echo():return
		if ev.is_action_pressed("ui_accept") and not held and Time.get_ticks_msec()>=blocked_until:
			keyboard=true
			held=true
		elif ev.is_action_released("ui_accept"):
			var ok=keyboard and held and has_focus()
			disarm()
			if ok:activated.emit()
		else:return
		queue_redraw()
		accept_event()
		return
	var id=-2
	if ev is InputEventScreenTouch:
		id=ev.index
		recent_touch=Time.get_ticks_msec()
	elif ev is InputEventMouseButton:
		if ev.device==InputEvent.DEVICE_ID_EMULATION or ev.button_index!=MOUSE_BUTTON_LEFT or Time.get_ticks_msec()-recent_touch<700:return
	else:return
	accept_event()
	if ev.canceled or id>0 or Time.get_ticks_msec()<blocked_until:
		disarm()
		return
	if ev.pressed:
		if held or not _has_point(ev.position):
			disarm()
			return
		origin=ev.position
		touch_id=id
		held=true
		queue_redraw()
	else:
		var trigger=held and not keyboard and id==touch_id and _has_point(ev.position) and ev.position.distance_to(origin)<=16
		disarm()
		if trigger:activated.emit()
