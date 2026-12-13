extends RefCounted
## Included only in isolated measurement exports. No player-session telemetry.
static var active=false
static var origin_us=0
static var events: Array=[]
static var truncated=false

static func reset(origin: int) -> void:
	origin_us=origin
	events=[]
	truncated=false
	active=true

static func record(label: String,begin_us: int) -> void:
	if not active: return
	if events.size()>=100000:
		truncated=true
		return
	events.append([begin_us-origin_us,Time.get_ticks_usec()-origin_us,label])
