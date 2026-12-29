# SPDX-License-Identifier: Apache-2.0
extends Node
## Short non-musical mechanical effects made from filtered noise. Audio is
## local to this player. No system or global bus settings are changed.
signal struck(player: AudioStreamPlayer)
const HZ := 22050
const Field := preload("res://game/model/fieldwork.gd")
var enabled := true
var engine := AudioStreamPlayer.new()
var transient := AudioStreamPlayer.new()
var switch := AudioStreamPlayer.new()
var motor := AudioStreamPlayer.new()
var ratchet := AudioStreamPlayer.new()
var flow := AudioStreamPlayer.new()
var soles := AudioStreamPlayer.new()
var latch: AudioStreamWAV
var separation: AudioStreamWAV
var catch: AudioStreamWAV
var lock: AudioStreamWAV
var clip: AudioStreamWAV
var previous := {}


func _ready() -> void:
	add_child(engine)
	add_child(transient)
	add_child(switch)
	add_child(motor)
	add_child(ratchet)
	add_child(flow)
	add_child(soles)
	soles.stream = noise(0.19,0.096,31.0)
	soles.volume_db = -22.0
	engine.stream = noise(2.1, 0.045, 0.0, true)
	engine.volume_db = -42.0
	switch.stream = noise(0.055, 0.81, 80.0)
	switch.volume_db = -23.0
	latch = noise(0.24, 0.34, 39.0)
	separation = noise(0.67, 0.085, 8.0)
	catch = noise(0.31,0.098,24.0)
	lock = noise(0.52,0.14,18.0)
	clip = noise(0.123,0.47,56.0)
	motor.stream = noise(0.61,0.19,0.0,true)
	ratchet.stream = noise(0.062,0.64,115.0)
	ratchet.volume_db = -20.0
	flow.stream = noise(1.43,0.17,0.0,true)
	transient.volume_db = -12.0


static func noise(duration: float, cutoff: float, decay: float, loop: bool = false) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = roundi(duration * 10000)
	var samples := roundi(duration * HZ)
	var pcm := PackedByteArray()
	pcm.resize(samples * 2)
	var low := 0.0
	var bass := 0.0
	for i in range(samples):
		var time := i / float(HZ)
		var white := rng.randf_range(-1, 1)
		low = lerpf(low, white, cutoff)
		bass = lerpf(bass, low, 0.038)
		var value := low * 0.73 + bass * 2.45
		var envelope := exp(-decay * time)
		if decay > 0.0 and time > duration * 0.46:
			envelope += 0.58 * exp(-decay * (time - duration * 0.46))
		envelope *= clampf(minf(time, duration - time) * 750.0, 0.0, 1.0)
		pcm.encode_s16(i * 2, roundi(clampf(value * envelope, -1.0, 1.0) * 30000))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = HZ
	sound.data = pcm
	if loop:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = samples
	return sound


func toggle() -> void:
	enabled = not enabled
	if not enabled:
		engine.stop()
		transient.stop()
		switch.stop()
		motor.stop()
		ratchet.stop()
		flow.stop()
		soles.stop()


func click() -> void:
	if enabled:
		strike(switch)


func strike(player: AudioStreamPlayer) -> void:
	player.play()
	struck.emit(player)


func construction_sound(vessel: Dictionary, seat: int) -> float:
	var f: Dictionary = vessel.ops.get("fit",{})
	var last: Dictionary = previous.get("ops",{}).get("fit",{})
	if f.is_empty() or f.stage!="work": return 0.0
	for key: String in ["beam","install"]:
		if key not in f: continue
		var before: Dictionary = last.get(key,{})
		if key=="beam" and f.beam.phase=="reel": return 0.46
		for i in 2:
			var end: Dictionary = f[key].ends[i]
			if not end.driver or seat not in [0,int(end.driver)]: continue
			var age: float = vessel.time-end.started
			if before.is_empty() or before.ends[i].driver!=end.driver or floori(age*9)>floori((previous.time-end.started)*9):
				strike(ratchet)
			return clampf(0.94-age*0.095,0.42,0.94)
	if f.driver and seat in [0,int(f.driver)]:
		var age: float = vessel.time-f.started
		# The pitch sags as the nut takes up load. Each ratchet click
		# comes from this suit, transmitted through the tool handle.
		if last.get("driver")!=f.driver or floori(age*9)>floori((previous.time-last.started)*9):
			strike(ratchet)
		return clampf(0.94-age*0.17,0.42,0.94)
	if f.checker and seat in [0,int(f.checker)]: return 0.36
	return 0.46 if f.item=="reeling" else 0.0


func station_contact(ops: Dictionary) -> void:
	var f: Dictionary = ops.get("fit",{})
	var last: Dictionary = previous.ops.get("fit",{})
	if last.is_empty() and f.is_empty():
		if previous.ops.operation not in ["transfer_cases","transfer_pallet"] or ops.operation!="": return
		transient.stream = catch
	elif f.is_empty():
		if last.stage!="deploy": return
		transient.stream = lock
	elif last.is_empty() or f.stage!=last.stage:
		transient.stream = catch
	elif f.verified!=last.verified:
		transient.stream = lock
	elif "beam" in f or "install" in f:
		var key := "beam" if "beam" in f else "install"
		var before: Dictionary = last.get(key,{})
		var now: Dictionary = f[key]
		var sound: AudioStream
		if before.is_empty() or before.get("phase")!=now.get("phase") or before.get("pin")!=now.get("pin"):
			sound = catch
		else:
			for i in 2:
				var prior: Dictionary = before.ends[i]
				var end: Dictionary = now.ends[i]
				if prior.get("held")!=end.get("held"): sound = latch
				if end.result!="" and end.result!=prior.result: sound = lock if end.result=="seated" else clip
		if not sound: return
		transient.stream = sound
	elif f.bolts!=last.bolts or f.item!=last.item:
		transient.stream = latch if f.item in ["carried","fitted"] else clip
	elif f.result!=last.result and f.result in ["slip","early","interrupted"]:
		transient.stream = clip
	else:
		return
	strike(transient)


func drive_sound(vessel: Dictionary, seat: int=0) -> void:
	# Follow accepted motion, including the short run-down after release.
	# The motor stays quiet when the brake is on or the arm is at rest.
	var w: Dictionary = vessel.work
	var effort := Vector2(w.vx,w.vy).length()
	if vessel.ops.operation!="": effort = 0.53
	if "fit" in vessel.ops: effort = maxf(effort,construction_sound(vessel,seat))
	var expedition: Dictionary = vessel.get("expedition",{})
	if expedition.get("phase")=="commission":
		var rates: Array = expedition.setup.rates
		effort = 0.54*maxf(absf(rates[0]),absf(rates[1]))
	elif expedition.get("phase") in ["survey","haul","return","build"]:
		var r: Dictionary = expedition.rover
		# Chassis vibration reaches the suited crew through the seats.
		if not r.remote and r.grounded and str(seat) not in expedition.get("walkers",{}):
			effort = minf(0.82,absf(r.speed)*0.103+absf(r.force)*0.063)
			if r.unload>0: effort = 0.38+0.07*sin(9.0*r.unload)
			if r.scoop: effort = maxf(effort,r.depth*(0.39+0.16*absf(r.speed)+0.06*sin(43.0*vessel.time)))
		for who: String in expedition.get("walkers",{}):
			if seat!=0 and int(who)!=seat: continue
			var boot: Dictionary = expedition.walkers[who]
			var past: Dictionary = previous.get("expedition",{}).get("walkers",{}).get(who,{})
			if boot.tool!="":
				var level: float = {"core":0.74,"driver":0.55,"welder":0.93,"level":0.15,"sensor":0.32,
					"sinter":0.29,"lift":0.33,"lay":0.61,
					"take":0.24,"mount":0.57,"pressure":0.37,"align":0.18,"crimp":0.49}[boot.tool]
				effort = maxf(effort,level+0.048*sin(boot.age*49.0))
			if past.is_empty(): continue
			# Contact reaches this player's helmet through the suit only.
			if boot.grounded and (boot.touches>past.touches or (boot.stance==0 and floori(boot.metres/0.46)>floori(past.metres/0.46))):
				soles.pitch_scale = 0.87 if boot.touches>past.touches else 1.0+0.1*sin(boot.metres*3.1)
				strike(soles)
			if boot.tool=="driver" and floori(boot.age*8.0)>floori(past.age*8.0): strike(ratchet)
			if boot.tool=="lay" and past.tool=="lay":
				if floori(boot.age-Field.INSERT)>floori(past.age-Field.INSERT): strike(ratchet)
			if boot.fade>past.fade and boot.result!="":
				transient.stream = clip if boot.result in ["Too loose","Too tight","Missed band"] else catch
				strike(transient)
	if effort>0.037:
		motor.volume_db = lerpf(-35.0,-22.0,effort)
		motor.pitch_scale = 0.51+effort*0.49
		if not motor.playing: motor.play()
	elif motor.playing:
		motor.stop()


func air_sound(state: Dictionary, seat: int) -> void:
	var s: Dictionary = state.vessel
	var heat := smoothstep(0.008,0.23,s.recovery.heat) if not s.impacted else 0.0
	var pulse := 0.0
	var jets: Dictionary = s.lander.get("release",{}).get("jets",{})
	if not jets.is_empty():
		pulse = Vector3(jets.x,jets.y,jets.z).length()*0.72
	if "approach" in s.lander:
		var port: Dictionary = s.lander.approach
		pulse = Vector3(port.translation,port.jet_side,port.jet_ahead).length()
	# Monitor gas flow through the pack being worn. Seat zero mixes
	# both packs in the side-by-side demonstration.
	for who: String in state.suits:
		if seat!=0 and int(who)!=seat: continue
		var suit: Dictionary = state.suits[who]
		var turn := Vector3(suit.jet_x,suit.jet_y,suit.jet_z).length()
		var move := Vector3(suit.ax,suit.ay,suit.az).length()/2.8
		pulse = maxf(pulse,maxf(turn,move))
	if pulse>0.08 or heat>0.01:
		flow.volume_db = lerpf(-36,-16,heat) if heat>0 else lerpf(-33,-23,minf(pulse,1.0))
		flow.pitch_scale = 0.53+heat*0.19 if heat>0 else 1.28
		if not flow.playing: flow.play()
	elif flow.playing:
		flow.stop()


func observe(state: Dictionary, seat: int=0) -> void:
	if not enabled or not state.has("vessel"):
		if engine.playing:
			engine.stop()
		if motor.playing:
			motor.stop()
		if flow.playing:
			flow.stop()
		previous = {}
		return
	var vessel: Dictionary = state.vessel
	drive_sound(vessel,seat)
	air_sound(state,seat)
	if vessel.throttle > 0:
		engine.volume_db = lerpf(-34.0, -13.0, sqrt(vessel.throttle))
		engine.pitch_scale = 0.73 + 0.4 * vessel.throttle
		if not engine.playing:
			engine.play()
	elif engine.playing:
		engine.stop()
	if not previous.is_empty():
		if previous.stage != vessel.stage or previous.impacted != vessel.impacted or previous.recovery.released!=vessel.recovery.released or previous.ops.get("fairing_at")!=vessel.ops.get("fairing_at"):
			transient.stream = separation
			strike(transient)
		elif previous.lander.is_empty()!=vessel.lander.is_empty():
			transient.stream = lock if vessel.lander.is_empty() else catch
			strike(transient)
		elif not vessel.lander.is_empty() and previous.lander.gear!=vessel.lander.gear:
			transient.stream = latch
			strike(transient)
		elif vessel.lander.get("phase") in ["surface","handover"] and previous.lander.get("phase") in ["descent","docking"]:
			transient.stream = lock if vessel.lander.phase=="handover" else catch
			strike(transient)
		elif vessel.lander.get("approach",{}).get("state") in ["capture","locking"] and vessel.lander.approach.state!=previous.lander.get("approach",{}).get("state"):
			transient.stream = catch if vessel.lander.approach.state=="capture" else latch
			strike(transient)
		elif previous.recovery.phase!=vessel.recovery.phase and vessel.recovery.phase in ["drogue","mains"]:
			transient.stream = catch
			strike(transient)
		elif vessel.ops.state!=previous.ops.state and vessel.ops.target in ["harbor","waystation"] and vessel.ops.state in ["capture","locking","docked","releasing"]:
			transient.stream = lock if vessel.ops.state=="docked" else (catch if vessel.ops.state=="capture" else latch)
			strike(transient)
		elif vessel.ops.target=="waystation" and vessel.ops.state=="docked":
			station_contact(vessel.ops)
		elif vessel.work.routed and not previous.work.routed:
			transient.stream = clip
			strike(transient)
		elif previous.work.fitted!=vessel.work.fitted or previous.work.fastened!=vessel.work.fastened or previous.work.braced!=vessel.work.braced:
			transient.stream = latch
			strike(transient)
		elif vessel.work.fitted and floori(vessel.work.stroke*10)>floori(previous.work.stroke*10):
			# One click per tooth passed. Stalling under load is silent.
			strike(ratchet)
		elif vessel.get("expedition",{}).get("phase")!=previous.get("expedition",{}).get("phase") and not vessel.get("expedition",{}).is_empty():
			transient.stream = lock if vessel.expedition.phase=="return" else latch
			strike(transient)
		elif previous.panel != vessel.panel:
			transient.stream = latch
			strike(transient)
	previous = vessel
