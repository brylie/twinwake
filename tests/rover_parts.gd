# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Exercise all complete socket combinations and a real guest edit,
## disconnect, recovery, flight and deployment over the loopback link.
const Link := preload("res://game/net/link.gd")
const Session := Link.Session
const Flight := Session.Flight
const Expedition := Session.Expedition
const Rover := Expedition.Rover
const Kit := Rover.Kit
const Assembly := Rover.Assembly
const Ground := Rover.Ground
const Soil := Rover.Soil
const Course := Flight.Lander.Course
const Navigation := preload("res://tests/landing_course.gd")
const Driver := preload("res://tests/driver.gd")
const HEAVY := {"drive":"hauler","wheels":"cleats","battery":"reserve","scanner":"range","drums":"sieve"}
const STEP := 1.0/60.0
var checks := 0
var failures := 0
var host := Link.new()
var guest := Link.new()
var pad := Stand.new()


class Stand extends Ground:
	func tyre_height(_p: Vector2) -> float: return 0.0
	func elevation(_p: Vector2) -> float: return 0.0
	func resources(_p: Vector2) -> Vector2: return Vector2(1.0,0.0)


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func roll(kit: Dictionary, seconds: float, freight: String="empty", dig: bool=false) -> Dictionary:
	var car := Rover.initial(freight,kit)
	car.x = 35.0
	car.scoop = dig
	car.spring = Rover.sag(car)
	for tick in roundi(seconds/STEP):
		if tick%6==0:
			Rover.command(car,{"op":"drive_rover","gas":1.0,"turn":0.0,"brake":false})
		Rover.step(pad,car,[],STEP)
	return car


func stop_distance(kit: Dictionary, freight: String, away: int=0) -> float:
	var car := Rover.initial(freight,kit)
	car.away = away
	car.x = 35.0
	car.speed = 5.0
	car.spring = Rover.sag(car)
	var predicted := Rover.braking_distance(car)
	for i in 400:
		Rover.step(pad,car,[],STEP)
		if car.speed==0: break
	check(car.speed==0.0 and absf(car.odometer-predicted)<0.012,"actual travel matches the stop prediction")
	return car.odometer


func variations() -> void:
	pad.boulders = []
	check(Kit.mass(Kit.STOCK)==Assembly.Size.ROVER_KG and Kit.mass(HEAVY)==276.0,"stock and hauler mass")
	var combinations := 0
	var lightest := INF
	var heaviest := 0.0
	for drive: String in Kit.CHOICES.drive:
		for mask in 16:
			var parts := {"drive":drive}
			for j in 4:
				var slot: String = Kit.SLOTS[j+1]
				parts[slot] = Kit.CHOICES[slot][(mask>>j)&1]
			var d := Session.Program.blueprint("scout",1)
			d.lander.rover_kit = parts
			var copy := Assembly.decode(JSON.parse_string(JSON.stringify(d)))
			check(Kit.valid(parts) and Assembly.check(d)=="" and copy.lander.rover_kit==parts,"flight ready and serializable")
			var kg := Kit.mass(parts)
			lightest = minf(lightest,kg)
			heaviest = maxf(heaviest,kg)
			var r := roll(parts,11.0)
			check(Rover.mass(r)==Rover.SEATED+kg and r.odometer>32 and r.grounded,"mass and wheel contact")
			check(absf(r.speed-Kit.PARTS[drive].speed)<0.55 and r.charge<1.0,"motor limiter and battery drain")
			check(stop_distance(parts,"habitat")>stop_distance(parts,"empty"),"allow extra room for a loaded stop")
			combinations += 1
	check(combinations==48 and lightest==219 and heaviest==276,"all builds and launch envelopes")
	print(combinations," assemblies from ",lightest," to ",heaviest," kg")
	var one := Kit.STOCK.duplicate()
	one.drive = "hauler"
	var quick := Kit.STOCK.duplicate()
	quick.drive = "sprint"
	check(roll(one,1.8,"habitat").speed>roll(quick,1.8,"habitat").speed,"more torque moves a heavy pallet sooner")
	one = Kit.STOCK.duplicate()
	one.wheels = "cleats"
	# With two aboard the 1,280 N brake is the limit. With one aboard
	# mesh tyres lose traction before reaching that braking force.
	check(stop_distance(one,"empty",2)<stop_distance(Kit.STOCK,"empty",2),"cleats improve traction on a light rover")
	one = Kit.STOCK.duplicate()
	one.battery = "reserve"
	check(roll(one,12).charge>roll(Kit.STOCK,12).charge,"larger battery maintains a higher state of charge")
	var site := Ground.site_at(0)
	var pos := site+Vector2.DOWN*10.0
	var car := Rover.initial("empty")
	car.x = pos.x
	car.z = pos.y
	car.angle = Ground.bearing(site+Ground.PROBE-pos)
	var e := {"phase":"survey","job":"scout","rover":car,"samples":[],"site":0,"layout":Session.Outpost.initial().layout}
	check(Expedition.check_work(e,0)!="","stock optics cannot scan from ten metres")
	e.rover_kit = HEAVY.duplicate()
	car.rover_kit = HEAVY.duplicate()
	check(Expedition.check_work(e,0)=="","telephoto can scan from ten metres")
	var tool := Transform3D(Basis.IDENTITY,pad.point(pos,Soil.RADIUS-0.022))
	var rich := Soil.yield_per_metre(e,pad,tool)
	e.rover_kit = Kit.STOCK.duplicate()
	var normal := Soil.yield_per_metre(e,pad,tool)
	check(normal>0.0 and is_equal_approx(rich,1.26*normal),"additional material from a rotary sieve")
	one = Kit.STOCK.duplicate()
	one.drums = "sieve"
	check(roll(one,4,"empty",true).charge<roll(Kit.STOCK,4,"empty",true).charge,"extra separation draws power")


func compatibility() -> void:
	var d := Session.Program.blueprint("scout",1)
	check(not "rover_kit" in d.lander and Assembly.check(Assembly.decode(d))=="","old saved rover remains flyable")
	var prior := Flight.new(d)
	var wet := Flight.Payload.lander_mass(prior.s.ops,0)
	var mass: float = Assembly.geometry(d).dry
	var budget := Assembly.ideal_delta_v(d)
	d.lander.rover_kit = HEAVY.duplicate()
	var fitted := Flight.new(d)
	check(is_equal_approx(Assembly.geometry(d).dry-mass,50.0) and Assembly.ideal_delta_v(d)<budget,"launch carries every part")
	check(Flight.Payload.lander_mass(fitted.s.ops,0)==wet+50.0,"Lark separates with the correct mass")
	Navigation.position(fitted)
	Navigation.position(prior)
	var target := Course.fix(62,95)
	check(Flight.Lander.margin(fitted.s,target)<Flight.Lander.margin(prior.s,target),"a heavier rover reduces return margin")
	var ballast := Flight.new(d,true,"land")
	Navigation.position(ballast)
	check(Flight.Lander.margin(ballast.s,target)<Flight.Lander.margin(fitted.s,target),"return with ballast unless a surface team unloads it")
	for bad: Variant in [null,[],5,{"wheels":"reserve"},{"wheels":null},{"wheel":"mesh"},{"drive":3},{"frame":"free"}]:
		d.lander.rover_kit = bad
		check(not Kit.valid(bad,false) and Assembly.decode(d).is_empty(),"reject malformed hardware")
	d.lander.rover_kit = {}
	check(not Assembly.decode(d).is_empty() and Assembly.check(d)!="","unfinished designs can be saved but cannot fly")
	d.lander.payload = "grid"
	check(Assembly.decode(d).is_empty() and Kit.fit(d.lander,"drive","hauler")!="","a separate pallet cannot also carry Trail")
	Assembly.Cargo.set_plan(d.lander,Assembly.Cargo.plan("grid"))
	check("rover_kit" not in d.lander,"changing the freight plan removes the rover")
	var program := Session.new("",false,true)
	program.design = Session.Program.blueprint("scout",1)
	var id: int = program.design.lander.id
	program.design.lander.payload = "empty"
	check(program.command(1,{"op":"reserve","id":id})=="","reserve Lark")
	check(program.command(1,{"op":"load_lander","id":id,"payload":"scout"})!="" and program.design.lander.payload=="empty","program requires a recovered lunar flight")


func stowed_rover() -> void:
	var crew := Session.new("",false,true)
	crew.assignment = "scout"
	for mission: String in Session.Program.FLIGHTS:
		crew.records[mission] = {}
	crew.design = Session.Program.blueprint("scout",1)
	var part: Dictionary = crew.design.lander
	part.rover_kit = HEAVY.duplicate()
	check(crew.command(1,{"op":"reserve","id":part.id})=="","reserve program Lark")
	check(crew.command(1,{"op":"load_lander","id":part.id,"payload":"grid"})=="","stow the custom rover")
	check(crew.command(1,{"op":"assignment","id":""})=="" and crew.assignment=="","switch to Free flight")
	var issue := crew.command(1,{"op":"return_program","revision":crew.design.revision})
	check(issue=="" and crew.assignment=="scout","recover program with other freight "+issue)
	if issue!="": return
	var current: Dictionary = crew.design.lander
	check(current.id!=part.id and current.payload=="grid","restored program stage has a fresh id")
	check(crew.command(1,{"op":"reserve","id":current.id})=="","reserve refitted Lark")
	check(crew.command(1,{"op":"load_lander","id":current.id,"payload":"scout"})=="" and current.get("rover_kit")==HEAVY,"restore stowed rover on refitted stage")


func pump() -> void:
	for step in 13:
		guest.tick(0.01)
		host.tick(0.01)
		OS.delay_msec(2)


func reconnect() -> bool:
	guest.join("127.0.0.1",host.server.get_local_port())
	for tries in 10:
		pump()
		if host.agreed and guest.agreed and not guest.state.is_empty(): return true
	check(false,"reconnect to shared rover "+guest.notice)
	return false


func fit(link: Link, slot: String, part: String) -> void:
	var d: Dictionary = link.state.design
	link.send({"op":"rover_part","id":d.lander.id,"slot":slot,"part":part,"revision":d.revision})
	pump()
	check(guest.state.design==host.state.design,"both see "+slot+" "+part)


func multiplayer() -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-trail-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	check(host.host(0,"127.0.0.1",folder),"start local workshop")
	if not host.server: return
	var h := host.authority
	h.design = Session.Program.blueprint("scout",1)
	h.free_moon.seed = 159373
	host.sync()
	if not reconnect(): return
	var id: int = h.design.lander.id
	guest.send({"op":"reserve","id":id})
	pump()
	fit(guest,"frame","")
	var rev: int = h.design.revision
	check(guest.state.design.lander.rover_kit.is_empty() and h.locks.get(str(id))==2,"guest strips the frame")
	check(h.command(1,{"op":"reserve","id":id})!="","host cannot steal the frame")
	check(h.command(1,{"op":"rover_part","slot":"wheels","part":"cleats","id":id,"revision":rev})!="","host cannot edit another reservation")
	check(h.command(2,{"op":"rover_part","slot":"wheels","part":"sieve","id":id,"revision":rev})!="","wrong socket refused")
	check(h.command(2,{"op":"rover_part","slot":"wheels","part":"cleats","id":id,"revision":rev-1})!="" and h.design.revision==rev,"stale edits cannot mutate it")
	fit(guest,"drive","hauler")
	fit(guest,"wheels","cleats")
	check(h.command(1,{"op":"launch","guided":true,"revision":h.design.revision})!="" and h.phase=="hangar","no launch with only two parts")
	check(h.command(1,{"op":"save_design"})=="","save an unfinished frame")
	var saved := Assembly.decode(h.archive.read(Session.Archive.DESIGN))
	check(saved==h.design and saved.lander.rover_kit.size()==2,"partial build survives reload")
	guest.send({"op":"load_lander","id":id,"payload":"grid"})
	pump()
	check(not "rover_kit" in h.design.lander and h.design.lander.payload=="grid","no rover mass on an alternative pallet")
	guest.send({"op":"load_lander","id":id,"payload":"scout"})
	pump()
	check(h.design.lander==saved.lander,"browsing payloads preserves edits on the same Lark")
	guest.stop()
	pump()
	check(h.locks.is_empty(),"disconnection releases Lark")
	host.send({"op":"reserve","id":id})
	if not reconnect(): return
	check(guest.state.locks.get(str(id))==1 and guest.state.design.lander==saved.lander,"rejoin while the host is fitting parts")
	fit(host,"scanner","range")
	fit(host,"drums","sieve")
	host.send({"op":"release"})
	pump()
	guest.send({"op":"reserve","id":id})
	pump()
	fit(guest,"battery","reserve")
	check(guest.state.design.lander.rover_kit==HEAVY,"complete the rover together")
	if failures: return
	host.send({"op":"launch","guided":true,"revision":h.design.revision})
	pump()
	if h.phase!="flight" or not guest.agreed:
		check(false,"launch the custom build "+guest.notice)
		return
	var f := h.flight
	var s := f.s
	Flight.Objectives.record(f.events,s,"launch","Departed Ardin")
	Navigation.position(f)
	check(guest.state.vessel.ops.rover_kit==HEAVY and guest.state.locks.is_empty(),"crew agrees on the manifest")
	var damaged := h.snapshot()
	damaged.vessel.ops.rover_kit.scanner = "stereo"
	check(not Link.valid_snapshot(damaged),"reject different hardware on the pallet")
	# In Free flight the pilot owns the chart. Give our guest the stick
	# to pick a target and then pass back for separation.
	host.send({"op":"pass"})
	pump()
	guest.send({"op":"aim_landing","latitude":38.88,"longitude":82.8})
	pump()
	check(Course.same(s.oru.target,Course.fix(38.88,82.8)),"guest chooses landing "+guest.notice)
	guest.send({"op":"pass"})
	pump()
	host.send({"op":"detach"})
	guest.send({"op":"gear"})
	pump()
	if s.lander.is_empty() or not s.lander.gear:
		check(false,"deploy the lander with two players")
		return
	check(guest.state.vessel.lander.cargo_kg==276.0,"guest sees the actual mass")
	for tick in 680:
		if s.lander.phase=="surface" or s.impacted: break
		if s.lander.phase in Course.OUTBOUND: h.advance(maxf(0.0,s.lander.date-s.time)+0.01)
		else: h.advance(1.0)
	check(s.lander.phase=="surface" and not s.impacted,"touch down in the chosen landscape")
	if failures: return
	host.send({"op":"sample_rock"})
	h.advance(3.0)
	pump()
	guest.send({"op":"deploy_rover"})
	pump()
	var e: Dictionary = s.expedition
	check(guest.agreed and e.phase=="survey" and s.lander.cargo_kg==0.0,"unload Trail once")
	if failures: return
	var remote: Dictionary = guest.state.vessel.expedition
	check(remote.rover.rover_kit==HEAVY and Expedition.scan_range(remote)==12 and Rover.mass(remote.rover)==Rover.SEATED+276.0,"same equipment on both clients")
	damaged = h.snapshot()
	damaged.vessel.expedition.rover.rover_kit.wheels = "mesh"
	check(not Link.valid_snapshot(damaged),"reject different wheels on the ground")
	check(Driver.travel(h,Ground.site_at(0,e)) and Driver.scan(h,0),"drive and survey using the custom rover")
	check(h.command(1,{"op":"tow"})=="","recover the rover")
	host.sync()
	pump()
	check(guest.agreed and guest.state.vessel.expedition.rover.rover_kit==HEAVY and guest.state.moon.places[0].mask==1,"recovery preserves hardware and discovery")


func _initialize() -> void:
	variations()
	compatibility()
	stowed_rover()
	if not failures: multiplayer()
	guest.stop()
	host.stop()
	print(checks," rover parts checks: ",failures," failures")
	quit(int(failures>0))
