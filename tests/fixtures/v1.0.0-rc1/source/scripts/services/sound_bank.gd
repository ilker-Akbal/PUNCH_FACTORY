class_name FactorySound
extends Node

const CUES=["ui","invalid","press","separate","fall","assembly","complete","upgrade","mode_start","mode_result","warning"]
const VOICES=6
static var instance: FactorySound
var enabled=true
var haptics=true
var streams: Dictionary={}
var voices: Array[AudioStreamPlayer]=[]
var music: AudioStreamPlayer
var last_cue: Dictionary={}
var suspended=false
var settings: Dictionary={}
var emitted: Dictionary={}

func _ready() -> void:
	instance=self
	for bus in ["Music","SFX"]:
		if AudioServer.get_bus_index(bus)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
			AudioServer.set_bus_send(AudioServer.bus_count-1,"Master")
	for cue in CUES: streams[cue]=load("res://assets/audio/"+cue+".wav")
	for i in range(VOICES):
		var voice=AudioStreamPlayer.new()
		voice.bus="SFX"
		voice.volume_db=-14
		add_child(voice)
		voices.append(voice)
	music=AudioStreamPlayer.new()
	music.bus="Music"
	music.volume_db=-18
	var loop=looping_pcm(load("res://assets/audio/workshop_loop.wav"))
	music.stream=loop
	add_child(music)
	configure(settings)

static func looping_pcm(source: AudioStreamWAV) -> AudioStreamWAV:
	# Godot's WAV mixer can decode the loop endpoint before wrapping. Keep the
	# original period and supply its first frame as an in-bounds guard sample.
	# See godotengine/godot#119778. Do not mutate the shared imported resource.
	assert(source.format in [AudioStreamWAV.FORMAT_8_BITS,AudioStreamWAV.FORMAT_16_BITS])
	var loop: AudioStreamWAV=source.duplicate()
	var bytes_per_frame=(2 if loop.format==AudioStreamWAV.FORMAT_16_BITS else 1)*(2 if loop.stereo else 1)
	var pcm=loop.data
	var frames=pcm.size()/bytes_per_frame
	assert(frames>0)
	pcm.append_array(pcm.slice(0,bytes_per_frame))
	loop.data=pcm
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin=0
	loop.loop_end=frames
	return loop

func configure(values: Dictionary) -> void:
	settings=PresentationSettings.normalize(values)
	enabled=bool(settings.sound)
	haptics=bool(settings.haptics)
	AudioServer.set_bus_mute(0,not enabled)
	for entry in [["Music","music_volume"],["SFX","sfx_volume"]]:
		var index=AudioServer.get_bus_index(entry[0])
		if index<0: continue
		var volume=float(settings[entry[1]])
		AudioServer.set_bus_mute(index,volume<=0)
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(.00001,volume)))
	if is_instance_valid(music):
		if enabled and not suspended and float(settings.music_volume)>0:
			if not music.playing: music.play()
		else: music.stop()

func suspend(value: bool) -> void:
	if value==suspended: return
	suspended=value
	for voice in voices: voice.stop()
	last_cue.clear()
	if is_instance_valid(music):
		music.stop()
		if not value: configure(settings)

func play(cue: String) -> void:
	if suspended or not streams.has(cue): return
	var now=Time.get_ticks_msec()
	if now-int(last_cue.get(cue,-10000))<(300 if cue=="warning" else 80): return
	last_cue[cue]=now
	if haptics and cue=="press": Input.vibrate_handheld(18,.25)
	if not enabled or float(settings.get("sfx_volume",.7))<=0: return
	for voice in voices:
		if not voice.playing:
			voice.stream=streams[cue]
			voice.play()
			emitted[cue]=int(emitted.get(cue,0))+1
			return
	# A saturated pool drops excess decoration, with no extra voice allocations.

func _exit_tree() -> void:
	if instance==self: instance=null
