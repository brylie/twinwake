# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Real flights, lock conflicts, saved variants, engine swaps and optional
## qualifications. No program record is fabricated to unlock a part.
const Pilot := preload("res://tests/pilot.gd")
const Assembly := Pilot.Assembly
const Program := Pilot.Program
const Technology := Program.Technology
const Flight := Pilot.Flight
const Orbit := Pilot.Orbit
const Session := Pilot.Session
const Archive := Pilot.Archive
const Link := Pilot.Link
const Workshop := Session.Workshop
const TestRange := Flight.TestRange
const Vehicle := Flight.Vehicle
const Coach := preload("res://game/ui/coach.gd")
const FlightProfile := preload("res://game/ui/flight_profile.gd")
var p := Pilot.new()
var host := Session.new(p.folder)
var server := Link.new()
var guest := Link.new()


func run_models() -> void:
	var legacy := Assembly.starter()
	legacy.version = 6
	var upgraded := Assembly.decode(legacy)
	p.check(upgraded==Assembly.starter(),"v6 loads unchanged with full tanks and Herons")
	for stage: Dictionary in Assembly.stages(upgraded):
		p.check(stage.motor=="heron" and stage.thrust==Assembly.THRUST*stage.engines,"legacy motor")
	for bad in [0,-5,2,7,30.5,120,"90",true,INF,NAN,{},[]]:
		var broken := upgraded.duplicate(true)
		broken.parts[2].fill = bad
		p.check(Assembly.decode(broken).is_empty(),"invalid fuel load")
	for bad in ["missing",0,{},[],false]:
		var broken := upgraded.duplicate(true)
		broken.parts[3].motor = bad
		p.check(Assembly.decode(broken).is_empty(),"invalid motor")
	legacy.parts[3].motor = "ibis"
	p.check(Assembly.decode(legacy).is_empty(),"no new propulsion in old design")
	var d := upgraded.duplicate(true)
	var pair := Assembly.kit(d,"radial")
	var mass := Assembly.dry_kg(pair)
	pair.fill = 25
	p.check(Assembly.dry_kg(pair)==mass and Assembly.fuel_kg(pair)==Assembly.capacity_kg(pair)/4.0,"fill changes wet mass alone")
	pair.motor = "osprey"
	d.parts[6].motor = "kestrel"
	d.parts[3].motor = "ibis"
	d.parts[2].fill = 20
	var before := d.duplicate(true)
	var stages := Assembly.stages(d)
	var wet: float = Assembly.geometry(d).dry+Assembly.geometry(d).fuel
	var independent := 0.0
	for i in range(stages.size()):
		var unit: Dictionary = stages[i]
		var motor: Dictionary = Assembly.MOTORS[["osprey","kestrel","ibis"][i]]
		p.check(absf(unit.wet-wet)<1e-6 and absf(unit.twr-motor.thrust*unit.engines/(4*wet))<1e-6,"stage mass and lift")
		independent += motor.exhaust*log(wet/(wet-unit.fuel))
		wet -= unit.dry+unit.fuel
	p.check(absf(wet)<1e-6 and absf(independent-Assembly.ideal_delta_v(d))<1e-6,"mixed stage budget")
	var f := Flight.new(d,false)
	for i in range(3):
		var fuel: float = f.s.fuel[i]
		var unit: Dictionary = stages[i]
		var speed := Vehicle.delta_v(f.s,stages)
		p.check(absf(speed-unit.dv)<1e-6,"available delta-v on stage "+str(i))
		p.check(absf(Vehicle.burn_time(f.s,stages,speed)-fuel/unit.flow)<1e-6,"burn solver uses stage exhaust")
		f.s.throttle = 0.5
		var one := Vehicle.integrate(f.s,stages,0.5)
		p.check(absf(one.fuel[i]-fuel+unit.flow/4.0)<1e-6,"midpoint fuel drain on stage "+str(i))
		if i<2: f.separate()
	var trace := TestRange.rehearse(d,"",20)
	p.check("samples" in trace and not trace.splits.is_empty(),"radial ignition and staging on plot")
	p.check(d==before and Assembly.decode(JSON.parse_string(JSON.stringify(d,"",false,true)))==d,"rehearsal has no side effects")
	var heavy := Assembly.starter(false)
	heavy.parts[-1].motor = "swift"
	p.check(Assembly.check(heavy)!="" and "error" in TestRange.rehearse(heavy,""),"cannot lift the stack")
	p.check(Workshop.decode({"format":1,"slots":{"A":d},"last":{"id":"hop"}}).is_empty(),"reject broken attempt")
	p.check(Workshop.decode({"format":1,"slots":{"D":d},"last":{}}).is_empty(),"only named slots")


func program_upgrade() -> void:
	var folder := p.folder.path_join("upgrade")
	var archive := Archive.new(folder)
	var before := Session.new("",true)
	# A 0.10 ledger already has regolith. Bringing the program through the
	# new workshop must not trigger the empty-depot migration a second time.
	before.outpost.regolith.kg = 60.0
	var original := before.records.duplicate(true)
	original.hop.erase("prior_rp")
	p.check(archive.write(Archive.PROGRAM,{"format":6,"records":original,"outpost":before.outpost})=="","store version 6")
	var after := Session.new(folder)
	p.check(not after.damaged_program and after.records==before.records and after.outpost==before.outpost,"keep old campaign and local material")
	p.check(Technology.bonuses(after.records)==0 and after.research==before.research,"convert historical kit exactly once")
	p.check(Technology.balance(after.records,after.research)==1+2*after.records.size(),"fund old recoveries retroactively")
	for kind in ["heron","radial","decoupler","mapper"]:
		p.check(Technology.allowed(kind,after.research),"prior hardware stays available")
	p.check(archive.read(Archive.PROGRAM).format==6 and not archive.exists(Archive.WORKSHOP),"opening leaves existing files alone")
	after.store_program()
	p.check(Session.new(folder).outpost.regolith.kg==60.0 and archive.read(Archive.PROGRAM).format==Program.FORMAT,"retain regolith in current format")
	var lunar := Session.new(folder,true)
	lunar.shelf.slots.A = Assembly.starter()
	lunar.store_shelf()
	p.check(Session.new(folder).shelf.slots.is_empty() and "A" in Session.new(folder,true).shelf.slots,"separate lunar and regular shelves")


func profiles() -> void:
	var d := Program.blueprint("hop",1)
	Assembly.insert(d,3,"engine")
	d.parts[3].motor = "kestrel"
	Assembly.attach(d,"chute")
	for bad in [null,false,4,"sleek",[]]:
		d.parts[0].profile = bad
		p.check(Assembly.decode(d).is_empty(),"unknown nose profile")
	for load_percent in [20,50]:
		d.parts[2].fill = load_percent
		var peaks := {}
		for key: String in Assembly.NOSES:
			d.parts[0].profile = key
			p.check(Assembly.decode(d)==d,"profile survives decoding")
			var rehearsal := TestRange.rehearse(d,"hop")
			peaks[key] = rehearsal.peak
			var f := Flight.new(d,false,"hop")
			f.control({"op":"ignite"})
			f.advance(105)
			p.check(absf(rehearsal.peak-f.s.training.peak)<2,"as-flown drag and nose mass")
		if load_percent==20:
			p.check(peaks.dome>peaks.ogive and peaks.ogive>peaks.point,"light shell helps on short hop")
		else:
			p.check(peaks.dome<peaks.ogive and peaks.ogive<peaks.point,"low drag helps on faster ascent")
	# A high-efficiency motor is sensitive to small errors in how thrust
	# ramps up after release. Check a hand cutoff as well as fuel exhaustion.
	var fast := d.duplicate(true)
	fast.parts[3].motor = "petrel"
	fast.parts[0].profile = "point"
	var plan := TestRange.rehearse(fast,"hop",13.0)
	var flight := Flight.new(fast,false,"hop")
	flight.control({"op":"ignite"})
	flight.advance(Vehicle.HOLD+13.0)
	flight.control({"op":"cut"})
	flight.advance(170.0)
	p.check(not plan.limited and plan.peak>34000 and absf(plan.peak-flight.s.training.peak)<2,"ramp through a high-power manual cutoff")
	Assembly.attach(d,"radial")
	var units := Assembly.stages(d)
	p.check(units[0].cd>units[1].cd and units[0].cd<Assembly.NOSES.ogive.cd,"strap-ons keep their own profiles")
	Assembly.attach(d,"lander")
	Assembly.attach(d,"port")
	var launch := Flight.new(d,false)
	launch.s.vx = 100.0
	var stage: Dictionary = launch.stages[0]
	var test := Vehicle.acceleration(launch.s,3800,stage)
	stage.cd = 0.95
	p.check(Vehicle.acceleration(launch.s,3800,stage)==test,"shrouded nose takes no separate drag")


func fast_trace() -> void:
	# A 200× coast crosses six or seven sample times on each physics tick.
	var d := Program.blueprint("edge",1)
	Assembly.attach(d,"shield")
	d.parts[2].fill = 65
	var slow := Flight.new(d,false,"edge")
	var fast := Flight.new(d,false,"edge")
	for f: Flight in [slow,fast]:
		f.control({"op":"ignite"})
		f.advance(Vehicle.HOLD+39.0)
		f.control({"op":"cut"})
		for i in range(250):
			if Orbit.distance(f.s)>Orbit.R+Orbit.AIR: break
			f.advance(0.25)
	var archive := Archive.new(p.folder.path_join("climb"))
	p.check(archive.save_flight(Archive.COAST,d,slow)=="","save an ascending coast above the air")
	var saved := archive.read(Archive.COAST)
	var readings := slow.climb_log.duplicate()
	var result := archive.restore(Archive.COAST)
	p.check(not result.is_empty(),"restore the measured climb")
	if result.is_empty(): return
	var resumed: Flight = result.flight
	p.check(resumed.recording_climb and resumed.climb_log==slow.climb_log,"keep readings made under thrust")
	var problem := fast.vote(1,[1],200)
	p.check(problem=="" and fast.rate==200,"fast test coast "+problem)
	fast.advance(0.1)
	slow.advance(fast.s.time-slow.s.time)
	p.check(fast.climb_log.size()==slow.climb_log.size() and fast.climb_log.size()>100,"equal trace lengths at both speeds")
	p.check(fast.climb_log==slow.climb_log,"same half-second heights through fast coast")
	resumed.advance(slow.s.time-resumed.s.time)
	p.check(resumed.climb_log==slow.climb_log,"resume at the next half second without missing or repeated samples")
	var profile_only := saved.duplicate()
	profile_only.erase("climb")
	p.check(archive.write(Archive.COAST,profile_only)=="","profile-only coast fixture")
	result = archive.restore(Archive.COAST)
	p.check(not result.is_empty() and result.flight.recording_profile and
		result.flight.profile_log==readings and result.flight.climb_log.is_empty(),"profile restores independently")
	for invalid: Variant in [null,{},{"active":1,"samples":readings},{"active":true,"samples":[0]},
			{"active":false,"samples":[1.25]},{"active":false,"samples":readings+[0]}]:
		saved.profile = invalid
		p.check(archive.write(Archive.COAST,saved)=="" and archive.restore(Archive.COAST).is_empty(),"reject broken profile history")
	saved.erase("profile")
	p.check(archive.write(Archive.COAST,saved)=="","climb-only coast fixture")
	result = archive.restore(Archive.COAST)
	p.check(not result.is_empty() and result.flight.recording_profile and result.flight.profile_log==readings,"older ascending saves seed the profile from the climb")
	for invalid: Variant in [null,{},{"active":1,"samples":[0]},{"active":true,"samples":[1]},
			{"active":false,"samples":[-1]},{"active":false,"samples":[1.25]},{"active":false,"samples":[40001]}]:
		saved.climb = invalid
		p.check(archive.write(Archive.COAST,saved)=="" and archive.restore(Archive.COAST).is_empty(),"reject broken climb history")
	saved.erase("climb")
	p.check(archive.write(Archive.COAST,saved)=="","legacy coast fixture")
	result = archive.restore(Archive.COAST)
	p.check(not result.is_empty(),"older flights still resume")
	if result.is_empty(): return
	result.flight.advance(1.0)
	p.check(not result.flight.recording_climb and result.flight.climb_log.is_empty(),"never invent an older flight's missing history")
	p.check(not result.flight.recording_profile and result.flight.profile_log.is_empty(),"no profile without measurements")


func resume_descent() -> void:
	var f := host.flight
	for i in range(500):
		if not f.recording_climb: break
		host.advance(0.25)
	host.advance(3.0)
	p.check(Orbit.dot_rv(f.s)<0 and f.profile_log.size()>f.climb_log.size(),"measured descent after the peak")
	p.act("save")
	if not server.host(0,"127.0.0.1",p.folder):
		p.check(false,server.notice)
		return
	server.send({"op":"resume"})
	var resumed := server.authority.flight
	p.check(resumed!=null,"resume Across the bay during descent")
	if not resumed:
		server.stop()
		return
	p.check(not resumed.recording_climb and resumed.recording_profile,"only the map is still recording")
	p.check(resumed.profile_log==f.profile_log and resumed.profile_log.back() is int,"restore all whole-metre samples")
	host.advance(2.0)
	server.tick(2.0)
	guest.join("127.0.0.1",server.server.get_local_port())
	exchange()
	var received: Array = guest.state.get("profile",[]).map(func(h): return int(h))
	p.check(guest.agreed and received==f.profile_log,"late join receives the uninterrupted profile")
	p.check(resumed.climb_log==f.climb_log,"descent does not extend the workshop climb")
	if "vessel" in guest.state:
		var chart := FlightProfile.new()
		chart.observe(guest.state)
		p.check(chart.history.size()==f.profile_log.size() and chart.history[-1].y==f.profile_log[-1],"guest sees measured descent on first view")
	guest.stop()
	server.stop()


func fit_hop() -> void:
	p.host = host
	host.join()
	p.act("assignment",{"id":"hop"})
	p.assemble()
	var d := host.design
	p.check(not host.guided and Assembly.check(d)!="","initial decision is live")
	var tank: Dictionary = d.parts[2]
	p.act("reserve",{"id":tank.id},2)
	p.check(host.command(2,{"op":"profile","id":tank.id,"profile":"point"})!="","cannot fit a fairing on a tank")
	p.check(host.command(2,{"op":"profile","id":d.parts[0].id,"profile":"point"})!="","reserve before editing nose")
	p.check(host.command(1,{"op":"insert","kind":"engine","slot":3,"revision":d.revision,"motor":"swift"})!="","guest controls adjacent socket")
	p.check(host.command(1,{"op":"fill","id":tank.id,"fill":50})!="","only the holder can set fill")
	p.check(host.command(2,{"op":"resize","id":tank.id,"length":2.5,"diameter":1.2})!="","respect program tank size")
	p.act("resize",{"id":tank.id,"length":1.7,"diameter":1.5},2)
	p.act("resize",{"id":tank.id,"length":1.0,"diameter":1.2},2)
	p.act("fill",{"id":tank.id,"fill":20},2)
	p.act("release",{},2)
	p.check(host.command(1,{"op":"insert","kind":"engine","slot":3,"revision":d.revision,"motor":"ibis"})!="","locked on insertion")
	p.act("insert",{"kind":"engine","slot":3,"revision":d.revision,"motor":"kestrel"})
	var motor: Dictionary = d.parts[-1]
	p.check(host.command(1,{"op":"motor","id":motor.id,"motor":"heron"})!="","locked on swap")
	p.check(host.command(1,{"op":"add_stage","revision":d.revision})!="","locked on quick assembly")
	p.act("attach",{"kind":"chute","revision":d.revision},2)
	p.check(host.command(2,{"op":"pin_design","slot":"A","revision":d.revision})!="","only host can replace shared drafts")
	p.act("pin_design",{"slot":"A","revision":d.revision})
	p.check(host.command(1,{"op":"recall_design","slot":"A","revision":d.revision})!="","protect guest lock")
	p.act("release",{},2)
	p.check(host.command(1,{"op":"mark_cutoff","revision":d.revision,"seconds":0.0,"turn":0})!="","zero time rejected")
	p.act("mark_cutoff",{"revision":d.revision,"seconds":6.0,"turn":0},2)
	var prediction := TestRange.rehearse(d,"hop",13.0)
	p.check(prediction.peak<1500 and prediction.stop=="Fuel out","shortfall predicted")
	p.act("launch",{"revision":d.revision,"guided":false})
	p.act("ignite")
	host.advance(90)
	p.check(host.flight.s.impacted and host.records.is_empty(),"crash gives no awards")
	p.check(absf(host.flight.s.training.peak-prediction.peak)<60,"same flight model as plot")
	p.act("hangar")
	p.act("reserve",{"id":motor.id})
	p.act("motor",{"id":motor.id,"motor":"swift"})
	p.check(host.snapshot().timing.is_empty(),"a change invalidates the crew timing mark")
	p.act("reserve",{"id":tank.id},2)
	p.act("fill",{"id":tank.id,"fill":25},2)
	p.act("pin_design",{"slot":"B","revision":d.revision})
	var again := Session.new(p.folder)
	p.check(again.shelf.slots.A.parts[3].motor=="kestrel" and again.shelf.slots.B.parts[3].motor=="swift","slot isolation")
	p.check(again.shelf.last.outcome=="Impact" and again.shelf.last.design.parts==again.shelf.slots.A.parts,"last failed flight saved")
	var actual := Workshop.recorded(again.shelf.last)
	p.check(actual.samples.size()>10 and absf(actual.peak-again.shelf.last.peak)<2,"measured climb retrievable after restart")
	var damaged := again.shelf.duplicate(true)
	damaged.last.samples[1] = -1
	p.check(Workshop.decode(damaged).is_empty(),"reject malformed telemetry")


func hand_launch(id: String, seconds: float) -> void:
	var d := host.design
	var tip := 250 if TestRange.profile(id) in ["arc","orbit"] else 0
	p.act("mark_cutoff",{"revision":d.revision,"seconds":seconds,"turn":tip},2)
	var plan := TestRange.rehearse(d,id,seconds,tip)
	p.check(plan.stop=="Cutoff" and Link.valid_snapshot(host.snapshot()),id+" ready with timing mark")
	p.act("launch",{"guided":false,"revision":d.revision})
	p.f = host.flight
	var f := p.f
	if id=="polar":
		p.check(Coach.lesson(host.snapshot(),2).action=="atlas","manual polar course cue")
		p.check(host.command(1,{"op":"ignite"})!="","polar requires an azimuth")
		p.act("course",{"value":90},2)
	p.act("ignite")
	while f.s.time<seconds+Vehicle.HOLD-1e-6 and not f.s.impacted and f.s.mode!="pad":
		host.advance(0.1)
		if tip>0 and not f.s.training.turn and Orbit.metrics(f.s).alt>tip:
			if id=="polar": p.check(Coach.lesson(host.snapshot(),1).caption=="Turn north","manual tip matches the chosen course")
			p.act("tip")
	p.check(f.s.mode=="manual" and f.s.throttle>0,"timing cue does not cut thrust")
	var state := host.snapshot()
	p.check(Link.valid_snapshot(state) and absf(state.coast_peak-plan.peak)<maxf(60,plan.peak*0.025),id+" actual trajectory matches the workshop")
	p.check(Coach.lesson(state,2).action=="call_cut" and Coach.lesson(state,1).action=="cut","distinct seats in hand flight")
	p.check(host.command(1,{"op":"call_cut"})!="" and host.command(2,{"op":"cut"})!="","engineer advises and pilot commands")
	p.act("call_cut")
	p.check(f.s.throttle>0 and "Engineer" in Coach.lesson(host.snapshot(),1).detail,"cutoff call reaches pilot")
	p.act("cut")
	if id=="arc": resume_descent()
	if TestRange.profile(id)=="orbit":
		p.check(Coach.lesson(host.snapshot(),2).action=="queue","engineer can queue the hand-flown insertion")
		p.act("queue")
		host.advance(130)
		p.check(Orbit.stable(f.s) and f.s.training.insert,"manual ascent and queued circularization")
		if not Orbit.stable(f.s): return
		while f.s.stage+1<f.stages.size(): p.act("stage")
		host.advance(3.0)
		if id=="polar":
			p.check(absf(Orbit.metrics(f.s).inclination-PI/2)<0.02,"manual ascent reaches a real polar orbit")
			p.act("beam",{"value":1},2)
			p.warp()
			host.advance(1.7)
			p.act("warp",{"rate":1},2)
			var spot := Pilot.Survey.footprint(f.s)
			p.act("pin",{"id":Pilot.Survey.pin_id(Vector2(spot.x,spot.y))},2)
		p.deorbit()
	p.recover(id)
	if TestRange.profile(id)!="orbit": p.check(absf(f.s.training.peak-state.coast_peak)<6.0,"live projection includes drag")
	p.act("hangar")


func exercise() -> void:
	fit_hop()
	if p.failures: return
	hand_launch("hop",13.0)
	if p.failures: return
	var best: Dictionary = host.records.hop.duplicate(true)
	p.check(Technology.bonuses(host.records)==2 and Technology.balance(host.records,host.research)==6,"one initial point, three mission points, two bonuses")
	p.check(not Technology.allowed("ibis",host.research),"bonuses fund a choice")
	p.check(host.research.is_empty() and not Technology.allowed("shield",host.research),"No automatic equipment after landing")
	p.buy(["ibis","pipit","wide","osprey"])
	p.check(Technology.balance(host.records,host.research)==0 and Session.new(p.folder).research==host.research,"spend all six points on alternatives")
	p.check(host.command(1,{"op":"assignment","id":"edge"}).contains("Heat shield") and host.assignment=="hop","briefing gate names missing hardware")
	p.check(host.command(1,{"op":"assist","enabled":true})!="" and not host.guided,"cannot enable unowned guidance")
	p.check(host.command(1,{"op":"launch","guided":true,"revision":host.design.revision})!="" and host.phase=="hangar","cannot smuggle assist in launch command")
	var waiting := Session.new(p.folder,false,true)
	p.check(waiting.assignment=="hop" and waiting.research==host.research,"restart with no points still offers First splash")
	p.check("research" in Program.marks(p.f.events,p.f.s),"qualifying flight reports new challenge")
	p.act("reserve",{"id":host.design.parts[2].id})
	p.act("fill",{"id":host.design.parts[2].id,"fill":40})
	p.act("release")
	hand_launch("hop",16.0)
	if p.failures: return
	p.check(host.records.hop.closest==best.closest and host.records.hop.leanest==best.leanest,"slower replay cannot undo progress")
	p.check(Program.research_receipt(p.f.events)=="+1 RP   ·   Repeat flight","replay earns a point without duplicating mission or challenge RP")
	p.check(Technology.balance(host.records,host.research)==1 and host.records.hop.replays==1,"a new launch can fund the required shield")
	p.buy(["shield"])
	p.check(Technology.balance(host.records,host.research)==0,"spend the repeat point on required equipment")
	var built: Dictionary = host.design.duplicate(true)
	var reopened := Session.new(p.folder, false, true)
	p.check(reopened.assignment=="edge" and reopened.design.parts==built.parts and reopened.design.kits==built.kits,"Next launch resumes the crew's recovered design after a restart")
	var original_save := reopened.archive.read(Archive.PROGRAM)
	for bad in [null, {}, Assembly.pod(), Assembly.starter()]:
		var legacy := original_save.duplicate(true)
		legacy.rocket = bad
		p.check(reopened.archive.write(Archive.PROGRAM,legacy)=="","Seed invalid or unearned saved rocket")
		var safe := Session.new(p.folder,false,true)
		p.check(safe.assignment=="edge" and safe.design==Assembly.pod(),"Bad hardware falls back to one pod for the next flight")
		p.check(safe.records==reopened.records and safe.research==reopened.research and not safe.damaged_program,"Keep the saved awards and research")
	p.check(reopened.archive.write(Archive.PROGRAM,original_save)=="","Restore isolated flight save")
	p.check(host.command(2,{"op":"assignment","id":"edge","keep":true,"revision":built.revision})!="","only the host reassigns the shared rocket")
	p.check(host.command(1,{"op":"assignment","id":"edge","keep":true,"revision":built.revision-1})!="","a stale refit cannot reassign the stack")
	p.act("assignment",{"id":"edge","keep":true,"revision":built.revision})
	p.check(host.design==built and host.assignment=="edge" and host.timing.is_empty(),"carry a custom rocket forward")
	var prior: int = host.design.next_id
	p.act("recall_design",{"revision":host.design.revision,"slot":"B"})
	p.check(host.assignment=="edge" and host.design.parts[0].id==prior and Program.preflight("edge",host.design,host.records,host.outpost,host.research).contains("Fit Heat shield"),"borrow hop craft with new IDs and need shield")
	p.act("attach",{"kind":"shield","revision":host.design.revision})
	p.act("add_stage",{"revision":host.design.revision})
	p.check(Assembly.stages(host.design).size()==2 and Assembly.check(host.design)=="","early staging from research")
	p.act("pin_design",{"slot":"C","revision":host.design.revision})
	var original := host.design.duplicate(true)
	var budget := Assembly.ideal_delta_v(original)
	p.act("reserve",{"id":host.design.parts[2].id},2)
	p.check(host.command(1,{"op":"swap_stages","revision":host.design.revision})!="","stage swap respects tank reservation")
	p.act("release",{},2)
	p.act("swap_stages",{"revision":host.design.revision})
	p.check(host.design.parts[2].id==original.parts[5].id and host.design.parts[-1].motor=="swift","stage swap moves tanks with engines")
	p.check(Assembly.ideal_delta_v(host.design)!=budget and Assembly.decode(host.design)==host.design,"ordering changes delta-v and keeps valid graph")
	p.act("swap_stages",{"revision":host.design.revision})
	p.check(host.design.parts==original.parts and host.design.connections==original.connections,"swap twice restores exact vehicle")
	pipit()
	p.act("assignment",{"id":"edge"})
	p.assemble()
	p.act("attach",{"kind":"shield","revision":host.design.revision})
	p.act("reserve",{"id":host.design.parts[2].id})
	p.act("copy_tank",{"id":host.design.parts[2].id,"revision":host.design.revision})
	p.check(host.design.parts[3].id!=host.design.parts[2].id and host.design.parts[2].fill==host.design.parts[3].fill,"fresh copy with matching fuel")
	hand_launch("edge",31.0)
	if p.failures: return
	p.check(Technology.achieved("pair",host.records) and Technology.balance(host.records,host.research)==4,"tank challenge plus mission, with no free hardware or refund")
	p.act("research",{"node":"radial","revision":host.research.size()},1)
	var reload := Session.new(p.folder)
	p.check(Technology.allowed("radial",reload.research),"side boosters arrive early")
	p.act("assignment",{"id":"arc"})
	p.assemble()
	p.act("attach",{"kind":"radial","revision":host.design.revision})
	var pair := Assembly.kit(host.design,"radial")
	p.check(pair.motor=="swift" and Program.hardware_issue(host.design,host.research)=="","mission-legal pair")
	p.act("motor",{"id":pair.id,"motor":"kestrel"})
	p.act("fill",{"id":pair.id,"fill":55})
	p.act("launch",{"guided":false,"revision":host.design.revision})
	p.act("ignite")
	host.advance(17)
	p.check(host.flight.s.stage==0 and host.flight.s.fuel[0]==0 and host.flight.s.fuel[1]==host.flight.stages[1].fuel,"wait for pilot to release empty boosters")
	p.act("stage")
	p.act("throttle",{"value":0.5})
	host.advance(1)
	p.check(host.flight.s.stage==1 and absf(host.flight.stages[1].fuel-host.flight.s.fuel[1]-14.0)<1e-5,"independent core fuel")
	p.act("hangar")
	p.act("starter")
	p.assemble()
	hand_launch("arc",TestRange.STARTS.arc)
	if p.failures: return
	p.buy(["heron"])
	p.act("assignment",{"id":"orbit"})
	p.assemble()
	hand_launch("orbit",TestRange.STARTS.orbit)
	p.check(host.records.size()==4 and host.shelf.slots.size()==3,"all four flown by hand, only flight awards tick the map")


func pipit() -> void:
	p.act("assignment",{"id":"edge"})
	p.assemble()
	var d := host.design
	p.act("attach",{"kind":"shield","revision":d.revision})
	p.check(host.command(1,{"op":"attach","kind":"radial","revision":d.revision})!="","liquid pair still locked")
	p.act("attach",{"kind":"radial","motor":"pipit","revision":d.revision})
	var pair := Assembly.kit(d,"radial")
	p.check(Assembly.solid(pair) and not "fill" in pair and Assembly.decode(d)==d,"Pipit snapshot")
	p.check(host.command(1,{"op":"motor","id":pair.id,"motor":"swift"})!="","cannot unlock liquid via a motor swap")
	p.check(host.command(1,{"op":"fill","id":pair.id,"fill":50})!="" and host.command(1,{"op":"resize","id":pair.id,"length":1.0,"diameter":1.4})!="","solid charge is determined by length alone")
	p.act("resize",{"id":pair.id,"length":1.1,"diameter":1.2})
	var invalid := d.duplicate(true)
	Assembly.kit(invalid,"radial").fill = 50
	p.check(Assembly.decode(invalid).is_empty(),"reject partly full solids")
	invalid = d.duplicate(true)
	invalid.parts[3].motor = "pipit"
	p.check(Assembly.decode(invalid).is_empty(),"no inline solid motor")
	var early := TestRange.rehearse(d,"edge",4.0)
	p.check(early.stop=="Solid burnout" and absf(early.cutoff.x-7.92)<0.001,"range waits for burnout")
	var proposal := TestRange.rehearse(d,"edge",20.0)
	p.act("launch",{"revision":d.revision,"guided":false})
	var f := host.flight
	p.act("ignite")
	host.advance(1.0)
	p.act("cut")
	p.check(f.s.fuel[0]==264 and f.s.mode=="pad","ignition countdown cancelled without spending charge")
	p.act("ignite")
	host.advance(Vehicle.HOLD+3)
	p.check(f.s.throttle==1 and Link.valid_snapshot(host.snapshot()),"solid is lit")
	for cmd: Dictionary in [{"op":"cut"},{"op":"throttle","value":0.5},{"op":"stage"}]:
		p.check(host.command(1,cmd)!="","cannot stop or drop a burning Pipit")
	host.advance(4.92)
	p.check(f.s.stage==0 and f.s.fuel[0]==0.0 and f.s.throttle==0,"solid burnout waits for hand staging")
	p.act("stage")
	p.act("throttle",{"value":1.0})
	host.advance(12.08)
	p.check(absf(f.prediction()-proposal.peak)<60,"solid and liquid test matches flight")
	p.act("cut")
	p.act("hangar")


func exchange(delta: float=0.0) -> void:
	for i in range(12):
		guest.tick(0)
		server.tick(delta if i==4 else 0.0)
		OS.delay_msec(2)


func multiplayer() -> void:
	p.check(server.host(0,"127.0.0.1",p.folder),"bind workshop")
	guest.join("127.0.0.1",server.server.get_local_port())
	exchange()
	server.send({"op":"assignment","id":"hop"})
	server.send({"op":"recall_design","slot":"B","revision":server.state.design.revision})
	exchange()
	if not guest.agreed:
		p.check(false,"join failed "+guest.notice)
		return
	p.check(guest.state.shelf==server.state.shelf,"host and guest share the shelf after restart")
	var points := Technology.balance(guest.state.records,guest.state.research)
	var revision: int = guest.state.research.size()
	guest.send({"op":"research","node":"sensors","revision":revision})
	exchange()
	p.check(guest.agreed and server.state.research.size()==revision,"guest cannot spend RP")
	guest.send({"op":"propose","node":"sensors","revision":revision})
	exchange()
	p.check(server.state.proposal=="sensors" and guest.state.proposal=="sensors","share a technology proposal")
	server.send({"op":"research","node":"sensors","revision":revision})
	exchange()
	p.check(guest.state.research==server.state.research and guest.state.proposal=="" and "sensors" in guest.state.research,"host commits one shared purchase")
	p.check(points-1==Technology.balance(guest.state.records,guest.state.research),"shared budget charged once")
	var d: Dictionary = guest.state.design
	guest.send({"op":"reserve","id":d.parts[3].id})
	exchange()
	guest.send({"op":"motor","id":d.parts[3].id,"motor":"ibis"})
	exchange()
	p.check(server.state.design.parts[3].motor=="ibis","guest fits earned engine")
	server.send({"op":"reserve","id":d.parts[0].id})
	server.send({"op":"profile","id":d.parts[0].id,"profile":"dome"})
	exchange()
	p.check(guest.state.design.parts[0].profile=="dome","simultaneous nose and motor edit on two seats")
	guest.send({"op":"mark_cutoff","revision":guest.state.design.revision,"seconds":17.5,"turn":0})
	exchange()
	p.check(server.state.timing.seconds==17.5,"engineer timing cue reaches pilot")
	server.send({"op":"launch","guided":false,"revision":server.state.design.revision})
	server.send({"op":"ignite"})
	exchange(15)
	p.check(guest.agreed and guest.state.stages[0].motor=="ibis" and guest.state.coast_peak>0,"guest receives live stage and height")
	guest.send({"op":"call_cut"})
	exchange()
	p.check(Coach.lesson(server.state,1).detail.contains("Engineer"),"TCP call reaches pilot")
	server.send({"op":"cut"})
	exchange()
	p.check(guest.state.vessel.throttle==0,"pilot acknowledged cutoff")
	p.check(Coach.lesson(guest.state,1).action=="full","pilot gets a second chance after calling too early")
	server.send({"op":"throttle","value":1.0})
	exchange(0.5)
	p.check(Coach.lesson(guest.state,2).action=="call_cut","old call no longer active on relight")
	guest.send({"op":"call_cut"})
	exchange(0.5)
	p.check(Flight.cutoff_called(server.state.vessel,server.state.events),"second call is live")
	server.send({"op":"throttle","value":0.0})
	exchange()
	var final_cut: float = server.state.vessel.time-server.state.vessel.release_at
	server.send({"op":"hangar","refit":true})
	exchange()
	p.check(guest.state.shelf.last.outcome=="Stopped" and not guest.show_program,"shared refit after stopping")
	p.check(absf(guest.state.shelf.last.cutoff-final_cut)<0.001,"record the last actual cutoff, including manual throttle")
	guest.stop()
	server.stop()
	var archive := Archive.new(p.folder)
	var bad := {"format":1,"slots":{"A":{"id":"corrupt"}},"last":{}}
	p.check(archive.write(Archive.WORKSHOP,bad)=="","damage isolated copy")
	var original := archive.read(Archive.WORKSHOP)
	var records: Dictionary = archive.read(Archive.PROGRAM).records
	var copy := Session.new(p.folder)
	p.check(copy.damaged_shelf and not copy.damaged_program and copy.records==records,"isolate bad shelf")
	copy.store_shelf()
	p.check(copy.archive.read(Archive.WORKSHOP)==original,"never overwrite a damaged shelf")


func single_stage_career() -> void:
	# A second complete path to orbit, with no paid engine, guidance,
	# staging or tank upgrade. Each flight starts with one pod.
	p.folder = p.folder.path_join("lean")
	host = Session.new(p.folder)
	host.join()
	p.host = host
	for mission: String in ["hop","edge","arc","orbit","polar"]:
		if p.failures: return
		p.buy(Program.required(mission))
		p.act("assignment",{"id":mission})
		if mission in ["orbit","polar"]:
			var single := Assembly.pod()
			Assembly.insert(single,0,"nose")
			Assembly.insert(single,2,"tank")
			Assembly.insert(single,3,"engine")
			single.parts[3].motor = "kestrel"
			for kind: String in Program.FLIGHTS[mission].parts: Assembly.attach(single,kind)
			p.assemble(single)
		else:
			p.assemble()
		var tank: int = host.design.parts[2].id
		if mission=="hop":
			p.act("insert",{"kind":"engine","slot":3,"revision":host.design.revision,"motor":"swift"})
			p.act("attach",{"kind":"chute","revision":host.design.revision})
			p.act("reserve",{"id":tank})
			p.act("fill",{"id":tank,"fill":25})
		elif mission=="edge":
			p.act("attach",{"kind":"shield","revision":host.design.revision})
			p.act("reserve",{"id":tank})
			p.act("copy_tank",{"id":tank,"revision":host.design.revision})
		p.check(Assembly.stages(host.design).size()==1 and not host.guided,"single stage by hand for "+mission)
		p.check(Technology.limits(host.research)==Technology.START_SIZE,"no automatic tooling on "+mission)
		var seconds: float = {"hop":13.0,"edge":31.0,"arc":23.5,"orbit":55.5,"polar":56.0}[mission]
		hand_launch(mission,seconds)
		if mission=="arc" and not p.failures: resume_repeat()
		if mission=="orbit": p.check(host.research==["shield"],"only shield through first orbit")
	p.check(host.records.size()==5 and host.research==["shield","sensors","power","mapper"],"purchase only the required nodes through polar survey")


func resume_repeat() -> void:
	# The first Across the bay coast was saved before that mission was
	# earned. Restoring it after recovery must not turn it into a replay.
	var initial := Technology.balance(host.records,host.research)
	for pass_id in range(3):
		if p.failures: return
		if pass_id==1:
			p.act("assignment",{"id":"arc"})
			p.assemble()
			p.act("launch",{"revision":host.design.revision,"guided":false})
			p.f = host.flight
			p.act("ignite")
			while p.f.s.time<23.5+Vehicle.HOLD-1e-6 and not p.f.s.impacted and p.f.s.mode!="pad":
				host.advance(0.1)
				if not p.f.s.training.turn and Orbit.metrics(p.f.s).alt>250: p.act("tip")
			p.act("cut")
			resume_descent()
		host = Session.new(p.folder,false,true)
		host.join()
		p.host = host
		p.act("resume")
		if p.failures: return
		p.f = host.flight
		p.check(host.assignment=="arc" and ("replay" in p.f.s.training)==(pass_id>0),"resume an actual first or repeat flight")
		p.recover("arc")
		var receipt := Program.research_receipt(p.f.events)
		p.check(receipt==("+1 RP   ·   Repeat flight" if pass_id==1 else ""),"only an unpaid new flight earns a replay point")
		p.check(Technology.balance(host.records,host.research)==initial+mini(1,pass_id),"no duplicate payout on resume")
		p.act("hangar")
	p.act("finish")
	host.advance(0.1)
	p.check(host.records.arc.replays==1 and Technology.balance(host.records,host.research)==initial+1,"splash playback cannot pay again")
	p.act("hangar")


func _initialize() -> void:
	run_models()
	program_upgrade()
	profiles()
	fast_trace()
	exercise()
	if not p.failures: multiplayer()
	if not p.failures: single_stage_career()
	print(p.count," workshop checks: ",p.failures," failures")
	quit(1 if p.failures else 0)
