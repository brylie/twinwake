# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Crew checklist used by full program flights and the rendering tests.
## All motion and work are real host commands, including the final pulse.
const Session := preload("res://game/model/session.gd")
const Link := preload("res://game/net/link.gd")
const Yard := Session.Flight.Yard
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
