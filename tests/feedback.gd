# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## The sound follows accepted work. Holding a stalled tool cannot make
## clicks. This uses the same samples as the game without a microphone.
const Effects := preload("res://game/ui/effects.gd")
const Flight := preload("res://game/model/flight.gd")
const Track := preload("res://scripts/movie_audio.gd")
var failures := 0
var checks := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL: ",why)
		failures += 1


func _initialize() -> void:
	test.call_deferred()


func test() -> void:
	var audio := Effects.new()
	root.add_child(audio)
	var track := Track.new()
	track.listen(audio)
	var flight := Flight.new(Flight.Assembly.starter())
	var s := flight.s
	var state := {"vessel":s,"suits":{}}
	var sounds: Array[AudioStream] = []
	audio.struck.connect(func(channel: AudioStreamPlayer): sounds.append(channel.stream))
	track.append(state.duplicate(true))
	s.work.fitted = true
	track.append(state.duplicate(true))
	check(sounds==[audio.latch],"Seat the socket")
	for i in range(1,100):
		s.work.stroke = i*0.01
		s.work.vx = 0.53
		track.append(state.duplicate(true))
	check(sounds.count(audio.ratchet.stream)==9 and audio.motor.playing,"Nine ratchet teeth and drive motor")
	s.work.vx = 0.0
	for i in range(6): track.append(state.duplicate(true))
	check(sounds.size()==10 and not audio.motor.playing,"Stalled tool is silent")
	s.work.fastened = true
	track.append(state.duplicate(true))
	s.work.fitted = false
	track.append(state.duplicate(true))
	check(sounds.size()==12 and sounds.back()==audio.latch,"Fastened and stowed")
	s.work.routed = true
	track.append(state.duplicate(true))
	check(sounds.back()==audio.clip,"Strain relief")
	s.ops.target = "harbor"
	for phase: String in ["capture","locking","docked"]:
		s.ops.state = phase
		track.append(state.duplicate(true))
	check(sounds.slice(-3)==[audio.catch,audio.latch,audio.lock],"Three distinct docking cues")
	s.ops.fairing_at = 40.0
	audio.observe(state.duplicate(true))
	s.lander = {"phase":"descent","gear":false,"release":{"jets":{"x":0.0,"y":1.0,"z":0.0}}}
	audio.observe(state.duplicate(true))
	check(audio.flow.playing and sounds.slice(-2)==[audio.separation,audio.catch],"Fairing, lunar latch and RCS flow")
	s.lander.gear = true
	audio.observe(state.duplicate(true))
	check(sounds.back()==audio.latch,"landing legs")
	s.lander = {"phase":"docking","gear":false,"approach":{"state":"final","translation":-1.0,"jet_side":0,"jet_ahead":0}}
	audio.observe(state.duplicate(true))
	check(audio.flow.playing,"translation jets on the active lander")
	s.lander.approach.translation = 0.0
	for phase: String in ["capture","locking","docked"]:
		s.lander.approach.state = phase
		if phase=="docked": s.lander.phase = "handover"
		audio.observe(state.duplicate(true))
	check(sounds.slice(-3)==[audio.catch,audio.latch,audio.lock] and not audio.flow.playing,"spring, locks and handover audible")
	s.lander = {}
	audio.observe(state.duplicate(true))
	check(not audio.flow.playing and sounds.back()==audio.lock,"crew transferred")
	flight.eva.exit_pod(1,8.0,1.6)
	state.suits = flight.eva.suits
	state.suits["1"].ax = 0.75
	audio.observe(state,2)
	check(not audio.flow.playing,"Partner pack stays quiet in local suit")
	audio.observe(state,1)
	check(audio.flow.playing,"Local pack flow")
	audio.toggle()
	check(not audio.flow.playing and not audio.ratchet.playing and not audio.transient.playing,"Mute in the middle of a stroke")
	check(track.pcm.size()==113*Track.SAMPLES*2,"Exact sample count")
	var peak := 0
	for i in range(track.pcm.size()/2): peak = maxi(peak,absi(track.pcm.decode_s16(i*2)))
	check(peak>400 and peak<32767,"Audible and unclipped")
	print(checks," tool and docking audio checks, peak ",peak,": ",failures," failures")
	audio.queue_free()
	# Give the mixer a buffer cycle to retire pending playback commands.
	await create_timer(0.55).timeout
	quit(1 if failures else 0)
