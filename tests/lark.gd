# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## An axial stage must be useful independently of the payload bay. Fly
## a relay deployment and a lunar round trip on the same pair of seats.
const Pilot := preload("res://tests/pilot.gd")
const Assembly := Pilot.Assembly
const Flight := Pilot.Flight
const Orbit := Pilot.Orbit
const Lander := Flight.Lander
const Size := Assembly.Size
const Cargo := Assembly.Cargo
var pilot := Pilot.new()


func _initialize() -> void:
	blueprints()
	discarded_mass()
	legacy_flight()
	clearance()
	if pilot.failures==0: both_missions()
	print(pilot.count," Lark stage checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)


func blueprints() -> void:
	var d := Pilot.Program.freighter(1,Assembly.Cargo.plan("grid","habitat"),"heavy")
	var tank := Assembly.anchor(d.parts,"bay")
	var bay := Assembly.attach(d,"bay")
	Assembly.kit(d,"bay").payload = "relay"
	var stage: Dictionary = d.lander
	var joint := {"bottom_of":stage.id,"top_of":d.parts[0].id}
	pilot.check(joint in d.connections and stage not in d.kits,"axial connection and independent stage")
	pilot.check({"mount":tank,"part":bay,"socket":"bay"} in d.connections,"cargo bay still uses the service tank")
	pilot.check(Assembly.check(d)=="" and Assembly.decode(d)==d,"valid Lark XL plus bay")
	var g := Assembly.geometry(d)
	pilot.check(is_equal_approx(g.height,g.carrier+Size.FAIRING_TIP),"launch envelope")
	pilot.check(g.span>=Size.FREIGHT_RADIUS*2.0 and g.width<Size.FREIGHT_RADIUS*2.0,"widest span independent of EVA hull")
	pilot.check(g.reserve==Lander.TANK+Assembly.Cargo.XL_FUEL and Assembly.dry_kg(stage)==Lander.DRY+Assembly.Cargo.XL_DRY+487.0,"XL tank and ground cargo")
	var f := Flight.new(d)
	pilot.check(is_equal_approx(g.dry+g.fuel,Flight.Vehicle.mass(f.s,f.stages)),"pad mass counted once")
	pilot.check(is_equal_approx(g.fuel-g.reserve,f.s.fuel.reduce(func(a,b): return a+b)),"no carrier cross-feed")
	for bad: String in ["attachment","both","missing","duplicate","truncated"]:
		var broken := d.duplicate(true)
		match bad:
			"attachment": broken.connections[0] = {"mount":tank,"part":stage.id,"socket":"lander"}
			"both": broken.kits.append(stage)
			"missing": broken.erase("lander")
			"duplicate": broken.lander.id = bay
			"truncated": broken.lander = "lander"
		pilot.check(Assembly.decode(broken).is_empty(),"reject "+bad)
	# Recreate a pre-0.7 design with the old graph and intact pallet IDs.
	var old := d.duplicate(true)
	old.kits.erase(Assembly.kit(old,"bay"))
	old.version = 4
	old.kits.insert(2,old.lander)
	old.erase("lander")
	old.connections = Assembly.edges(old.parts,old.kits)
	var upgraded := Assembly.decode(old)
	pilot.check(upgraded.get("lander")==stage and joint in upgraded.connections and upgraded.revision==d.revision,"legacy manifest on a new joint")
	old.connections[old.parts.size()+2].mount = -1
	pilot.check(Assembly.decode(old).is_empty(),"validate the old mount before migration")
	var draft := Assembly.empty(107)
	Assembly.insert(draft,0,"tank")
	draft.version = 4
	draft.kits.append({"kind":"lander","payload":"habitat","id":108})
	draft.next_id = 109
	draft.connections = Assembly.edges(draft.parts,draft.kits)
	var partial := Assembly.decode(draft)
	pilot.check(partial.get("lander")==draft.kits[0] and partial.parts[0].kind=="nose" and partial.parts[1].id==107,"preserve the load in a tank-only v4 draft")
	pilot.check(Assembly.decode(partial)==partial and Assembly.check(partial)!="","upgraded draft remains editable but incomplete")
	draft.parts.clear()
	draft.connections = Assembly.edges(draft.parts,draft.kits)
	pilot.check(Assembly.decode(draft).is_empty(),"old lander still required a valid service tank")
	var slim := Assembly.starter(false)
	Assembly.attach(slim,"port")
	Assembly.attach(slim,"lander")
	var narrow := Assembly.geometry(slim)
	pilot.check(narrow.span==Size.FAIRING_RADIUS*2.0 and narrow.width==Size.POD_RADIUS*2.0,"fairing defines span without boosters")
	# A suit or tether can pass the empty nose only after Lark leaves.
	var suit := {}
	var point := Vector3(2.42,Size.HATCH+Size.LARK_ORIGIN+Size.RACK_Y,0)
	f.eva.commit(suit,point,Vector3.LEFT)
	pilot.check(suit.x>2.6 and suit.vx>=0.0,"EVA bounces off the freight rack")
	var skin := Size.clear_lark(Vector3(2.01,point.y,0),Size.HATCH,0.028,true)
	pilot.check(skin.x>2.2,"tether clears the same rack")
	f.eva.lark = false
	f.eva.commit(suit,point,Vector3.LEFT)
	pilot.check(suit.x==point.x and suit.vx<0.0,"no invisible collision after staging")


func discarded_mass() -> void:
	# Cargo waiting for pickup weighs nothing until its transfer. The
	# separate relay in the carrier bay must stay with the service section.
	var order := Cargo.plan("grid","fuel")
	order.slots[0].route = "store"
	order.slots[1].route = "fetch"
	var xl := Pilot.Program.freighter(1,order,"heavy")
	Assembly.attach(xl,"bay")
	Assembly.kit(xl,"bay").payload = "relay"
	var wet := Lander.DRY+Lander.TANK+Cargo.XL_MASS
	check_split(xl,0,wet+Cargo.KG.grid)
	check_split(xl,1,wet)
	check_split(xl,2,wet+Cargo.KG.fuel)
	var slim := Assembly.starter(false)
	Assembly.attach(slim,"port")
	Assembly.attach(slim,"lander")
	slim.lander.payload = "habitat"
	check_split(slim,0,Lander.DRY+Lander.TANK+Assembly.CARGO_KG.habitat)


func check_split(d: Dictionary, exchanged: int, expected: float) -> void:
	var f := Flight.new(d,false)
	while f.s.stage+1<f.stages.size(): f.separate()
	f.s.ops.fairing_at = 0.0
	if "manifest" in f.s.ops: f.s.ops.exchanged = exchanged
	var discarded := Flight.Vehicle.mass(f.s,f.stages)-Pilot.Recovery.mass(f.s)
	var stage := str(f.s.stage)
	f.release_pod()
	var pieces := f.debris.pieces
	var fore: float = 0.76*PI*3.5**2/(4.0*pieces[stage+"fore"].area_mass)
	var service: float = 0.76*PI*f.stages[-1].diameter**2/(4.0*pieces[stage+"service"].area_mass)
	pilot.check(is_equal_approx(fore,expected),"discarded Lark %.1f kg, expected %.1f kg"%[fore,expected])
	pilot.check(is_equal_approx(service,discarded-expected),"service drag excludes exactly the attached Lark")


func legacy_flight() -> void:
	# Actual v0.6.0 free-flight checkpoint taken at Oru capture. Both
	# the power array and habitat were loaded on the old side mount.
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/flight-v6.json"))
	var archive := Pilot.Archive.new(pilot.folder.path_join("legacy"))
	pilot.check(archive.write(Pilot.Archive.RECORD,original)=="","install pre-stage flight")
	var migrated := archive.restore(Pilot.Archive.RECORD)
	pilot.check(not migrated.is_empty(),"load old orbital checkpoint")
	if migrated.is_empty(): return
	var f: Flight = migrated.flight
	var d: Dictionary = migrated.design
	var s := f.s
	pilot.check(d.lander.id==27 and d.lander.manifest==Assembly.Cargo.plan("grid","habitat"),"preserve XL pallet order and part ID")
	pilot.check(s.ops.fairing_at==0 and s.ops.spent.is_empty() and not s.ops.lander_gone,"launch cover already gone in space")
	pilot.check(absf(Flight.Vehicle.mass(s,f.stages)-9469.5373472941)<1e-6 and s.fuel==original.vessel.fuel,"original mass and carrier propellant")
	pilot.check(Flight.Rendezvous.distance(s,original.vessel)==0.0 and Flight.Rendezvous.relative_speed(s,original.vessel)==0.0,"no orbital drift on migration")
	pilot.check(archive.save_flight(Pilot.Archive.COAST,d,f)=="","save converted flight")
	var restored := archive.restore(Pilot.Archive.COAST)
	pilot.check(not restored.is_empty() and restored.design==d and restored.flight.s.ops==s.ops,"no second migration")
	var bad := archive.read(Pilot.Archive.COAST)
	bad.vessel.ops.fairing_at = -1.0
	pilot.check(archive.write(Pilot.Archive.COAST,bad)=="" and archive.restore(Pilot.Archive.COAST).is_empty(),"no restored fairing in lunar orbit")
	var stranded := original.duplicate(true)
	var blueprint: Dictionary = stranded.design
	blueprint.kits.erase(Assembly.kit(blueprint,"port"))
	blueprint.connections = Assembly.edges(blueprint.parts,blueprint.kits)
	stranded.vessel.ops.kits.erase("port")
	pilot.check(archive.write(Pilot.Archive.COAST,stranded)=="","install pre-stage return-only flight")
	var rescued := archive.restore(Pilot.Archive.COAST)
	pilot.check(not rescued.is_empty() and Assembly.check(rescued.design).contains("collar"),"allow old crew home but require collar on relaunch")
	if not rescued.is_empty():
		pilot.check(rescued.flight.control({"op":"detach"})!="" and not "port" in rescued.flight.s.ops.kits,"no phantom docking hardware")
	original.vessel.ops.kits.erase("lander")
	pilot.check(archive.write(Pilot.Archive.COAST,original)=="" and archive.restore(Pilot.Archive.COAST).is_empty(),"do not invent hardware in an inconsistent v6 save")
	f.advance(4.0)
	pilot.check(f.control({"op":"sync_base"})=="" and f.control({"op":"detach"})=="","fly Lark from converted checkpoint")
	if s.lander.is_empty(): return
	pilot.check(s.lander.cargo_kg==487.0 and s.lander.fuel==Lander.TANK+Assembly.Cargo.XL_FUEL,"old freight and full lunar reserve")


func clearance() -> void:
	# Different orbital planes and arbitrary manual attitudes must not
	# put a free-flying vehicle in either plume when braking starts.
	for pitch: float in [0,0.42,-1.23,PI]:
		for heading: float in [0,1.57,-1.3,PI]:
			var d := Pilot.Program.blueprint("grid",1)
			var f := Flight.new(d)
			var s := f.s
			s.stage = f.stages.size()-1
			s.body = Orbit.MOON
			s.time = 1500.0
			s.mode = "manual"
			s.ascent = "complete"
			s.x = Orbit.LUNAR_R+12300.0
			s.vy = sqrt(Orbit.LUNAR_MU/s.x)*0.8
			s.vz = s.vy*0.75
			s.pitch = pitch
			s.heading = heading
			s.ops.fairing_at = 43.0
			s.ops.wing_at = 60.0
			s.ops.power = true
			s.ops.link = true
			var total := Flight.Vehicle.mass(s,f.stages)
			pilot.check(f.control({"op":"detach"})=="","release in lunar orbit")
			var l: Dictionary = s.lander
			if l.is_empty(): return
			var initial := Flight.Rendezvous.distance(s,l.parked)
			pilot.check(is_equal_approx(total,Flight.Vehicle.mass(s,f.stages)+Lander.dry(l)+l.fuel),"crew, cargo and propellant conserved at separation")
			pilot.check(absf(initial-f.port_offset()-Size.LARK_AFT)<1e-6 and s.throttle==0.0,"collar to collar before ignition")
			pilot.check(f.control({"op":"detach"})!="" and f.control({"op":"throttle","value":1.0})!="","reject a double release or early ignition")
			var minimum := INF
			for i in range(90):
				f.advance(0.1)
				if i==10:
					pilot.check(Orbit.distance(l.release.jets)>0.05 and Lander.valid(l,s),"active guidance jets replicated to crewmate")
				minimum = minf(minimum,Flight.Rendezvous.distance(s,Lander.orbiter(s,s.time)))
				if s.throttle!=0.0: pilot.check(false,"no early ignition")
			pilot.check(minimum>=initial and not "release" in l and l.fuel<Lander.TANK,"clearance manoeuvre charges Lark")
			f.advance(Flight.STEP)
			var parked := Lander.orbiter(s,s.time)
			var exhaust := Orbit.direction(s,s.pitch,s.heading)
			var along := 0.0
			var away := 0.0
			for k: String in ["x","y","z"]:
				along += (parked[k]-s[k])*exhaust[k]
				away += l.normal[k]*s[k]
			var lateral := sqrt(Flight.Rendezvous.distance(parked,s)**2-along**2)
			pilot.check(s.throttle>0.0 and lateral>15.5 and absf(away)<0.001,"clear plume and coplanar departure")
			pilot.check(absf(Flight.Attitude.error(s))<0.01,"braking begins after slew")


func both_missions() -> void:
	pilot.host = Pilot.Session.new(pilot.folder)
	var host := pilot.host
	host.join()
	var d := host.design
	pilot.act("reserve",{"id":d.parts[0].id},2)
	pilot.check(host.command(1,{"op":"attach","kind":"lander","revision":d.revision})!="","crewmate holds the nose")
	pilot.act("release",{},2)
	for kind: String in ["port","radio","solar","bay","lander"]:
		pilot.act("attach",{"kind":kind,"revision":d.revision},2 if kind=="lander" else 1)
	var bay := Assembly.kit(d,"bay")
	pilot.check(host.locks.get(str(bay.id))==1 and host.locks.get(str(d.lander.id))==2,"edit each payload independently")
	pilot.act("load_bay",{"id":bay.id,"payload":"relay"})
	pilot.act("release",{},2)
	pilot.act("delete",{"id":bay.id})
	pilot.check("lander" in d and Assembly.check(d)=="","no bay needed")
	pilot.act("attach",{"kind":"bay","revision":d.revision})
	bay = Assembly.kit(d,"bay")
	pilot.act("load_bay",{"id":bay.id,"payload":"relay"})
	pilot.act("reserve",{"id":d.lander.id},2)
	pilot.act("delete",{"id":d.lander.id},2)
	pilot.check(not "lander" in d and bay.payload=="relay" and Assembly.check(d)=="","remove the stage independently")
	pilot.act("attach",{"kind":"lander","revision":d.revision},2)
	pilot.act("release",{},2)
	pilot.act("save_design")
	pilot.act("load_design")
	d = host.design
	pilot.act("launch",{"revision":d.revision,"guided":true})
	pilot.f = host.flight
	var f := pilot.f
	if not f: return
	pilot.check(f.s.ops.fairing_at<0 and f.s.ops.cargo=="relay","fully shrouded start with carrier payload")
	pilot.act("ignite")
	for j in range(680):
		host.advance(0.25)
		if f.s.ops.fairing_at<0: pilot.check(Orbit.metrics(f.s).alt<Orbit.AIR+60,"shed the cover in vacuum")
		if f.s.mode=="manual" or f.s.impacted: break
	pilot.check(Orbit.stable(f.s) and f.s.ops.fairing_at>0 and Flight.Payload.mass_change(f.s.ops)==-Assembly.FAIRING_KG,"fairing mass released once")
	if f.s.stage+1<f.stages.size():
		pilot.act("stage")
		host.advance(3.0)
	pilot.check(host.command(1,{"op":"detach"})!="" and not f.s.ops.lander_gone,"cannot separate Lark above Ardin")
	pilot.satellite_flight("relay")
	pilot.check(not f.s.ops.lander_gone and f.s.ops.deployed.body==Orbit.HOME,"Kite releases independently")
	if pilot.failures: return
	pilot.act("plan")
	pilot.go_plan()
	pilot.coast_to_guard()
	pilot.act("plan")
	pilot.go_plan()
	host.advance(4.0)
	pilot.check(Orbit.stable(f.s) and f.s.body==Orbit.MOON,"capture with combined mission")
	var before := Flight.Vehicle.mass(f.s,f.stages)
	pilot.landing()
	f = pilot.f
	if pilot.failures: return
	pilot.check(is_equal_approx(before-Flight.Vehicle.mass(f.s,f.stages),Lander.DRY+Lander.TANK),"no duplicate charge after crew return")
	pilot.check(Orbit.stable(f.s.ops.spent) and f.s.ops.spent.body==Orbit.MOON and f.s.ops.deployed.body==Orbit.HOME,"separate lunar and relay epochs")
	pilot.check(host.command(1,{"op":"detach"})!="","cannot reuse a released stage")
	pilot.come_home("")
