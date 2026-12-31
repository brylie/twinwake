# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Mission sequence, required equipment and optional purchases.
const Pilot := preload("res://tests/pilot.gd")
const Assembly := Pilot.Assembly
const Program := Pilot.Program
const Technology := Program.Technology
const Archive := Pilot.Archive
const Session := Pilot.Session
const Link := Pilot.Link
const TestRange := Pilot.Flight.TestRange
var test := Pilot.new()


func graph() -> void:
	var seen := []
	for branch: String in Technology.BRANCHES:
		var previous := ""
		for id: String in Technology.BRANCHES[branch]:
			test.check(id in Technology.NODES and id not in seen and id not in Program.FLIGHTS,"unique capability "+id)
			var node: Dictionary = Technology.NODES[id]
			test.check(node.cost>0 and (node.needs.is_empty() or node.needs==[previous]),"declared edges match diagram")
			test.check((Technology.issue(id,{},[])=="")==(node.needs.is_empty() and node.cost<=Technology.START),"affordable roots available immediately")
			for dep: String in node.needs: test.check(dep in seen,"acyclic "+dep)
			previous = id
			seen.append(id)
	test.check(seen.size()==Technology.NODES.size(),"all nodes visible")
	for id: String in Technology.CHALLENGES: test.check(Technology.CHALLENGES[id].flight in Program.FLIGHTS,"bonus has a flight")
	for id: String in Program.FLIGHTS:
		for dep: String in Program.FLIGHTS[id].needs: test.check(dep not in seen,"mission graph contains no purchases")
		var prerequisites: Array = Program.FLIGHTS[id].needs.duplicate()
		var done := {}
		while not prerequisites.is_empty():
			var current: String = prerequisites.pop_back()
			if current in done: continue
			done[current] = {}
			prerequisites.append_array(Program.FLIGHTS[current].needs)
		var required := Program.pending(id,[])
		var all_needs := required.duplicate()
		for mission: String in done: all_needs.append_array(Program.required(mission))
		var path := Technology.missing(all_needs,[])
		test.check(Technology.valid(path,done),"all required research on the shortest route to "+id+" affordable without a replay or challenge")
		test.check("guidance" not in path and "stretch" not in path and "decoupler" not in path,"rocket choices stay optional for "+id)
		test.check(Program.ready(id,done,required) and Program.pending(id,required).is_empty(),"can select "+id+" with required equipment")
		for kind: String in Program.FLIGHTS[id].parts:
			test.check(Technology.allowed(kind,required),"all fittings covered by "+id+" briefing")
		for node: String in required:
			var without := required.duplicate()
			without.erase(node)
			test.check(not Program.ready(id,done,without),"required "+node+" has to be purchased for "+id)
		test.check(Program.hardware_issue(Program.blueprint(id,1),seen)=="","reference craft legal with full lab "+id)
	test.check(Technology.cost(Technology.missing(["decoupler","stretch","guidance"],[]))==Technology.PER_MILESTONE,"one recovery can buy all three upgrades")
	test.check(Program.pending("relay",["shield"])==["sensors","power","bay"],"radio and wings share a purchase")
	test.check(Program.pending("scout",[]).has("trail"),"rover freight listed separately from Lark")



func experiment(id: String) -> void:
	var folder := test.folder.path_join(id)
	var parent := test.folder
	test.folder = folder
	var host := Session.new(folder)
	host.join()
	test.host = host
	test.act("assignment",{"id":"hop"})
	test.assemble()
	var initial: Dictionary = host.design.duplicate(true)
	test.act("research",{"node":id,"revision":0})
	test.check(host.research==[id] and Technology.balance(host.records,host.research)==0,"spend starter point on "+id)
	test.check(host.design==initial and host.assignment=="hop" and host.records.is_empty(),"research does not replace a rocket or select a flight")
	test.check(Program.next_flight(host.records)=="hop" and not Program.available("edge",host.records),"no shortcut on mission map")
	test.check(Session.new(folder).research==[id] and Session.new(folder,true).research==Session.new("",true).research,"independent saved programs")
	for root: String in ["ibis","decoupler","stretch","sensors"]:
		test.check((root in host.research)==(root==id),"one independent choice")
	var engine := "ibis" if id=="ibis" else "swift"
	var d := host.design
	test.act("insert",{"slot":3,"kind":"engine","motor":engine,"revision":d.revision})
	test.act("attach",{"kind":"chute","revision":d.revision})
	match id:
		"decoupler":
			test.act("add_stage",{"revision":d.revision})
			test.check(Assembly.stages(d).size()==2,"first launch supports inline stages")
		"stretch":
			test.act("reserve",{"id":d.parts[2].id})
			test.act("resize",{"id":d.parts[2].id,"length":3.0,"diameter":1.8})
			test.act("fill",{"id":d.parts[2].id,"fill":10})
			test.check(Assembly.capacity_kg(d.parts[2])>3700,"real capacity change")
		"ibis":
			test.check(Assembly.stages(d)[0].thrust==8000,"light engine fitted")
		"sensors":
			for kind in ["gravity","light"]: test.act("attach",{"kind":kind,"revision":d.revision})
			test.check(not Assembly.kit(d,"gravity").is_empty(),"real science kit")
	test.check(Program.preflight("hop",d,host.records,host.outpost,host.research)=="","can fly upgraded kit")
	test.check(Program.preflight("hop",d,host.records,host.outpost,[])!="","same stack without research rejected")
	test.check("samples" in TestRange.rehearse(d,"hop",13.0),"can test "+id)
	test.act("launch",{"revision":d.revision,"guided":false})
	if not host.flight: return
	test.f = host.flight
	test.check(host.command(1,{"op":"research","node":"osprey","revision":1})!="","no research in flight")
	test.check(host.command(2,{"op":"sample"})!="","cannot collect on launch pad")
	test.act("ignite")
	host.advance(Pilot.Flight.Vehicle.HOLD+10.0)
	test.check(host.command(2,{"op":"sample"})!="","no powered measurements")
	test.act("cut")
	host.advance(4.0)
	test.act("hangar",{"refit":true})
	test.check(host.records.is_empty() and host.research==[id],"unfinished flight cannot fund research")
	# Finish on the chosen hardware. Each branch has a different burn plan.
	test.check(host.design==d and host.shelf.last.outcome=="Stopped","refit the first attempt")
	if id=="decoupler":
		test.act("reserve",{"id":d.parts[5].id})
		test.act("fill",{"id":d.parts[5].id,"fill":20})
	var seconds: float = {"ibis":19.5,"decoupler":10.5,"stretch":20.5,"sensors":13.5}[id]
	var plan := TestRange.rehearse(d,"hop",seconds)
	test.check(plan.stop=="Cutoff" and absf(plan.peak-Technology.BULLSEYE)<=Technology.TOLERANCE,"precision plan for "+id)
	test.act("launch",{"revision":host.design.revision,"guided":false})
	test.f = host.flight
	test.act("ignite")
	host.advance(Pilot.Flight.Vehicle.HOLD)
	for tick in range(roundi(seconds*20)):
		host.advance(0.05)
		if id=="decoupler" and test.f.s.stage==0 and test.f.s.fuel[0]==0:
			test.act("stage")
			test.act("throttle",{"value":1.0})
	test.act("cut")
	if id=="decoupler": test.check(test.f.s.stage==1,"drop the empty lower stage and light Swift")
	if id=="sensors":
		host.advance(2.0)
		test.act("sample",{},2)
	test.recover("hop")
	test.check(absf(test.f.s.training.peak-plan.peak)<15.0,"rehearsed and achieved height with "+id)
	test.act("hangar")
	test.check(Program.available("edge",host.records) and host.research==[id] and Technology.balance(host.records,host.research)==4,"same next flight and reward with "+id)
	test.folder = parent


func program_hangar() -> void:
	var folder := test.folder.path_join("program-hangar")
	var sandbox := Session.new(folder)
	test.check(sandbox.command(1, {"op":"save_design"}) == "", "Save an unrestricted sample")
	test.check(sandbox.command(1, {"op":"pin_design","slot":"A","revision":1}) == "", "Pin sandbox vehicle")
	var host := Session.new(folder, false, true)
	host.join()
	test.host = host
	var initial := host.design.duplicate(true)
	test.check(host.assignment == "hop" and initial == Assembly.pod() and not host.guided, "Fresh program starts with a single command pod")
	test.check(Program.hardware_issue(initial,host.research) == "", "Only earned parts before selecting a lesson")
	for player in [1,2]:
		for cmd in [{"op":"load_design"}, {"op":"recall_design","slot":"A","revision":1},
				{"op":"attach","kind":"radial","revision":1}, {"op":"insert","kind":"engine","slot":3,"motor":"heron","revision":1}]:
			test.check(host.command(player,cmd) != "" and host.design == initial and host.assignment == "hop", "Reject unearned hardware without replacing the shared design")
	test.assemble()
	var built := host.design.duplicate(true)
	test.act("reserve", {"id":built.parts[2].id}, 2)
	test.check(host.command(1, {"op":"empty","revision":built.revision}) != "" and host.design == built, "Guest reservation protects the build")
	test.act("resize", {"id":built.parts[2].id,"length":1.3,"diameter":1.2}, 2)
	test.act("release", {}, 2)
	test.check(host.command(1, {"op":"empty","revision":built.revision}) != "" and host.design.parts.size()==3, "Guest edits invalidate stale confirmation")
	test.act("save_design")
	test.act("reserve", {"id":initial.parts[0].id})
	test.act("empty", {"revision":host.design.revision})
	test.check(host.design.parts.is_empty() and host.locks.is_empty() and host.assignment == "hop" and host.saved_revision==0, "Clear removes the vehicle and keeps the mission")
	test.check(host.snapshot().has_design and "A" in host.shelf.slots, "Clear preserves design saves")
	test.act("load_design")
	test.check(host.assignment=="hop" and host.design.parts[2].length==1.3 and host.saved_revision==host.design.revision, "Load compatible design into the same mission")
	test.check(host.design.parts[0].id>=initial.next_id and host.command(2,{"op":"reserve","id":initial.parts[0].id})!="","Delayed edits cannot address replacement parts")
	test.act("starter")
	test.check(host.design.parts.size()==1 and host.design.parts[0].kind=="command" and host.assignment=="hop" and host.design.kits.is_empty(), "Reset restores just the pod")
	test.act("assignment", {"id":""})
	test.act("recall_design", {"slot":"A","revision":host.design.revision})
	test.check(not Assembly.kit(host.design, "radial").is_empty() and host.research.is_empty(), "Unrestricted sandbox without a research purchase")
	test.check(host.command(1,{"op":"assignment","id":"hop","keep":true,"revision":host.design.revision})!="" and host.assignment=="", "Sandbox hardware cannot be carried back into a mission")
	test.act("assignment", {"id":"hop"})
	test.check(host.design.parts.size()==1 and host.records.is_empty() and host.research.is_empty(), "Reenter program with only the initial hardware")


func validation() -> void:
	var folder := test.folder.path_join("validation")
	var host := Session.new(folder)
	host.join()
	test.host = host
	for wrong in ["hop","",1,false,null,{},[],"pipit","osprey","gravity","chute"]:
		test.check(host.command(1,{"op":"research","node":wrong,"revision":0})!="","block invalid choice or missing prerequisite")
	test.check(host.command(2,{"op":"research","node":"ibis","revision":0})!="","guest cannot commit")
	test.act("propose",{"node":"ibis","revision":0},2)
	test.check(host.research.is_empty() and Link.valid_snapshot(host.snapshot()),"suggestion costs nothing")
	host.leave()
	test.check(host.proposal=="" and host.research.is_empty(),"clear proposal on disconnect")
	host.join()
	test.act("research",{"node":"ibis","revision":0})
	for node in ["ibis","decoupler","osprey"]:
		test.check(host.command(1,{"op":"research","node":node,"revision":1})!="","no repeats or overdrafts")
		test.check(host.command(1,{"op":"research","node":node,"revision":0})!="","no stale request")
	test.check(host.research==["ibis"] and host.records.is_empty(),"failed purchases are atomic")
	for bad in [null,"ibis",{},[false],[{}],["hop"],["ibis","ibis"],["pipit"],["ibis","osprey"],["ibis","sensors"]]:
		var data := host.snapshot()
		data.research = bad
		test.check(not Link.valid_snapshot(data),"reject corrupt research snapshot")
	var saved := host.archive.read(Archive.PROGRAM)
	saved.research = ["osprey"]
	test.check(host.archive.write(Archive.PROGRAM,saved)=="","seed invalid purchase in isolated save")
	var reload := Session.new(folder)
	test.check(reload.damaged_program and reload.research.is_empty() and reload.program_error!="","isolate damaged research")
	reload.store_program()
	test.check(host.archive.read(Archive.PROGRAM)==saved,"do not overwrite unreadable ledger")
	saved.erase("research")
	test.check(host.archive.write(Archive.PROGRAM,saved)=="","simulate missing research in a current save")
	reload = Session.new(folder)
	reload.store_program()
	test.check(reload.damaged_program and host.archive.read(Archive.PROGRAM)==saved,"only legacy programs can omit research")


func migrate_research() -> void:
	# A 0.11.2 pilot bought a ring before it became standard, then used
	# issued equipment to qualify for three specialist upgrades.
	var old := Session.new("",true)
	var folder := test.folder.path_join("legacy")
	var archive := Archive.new(folder)
	var records := old.records.duplicate(true)
	records.hop.erase("prior_rp")
	var saved := {"format":7,"outpost":old.outpost,"records":records,
			"research":["decoupler","petrel","swath","crossfeed"]}
	var wallet := 1+2*records.size()+Technology.bonuses(records)-6-4-5
	test.check(archive.write(Archive.PROGRAM,saved)=="","seed 0.11.2 program")
	var source := folder.path_join(Archive.PROGRAM)
	var backup := folder.path_join(Archive.PRE_RESEARCH)
	var original := FileAccess.get_file_as_bytes(source)
	var upgraded := Session.new(folder,false,true)
	test.check(not upgraded.damaged_program and upgraded.research.size()==Technology.NODES.size()-1,"historical gear and prerequisites converted")
	test.check(Technology.balance(upgraded.records,upgraded.research)==wallet,"keep the old unspent budget including refunds")
	test.check(not archive.exists(Archive.PRE_RESEARCH) and FileAccess.get_file_as_bytes(source)==original,"opening alone changes no files")
	test.host = upgraded
	test.act("research",{"node":"composite","revision":upgraded.research.size()})
	test.check(archive.read(Archive.PROGRAM).format==Program.FORMAT and FileAccess.get_file_as_bytes(backup)==original,"first write preserves exact source")
	var current := Session.new(folder,false,true)
	test.check(not current.damaged_program and current.research==upgraded.research and Technology.balance(current.records,current.research)==wallet-5,"no extra points on reopening")
	current.store_program()
	test.check(FileAccess.get_file_as_bytes(backup)==original,"a later save leaves the backup intact")
	for invalid in [["guidance"],["ibis","ibis"],["petrel"],["ibis","osprey"]]:
		var bad := {"format":7,"outpost":Session.Outpost.initial(),"records":{},"research":invalid}
		test.check(archive.write(Archive.PROGRAM,bad)=="","seed bad earlier ledger")
		var protected := Session.new(folder)
		protected.store_program()
		test.check(protected.damaged_program and archive.read(Archive.PROGRAM).research==invalid,"never rewrite a broken or overdrawn earlier ledger")
	for bad in [-1,0,1.5,2147483648,"2",true]:
		var lesson := Program.initial("hop")
		lesson.replay = bad
		test.check(not Program.valid_training(lesson),"invalid replay number rejected")
		var broken := records.duplicate(true)
		broken.hop.replays = bad
		test.check(not Program.valid_records(broken),"invalid reward count rejected")


func specializations() -> void:
	var host := Session.new()
	host.join()
	test.host = host
	var d := host.design
	var tank: Dictionary = d.parts[2]
	var pair := Assembly.kit(d,"radial")
	var radar := Assembly.kit(d,"mapper")
	var cap := Assembly.capacity_kg(tank)
	var shell := Assembly.dry_kg(tank)
	var hardware := Assembly.dry_kg(pair)
	for part: Dictionary in [tank,pair,radar]:
		test.act("reserve",{"id":part.id})
		var cmd := {"op":"upgrade","id":part.id,"revision":d.revision,"enabled":true}
		test.check(host.command(2,cmd)!="","upgrade respects reservations")
		test.check(host.command(1,cmd)=="" and host.command(1,cmd)!="","fresh upgrade only")
		test.check(part.option==Assembly.OPTIONS[part.kind],"appropriate specialist part")
	test.check(is_equal_approx(Assembly.capacity_kg(tank),cap*0.9),"liner reduces usable volume")
	test.check(Assembly.dry_kg(tank)<shell and Assembly.dry_kg(pair)==hardware+60,"composite mass and manifold mass")
	test.check(Assembly.dry_kg(radar)==42,"wide receiver mass")
	test.act("reserve",{"id":pair.id})
	test.check(host.command(1,{"op":"motor","id":pair.id,"motor":"petrel"})!="","Petrel inline only")
	test.act("motor",{"id":pair.id,"motor":"kestrel"})
	test.act("reserve",{"id":d.parts[3].id})
	test.act("motor",{"id":d.parts[3].id,"motor":"petrel"})
	test.check(Assembly.decode(JSON.parse_string(JSON.stringify(d,"",false,true)))==d,"all options survive design encoding")
	test.check(Program.hardware_issue(d,[])!="","no borrowed upgrades")
	var units := Assembly.stages(d)
	var launch: Dictionary = units[0]
	test.check(launch.engines==3 and launch.thrust==2*28000+220000 and launch.crossfeed,"combined thrust")
	var expected := 2.0*28000/1000+220000.0/1650
	test.check(absf(launch.flow-expected)<1e-8 and is_equal_approx(launch.exhaust,launch.thrust/expected),"mixed exhaust speed")
	test.check(units[2].exhaust==2550 and units[2].thrust==52000,"long-burn upper")
	var f := Pilot.Flight.new(d,false)
	test.check(f.wide_radar,"upgrade travels with the rocket")
	f.s.throttle = 1.0
	var one := Pilot.Flight.Vehicle.integrate(f.s,units,0.25)
	test.check(is_equal_approx(one.fuel[0],launch.fuel-expected*0.25) and one.fuel[1]==units[1].fuel,"only the side pair drains")
	var plan := TestRange.rehearse(d,"",26)
	test.check("samples" in plan and plan.splits.size()==1,"rehearse mixed stage order")
	test.act("launch",{"revision":d.revision,"guided":false})
	test.act("ignite")
	# The pre-release ramp and the slow rise to full power are part of
	# the plotted burn, so test against that time on both sides of staging.
	var duration: float = plan.splits[0].x
	host.advance(Pilot.Flight.Vehicle.HOLD+duration-0.1)
	test.check(host.flight.s.fuel[0]>0 and host.flight.s.fuel[0]<expected*0.2,"predicted burnout imminent")
	host.advance(0.2)
	test.check(host.flight.s.stage==0 and host.flight.s.fuel[0]==0 and host.flight.s.fuel[1]==units[1].fuel,"actual burnout keeps the core full")
	test.act("stage")
	test.act("throttle",{"value":1.0})
	host.advance(26-duration-0.1)
	test.act("cut")
	test.check(host.flight.s.fuel[1]<units[1].fuel and host.flight.s.fuel[2]==units[2].fuel,"core uses its own fuel after separation")
	test.check(Link.valid_snapshot(host.snapshot()),"upgraded stack network snapshot")
	test.act("hangar")
	test.act("reserve",{"id":pair.id})
	test.act("motor",{"id":pair.id,"motor":"pipit"})
	test.check("option" not in pair and Assembly.solid(pair),"remove crossfeed when fitting solids")
	test.check(host.command(1,{"op":"upgrade","id":pair.id,"enabled":true,"revision":d.revision})!="","reject crossfeed on solid motors")
	var bad := d.duplicate(true)
	Assembly.kit(bad,"radial").option = "crossfeed"
	test.check(Assembly.decode(bad).is_empty(),"reject bad saved option for a solid")
	bad = d.duplicate(true)
	bad.parts[0].option = "composite"
	test.check(Assembly.decode(bad).is_empty(),"reject option in wrong socket")
	var survey := Pilot.Survey.new()
	var wide := Pilot.Survey.new()
	var track := {"body":"Ardin","time":0.0,"beam":1,"x":112000.0,"y":0.0,"z":0.0,"vx":0.0,"vy":597.6,"vz":0.0,
		"mode":"manual","impacted":false,"recovery":{"phase":"stowed"}}
	survey.scan(track)
	wide.scan(track,true)
	var spot := Pilot.Survey.footprint(track,true)
	test.check(is_equal_approx(spot.z,1.5*Pilot.Survey.footprint(track).z) and wide.coverage>survey.coverage*2.0,"50 percent wider ground track covers more area")
	test.check(absf(spot.y)+spot.z<acos(Pilot.Orbit.R/112000.0),"side-looking wide beam inside horizon")


func established_crew() -> void:
	# The built-in, flown Lunar start lets an established program research
	# specialist equipment in a different order with no effect on the map.
	var path := test.folder.path_join("lunar")
	var host := Session.new(path,true)
	host.join()
	test.host = host
	var completed := host.records.duplicate(true)
	var legacy := host.research.duplicate()
	var initial := Technology.balance(completed,legacy)
	test.check(not Technology.valid(["radial"],completed),"historical purchase without its prerequisite")
	test.act("assignment",{"id":"polar"})
	test.assemble()
	test.act("attach",{"kind":"mapper","revision":host.design.revision})
	test.act("release")
	var d := host.design
	for part: Dictionary in [d.parts[2],Assembly.kit(d,"radial"),Assembly.kit(d,"mapper")]:
		test.act("reserve",{"id":part.id},2)
		var before := d.duplicate(true)
		var cmd := {"op":"upgrade","id":part.id,"revision":d.revision,"enabled":true}
		test.check(host.command(2,cmd)!="" and d==before,"no upgrade before research")
		test.act("research",{"node":Assembly.OPTIONS[part.kind],"revision":host.research.size()},1)
		test.check(host.command(2,cmd)=="" and d!=before,"engineer fits the upgrade after host approval")
	test.act("release",{},2)
	test.act("research",{"node":"petrel","revision":host.research.size()})
	test.act("reserve",{"id":d.parts[3].id})
	test.act("motor",{"id":d.parts[3].id,"motor":"petrel"})
	test.act("pin_design",{"slot":"C","revision":d.revision})
	var again := Session.new(path,true)
	again.join()
	test.host = again
	test.check(again.records==completed,"research leaves the converted record intact")
	test.check(again.research==legacy+["composite","crossfeed","swath","petrel"],"persistent distinct progression")
	test.check(Technology.balance(again.records,again.research)==initial-20,"retain specialist cost on reload")
	test.act("assignment",{"id":"polar"})
	test.act("recall_design",{"slot":"C","revision":again.design.revision})
	test.check(Assembly.stages(again.design)==Assembly.stages(d),"specialist build survives recall")
	var adapted := again.design.duplicate(true)
	test.act("assignment",{"id":"relay","keep":true,"revision":adapted.revision})
	test.check(again.assignment=="relay" and again.design==adapted,"Adapt a specialist rocket across mission branches")
	test.act("assignment",{"id":"polar","keep":true,"revision":adapted.revision})
	test.check(Link.valid_snapshot(again.snapshot()),"late program valid on both seats")
	test.act("launch",{"guided":false,"revision":again.design.revision})
	test.check(again.flight!=null and again.flight.wide_radar and again.flight.stages[0].crossfeed,"upgraded mission stack reaches pad")


func _initialize() -> void:
	graph()
	program_hangar()
	validation()
	migrate_research()
	specializations()
	established_crew()
	for id in ["ibis","decoupler","stretch","sensors"]:
		if test.failures: break
		experiment(id)
	print(test.count," technology checks: ",test.failures," failures")
	quit(1 if test.failures else 0)
