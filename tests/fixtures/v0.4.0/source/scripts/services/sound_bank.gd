class_name FactorySound
extends Node

var enabled: bool = true
var haptics: bool = true
var streams: Dictionary = {}

func _ready() -> void:
	streams["press"] = _tone(110.0, 0.10, 0.45, true)
	streams["invalid"] = _tone(180.0, 0.12, 0.2, false)
	streams["fall"] = _tone(340.0, 0.09, 0.15, true)
	streams["assembly"] = _tone(760.0, 0.16, 0.22, false)
	streams["complete"] = _tone(1046.5, 0.38, 0.23, false)

func play(cue: String) -> void:
	if haptics and cue == "press": Input.vibrate_handheld(18, 0.25)
	if not enabled or not streams.has(cue): return
	var p = AudioStreamPlayer.new()
	p.stream = streams[cue]
	p.volume_db = -8
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func _tone(frequency: float, duration: float, amplitude: float, percussive: bool) -> AudioStreamWAV:
	var rate = 22050
	var data = PackedByteArray()
	data.resize(int(rate * duration) * 2)
	for i in range(data.size() / 2):
		var t = float(i) / rate
		var env = pow(1.0 - t / duration, 2.0) * minf(t * 500, 1)
		var phase = TAU * frequency * t
		var wave = sin(phase * (1.0 - 0.45 * t / duration)) if percussive else sin(phase) + 0.3 * sin(phase * 1.5)
		data.encode_s16(i * 2, int(clampf(wave * env * amplitude, -1, 1) * 32767))
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
