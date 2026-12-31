# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## The two ends must be physically coupled, even after a seat change.
## All pilot actions use the public command path. Geometry fixtures are
## separate from flight state so the crew never get a free placement.
const Pilot := preload("res://tests/assembly_pilot.gd")
const Beam := Pilot.Beam
const Motion := Beam.Motion
const Walk := Beam.Walk
const Link := Pilot.Link
const Session := Pilot.Session
const Guide := preload("res://game/ui/team_lift.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		if failures<12: printerr("FAIL ",message)
		failures += 1


func open_lab(paired: bool=true, both: bool=true) -> Pilot:
	var host := Session.new()
	host.debug_shortcuts = true
	if paired: host.join()
	check(host.command(1,{"op":"eva_lab","kind":"beam"})=="","explicit developer beam exercise")
	var crew := Pilot.new(host)
	crew.act(1,"eva")
	if paired and both: crew.act(2,"eva")
	check(crew.error=="",crew.error)
	if both: crew.take_beam()
	check(crew.error=="","grip "+crew.error)
	return crew


func wire(host: Session) -> Dictionary:
	return JSON.parse_string(JSON.stringify(host.snapshot()))


func mass_and_momentum() -> void:
	var crew := open_lab(true,false)
	var host := crew.host
	var b: Dictionary = host.flight.s.ops.fit.beam
	crew.act(1,"approach")
	crew.wait_for(1)
	crew.act(1,"grab")
	crew.fire(1,Vector3.UP)
	host.advance(0.61)
	check(b.phase=="rack" and Walk.position(b.body)==Motion.RACK,"guest aboard never supplies thrust")
	crew.act(2,"eva")
	crew.act(2,"approach")
	crew.wait_for(2)
	crew.act(2,"grab")
	check(b.phase=="flight" and crew.error=="","only the second grip frees the member")
	for op: String in ["seat","drive","board","switch_job","recall","commission"]:
		check(host.command(1,{"op":op})!="","reject "+op+" while carrying on the rack")
	for who in [1,2]: crew.fire(who,Vector3.UP)
	host.advance(0.18)
	var v := Walk.velocity(b.body)
	var expected := 0.18*Motion.ACCEL*2*Motion.CREW/(2*Motion.CREW+Motion.KG)
	check(absf(v.y-expected)<0.00005 and v.y<Motion.ACCEL*0.18,"acceleration includes two crew and the 84 kg frame")
	check(Walk.angular(b.body).length()<0.0001,"matched thrust translates")
	crew.fire(1,Vector3.DOWN)
	crew.fire(2,Vector3.UP)
	host.advance(0.21)
	check(Walk.angular(b.body).z>0.15 and v.distance_to(Walk.velocity(b.body))<0.0001,"opposed jets provide a pure couple")
	var p := Walk.position(b.body)
	for who in [1,2]: crew.fire(who,Vector3.ZERO)
	host.advance(0.4)
	check(Walk.position(b.body).distance_to(p+v*0.4)<0.0001,"zero throttle coasts")
	for i in 2:
		var suit: Dictionary = host.flight.eva.suits[str(i+1)]
		var grip := Walk.position(suit)+Walk.attitude(suit)*Beam.HOLD
		check(Motion.point(b.body,i).distance_to(grip)<0.0001,"fixed hand transform during spin")
	check(Link.valid_snapshot(wire(host)),"rotating packet")
	var right: Dictionary = host.flight.eva.suits["2"]
	var vel := Walk.velocity(right)
	check(vel.distance_to(v)>0.18,"tangential speed at a grip")
	crew.act(2,"grab")
	check(not right.coupled and Walk.velocity(right).distance_to(vel)<0.0001,"release keeps tangential velocity")
	check(host.command(2,{"op":"recall"})!="","cannot reel through a partner's grip")
	crew.act(1,"grab")
	var after := Walk.position(b.body)
	host.advance(0.38)
	check(Walk.position(b.body).distance_to(after+v*0.38)<0.0001,"loose beam retains momentum")
	crew.act(2,"recall")
	host.advance(0.055)
	check(b.phase=="reel" and Link.valid_snapshot(wire(host)),"retrieval line")
	host.advance(4.0)
	check(b.phase=="rack" and Walk.position(b.body)==Motion.RACK and crew.error=="","recovered independent of job")


func pivot_and_driver() -> void:
	var crew := open_lab()
	var host := crew.host
	var f: Dictionary = host.flight.s.ops.fit
	var b: Dictionary = f.beam
	crew.beam_crew("index_unit")
	# Approach slightly off centre. Trim the far shoe about the first
	# catch using a single pack, then damp the rotation with both.
	for tick in 32:
		for i in [1,2]: crew.fire(i,Vector3.UP)
		host.advance(0.1)
	crew.beam_crew("brake")
	host.advance(1.45)
	for tick in 10:
		for i in [1,2]: crew.fire(i,Vector3.FORWARD)
		host.advance(0.105)
	crew.beam_crew("brake")
	host.advance(1.6)
	crew.act(1,"seat")
	host.advance(0.44)
	check(b.pin==0 and host.command(1,{"op":"seat"})!="","same shoe cannot catch twice")
	crew.beam_crew("index_unit")
	crew.fire(2,Vector3.DOWN)
	host.advance(0.56)
	check(Motion.point(b.body,0).distance_to(Motion.target(0))<0.0005,"first end cannot slide")
	check(Motion.point(b.body,1).distance_to(Motion.target(1))>0.10,"free end rotates")
	crew.beam_crew("brake")
	crew.beam_crew("index_unit")
	host.advance(3.2)
	check(Beam.can_pin(b,1) and Link.valid_snapshot(wire(host)),"level and brake about a pivot")
	crew.act(2,"seat")
	host.advance(0.15)
	check(b.phase=="lock" and Link.valid_snapshot(wire(host)),"physical closing stroke")
	host.advance(0.66)
	check(b.phase=="bolts" and not f.verified,"the catches alone do not enable commissioning")
	crew.beam_crew("approach")
	for seat in [1,2]: crew.wait_for(seat)
	crew.beam_crew("drive")
	host.advance(0.41)
	crew.act(1,"release_driver")
	host.advance(2.42)
	check(b.ends[0].result=="early" and b.ends[1].result=="slip","independent driver clutch limits")
	crew.beam_crew("drive")
	host.advance(Beam.TORQUE[0]/Beam.RATE)
	crew.act(1,"release_driver")
	check(b.ends[0].done and b.ends[1].driver==2 and not f.verified,"no second bolt by proxy")
	host.leave()
	crew.paired = false
	check(b.ends[0].done and b.ends[1].driver==0 and not f.verified,"lost guest releases only their tool")
	crew.act(1,"approach")
	crew.wait_for(1)
	crew.act(1,"drive")
	host.advance(Beam.TORQUE[1]/Beam.RATE)
	crew.act(1,"release_driver")
	check(crew.error=="" and f.verified and b.phase=="fixed","solo completes interrupted lift "+crew.error)


func reconnect() -> void:
	var waiting := open_lab(true,false)
	waiting.act(1,"approach")
	waiting.wait_for(1)
	waiting.act(1,"grab")
	waiting.fire(1,Vector3.UP)
	waiting.host.leave()
	var start: Dictionary = waiting.host.flight.s.ops.fit.beam
	waiting.host.advance(0.65)
	check(start.phase=="flight" and start.ends[0].held and start.ends[0].brake,"sling takes the empty end after disconnect at rack")
	check(Walk.position(start.body).is_equal_approx(Motion.RACK),"discard pending thrust when taking the load")
	var crew := open_lab(false)
	var host := crew.host
	var f: Dictionary = host.flight.s.ops.fit
	check(host.snapshot().vessel.ops.fit.beam.assist,"sling visible in solo")
	crew.fire(1,Vector3.UP)
	host.advance(0.25)
	check(Walk.angular(f.beam.body).is_zero_approx(),"sling mirrors the burn")
	host.join()
	crew.paired = true
	var state := wire(host)
	check(Link.valid_snapshot(state) and not state.vessel.ops.fit.beam.assist and f.beam.ends[0].brake,"join removes the sling and cuts the burn")
	host.advance(1.0)
	crew.act(2,"eva")
	crew.act(2,"approach")
	crew.wait_for(2)
	crew.act(2,"grab")
	check(f.beam.ends[1].held and Link.valid_snapshot(wire(host)),"new crew can take over "+crew.error)
	host.leave()
	crew.paired = false
	check(f.beam.ends[0].held and not f.beam.ends[1].held and host.snapshot().vessel.ops.fit.beam.assist,"lost grip transfers to tag line")
	crew.fly_beam()
	crew.wrench_beam()
	check(crew.error=="" and f.verified,"finish after crew change "+crew.error)


func stopping_cues() -> void:
	for paired in [true,false]:
		var crew := open_lab(paired)
		var host := crew.host
		var b: Dictionary = host.flight.s.ops.fit.beam
		crew.beam_crew("index_unit")
		host.advance(2.0)
		for axis: Vector3 in [Vector3.UP,Vector3.FORWARD]:
			var under_thrust := 0.0
			for j in 90:
				crew.fire(1,axis)
				if paired: crew.fire(2,axis)
				host.advance(0.06)
				var cue := Guide.flying(b,host.snapshot().suits["1"],paired)
				if cue.action=="brake":
					under_thrust = (j+1)*0.06
					break
			check(under_thrust>0,"braking prompt along "+str(axis))
			host.advance(0.18)
			var before := Walk.position(b.body)
			var projected := Motion.runout(Walk.velocity(b.body).length())
			crew.beam_crew("brake")
			host.advance(1.7)
			var end := Walk.position(b.body)
			check(absf(end.distance_to(before)-projected)<0.02,"matched brake distance")
			check(absf((Motion.GOAL-end).dot(axis))<Beam.CAPTURE,"brake prompt leaves a capturable error "+str(Motion.GOAL-end))
		check(Beam.can_pin(b,0) and Beam.can_pin(b,1),"following prompts reaches catches "+str(b.body))


func packets() -> void:
	var crew := open_lab()
	var state := wire(crew.host)
	check(Link.valid_snapshot(state),"valid shared beam")
	for issue: String in ["phase","credit","owner","pin","short","q","pose","velocity","driver","hand","role","joint","assist","inconsistent"]:
		var other := state.duplicate(true)
		var b: Dictionary = other.vessel.ops.fit.beam
		match issue:
			"phase": b.phase = "fixed"
			"credit": other.vessel.ops.fit.verified = true
			"owner": other.suits["2"].end_id = 0
			"pin": b.pin = 0
			"short": b.ends.pop_front()
			"q": b.body.qx = 0.7
			"pose": b.body.y += 0.33
			"velocity": b.body.vx = 1.0
			"driver": b.ends[1].driver = 1
			"hand": b.ends[1].held = false
			"role": other.suits["1"].station = "rig"
			"joint": b.ends[0].done = true
			"inconsistent": other.suits.erase("1")
			"assist": b.assist = true
		check(not Link.valid_snapshot(other),"reject inconsistent packet "+issue)


func _initialize() -> void:
	mass_and_momentum()
	pivot_and_driver()
	reconnect()
	stopping_cues()
	packets()
	print(checks," two-ended lift checks: ",failures," failures")
	quit(int(failures>0))
