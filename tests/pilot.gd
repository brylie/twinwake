# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Fly each prerequisite from a clean host, using both seats. No test
## awards a prerequisite by mutating the ledger or setting a flight flag.
const Tools := preload("res://tests/tools.gd")
const Program := preload("res://game/model/program.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Archive := preload("res://game/model/archive.gd")
const Session := preload("res://game/model/session.gd")
const Flight := preload("res://game/model/flight.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Survey := preload("res://game/model/survey.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Link := preload("res://game/net/link.gd")
var failures := 0
var count := 0
# A long test session can reuse process IDs while the previous pilot's
# ledger still exists. Always start a campaign in a fresh directory.
var folder := OS.get_temp_dir().path_join("twinwake-program-%d-%d" % [OS.get_process_id(),int(Time.get_unix_time_from_system()*1000000)])
var host: Session
var f: Flight


func check(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		printerr("FAIL: ",why)
		failures += 1


func act(op: String, data: Dictionary = {}, seat: int = 0) -> void:
	if seat==0:
		seat = 3-host.pilot if op in Program.SYSTEMS and host.assignment!="" and host.crew.size()==2 else host.pilot
	var cmd := {"op":op}
	cmd.merge(data)
	var problem := host.command(seat,cmd)
	check(problem == "",str(cmd)+"  "+problem)


func buy(nodes: Array) -> void:
	for node: String in Program.Technology.missing(nodes,host.research):
		act("research",{"node":node,"revision":host.research.size()},1)
		if failures: return


func research_for(id: String) -> void:
	# The test crew chooses the legacy two-stage carrier and assisted
	# ascent. Manual and single-stage careers spend differently.
	if id=="": return
	buy(["guidance"]+Program.required(id))
	if id not in Program.SUBORBITAL: buy(["heron","decoupler","wide"])
	if id not in Program.SUBORBITAL+["orbit"]: buy(["radial"])


func assemble(target: Dictionary = {}) -> void:
	# Reproduce the reference flight profiles using the same operations as
	# two players. The mission selector supplies only the command pod.
	var d := host.design
	check(d.parts.size() == 1 and d.parts[0].kind == "command" and Assembly.fittings(d).is_empty(), "Begin with just a pod")
	if target.is_empty(): target = Program.blueprint(host.assignment, 1, host.outpost)
	for slot in target.parts.size():
		var part: Dictionary = target.parts[slot]
		if part.kind == "command": continue
		var data := {"slot":slot, "revision":d.revision, "kind":part.kind}
		if "motor" in part: data.motor = part.motor
		act("insert",data,1)
		if failures: return
		if part.kind == "tank":
			act("resize",{"id":d.parts[slot].id,"length":part.length,"diameter":part.diameter},1)
	act("release",{},1)
	var engineer := 2 if 2 in host.crew else 1
	for kit: Dictionary in Assembly.fittings(target):
		act("attach",{"revision":d.revision,"kind":kit.kind},engineer)
		if failures: return
		var item := Assembly.kit(d,kit.kind)
		if kit.kind == "radial":
			act("resize",{"id":item.id,"length":kit.length,"diameter":kit.diameter},engineer)
		if kit.get("payload","empty") != "empty":
			act("load_"+kit.kind,{"id":item.id,"payload":kit.payload},engineer)
			if kit.payload=="scout" and "rover_kit" in item:
				var plan: Dictionary = kit.get("rover_kit",Assembly.TrailKit.STOCK)
				for slot: String in plan:
					act("rover_part",{"id":item.id,"revision":d.revision,"slot":slot,"part":plan[slot]},engineer)
	act("release",{},engineer)
	check(Program.hardware_issue(d,host.research)=="","Assembled with earned hardware")


func prepare(id: String) -> void:
	host = Session.new(folder)
	# Exercise a reproducible world in long flight chains. Geography tests
	# cover many seeds independently of the test driver's approach route.
	if host.program_moon.places.is_empty(): host.program_moon.seed = 734051
	if host.free_moon.places.is_empty(): host.free_moon.seed = 159373
	host.join()
	research_for(id)
	if failures: return
	act("assignment",{"id":id})
	check(host.assignment == id,"assignment "+id)
	assemble()
	if failures: return
	var d := host.design
	check(Link.valid_snapshot(host.snapshot()),"two-seat hangar")
	if id=="hop":
		check(Assembly.check(d)!="","choose the first motor")
		act("insert",{"revision":d.revision,"kind":"engine","slot":d.parts.size(),"motor":"swift"})
		act("release")
		# Earn the light-load bonus. This funds the test crew's extra
		# boosters on its very first satellite launch.
		act("reserve",{"id":d.parts[2].id},2)
		act("fill",{"id":d.parts[2].id,"fill":25},2)
		act("release",{},2)
	for kit: String in Program.FLIGHTS[id].parts:
		if Assembly.kit(d,kit).is_empty():
			act("attach",{"kind":kit,"revision":d.revision},2)
			act("release",{},2)
	if id == "edge":
		var tank: Dictionary = d.parts[2]
		check(Program.preflight(id,d,host.records,host.outpost,host.research)=="" and Flight.TestRange.rehearse(d,id).peak<Orbit.AIR,"short tank can fly and miss")
		act("reserve",{"id":tank.id},2)
		act("resize",{"id":tank.id,"length":1.6,"diameter":1.2},2)
		act("release",{},2)
	if id in Program.PAYLOAD:
		var bay := Assembly.kit(d,"bay")
		act("reserve",{"id":bay.id},2)
		act("load_bay",{"id":bay.id,"payload":Program.PAYLOAD[id]},2)
		act("release",{},2)
	check(Assembly.decode(JSON.parse_string(JSON.stringify(d)))==d,"design round trip")
	print(id,"   Δv ",snappedf(Assembly.ideal_delta_v(d),0.1))
	act("launch",{"revision":d.revision,"guided":true})
	f = host.flight


func launch(id: String) -> void:
	prepare(id)
	if f == null:
		return
	if id in Program.POLAR:
		check(host.command(1,{"op":"ignite"})!="","polar needs north")
		act("course",{"value":90})
	act("ignite")
	for i in range(600):
		host.advance(0.25)
		var a := Orbit.metrics(f.s)
		if id == "arc" and not f.s.training.turn and a.alt>250:
			act("tip")
		if id == "orbit" and not f.s.training.insert and f.s.ascent=="coast":
			act("queue")
		if f.s.mode == "manual" or f.s.impacted:
			break
	check(not f.s.impacted and f.s.mode=="manual","completed ascent")
	var m := Orbit.metrics(f.s)
	print("  Cutoff ",f.s.time,"  alt ",m.alt," ap ",m.ap," pe ",m.pe,"  v ",m.speed," m/s")
	if id not in Program.SUBORBITAL:
		check(Orbit.stable(f.s),"stable orbit "+id)
		while f.s.stage+1 < f.stages.size() and not f.s.impacted:
			var before: int = f.s.stage
			act("stage")
			if before==f.s.stage:
				break
		host.advance(3.0)


func warp() -> void:
	act("warp",{"rate":200})
	check(f.rate==1,"one seat cannot accelerate")
	act("warp",{"rate":200},2)
	check(f.rate==200,"both seats agree")


func deorbit() -> void:
	if f.s.training.id == "orbit":
		var fuel: Array = f.s.fuel.duplicate()
		var speed := Orbit.speed(f.s)
		check(host.command(1,{"op":"trial","value":-20})!="","only the engineer can set the classroom burn")
		check(host.command(2,{"op":"trial","value":-70})!="","reject unbounded trials")
		act("trial",{"value":-20})
		check(host.command(2,{"op":"deorbit"})!="","retrograde first")
		act("retrograde")
		act("trial",{"value":20})
		check(Orbit.metrics(Flight.Planner.trial(f.s,20)).ap>Orbit.metrics(f.s).ap+10000.0,"prograde lifts the high point")
		check(f.s.fuel==fuel and Orbit.speed(f.s)==speed,"preview costs no fuel or velocity")
		host.advance(5.5)
		check(host.command(2,{"op":"deorbit"})!="","prograde cannot initiate entry")
		act("trial",{"value":-5})
		check(host.command(2,{"op":"deorbit"})!="","too little braking")
		act("trial",{"value":-40})
		check(host.command(2,{"op":"deorbit"})!="","too steep")
		act("trial",{"value":-20})
	act("deorbit")
	if f.s.plan.is_empty():
		return
	if f.s.training.id=="orbit":
		check(absf(f.s.plan.dv-20.0)<0.0001 and Flight.Planner.in_corridor(f.s.plan.pe),"actual burn uses the engineer’s selection")
	print("  Entry burn ",f.s.plan.dv," m/s  forecast ",f.s.plan.pe)
	var forecast: float = f.s.plan.pe
	check(f.s.training.id=="orbit" or absf(forecast+2000)<5.0,"standard entry corridor")
	act("arm")
	host.advance(5.5)
	act("save")
	var copy := Session.new(folder)
	check(copy.command(1,{"op":"resume"})=="" and copy.flight.s.training.id==f.s.training.id
		and absf(copy.flight.s.training.range-f.s.training.range)<1e-8
		and absf(copy.flight.s.training.peak-f.s.training.peak)<1e-8,"restore active lesson")
	warp()
	host.advance(10.0)
	check(absf(Orbit.metrics(f.s).pe-forecast)<8.0 and f.rate==1,"actual entry orbit matches forecast")
	if f.restriction()=="":
		warp()
		host.advance(3.0)


func recover(id: String) -> void:
	for i in range(1250):
		host.advance(0.25)
		if f.s.impacted or f.s.recovery.phase=="splash":
			break
		if Recovery.can_release(f.s):
			act("release_pod")
		if Recovery.can_deploy(f.s) and not f.s.recovery.auto:
			act("deploy")
	print("  End ",f.s.time,"  peak ",f.s.training.peak,"  range ",f.s.training.range,
		"  touchdown ",f.s.recovery.speed,"  missing ",Program.remaining(f.s,f.events))
	if id=="":
		check(f.s.recovery.phase=="splash" and not Program.passed(f.s,f.events),"Free flight recovered without credit")
	else:
		check(Program.passed(f.s,f.events),id+" checklist and splash")
		check(id in host.records and id in Session.new(folder).records,id+" earned, shared and persisted")
	check(Link.valid_snapshot(host.snapshot()),"valid debrief")
	check(not host.archive.restore(Archive.FINISH).is_empty(),"playback after recovery")


func basics() -> void:
	host = Session.new(folder)
	host.join()
	var design := host.design.duplicate(true)
	check(host.command(2,{"op":"assignment","id":"hop"})!="","host chooses")
	check(host.command(1,{"op":"assignment","id":"land"})!="","prerequisite gate")
	act("assignment",{"id":"hop"})
	check(host.command(2,{"op":"attach","kind":"radio","revision":host.design.revision})!="","gated hardware")
	check(host.command(1,{"op":"launch","guided":true,"revision":host.design.revision})!="","fit chutes first")
	act("assignment",{"id":""})
	check(host.design.parts==design.parts and host.design.kits==design.kits,"free design preserved")
	for id: String in Program.FLIGHTS:
		for key: String in Program.FLIGHTS[id].steps:
			check(key in Program.STEPS,id+" has a teaching cue for "+key)
	for id: String in Program.SUBORBITAL:
		launch(id)
		if f == null:
			return
		recover(id)
		if failures:
			return
	launch("orbit")
	if f and not failures:
		deorbit()
		recover("orbit")


func power() -> void:
	check(host.command(2,{"op":"link"})!="","link needs power")
	act("power",{},2)
	check(f.restriction()!="","wings moving")
	host.advance(2.6)
	act("link",{},2)


func satellite_flight(id: String) -> void:
	power()
	check(host.command(2,{"op":"deploy_sat"})!="","doors closed")
	act("open_bay",{},2)
	host.advance(2)
	var mass := Flight.Vehicle.mass(f.s,f.stages)
	act("deploy_sat",{},2)
	check(is_equal_approx(mass-Flight.Vehicle.mass(f.s,f.stages),Assembly.LOAD_MASS[Program.PAYLOAD[id]]),"deployed mass")
	check(host.command(1,{"op":"deploy_sat"})!="","cannot duplicate satellite")
	check(host.command(1,{"op":"signal"})!="","signal must clear")
	host.advance(4.0)
	act("signal",{},2)
	act("close_bay",{},2)
	host.advance(2)
	check(f.s.ops.signal and f.s.ops.packet.range>3 and Orbit.stable(f.s.ops.deployed),"confirmed independent orbit")


func repair() -> void:
	for who in [1,2]:
		act("eva",{},who)
		act("approach",{},who)
	host.advance(8)
	var w: Dictionary = f.s.work
	var gap := f.eva.position(f.eva.suits["1"]).distance_to(f.eva.position(f.eva.suits["2"]))
	print("  ",w.kind," EVA · ",snappedf(gap,0.01)," m between work stations")
	check(gap>3.5,"different physical stations")
	check(host.command(1,{"op":"inspect"})!="","operator cannot inspect from the controls")
	check(host.command(2,{"op":"reserve_power"})!="","technician has no power switch")
	act("reserve_power")
	act("inspect",{},2)
	check(host.command(1,{"op":"brace"})!="","cannot lock misaligned pins")
	act("fit_tool",{},2)
	check(host.command(2,{"op":"remove_tool"})!="","finish before packing the tool")
	if w.kind=="kite":
		check(host.command(1,{"op":"aim_dish","value":w.bearing})!="","only the technician can aim")
		check(host.command(2,{"op":"turn_tool","value":0.1})!="","no crank on Kite")
		check(host.command(2,{"op":"route_lead","x":0.0,"y":0.0})!="","no instant plug jumps")
	else:
		check(host.command(2,{"op":"aim_dish","value":1})!="","no antenna controls on a wing")
		check(host.command(2,{"op":"turn_tool","value":0.02})!="","cannot turn before support")
	check(Tools.align(host,1),"Operator balances the mechanism")
	act("brace")
	if w.kind!="kite":
		act("move",{"x":0,"y":0,"z":1})
		host.advance(1.0)
		check(host.command(2,{"op":"turn_tool","value":0.08})!="","both stations must be staffed")
		act("approach")
		host.advance(5.5)
		check(host.command(2,{"op":"turn_tool","value":1.0})!="","no instant wind")
	check(Tools.use(host,1,2),"Physical tool movement complete")
	check(host.command(1,{"op":"restore_power"})!="","wait for tool removal")
	act("remove_tool",{},2)
	if w.kind=="kite":
		check(host.command(1,{"op":"restore_power"})!="","need a signal before testing")
		check(host.command(2,{"op":"aim_dish","value":4})!="","antenna stops")
		act("aim_dish",{"value":w.bearing},2)
		check(host.command(1,{"op":"restore_power"})!="","motor still slewing")
		host.advance(2.0)
		check(Flight.Maintenance.strength(w)==100 and w.routed,"Cable connected and dish aimed")
	check(f.s.panel!="fixed","power test required")
	act("restore_power")
	check(f.eva.greeting<0,"crew stay at work stations after repair")
	for who in [1,2]: act("board",{},who)
	host.advance(8)
	check(f.eva.suits.is_empty() and f.s.panel=="fixed","repaired and returned")


func go_plan() -> void:
	if f.s.plan.is_empty():
		check(false,"expected burn")
		return
	var end: float = f.s.plan.start+f.s.plan.duration
	print("  ",f.s.plan.kind," in ",snappedf(f.s.plan.start-f.s.time,0.1)," Δv ",snappedf(f.s.plan.dv,0.01))
	act("arm")
	host.advance(5.5)
	if f.restriction()=="" and end-f.s.time>15:
		act("save")
		check(not host.archive.restore(Archive.COAST).is_empty(),"planned checkpoint")
		warp()
		var fast: float = (f.s.plan.start-f.s.time-5)/200
		host.advance(fast+0.02)
		check(f.rate==1,"slowed for ignition")
	if end>f.s.time:
		host.advance(end-f.s.time+0.12)
	check(f.s.mode=="manual","burn ended")


func docking(id: String) -> void:
	power()
	var goal := "harbor" if id!="service" else "kite"
	check(host.command(1,{"op":"rendezvous","target":goal})!="","engineer plans intercept")
	act("rendezvous",{"target":goal})
	if failures: return
	go_plan()
	if failures: return
	go_plan()
	if failures: return
	host.advance(5)
	var o: Dictionary = f.s.ops
	print("  Target ",goal," status ",o.state," gap ",o.gap,"  ",f.last_stop)
	check(o.state=="hold","outer hold point")
	check(host.command(2,{"op":"dock"})!="","refuse distant dock")
	check(host.command(1,{"op":"throttle","value":1.0})!="","lock main engine")
	check(host.command(1,{"op":"warp","rate":10})!="","local operations at 1x")
	if failures: return
	act("close")
	host.advance(4.0)
	act("brake_close")
	host.advance(6.0)
	check(o.closing==0 and o.gap>10,"manual hold")
	act("close")
	if goal=="harbor":
		var line := Flight.Rendezvous.lane(f.s,goal)
		var jet := "slide_in" if line>0 else "slide_out"
		check(absf(Orbit.distance(f.s)-Flight.Rendezvous.TARGETS.harbor[0]-line)<0.001,"intercept on the offset approach lane")
		check(host.command(1,{"op":jet})!="","only the engineer can translate")
		check(host.command(2,{"op":"final"})!="","only pilot can close")
		if id=="rescue":
			host.advance(41)
			check(o.state=="ready" and host.command(1,{"op":"final"})!="","9 m hold until lined up")
			act("slide_out")
			host.advance(28)
			check(o.level<=4.01 and o.slide==0,"drift guard stops a wrong-way pulse")
		var start: float = o.level
		act(jet)
		var crossing := Flight.Rendezvous.PORT_SIDE/Flight.Rendezvous.SHIFT
		host.advance(absf(start)/Flight.Rendezvous.SHIFT-crossing)
		check(absf(o.slide)>0.079 and (o.closing>0 or o.state=="ready"),"independent radial drift")
		act("slide_right")
		host.advance(crossing-0.73)
		check(absf(o.drift)>0.079 and f.s.z< -0.8,"real motion normal to the orbital plane")
		check(Flight.Rendezvous.stopping_point(o).length()<Flight.Rendezvous.TOLERANCE,"two-axis stop prediction")
		act("stop_slide")
		host.advance(4.0)
		check(Flight.Rendezvous.aligned(o) and absf(Orbit.distance(f.s)-116000.0)<0.0001,"fine alignment after braking")
		check(host.command(2,{"op":"slide_out"})!="","cannot dislodge a locked collar")
	host.advance(42.0)
	check(o.state=="ready" and absf(o.gap-9)<0.02,"inner stop")
	act("final")
	if goal=="harbor":
		if id=="rescue":
			host.advance(24)
			check(o.state=="ready" and o.recheck=="fast" and o.gap>0.38,"overspeed hold preserves the ship")
			act("final")
		else:
			host.advance(12)
			act("slower")
			host.advance(6)
			act("slower")
			host.advance(12)
		host.advance(10)
		check(o.state=="capture" and absf(o.gap-Flight.Rendezvous.TRAVEL)<0.001 and absf(o.closing)<0.001,"soft capture")
	else:
		host.advance(24.0)
		check(o.state=="capture" and o.gap<0.01 and o.closing==0,"matched with Kite")
	if failures: return
	var mass := Flight.Vehicle.mass(f.s,f.stages)
	if id=="service":
		check(host.command(2,{"op":"grapple"})!="","cannot reach through a closed door")
		act("open_bay",{},2)
		host.advance(2)
		act("grapple",{},2)
		host.advance(7)
		check(host.command(2,{"op":"close_bay"})!="","arm must fold before the doors close")
		repair()
		act("release_sat",{},2)
		host.advance(7)
	else:
		act("dock")
		host.advance(0.86)
		check(o.state=="locking" and o.gap>0.02 and o.gap<0.10,"motorized collar retraction")
		check(host.command(2,{"op":"open_bay"})!="" and host.command(1,{"op":"depart"})!="","wait for a hard lock")
		host.advance(1.37)
		check(o.state=="docked" and o.gap==0 and o.closing==0,"hard lock")
		if id=="supply":
			act("open_bay",{},2)
			host.advance(2)
			act("unload",{},2)
			check(host.command(1,{"op":"depart"})!="","no undocking while unloading")
			host.advance(7)
			check(o.delivered and is_equal_approx(mass-Flight.Vehicle.mass(f.s,f.stages),210.0),"delivered food mass")
			act("close_bay",{},2)
			host.advance(2)
		if id=="rescue":
			act("rescue",{},2)
			check(o.passengers==2 and is_equal_approx(Flight.Vehicle.mass(f.s,f.stages)-mass,Assembly.Size.CREW_PAIR),"two additional suited occupants")
		act("depart")
	host.advance(58)
	check(o.state=="" and Orbit.stable(f.s),"safe departure")


func branch(id: String) -> void:
	launch(id)
	if f==null or failures: return
	match id:
		"polar":
			act("beam",{"value":1},2)
			warp()
			host.advance(1.7)
			act("warp",{"rate":1},2)
			var spot := Survey.footprint(f.s)
			act("pin",{"id":Survey.pin_id(Vector2(spot.x,spot.y))},2)
		"eva":
			act("power")
			host.advance(2.6)
			repair()
		"relay","imager":
			satellite_flight(id)
		"station","supply","rescue","service":
			docking(id)
	if failures: return
	deorbit()
	recover(id)


func coast_to_guard() -> void:
	host.advance(4.0)
	warp()
	for i in range(1200):
		host.advance(0.1)
		if f.rate==1:
			break
	check(f.rate==1,"safe slowdown")
	host.advance(6.0)


func reach_oru(id: String) -> void:
	launch(id)
	if f==null or failures: return
	if id in Program.LANDINGS or id in Program.Cargo.PROJECTS or (id=="" and "lander" in f.s.ops.kits):
		power()
	act("plan")
	go_plan()
	if failures: return
	coast_to_guard()
	check(f.s.body==Orbit.MOON,"enter lunar frame")
	if failures: return
	act("plan")
	go_plan()
	host.advance(4.0)
	print("  Lunar orbit  ",Orbit.metrics(f.s))
	check(Orbit.stable(f.s) and host.archive.exists(Archive.RECORD),"orbiter checkpoint")


func come_home(id: String) -> void:
	act("plan")
	go_plan()
	if failures: return
	coast_to_guard()
	check(f.s.body==Orbit.HOME,"return to Ardin")
	act("release_pod")
	coast_to_guard()
	recover(id)


func landing(field_job: Callable=Callable()) -> void:
	if (host.assignment in Program.Outpost.SURFACE and host.assignment!="scout") or "trip" in f.s.expedition:
		check(host.command(1,{"op":"detach"})!="","No descent before beacon fix")
		act("sync_base",{},3-host.pilot if host.crew.size()==2 else host.pilot)
	act("detach")
	var l: Dictionary = f.s.lander
	if l.is_empty():
		return
	check(host.command(2,{"op":"ascend"})!="","pilot and sample required")
	host.advance(4.0)
	act("gear",{},2)
	for i in range(650):
		if l.phase in Flight.Lander.Course.OUTBOUND and f.restriction()=="" and f.rate==1:
			for who in host.crew: act("warp",{"rate":200},who)
		host.advance(1.0)
		if f.s.impacted or l.phase not in ["descent"]+Flight.Lander.Course.OUTBOUND:
			break
	print("  Feet ",l.phase," ",l.touch," m/s  fuel ",l.fuel,"  altitude ",Orbit.metrics(f.s).alt)
	check(l.phase=="surface" and not f.s.impacted and l.touch<=2.5,"lunar touchdown")
	if failures: return
	check(Link.valid_snapshot(host.snapshot()),"lander telemetry")
	check(host.command(1,{"op":"warp","rate":10})!="","no surface warp")
	var parked := Flight.Lander.orbiter(f.s,f.s.time)
	host.advance(15.0)
	check(absf(Orbit.distance(f.s)-Orbit.LUNAR_R)<1e-6 and Flight.Rendezvous.distance(parked,Flight.Lander.orbiter(f.s,f.s.time))>1000.0,"lander stationary while orbiter moves")
	act("sample_rock",{},2)
	host.advance(1.0)
	check(host.command(1,{"op":"ascend"})!="" and not l.sample,"cannot lift off with drill extended")
	host.advance(2.0)
	if field_job.is_valid():
		check(host.command(1,{"op":"ascend"})!="","Park Trail before ascending")
		field_job.call()
		if failures: return
	act("ascend")
	for i in range(280):
		if l.phase=="plane_home" and f.restriction()=="" and f.rate==1:
			for who in host.crew: act("warp",{"rate":200},who)
		host.advance(1)
		if f.s.impacted or l.phase not in ["ascending","plane_home"]:
			break
	host.advance(6)
	print("  Return ",l.phase," ",Orbit.metrics(f.s)," fuel ",l.fuel)
	check(l.phase=="parking" and Orbit.stable(f.s),"ascent reaches parking orbit")
	if failures: return
	act("plot_join")
	print("  Window in ",l.date-f.s.time,"  transit ",l.arrival-l.date)
	act("save")
	check(not host.archive.restore(Archive.COAST).is_empty(),"lander checkpoint")
	var saved_date: float = l.date
	act("hangar",{},1)
	act("resume",{},1)
	if not host.flight: return
	f = host.flight
	l = f.s.lander
	# The JSON round trip can change the last bit of an epoch in seconds.
	check(l.phase=="window" and absf(l.date-saved_date)<1.0e-9 and l.sample,"restored rendezvous and sample")
	if failures: return
	coast_to_guard()
	check(l.phase=="transfer","intercept maneuver")
	coast_to_guard()
	print("  Meeting ",l.phase,"  gap ",l.gap,"  ",f.events.back())
	check(l.phase=="berth" and absf(l.gap-Flight.Lander.MEET)<0.5,"orbiter match without position snap")
	if failures: return
	dock_lark()
	host.advance(28)
	check(f.s.lander.is_empty() and Orbit.stable(f.s),"rejoined orbiter")
	var goal := Orbit.after(l.parked,f.s.time-l.parked.time)
	check(Flight.Rendezvous.distance(f.s,goal)<0.05,"original return ship")


func dock_lark() -> void:
	act("rejoin")


func certify() -> void:
	basics()
	for id: String in ["polar","eva","relay","imager","station","supply","rescue","service"]:
		if failures:
			break
		branch(id)
	if not failures:
		reach_oru("oru")
		if not failures: come_home("oru")
	if not failures:
		reach_oru("land")
		if not failures: landing()
		if not failures: come_home("land")
	print(count," mission curriculum checks: ",failures," failures")
