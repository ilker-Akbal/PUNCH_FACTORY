extends SceneTree
var checks=[]
var failures=[]
var sound: FactorySound
var capture: AudioEffectCapture

func _initialize() -> void: call_deferred("run")
func check(label: String,ok: bool) -> void:
	checks.append({"check":label,"pass":ok})
	print(("PASS: " if ok else "FAIL: ")+label)
	if not ok: failures.append(label)

func sample(seconds: float) -> PackedVector2Array:
	capture.clear_buffer()
	await create_timer(seconds).timeout
	return capture.get_buffer(capture.get_frames_available())

func peak(frames: PackedVector2Array) -> float:
	var value=0.0
	for frame in frames: value=maxf(value,maxf(absf(frame.x),absf(frame.y)))
	return value

func write_wave(frames: PackedVector2Array) -> void:
	var data=PackedByteArray()
	data.resize(frames.size()*4)
	for i in range(frames.size()):
		data.encode_s16(i*4,roundi(clampf(frames[i].x,-1,1)*32767))
		data.encode_s16(i*4+2,roundi(clampf(frames[i].y,-1,1)*32767))
	var wav=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.stereo=true
	wav.mix_rate=roundi(AudioServer.get_mix_rate())
	wav.data=data
	wav.save_to_wav("res://build/audio/engine-master-capture.wav")

func run() -> void:
	# Real engine decode across several wraps with different block boundaries.
	# This catches the endpoint overread/incorrect repeat missed by mute tests.
	var tiny=AudioStreamWAV.new()
	tiny.format=AudioStreamWAV.FORMAT_16_BITS
	tiny.mix_rate=roundi(AudioServer.get_mix_rate())
	var original=PackedByteArray()
	original.resize(8)
	var sequence=[24000,18000,12000,6000]
	for i in range(4): original.encode_s16(i*2,sequence[i])
	tiny.data=original
	var guarded=FactorySound.looping_pcm(tiny)
	var playback=guarded.instantiate_playback()
	playback.start()
	var whole=playback.mix_audio(1.0,34)
	var split=guarded.instantiate_playback()
	split.start()
	var pieces=split.mix_audio(1.0,5)
	pieces.append_array(split.mix_audio(1.0,7))
	pieces.append_array(split.mix_audio(1.0,22))
	var correct=whole.size()==34 and pieces.size()==34
	for i in range(2,34):
		correct=correct and absf(whole[i].x-sequence[(i-2)%4]/32767.0)<.0001 and whole[i].is_equal_approx(pieces[i])
	check("PCM loop repeats every original frame independent of mix block boundaries",correct)
	check("Loop preparation keeps original imported PCM resource unchanged",tiny.data==original and tiny.loop_mode==AudioStreamWAV.LOOP_DISABLED)
	sound=FactorySound.new()
	root.add_child(sound)
	sound.configure({"sound":true,"haptics":false,"music_volume":1.0,"sfx_volume":1.0})
	check("Master, Music and SFX routing; exactly six SFX voices and one music player",AudioServer.get_bus_index("Music")>0 and AudioServer.get_bus_index("SFX")>0 and sound.voices.size()==6 and sound.get_child_count()==7 and sound.music.bus=="Music")
	capture=AudioEffectCapture.new()
	capture.buffer_length=12
	AudioServer.add_bus_effect(0,capture)
	var recording=await sample(8.5)
	var music_peak=peak(recording)
	var available=not recording.is_empty() and music_peak>0.00001
	if available: write_wave(recording)
	check("Music loop has exact configured sample range",sound.music.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and sound.music.stream.loop_end==176400)
	var events={}
	for cue in FactorySound.CUES:
		sound.play(cue)
		sound.play(cue)
		await create_timer(.52).timeout
		events[cue]=int(sound.emitted.get(cue,0))
		check("Distinct cue plays once under duplicate trigger: "+cue,events[cue]==1)
	sound.configure({"sound":true,"haptics":false,"music_volume":0.0,"sfx_volume":1.0})
	check("Zero music stops loop and mutes only Music",not sound.music.playing and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	capture.clear_buffer()
	for cue in FactorySound.CUES: sound.play(cue)
	await create_timer(.55).timeout
	var mixed=capture.get_buffer(capture.get_frames_available())
	var mixed_peak=peak(mixed)
	check("Burst never allocates extra players",sound.get_child_count()==7)
	sound.configure({"sound":true,"haptics":false,"music_volume":0.0,"sfx_volume":0.0})
	await create_timer(.2).timeout
	sound.play("press")
	var zero=await sample(.25)
	check("Both zero-volume buses are silent",peak(zero)==0.0 and not sound.music.playing)
	sound.configure({"sound":false,"haptics":false,"music_volume":1.0,"sfx_volume":1.0})
	sound.play("complete")
	check("Legacy master mute remains silent",AudioServer.is_bus_mute(0) and not sound.music.playing)
	sound.configure({"sound":true,"haptics":false,"music_volume":1.0,"sfx_volume":1.0})
	sound.play("press")
	sound.suspend(true)
	var stopped=true
	for voice in sound.voices: stopped=stopped and not voice.playing
	var emitted=sound.emitted.duplicate(true)
	sound.play("complete")
	check("Pause/background stops all players and drops stale cues",stopped and not sound.music.playing and emitted==sound.emitted)
	for i in range(5): sound.suspend(false)
	check("Repeated return keeps one music player without stacked voices",sound.music.playing and sound.get_child_count()==7)
	if available:
		check("Actual engine mix has headroom, music and SFX are non-silent",music_peak>0 and mixed_peak>0 and maxf(music_peak,mixed_peak)<.95)
	var report={"checks":checks,"failures":failures,"driver":"Dummy (explicit headless test driver)","engine_capture_available":available,"music_peak":music_peak,"burst_peak":mixed_peak,"events":events,"listening_test":false,"capture_is_bus_mix_not_acoustic_output":true}
	var file=FileAccess.open("res://build/test-results/audio.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	AudioServer.remove_bus_effect(0,0)
	capture=null
	sound.suspend(true)
	sound.queue_free()
	await process_frame
	sound=null
	await create_timer(.2).timeout
	quit(0 if failures.is_empty() else 1)
