# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Two real endpoints. Exchange jobs before exit, leave the support, lose
## the remote seat under load, save, restore and finish the same job.
const Pilot := preload("res://tests/pilot.gd")
const Link := preload("res://game/net/link.gd")
const Session := preload("res://game/model/session.gd")
const Archive := preload("res://game/model/archive.gd")
const Work := preload("res://game/model/maintenance.gd")
const Walk := preload("res://game/model/spacewalk.gd")
const UI := preload("res://game/ui/worksite.gd")
var host := Link.new()
var guest := Link.new()
var failures := 0
var count := 0


func check(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",why," · ",host.notice," / ",guest.notice)


func exchange(dt: float=0.0) -> void:
	for i in range(12):
		guest.tick(0)
		host.tick(dt if i==6 else 0.0)
		OS.delay_msec(2)


func reconnect() -> void:
	guest.join("127.0.0.1",host.server.get_local_port())
	exchange()
	check(guest.agreed and guest.state.get("assignment")==host.authority.assignment,"Full station snapshot on join")


func both_outside() -> void:
	guest.send({"op":"eva"})
	host.send({"op":"eva"})
	exchange()
	host.send({"op":"approach"})
	guest.send({"op":"approach"})
	exchange(9)
	if not guest.agreed: return
	var suits: Dictionary = guest.state.suits
	check(suits.size()==2 and suits["2"].station=="desk" and suits["1"].station=="site","Swapped station assignment")
	check(suits["1"].ready and suits["2"].ready and Walk.position(suits["1"]).distance_to(Walk.position(suits["2"]))>4.0,"Both routes reach distinct stations")


func paired() -> void:
	var pilot := Pilot.new()
	pilot.basics()
	check(pilot.failures==0,"Earned prerequisite orbits")
	if not host.host(0,"127.0.0.1",pilot.folder):
		check(false,"Host")
		return
	reconnect()
	guest.send({"op":"assignment","id":"eva"})
	exchange()
	check(guest.state.assignment=="","Host selects")
	pilot.host = host.authority
	pilot.research_for("eva")
	host.send({"op":"assignment","id":"eva"})
	pilot.assemble()
	host.sync()
	exchange()
	guest.send({"op":"attach","kind":"gravity","revision":guest.state.design.revision})
	guest.send({"op":"release"})
	exchange()
	host.send({"op":"launch","guided":true,"revision":host.state.design.revision})
	host.send({"op":"ignite"})
	exchange(136)
	host.send({"op":"stage"})
	exchange(3)
	var f := host.authority.flight
	if not f or not guest.agreed:
		check(false,"Both seats in orbit")
		return
	host.send({"op":"power"})
	check(not f.s.ops.power,"Engineer owns deployment")
	guest.send({"op":"power"})
	exchange(3)
	check(f.s.ops.power and guest.state.vessel.ops.power,"Solar wings deployed over TCP")
	host.send({"op":"pass"})
	exchange()
	check(guest.state.pilot==2,"Partner pilots")
	both_outside()
	if failures: return
	var w: Dictionary = f.s.work
	check(w.operator==2 and w.kind=="wing","Pilot starts at the support")
	guest.send({"op":"pass"})
	exchange()
	check(guest.state.pilot==1 and w.operator==2,"Pilot transfer does not move stations")
	host.send({"op":"reserve_power"})
	guest.send({"op":"inspect"})
	exchange()
	check(not w.reserve and not w.surveyed,"No reaching across the craft")
	host.send({"op":"inspect"})
	guest.send({"op":"reserve_power"})
	exchange()
	check(w.reserve and w.surveyed and guest.state.vessel.work.surveyed,"Inspection automatically shared")
	guest.send({"op":"drive","x":0.1,"y":1.0})
	exchange()
	check(w.pulse==0.0,"No second axis on the wing")
	guest.send(Pilot.Tools.pulse(w))
	exchange(0.18)
	check(not Work.aligned(w) and absf(w.position)>0.0,"Servo position shared in transit")
	for i in range(50):
		if Work.aligned(w): break
		guest.send(Pilot.Tools.pulse(w))
		exchange(0.1)
	guest.send({"op":"brace"})
	exchange()
	check(w.braced,"Remote operator held the stop")
	for bad: String in ["role","module","tool","progress","attitude","pulse","axis","live"]:
		var sample: Dictionary = host.state.duplicate(true)
		match bad:
			"role": sample.suits["2"].station = "site"
			"module": sample.vessel.work.kind = "kite"
			"tool": sample.vessel.work.packed = true
			"progress": sample.vessel.work.stroke = 2
			"attitude": sample.suits["1"].qw = 17
			"pulse": sample.vessel.work.pulse = -1
			"axis": sample.vessel.work.lift = 0.3
			"live": sample.vessel.work.reserve = false
		check(not Link.valid_snapshot(sample),"Reject invalid "+bad)
	host.send({"op":"fit_tool"})
	host.send(Pilot.Tools.advance_crank(w))
	exchange(0.43)
	check(w.stroke>0 and not w.fastened,"Working under load")
	var retained: float = w.stroke
	host.send({"op":"spin","x":0.0,"y":1.0,"z":0.0})
	exchange(0.26)
	check(not w.fitted and not w.packed and w.stroke==retained,"Moving the suit removes the tool and leaves the ratchet set")
	check(not guest.state.vessel.work.fitted,"The operator sees the bare hinge too")
	host.send({"op":"approach"})
	exchange(7)
	host.send({"op":"fit_tool"})
	exchange()
	check(w.fitted and w.stroke==retained,"The technician can remount at the same angle")
	guest.send({"op":"board"})
	exchange(0.25)
	host.send(Pilot.Tools.advance_crank(w))
	check(w.stroke==retained,"Unattended support cannot be used")
	guest.send({"op":"approach"})
	exchange(7)
	host.send(Pilot.Tools.advance_crank(w))
	exchange(0.41)
	check(w.stroke>retained,"Turn restarted")
	guest.stop()
	exchange()
	check(host.authority.crew==[1] and f.eva.suits.size()==1 and not w.fitted and w.braced and w.stroke>retained,"Crew loss returns the crank to the suit and preserves the ratchet")
	host.send({"op":"board"})
	exchange(9)
	host.send({"op":"save"})
	var first := w.duplicate(true)
	check(host.state.has_campaign,"Save a partially repaired wing aboard")
	host.send({"op":"hangar"})
	host.send({"op":"resume"})
	f = host.authority.flight
	if not f:
		check(false,"Restore")
		return
	w = f.s.work
	for key: String in first:
		if first[key] is float:
			check(absf(w[key]-first[key])<1.0e-12,"Same restored reading "+key)
		else:
			check(w[key]==first[key],"Retained "+key)
	check(f.s.panel=="inspected","Partial repair preserved")
	reconnect()
	both_outside()
	if failures: return
	host.send({"op":"fit_tool"})
	for i in range(12):
		host.send(Pilot.Tools.advance_crank(w))
		exchange(0.1)
	check(Work.error(w).length()>Work.MAX_LOAD and not w.fastened,"A static motor cannot finish a paired repair")
	for i in range(90):
		if w.fastened: break
		guest.send(Pilot.Tools.pulse(w))
		if Work.error(w).length()<=Work.MAX_LOAD:
			host.send(Pilot.Tools.advance_crank(w))
		exchange(0.1)
	check(w.fastened and not w.tested and w.fitted,"Host technician finishes after reconnect")
	host.send({"op":"remove_tool"})
	exchange(0.7)
	check(w.packed and not w.fitted and guest.state.vessel.work.packed,"No tool left behind")
	var positions := [Walk.position(host.state.suits["1"]),Walk.position(host.state.suits["2"])]
	guest.send({"op":"restore_power"})
	exchange(0.65)
	check(f.s.panel=="fixed" and f.s.science.has("Ardin") and f.eva.greeting<0,"Guest tests power and sensor records science")
	check(Walk.position(host.state.suits["1"])==positions[0] and Walk.position(host.state.suits["2"])==positions[1],"No movement after a repair")
	host.send({"op":"meet"})
	exchange(8)
	check(f.eva.greeting<0 and Walk.position(host.state.suits["2"])==positions[1],"Invitation never pulls a partner along")
	guest.send({"op":"meet"})
	exchange(9)
	check(guest.state.greeting>=0,"Both opted in")
	host.send({"op":"board"})
	exchange(8)
	check(f.eva.suits.size()==1 and "boarded" not in Session.Program.marks(f.events,f.s),"One still outside")
	guest.stop()
	exchange()
	check("boarded" in Session.Program.marks(f.events,f.s) and f.eva.suits.is_empty(),"Last seat disconnect completes boarding")
	solo_service(pilot)
	# A broken host file must never be replaced by an empty program.
	var broken := {"format":1,"records":{"land":{}}}
	check(host.authority.archive.write(Archive.PROGRAM,broken)=="","Damaged test ledger")
	var recovered := Session.new(pilot.folder)
	check(recovered.damaged_program and recovered.records.is_empty(),"Bad ledger does not grant flights")
	var new_program := Pilot.new()
	new_program.folder = pilot.folder
	new_program.launch("hop")
	# Finish a real flight. The new award is local to this session while
	# the original damaged file remains available for manual recovery.
	var attempt := new_program.host
	for _i in range(1200):
		attempt.advance(0.25)
		var s: Dictionary = attempt.flight.s
		if s.impacted or s.recovery.phase=="splash": break
		if Pilot.Recovery.can_release(s): new_program.act("release_pod")
		if Pilot.Recovery.can_deploy(s): new_program.act("deploy")
	check(new_program.failures==0 and attempt.scored and "hop" in attempt.records,"New award kept in memory")
	check(recovered.archive.read(Archive.PROGRAM).get("records")==broken.records,"Preserve original data")


func solo_service(pilot: Pilot) -> void:
	pilot.branch("relay")
	pilot.branch("eva")
	pilot.launch("service")
	pilot.power()
	pilot.act("rendezvous",{"target":"kite"})
	pilot.go_plan()
	pilot.go_plan()
	pilot.host.advance(5.5)
	pilot.act("close")
	pilot.host.advance(42)
	pilot.act("final")
	pilot.host.advance(24)
	pilot.act("open_bay")
	pilot.host.advance(2)
	pilot.act("grapple")
	pilot.host.advance(7)
	pilot.host.leave()
	check(pilot.failures==0 and pilot.f.s.ops.state=="grappled","Kite berthed, partner disconnects")
	if failures: return
	solo(pilot.host)
	pilot.act("release_sat")
	for i in range(280):
		if pilot.f.s.ops.state=="": break
		pilot.host.advance(0.25)
	check(pilot.failures==0 and pilot.f.s.ops.state=="","Solo release and clearance")


func solo(h: Session, wing: bool=false) -> void:
	var act := func(op: String, data: Dictionary={}) -> void:
		var cmd := {"op":op}
		cmd.merge(data)
		var problem := h.command(1,cmd)
		check(problem.is_empty(),"Solo "+op+"  "+problem)
	var kite := h.assignment=="service"
	if not kite:
		if wing:
			act.call("attach",{"kind":"solar","revision":h.design.revision})
			act.call("release")
		act.call("launch",{"guided":true,"revision":h.design.revision})
		act.call("ignite")
		h.advance(136)
		act.call("stage")
		h.advance(3)
		if wing:
			act.call("power")
			h.advance(3)
	act.call("eva")
	var w: Dictionary = h.flight.s.work
	check(w.kind==("kite" if kite else ("wing" if wing else "panel")),"The selected equipment determines the fault")
	var circuit := ["site","desk","site","desk"]
	for place: String in circuit:
		var state := h.snapshot()
		check(state.suits["1"].station==place and UI.advise(state,1).action=="approach","Solo directs next station")
		act.call("approach")
		h.advance(10)
		check(h.snapshot().suits["1"].ready,"Solo reached "+place)
		if not w.surveyed:
			act.call("inspect")
		elif not w.braced:
			act.call("reserve_power")
			check(Pilot.Tools.align(h,1),"Slide the service mechanism into place")
			act.call("brace")
		elif not w.fastened:
			act.call("fit_tool")
			check(Pilot.Tools.use(h,1,1),"Solo tool control")
			act.call("remove_tool")
			if kite:
				act.call("aim_dish",{"value":w.bearing})
				h.advance(2)
				check(Work.strength(w)==100,"Dish and arm settled")
		else:
			act.call("restore_power")
	act.call("board")
	h.advance(12)
	check(h.flight.eva.suits.is_empty() and w.tested and (kite or h.flight.s.science.has("Ardin")),"Solo finished "+w.kind+" and boarded")


func _initialize() -> void:
	solo(Session.new())
	solo(Session.new(),true)
	paired()
	guest.stop()
	host.stop()
	print(count," teamwork checks: ",failures," failures")
	quit(1 if failures else 0)
