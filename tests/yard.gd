# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Pilot := preload("res://tests/assembly_pilot.gd")
const Session := Pilot.Session
const Yard := Pilot.Yard
const Cargo := Session.Cargo
const Walk := Yard.Walk
const Link := Pilot.Link
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",message)
		failures += 1


func build(kind: String, paired: bool, swap: bool=false) -> void:
	var host := Session.new()
	host.debug_shortcuts = true
	if paired: host.join()
	var original := host.snapshot()
	check(host.command(2,{"op":"eva_lab","kind":kind})!="","only the host starts a lab")
	check(host.command(1,{"op":"eva_lab","kind":kind})=="","start "+kind)
	if swap: host.command(1,{"op":"pass"})
	var team := Pilot.new(host)
	var s := host.flight.s
	check(Session.Flight.Orbit.stable(s) and Yard.docked(s.ops),"rig in stable orbit")
	check(host.command(1,{"op":"save"})!="","lab cannot overwrite coast")
	if paired: check(Link.valid_snapshot(host.snapshot()),"crew sees lab")
	team.act(team.technician,"transfer_pallet")
	host.advance(2)
	team.moment("lift")
	check(host.command(1,{"op":"eva"})!="","crew waits for boom")
	host.advance(Yard.LIFT)
	check(s.ops.exchanged==0 and host.command(team.technician,{"op":"commission"})!="","no automatic installation")
	var result := team.assemble()
	check(result=="","%s · %s · %s" % [kind,paired,result])
	if result!="": return
	check(s.ops.exchanged==1 and not ("fit" in s.ops) and s.expedition.trip[Session.Outpost.Logistics.SYSTEM[kind]],"actual structure in service")
	check(host.command(1,{"op":"hangar"})=="","leave lab")
	var after := host.snapshot()
	for key: String in ["design","records","outpost","assignment","saved_time","has_campaign"]:
		check(original[key]==after[key],"training leaves "+key+" untouched")


func prepare(kind: String, swap: bool=false) -> Pilot:
	var host := Session.new()
	host.debug_shortcuts = true
	host.join()
	check(host.command(1,{"op":"eva_lab","kind":kind})=="","prepare "+kind)
	if swap: check(host.command(1,{"op":"pass"})=="","pass helm")
	var team := Pilot.new(host)
	team.act(team.technician,"transfer_pallet")
	host.advance(Yard.LIFT+0.3)
	for seat: int in [team.pilot,team.technician]:
		team.act(seat,"eva")
		for op: String in ["grab","seat","drive","test_joint","pulse_in","commission"]:
			check(host.command(seat,{"op":op})!="","reject "+op+" from the hatch")
		team.act(seat,"approach")
	team.wait_for(team.pilot)
	team.wait_for(team.technician)
	host.advance(0.5)
	team.moment("both in place")
	check(team.error=="",team.error)
	return team


func thrust(team: Pilot, player: int, axis: Vector3, rotate: bool=false) -> void:
	var op := "spin" if rotate else "move"
	check(team.host.command(player,{"op":op,"x":axis.x,"y":axis.y,"z":axis.z})=="","manual "+op)


func drift() -> void:
	var team := prepare("pier")
	var host := team.host
	var s := host.flight.s
	var f: Dictionary = s.ops.fit
	var rig: Dictionary = host.flight.eva.suits["1"]
	team.act(1,"grab")
	check(f.holder==1 and rig.load_kg==32,"load transferred to rigger")
	for op: String in ["board","switch_job","recall","seat","drive"]:
		check(host.command(1,{"op":op})!="","reject "+op+" at rack while loaded")
	team.act(2,"switch_job")
	check(host.command(2,{"op":"grab"})!="" and f.holder==1,"one unit, one holder")
	team.act(2,"switch_job")
	thrust(team,1,Vector3.BACK)
	host.advance(0.4)
	var speed := Walk.ACCEL*Walk.INPUT_WINDOW
	check(is_equal_approx(rig.vz,speed/(1.0+rig.load_kg/(Yard.Size.PACK_KG+Yard.Size.SUIT_KG+Yard.Size.CREW_KG))) and rig.vz<speed,"mass reduces acceleration")
	host.advance(1.0)
	thrust(team,1,Vector3.UP,true)
	host.advance(0.2)
	var expected := Yard.motion(rig)
	team.act(1,"grab")
	check(f.item=="loose" and not rig.load_kg and not f.holder,"part released")
	check(Walk.velocity(f.part).distance_to(expected)<0.001 and absf(expected.x)>0.3,"part inherits grip velocity, including tangential motion")
	var position := Walk.position(f.part)
	var q := Walk.attitude(f.part)
	var w := Walk.angular(f.part)
	team.act(1,"brake")
	host.advance(0.75)
	check(Walk.velocity(rig).length()<0.001 and Walk.angular(rig).length()<0.001,"suit brakes independently")
	check(Walk.position(f.part).distance_to(position+expected*0.75)<0.001,"loose unit coasts")
	check(q.angle_to(Walk.attitude(f.part))>0.25 and Walk.angular(f.part).is_equal_approx(w),"loose unit spins")
	check(host.command(1,{"op":"grab"})!="","cannot grab through a gap")
	team.moment("inertial release")
	team.act(2,"recall")
	check(f.item=="reeling" and host.command(1,{"op":"grab"})!="","retrieval line interlock")
	host.advance(8)
	check(f.item=="rack" and Walk.position(f.part)==Yard.CRADLE and Walk.angular(f.part)==Vector3.ZERO,"line returns unit")
	team.act(1,"approach")
	team.wait_for(1)
	team.act(1,"grab")
	team.act(1,"grab")
	check(f.item=="loose","short release")
	team.act(1,"grab")
	check(f.item=="carried","free catch in reach")
	team.act(1,"approach")
	team.wait_for(1,true)
	check(not Yard.telemetry(s,rig,true).ready and host.command(1,{"op":"seat"})!="","no seating from standoff")
	var info := Yard.telemetry(s,rig,true)
	check(absf(info.roll+PI/6)<0.015,"negative roll for coolant pump")
	thrust(team,1,Vector3.FORWARD,true)
	host.advance(0.65)
	check(Yard.telemetry(s,rig,true).angle<0.24,"manual roll closes on the key")
	team.act(1,"index_unit")
	host.advance(1)
	team.act(1,"pulse_in")
	host.advance(0.7)
	check(absf(rig.vz+Yard.PULSE)<0.0001,"one pulse to coast in")
	team.act(1,"pulse_out")
	host.advance(0.75)
	check(absf(rig.vz)<0.0001,"opposite pulse cancels approach")
	team.act(1,"pulse_in")
	team.wait_for(1)
	team.act(1,"seat")
	team.moment("keyed")
	check(f.item=="fitted" and Walk.attitude(f.part).is_equal_approx(Yard.keyed("pier")) and not rig.load_kg,"unit stays seated")
	check(team.error=="",team.error)


func clutch() -> void:
	var team := prepare("loft")
	var host := team.host
	var f: Dictionary = host.flight.s.ops.fit
	team.act(2,"drive")
	host.advance(0.2)
	check(host.command(1,{"op":"release_driver"})!="" and f.driver==2,"only active tool can release")
	team.act(2,"release_driver")
	check(f.result=="early" and f.bolts==0,"early release")
	team.act(2,"drive")
	host.advance(3)
	check(f.result=="slip" and not f.driver and f.bolts==0,"clutch slips")
	team.act(2,"release_driver")
	team.act(2,"drive")
	thrust(team,2,Vector3.UP)
	check(f.result=="interrupted" and not f.driver,"jets release tool")
	team.act(2,"brake")
	team.bolt()
	team.act(2,"approach")
	team.wait_for(2)
	check(host.command(2,{"op":"drive"})!="" and f.bolts==1,"lower bolt needs a seated unit")
	team.act(1,"grab")
	team.act(1,"approach")
	team.wait_for(1,true)
	team.act(1,"pulse_in")
	team.wait_for(1)
	team.act(1,"seat")
	check(host.command(1,{"op":"test_joint"})!="","two bolts needed")
	team.bolt()
	team.act(1,"test_joint")
	host.advance(Yard.TEST_TIME*0.64)
	check(f.checker==1 and not f.verified,"test requires dwell")
	thrust(team,1,Vector3.LEFT)
	check(not f.checker and not f.verified,"test cancelled on movement")
	team.act(1,"approach")
	team.wait_for(1)
	team.act(1,"test_joint")
	host.advance(Yard.TEST_TIME+0.1)
	check("install" in f and not f.verified and f.bolts==2,"test releases the shell kit")
	for who in [1,2]: team.act(who,"approach")
	team.wait_for(1)
	team.wait_for(2)
	for who in [1,2]: team.act(who,"drive")
	var ends: Array = f.install.ends
	host.advance(1.37)
	team.act(1,"release_driver")
	var held: float = ends[0].feed
	check(held>0.5 and held<0.7 and ends[1].driver==2 and ends[0].step==0,"early stop preserves partial feed and the other operator")
	team.moment("partial feed")
	var bad := host.snapshot()
	bad.vessel.ops.fit.install.ends[1].driver = 1
	check(not Link.valid_snapshot(bad),"reject swapped driver")
	host.leave()
	check(ends[1].driver==0 and absf(ends[1].feed-held)<0.001,"lost feed held on pawl")
	host.join()
	team.act(2,"eva")
	team.act(2,"approach")
	team.wait_for(2)
	team.act(2,"drive")
	host.advance(4.0)
	check(ends[1].feed==1.0 and ends[1].step==0 and ends[1].result=="slip","slip preserves travel without seating the fastener")
	team.act(2,"release_driver")
	team.act(2,"drive")
	host.advance(Yard.Install.torque(f,1)/Yard.RATE)
	team.act(2,"release_driver")
	check(ends[1].step==1 and not Yard.Install.ready(f,1) and not f.verified,"higher ring requires both supports")
	team.act(2,"approach")
	host.advance(4.0)
	check(host.command(2,{"op":"drive"})!="","cannot drive an unsupported bank")
	bad = host.snapshot()
	bad.vessel.ops.fit.install.ends[1].feed = 0.1
	check(not Link.valid_snapshot(bad),"reject unsupported ring")
	team.act(1,"drive")
	host.advance(Yard.Install.remaining(f,0)+Yard.Install.torque(f,0)/Yard.RATE)
	team.act(1,"release_driver")
	check(Yard.Install.ready(f,1) and ends[0].step==1,"the opposite bank can move again")
	team.install()
	check(f.verified,"the shell is secure on both sides "+team.error)
	check(host.command(2,{"op":"commission"})!="","no deployment with crew outside")
	team.moment("stop and recover")
	check(team.error=="",team.error)


func disconnect_during_assembly() -> void:
	var team := prepare("truss",true)
	var host := team.host
	var f: Dictionary = host.flight.s.ops.fit
	team.act(2,"grab")
	team.act(2,"approach")
	host.advance(1.1)
	team.moment("guest carrying")
	var copy := host.snapshot()
	copy.suits["2"].load_kg = 0
	check(not Link.valid_snapshot(copy),"reject missing carried mass")
	copy = host.snapshot()
	copy.vessel.ops.fit.part.x += 0.3
	check(not Link.valid_snapshot(copy),"reject detached carrier")
	copy = host.snapshot()
	copy.vessel.ops.fit.part.qx = 2
	check(not Link.valid_snapshot(copy),"reject invalid orientation")
	host.leave()
	check(f.item=="reeling" and not f.holder and host.pilot==1,"dropped guest unit reels to the rack")
	host.advance(8)
	check(f.item=="rack" and host.snapshot().suits["1"].station=="rig","solo takes open role")
	check(team.error=="",team.error)
	team = Pilot.new(host)
	team.act(1,"approach")
	team.wait_for(1)
	team.act(1,"grab")
	check(team.error=="" and f.holder==1,"host can take the unit "+team.error)
	host.join()
	team = Pilot.new(host)
	team.act(2,"eva")
	team.act(2,"approach")
	team.wait_for(2)
	team.act(2,"drive")
	host.advance(0.5)
	team.moment("guest driving")
	check(f.driver==2 and team.error=="","rejoining guest takes the open tool "+team.error)
	host.leave()
	check(f.driver==0 and f.bolts==0 and f.result=="interrupted","lost driver cannot finish a pull")
	team = Pilot.new(host)
	team.act(1,"approach")
	team.wait_for(1,true)
	team.act(1,"index_unit")
	host.advance(2)
	team.act(1,"pulse_in")
	team.wait_for(1)
	team.act(1,"seat")
	for i in range(2):
		team.act(1,"approach")
		team.wait_for(1)
		team.bolt()
	team.act(1,"approach")
	team.wait_for(1)
	team.act(1,"test_joint")
	host.advance(2.0)
	team.beam()
	team.act(1,"board")
	host.advance(13.0)
	team.act(1,"commission")
	host.advance(Yard.UNFOLD+0.1)
	check(team.error=="" and host.flight.s.expedition.trip.truss,"host can complete the job solo "+team.error)
	check(host.command(1,{"op":"commission"})!="","no duplicate commission")


func behind_wings() -> void:
	var host := Session.new()
	host.debug_shortcuts = true
	host.join()
	var team := Pilot.new(host)
	check(host.command(1,{"op":"eva_lab","kind":"pier"})=="","open pier test")
	team.act(2,"transfer_pallet")
	host.advance(Yard.LIFT+0.1)
	var pack := host.flight.eva
	var starts := [
		Vector3(3.796,9.149,-22.343),Vector3(-3.873,20.884,-13.599),
		Vector3(2.582,20.771,-13.324),Vector3(0,10.3,-2.36),
		Vector3(5.52,10.27,-0.65),Vector3(2.97,9.60,-1.47),
	]
	for seat in [1,2]:
		var who := str(seat)
		for start: Vector3 in starts:
			if seat==2: start.x *= -1
			for op: String in ["approach","board"]:
				team.act(seat,"eva")
				var g: Dictionary = pack.suits[who]
				var anchor := Walk.anchor(who,false)
				pack.commit(g,start,Vector3(0.5,-0.15,0))
				team.act(seat,op)
				var reachable := true
				for waypoint: Vector3 in pack.paths[who]:
					if waypoint.distance_to(anchor)>pack.line_limit(): reachable = false
				check(reachable,"guided path within tether from "+str(start))
				var smooth := true
				for frame in range(900):
					var old := Walk.position(g)
					pack.advance(0.04)
					if Walk.position(g).distance_to(old)>Walk.MAX_SPEED*0.04+0.001: smooth = false
					if who not in pack.suits or not g.auto: break
				check(smooth,"no teleport around the wings")
				var arrived: bool = who not in pack.suits if op=="board" else Yard.telemetry(host.flight.s,g,true).ready
				check(arrived,"reach "+op+" from "+str(start))
				pack.board(seat)
	check(team.error=="",team.error)


func _initialize() -> void:
	for kind: String in Cargo.HARDWARE:
		build(kind,false)
		build(kind,true,kind=="pier")
	drift()
	clutch()
	disconnect_during_assembly()
	behind_wings()
	print(checks," orbital construction checks: ",failures," failures")
	quit(1 if failures else 0)
