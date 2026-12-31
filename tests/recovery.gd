# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Controlled entry trajectories exercise pilot interlocks and failure modes
## in addition to the complete mission with the default recovery computer.
const Flight := preload("res://game/model/flight.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Link := preload("res://game/net/link.gd")
const FlightProfile := preload("res://game/ui/flight_profile.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ",label)
		failures += 1


func inbound(omit: String = "") -> Flight:
	var design := Assembly.starter(false)
	if omit != "":
		design.kits.erase(Assembly.kit(design,omit))
		Assembly.reconnect(design)
	var f := Flight.new(design,false)
	f.control({"op":"ignite"})
	f.manual()
	f.separate()
	f.s.merge({"time":1500.0, "x":Orbit.R + 6630.0, "vx":-162.0, "vy":748.0, "panel":"loose"}, true)
	f.s.recovery.phase = "inbound"
	f.control({"op":"retrograde"})
	return f


func falling_stages() -> void:
	var design := Assembly.starter()
	var f := Flight.new(design,false)
	f.manual()
	f.s.merge({"x":Orbit.R+1950.0,"vx":-10.0,"time":46.0},true)
	f.separate()
	f.advance(2.2)
	f.separate()
	f.advance(3.0)
	var pieces := f.debris.pieces
	check(pieces.size()==3,"Older boosters and newly released core coexist")
	check(pieces["0left"].y < -10.0 and pieces["0right"].y>10.0,"Both sides keep separating beyond five seconds")
	check(f.control({"op":"release_pod"})=="","Pod separates above the recovery floor")
	f.deploy()
	var service: Dictionary = pieces["2service"]
	f.advance(6.0)
	check(pieces.size()==4 and Orbit.distance(service)<Orbit.distance(f.s)-10,"Service section keeps falling behind the pod")
	var wire: Dictionary = JSON.parse_string(JSON.stringify(pieces,"",false,true))
	check(Flight.StageDrift.valid(wire,f.stages,design,f.s),"Detached stages survive the network round trip")
	wire["2service"].x = INF
	check(not Flight.StageDrift.valid(wire,f.stages,design,f.s),"Reject a non-finite trajectory")
	for i in range(400):
		if service.impact>=0: break
		f.advance(0.1)
	check(service.impact>service.released+6 and absf(Orbit.distance(service)-Orbit.R)<0.05,"Hardware intersects the waterline")
	check("2service" in pieces and not f.s.impacted,"Spray while the pod is airborne")
	f.advance(3.1)
	check("2service" not in pieces and f.s.recovery.phase!="splash","Spray clears before recovery")


func terminal_stages(recover: bool) -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-terminal-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	var host := Link.Session.new(folder)
	host.join()
	host.command(1,{"op":"launch","guided":false,"revision":1})
	var f := host.flight
	f.control({"op":"ignite"})
	f.manual()
	f.s.merge({"time":40.0,"x":Orbit.R+1500.0,"vx":-6.0},true)
	f.separate()
	f.release_pod()
	if recover:
		f.deploy()
		f.deploy()
	# One booster hits just before the pod, the service section just after.
	f.s.x = Orbit.R+0.6
	var early: Dictionary = f.debris.pieces["0left"]
	var late: Dictionary = f.debris.pieces["1service"]
	early.x = Orbit.R+0.2
	late.x = Orbit.R+2.0
	host.advance(0.15)
	check(f.s.impacted!=recover and (f.s.recovery.phase=="splash")==recover,"expected terminal condition")
	if recover: check(host.record_status=="Recovery saved","save recovery while the other pieces are falling")
	check(early.impact>=0 and late.impact<0,"one splash in progress and one stage still falling")
	check(absf(early.at-40.15)<1e-8,"include the unused fraction of the contact frame")
	var ship := f.s.duplicate(true)
	var events := f.events.duplicate(true)
	host.advance(0.5)
	check(late.impact>ship.time and early.at>ship.time,"both detached clocks advance past the final ship time")
	var wire: Dictionary = JSON.parse_string(JSON.stringify(host.snapshot(),"",false,true))
	check(Link.valid_snapshot(wire),"guest accepts spray after the flight ends")
	var bad := wire.duplicate(true)
	bad.detached["1service"].impact = late.at+1.0
	check(not Link.valid_snapshot(bad),"reject impact after the stage clock")
	wire.vessel.impacted = false
	wire.vessel.recovery.phase = "capsule"
	check(not Link.valid_snapshot(wire),"live flight rejects detached clocks in the future")
	host.advance(2.5)
	check("0left" not in f.debris.pieces and "1service" in f.debris.pieces,"expire each splash three seconds after its own impact")
	host.advance(120.0)
	check("detached" not in host.snapshot() and f.s==ship and f.events==events,"finish debris without advancing the vessel or its events")


func inbound_forecast(altitude: float, radial: float, east: float) -> void:
	for auto_chutes: bool in [true,false]:
		var f := inbound()
		f.s.training = Flight.Program.initial("orbit")
		f.s.merge({"time":150.0,"x":Orbit.R+altitude,"vx":radial,"vy":east},true)
		f.s.recovery.auto = auto_chutes
		var before := f.s.duplicate(true)
		var chart := FlightProfile.new()
		chart.observe({"vessel":f.s,"stages":f.stages})
		chart.predict(f.s)
		check(f.s==before,"forecast leaves real fuel, attitude and chutes untouched")
		check(not chart.forecast.is_empty(),"profile available on the inbound coast")
		if chart.forecast.is_empty(): return
		f.advance(300.0)
		check(Recovery.capsule(f.s) and (f.s.recovery.phase=="splash")==auto_chutes,"only automatic chutes recover this inbound flight")
		var actual: float = f.s.time-f.s.release_at
		var end := chart.forecast[-1]
		check(end.y==0 and absf(end.x-actual)<0.25,"inbound forecast with auto=%s ends at %.2f s, flew %.2f s"%[auto_chutes,end.x,actual])


func _initialize() -> void:
	falling_stages()
	terminal_stages(true)
	terminal_stages(false)
	inbound_forecast(6630.0,-162.0,748.0)
	inbound_forecast(7500.0,-25.0,540.0)
	var manual := inbound()
	check(manual.control({"op":"deploy"}) != "", "no chutes on the attached service stage")
	check(manual.control({"op":"release_pod"}) == "", "release equipment")
	check(manual.control({"op":"release_pod"}) != "", "release only once")
	check(manual.control({"op":"deploy"}) != "", "refuse unsafe drogue")
	check(manual.control({"op":"auto_chutes", "enabled":1}) != "", "require boolean")
	check(manual.control({"op":"auto_chutes", "enabled":false}) == "", "manual mode")
	check(manual.spacewalk(1,{"op":"eva"}) != "", "no crew exit during entry")
	check(manual.control({"op":"throttle","value":1.0}) != "", "no engine on capsule")
	check(manual.vote(1,[1],50) != "", "cannot accelerate through separation")
	var initial := Recovery.mass(manual.s)
	for i in range(1200):
		manual.advance(0.25)
		if Recovery.can_deploy(manual.s):
			var drogue: bool = manual.s.recovery.drogue < 0
			check(manual.control({"op":"deploy"}) == "", "pilot deploys a safe canopy")
			if drogue:
				check(manual.control({"op":"deploy"}) != "", "wait for mains envelope")
			else:
				check(manual.control({"op":"deploy"}) != "", "no duplicate mains")
		if manual.s.impacted or manual.s.recovery.phase == "splash":
			break
	check(manual.s.recovery.mains > manual.s.recovery.drogue and manual.s.recovery.drogue > 1500,"drogue then mains")
	check(manual.s.recovery.phase == "splash" and not manual.s.impacted,"manual chute recovery")
	check(manual.s.recovery.ablator > 0 and manual.s.recovery.ablator < Recovery.ABLATOR,"partial ablation")
	check(absf(initial - Recovery.mass(manual.s) - (Recovery.ABLATOR-manual.s.recovery.ablator)) < 0.00001,"ablator removed from capsule mass")
	for kind: String in ["shield","chute"]:
		var unsafe := inbound(kind)
		unsafe.advance(180.0)
		check(unsafe.s.impacted and unsafe.s.recovery.phase != "splash", "unsafe without " + kind)
		check(unsafe.events.back().id == ("heat" if kind == "shield" else "impact"), "separate cause of failure " + kind)
	var late := inbound()
	late.advance(2.0)
	check(Recovery.capsule(late.s), "automatic release at entry")
	late.control({"op":"auto_chutes","enabled":false})
	late.advance(120.0)
	check(late.s.impacted and late.s.recovery.drogue < 0.0,"manual setting respected")
	print("Capsule and parachutes: ",failures," failures")
	quit(1 if failures else 0)
