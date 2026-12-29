# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Crew checklist used by full program flights and the rendering tests.
## All motion and work are real host commands, including the final pulse.
const Session := preload("res://game/model/session.gd")
const Link := preload("res://game/net/link.gd")
const Yard := Session.Flight.Yard
const Beam := Yard.Beam
const Motion := Beam.Motion
var host: Session
var pilot: int
var technician: int
var paired: bool
var capture: Callable
var error := ""


func _init(session: Session, observer: Callable=Callable()) -> void:
	host = session
	pilot = host.pilot
	paired = host.crew.size()==2
	technician = 3-pilot if paired else pilot
	capture = observer


func act(player: int, op: String) -> void:
	if error!="": return
	var issue := host.command(player,{"op":op})
	if issue!="": error = "%d %s · %s" % [player,op,issue]


func moment(tag: String) -> void:
	if error!="": return
	if paired and not Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))):
		error = "invalid replicated state at "+tag
		return
	if capture.is_valid(): capture.call(tag)


func wait_for(player: int, standoff: bool=false) -> void:
	if error!="": return
	var s := host.flight.s
	for i in range(160):
		host.advance(0.1)
		var suit: Dictionary = host.flight.eva.suits[str(player)]
		var info := Yard.telemetry(s,suit,paired)
		if info.ready or (standoff and not suit.auto and suit.mode=="hold" and Yard.Walk.angular(suit).length()<0.03): return
		if i==159: error = "missed "+str([player,info,suit])


func bolt() -> void:
	if error!="": return
	var f: Dictionary = host.flight.s.ops.fit
	var count: int = f.bolts
	act(technician,"drive")
	host.advance(Yard.requested(f)/Yard.RATE)
	moment("torque-"+str(count))
	act(technician,"release_driver")
	if error=="" and f.bolts!=count+1: error = "torque · "+str(f)


func assemble() -> String:
	# The top fastener can be driven while the connector is in transit.
	act(pilot,"eva")
	if paired: act(technician,"eva")
	moment("hatch")
	act(pilot,"approach")
	if paired: act(technician,"approach")
	wait_for(pilot)
	moment("rack")
	act(pilot,"grab")
	act(pilot,"approach")
	host.advance(1.0)
	moment("carrying")
	if paired:
		wait_for(technician)
		bolt()
		act(technician,"approach")
	wait_for(pilot,true)
	moment("standoff")
	if error=="" and Yard.ROLL[host.flight.s.ops.fit.kind]!=0:
		act(pilot,"index_unit")
		host.advance(2.4)
		moment("keyed")
	act(pilot,"pulse_in")
	wait_for(pilot)
	moment("in-range")
	act(pilot,"seat")
	moment("latched")
	if not paired:
		act(pilot,"approach")
		wait_for(pilot)
		bolt()
		act(pilot,"approach")
	wait_for(technician)
	bolt()
	if not paired: act(pilot,"approach")
	wait_for(pilot)
	act(pilot,"test_joint")
	host.advance(Yard.TEST_TIME+0.25)
	if "beam" in host.flight.s.ops.fit: beam()
	elif "install" in host.flight.s.ops.fit: install()
	moment("verified")
	act(pilot,"board")
	if paired: act(technician,"board")
	host.advance(13.0)
	if error!="" or not host.flight.eva.suits.is_empty(): return error if error!="" else "blocked return"
	moment("inside")
	act(technician,"commission")
	host.advance(Yard.UNFOLD*0.5)
	moment("unfolding")
	host.advance(Yard.UNFOLD)
	moment("online")
	return error


func beam_crew(op: String) -> void:
	act(1,op)
	if paired: act(2,op)


func fire(player: int, axis: Vector3) -> void:
	if error!="": return
	var issue := host.command(player,{"op":"move","x":axis.x,"y":axis.y,"z":axis.z})
	if issue!="": error = "%d RCS · %s" % [player,issue]


func take_beam() -> void:
	moment("beam-rack")
	beam_crew("approach")
	wait_for(1)
	if paired: wait_for(2)
	beam_crew("grab")
	moment("beam-grab")


func fly_beam() -> void:
	if error!="": return
	var b: Dictionary = host.flight.s.ops.fit.beam
	beam_crew("index_unit")
	for tick in 180:
		var gap := Motion.GOAL-Yard.Walk.position(b.body)
		var drift := Yard.Walk.velocity(b.body)
		if gap.length()<0.105 and drift.length()<0.2: break
		var aim := (gap*1.65).limit_length(1.38)
		var thrust := ((aim-drift)*3.2).limit_length()
		fire(1,thrust)
		if paired: fire(2,thrust)
		host.advance(0.10)
		if tick==20: moment("beam-flight")
		if tick==179: error = "beam missed "+str([gap,drift,b])
	beam_crew("brake")
	host.advance(0.50)
	moment("beam-near")
	act(1,"seat")
	moment("beam-pivot")
	host.advance(0.25)
	act(2 if paired else 1,"seat")
	host.advance(0.75)
	moment("beam-locked")


func wrench_beam() -> void:
	beam_crew("approach")
	wait_for(1)
	if paired: wait_for(2)
	beam_crew("drive")
	host.advance(Beam.TORQUE[0]/Beam.RATE)
	moment("beam-torque")
	act(1,"release_driver")
	if not paired:
		act(1,"approach")
		wait_for(1)
		act(1,"drive")
	host.advance((Beam.TORQUE[1]-(Beam.TORQUE[0] if paired else 0))/Beam.RATE)
	act(2 if paired else 1,"release_driver")
	if error=="" and not host.flight.s.ops.fit.verified: error = "beam not verified"


func beam() -> void:
	take_beam()
	fly_beam()
	wrench_beam()


func install() -> void:
	if error!="": return
	var f: Dictionary = host.flight.s.ops.fit
	moment("frame-released")
	for j in Yard.Install.count(f):
		for i in 2:
			if f.install.ends[i].step>j: continue
			var seat := i+1 if paired else 1
			act(seat,"approach")
			wait_for(seat)
			if error!="": return
			act(seat,"drive")
			var seconds := Yard.Install.remaining(f,i)+Yard.Install.torque(f,i)/Yard.RATE
			host.advance(seconds*0.49)
			moment("fit-%d-%d" % [j,i])
			host.advance(seconds*0.51)
			act(seat,"release_driver")
			if error=="" and f.install.ends[i].step!=j+1: error = "missed feed "+str(f.install)
			if error!="": return
		moment("ring-"+str(j))
