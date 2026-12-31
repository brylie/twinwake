# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Exercise the same landing, surface work, log and guest snapshot paths
## through which a crew discovers a new region. No prerequisite awards.
const Link := preload("res://game/net/link.gd")
const Session := Link.Session
const Flight := Session.Flight
const Expedition := Session.Expedition
const Outpost := Session.Outpost
const Ground := Expedition.Ground
const Soil := Expedition.Soil
const Rover := Expedition.Rover
const Moon := Session.Moon
const Course := Moon.Course
const Navigation := preload("res://tests/landing_course.gd")
const Driver := preload("res://tests/driver.gd")
var checks := 0
var failures := 0
var folder := OS.get_temp_dir().path_join("twinwake-landings-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func verify_wire(host: Session, label: String) -> void:
	var state: Dictionary = JSON.parse_string(JSON.stringify(host.snapshot(),"",false,true))
	check(Link.valid_snapshot(state),"rejoining guest · "+label)
	check(host.phase!="flight" or state.vessel.oru.seed==state.moon.seed,"shared atlas · "+label)


func geography() -> void:
	var p := Course.fix(0.0,-180.0)
	var other := Course.fix(0.001,179.999)
	var region := Moon.region(787326,p)
	var same := Moon.region(787326,other)
	var chart := {"seed":787326,"places":[]}
	check(Moon.same_field(region,same) and not Moon.same_field(region,Moon.region(787326,Course.fix(1,0))),"field identity matches the terrain and landing log")
	check(Moon.code(region)==Moon.code(same) and Moon.name_for(region)==Moon.name_for(same),"the date line does not split a landing")
	check(Moon.sector(Course.fix(89.999,0))==Moon.sector(Course.fix(89.999,130)),"continuous polar field")
	check(Ground.generate(region)==Ground.generate(same),"nearby fixes share the same mineral survey")
	check(Ground.generate(region)!=Ground.generate(Moon.region(787327,p)),"different agencies get different terrain")
	check(Moon.visit(chart,p,[]) and Moon.visit(chart,other,[2]) and chart.places.size()==1,"group neighbouring visits")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(chart))
	check(not Moon.visit(loaded,p,[2]) and Moon.visit(loaded,p,[0]) and loaded.places[0].mask==5,"cumulative log survives JSON")
	check(Moon.valid(loaded),"valid log")
	loaded.places.append({"point":other,"mask":4})
	check(not Moon.valid(loaded),"reject repeated regions")
	for broken: Variant in [null,{"seed":-1,"places":[]},{"seed":1,"places":[{"point":p,"mask":8}]},
		{"seed":1,"places":[{"point":{"lon":22,"lat":90000},"mask":1}]}]:
		check(not Moon.valid(broken),"reject invalid observation")
	for i in Moon.WIRE_WINDOW+5:
		Moon.visit(chart,Course.fix(i-56,11),[1])
	var compact := Moon.snapshot(chart)
	check(compact.places.size()==Moon.WIRE_WINDOW and Moon.valid(compact,true) and not Moon.valid(chart,true),"bound repeated radio data")
	check(Moon.entry_at(chart,p).mask==4 and Moon.entry_at(compact,p).is_empty(),"preserve the complete host file")
	var count: int = chart.places.size()
	check(Moon.visit(chart,other,[]) and Moon.snapshot(chart).places.back().mask==4,"a return outside the recent window brings its assays back to both seats")
	check(not Moon.visit(chart,p,[]) and chart.places.size()==count,"no duplicate or repeated write for the same landing")
	var low := INF
	var high := 0.0
	var dim := INF
	var bright := 0.0
	var smallest := INF
	var highest := 0.0
	for n in 64:
		var r := Moon.region(547+n,Course.fix(n*2-62,n*5-153))
		var e := {"region":r,"samples":[],"site":-1}
		var ground := Ground.new(r)
		var behind := Vector2(1.7,-1.8)
		check(is_equal_approx(ground.elevation(behind),ground.grade.dot(behind)),"contact plane matches slope")
		var seen := {}
		for i in 3:
			var site := Ground.site(i,e)
			check(Ground.title(i,e)=="Signal "+str(i+1),"unknown place has no name")
			e.samples.append(i)
			var title := Ground.title(i,e)
			check(title==Moon.name_for(r,i) and title not in seen,"named on measurement")
			seen[title] = true
			check(ground.resources(site.at)==Vector2(site.ore,site.sun),"assay at the reference rock")
			check(absf(ground.elevation(site.at)-site.height)<0.001,"build bench and collision agree")
			check(Rover.obstruction(site.at,[],ground.boulders)=="","clear work position")
			var o := Outpost.initial()
			o.region = r
			o.crew = true
			o.site = i
			var flow := Outpost.forecast(o)
			check(is_equal_approx(flow.sun,0.23*site.sun) and is_equal_approx(flow.ice,0.064*site.ice),"life support uses local conditions")
			var drive: Vector2 = site.at+Vector2.DOWN*10.0
			var car := Rover.initial("empty")
			car.x = drive.x
			car.z = drive.y
			car.charge = 0.5
			Rover.settle(car,e)
			Rover.step(ground,car,[],0.1)
			dim = minf(dim,car.charge)
			bright = maxf(bright,car.charge)
			var tool := Transform3D(Basis.IDENTITY,ground.point(drive,Soil.RADIUS-0.022))
			var batch := Soil.yield_per_metre({"region":r,"site":i,"layout":o.layout},ground,tool)
			check(batch>0 and batch<=Soil.KG_PER_M*1.43,"scoop output in bounds")
			low = minf(batch,low)
			high = maxf(batch,high)
		smallest = minf(Moon.slope(r),smallest)
		highest = maxf(Moon.slope(r),highest)
	check(low<15 and high>21 and dim<bright,"real variations in collection and solar recharge")
	check(smallest<1 and highest>7,"flat and difficult slopes")
	print("Across 64 landing fields · %.1f–%.1f° · %.1f–%.1f kg/m" % [smallest,highest,low,high])


func launch(seed_value: int, save_dir: String="", carry_rover: bool=true) -> Session:
	var h := Session.new(save_dir)
	if h.free_moon.places.is_empty(): h.free_moon.seed = seed_value
	h.join()
	h.design = Session.Program.blueprint("scout",1)
	if not carry_rover: h.design.lander.payload = "empty"
	check(h.command(1,{"op":"launch","guided":true,"revision":h.design.revision})=="","launch Lark")
	Flight.Objectives.record(h.flight.events,h.flight.s,"launch","Departed Ardin")
	Navigation.position(h.flight)
	return h


func arrive(h: Session, gear: bool=true) -> void:
	var s := h.flight.s
	check(h.command(1,{"op":"aim_landing","latitude":38.88,"longitude":82.80})=="","target an arbitrary field")
	check(h.command(1,{"op":"detach"})=="","release the lander")
	if gear: check(h.command(1,{"op":"gear"})=="","deploy feet")
	h.advance(11.0)
	verify_wire(h,"coasting to node")
	if h.free_moon.places.is_empty():
		check(not "region" in s.expedition and not "landed" in s.oru,"unvisited field hidden")
	for i in 620:
		if s.impacted or s.lander.phase=="surface": break
		if s.lander.phase in Course.OUTBOUND: h.advance(maxf(0.0,s.lander.date-s.time)+0.01)
		else: h.advance(1.0)


func failed_plane_change(returning: bool) -> void:
	var h := launch(1831,"",false)
	var s := h.flight.s
	if returning:
		arrive(h)
		check(h.command(1,{"op":"sample_rock"})=="","secure the core")
		h.advance(3.0)
		check(h.command(1,{"op":"ascend"})=="","leave the surface")
		for i in 260:
			if s.lander.phase!="ascending": break
			h.advance(1.0)
	else:
		check(h.command(1,{"op":"aim_landing","latitude":38.88,"longitude":82.80})=="","select inclined route")
		check(h.command(1,{"op":"detach"})=="","separate before the plane change")
		h.advance(11.0)
	var l: Dictionary = s.lander
	var phase := "plane_home" if returning else "plane_out"
	check(l.get("phase")==phase,"approach "+phase)
	if l.get("phase")!=phase: return
	var wait: float = l.date-s.time
	var coast := Flight.Orbit.after(s,wait)
	var normal: Dictionary = l.normal.duplicate()
	l.fuel = 0.01
	h.advance(wait+0.1)
	check(s.impacted and l.fuel==0.0 and l.phase==phase,"fuel exhaustion at "+phase)
	check(l.normal==normal and ("original" in l)==returning,"keep approach plane on failed "+phase)
	check(Flight.Rendezvous.relative_speed(s,coast)<1e-6,"no unpaid velocity change at "+phase)
	verify_wire(h,"out of fuel at "+phase)


func restore_before_landing() -> void:
	var depot := folder+"-coast"
	var h := launch(738193,depot)
	var s := h.flight.s
	for i in s.stage: s.fuel[i] = 0.0
	check(h.command(1,{"op":"aim_landing","latitude":38.88,"longitude":82.80})=="","set an unvisited target")
	check(h.command(1,{"op":"detach"})=="" and h.command(1,{"op":"gear"})=="","depart for the new world")
	h.advance(11.0)
	check(s.lander.phase in Course.OUTBOUND and h.command(1,{"op":"save"})=="","save during the first approach")
	var resumed := Session.new(depot)
	resumed.free_moon.seed = 4191
	resumed.join()
	var message := resumed.command(1,{"op":"resume"})
	check(message=="","resume before discovery "+message)
	if message!="": return
	check(resumed.free_moon.seed==738193 and resumed.free_moon.places.is_empty(),"restore the original undiscovered Moon")
	check(Course.same(resumed.flight.s.oru.target,s.oru.target),"preserve the chosen landing")
	verify_wire(resumed,"detached coast on a new host")
	var other := Session.new(depot)
	other.free_moon.seed = 4191
	Moon.visit(other.free_moon,Course.fix(15,76),[])
	check(other.command(1,{"op":"resume"})!="" and other.phase=="hangar" and other.free_moon.seed==4191,"do not mix a different atlas into a saved flight")


func restore_direct() -> void:
	var depot := folder+"-direct"
	var h := launch(1831,depot)
	var old := Course.fix(54.0,-117.0)
	Moon.visit(h.free_moon,old,[1])
	var s := h.flight.s
	for i in s.stage: s.fuel[i] = 0.0
	h.prepare_moon()
	check(Course.same(s.oru.target,old),"fresh survey suggests most recent visit")
	check(h.command(1,{"op":"clear_landing"})=="" and s.oru.target.is_empty(),"fly direct cancels suggested course")
	check(h.command(1,{"op":"save"})=="","save an attached direct descent")
	var resumed := Session.new(depot)
	resumed.free_moon = h.free_moon.duplicate(true)
	resumed.join()
	var issue := resumed.command(1,{"op":"resume"})
	check(issue=="","resume a direct descent "+issue)
	if issue!="": return
	check(resumed.flight.s.oru.target.is_empty(),"no previous pin overrides saved Fly direct")
	verify_wire(resumed,"restored direct descent")


func discovery() -> void:
	var h := launch(159373,folder)
	arrive(h,false)
	check(h.flight.s.impacted and h.free_moon.places.is_empty() and not h.archive.exists(Session.Archive.FREE_MOON),"a crash grants no site")
	h = launch(159373,folder)
	arrive(h)
	var s := h.flight.s
	check(s.lander.phase=="surface" and h.free_moon.places.size()==1 and h.free_moon.places[0].mask==0,"touchdown logs only the landing")
	if failures or s.impacted: return
	var e: Dictionary = s.expedition
	check(Course.same(e.region.point,s.oru.landed) and e.region.seed==159373,"ground tied to the physical landing")
	var margin := Flight.Lander.surface_margin(s)
	check(s.lander.cargo_kg==Rover.Size.ROVER_KG and margin>0.0,"checking the return does not unload the rover")
	verify_wire(h,"on the ground")
	check(h.command(1,{"op":"sample_rock"})=="","take sample")
	h.advance(3.0)
	check(h.command(2,{"op":"deploy_rover"})=="","engineer deploys Trail")
	check(s.lander.cargo_kg==0.0 and is_equal_approx(Flight.Lander.surface_margin(s),margin),"projected and unloaded rover margin agree")
	check(h.command(2,{"op":"finish_survey"})!="","cannot file a blank survey")
	check(Driver.travel(h,Ground.site_at(0,e)) and Driver.scan(h,0),"drive and scan")
	check(h.free_moon.places[0].mask==1 and e.mapped==1,"only the visited outcrop is measured")
	check(h.command(1,{"op":"finish_survey"})!="","only the engineer can file")
	check(h.command(2,{"op":"finish_survey"})=="" and e.chosen==-1,"compare locations before committing")
	check(Driver.travel(h,Ground.HOME) and h.command(1,{"op":"park_rover"})=="","stow the rover without a beacon")
	verify_wire(h,"unclaimed and parked")
	check(not Outpost.complete(h.outpost,s) and h.outpost.site==-1 and h.records.is_empty(),"no outpost, hardware or credit")
	var corrupt := h.snapshot()
	corrupt.vessel.oru.landed.lat += 99
	check(not Link.valid_snapshot(corrupt),"reject a moved landing")
	corrupt = h.snapshot()
	corrupt.moon.seed += 1
	check(not Link.valid_snapshot(corrupt),"reject a mismatched world")
	var again := launch(345,folder)
	check(again.free_moon.seed==159373 and again.program_moon.places.is_empty(),"saved world and separate program")
	check(Course.same(again.flight.s.oru.target,s.oru.landed),"last landing is offered again")
	arrive(again)
	var revisit: Dictionary = again.flight.s.expedition
	check(again.free_moon.places.size()==1 and revisit.mapped==1 and Ground.title(0,e)==Ground.title(0,revisit),"no duplicate and same name on return")
	check(h.flight.field.ground.stations==again.flight.field.ground.stations and Ground.title(1,revisit)=="Signal 2","same terrain, hidden second signal")
	verify_wire(again,"revisit")


func compare_slopes() -> void:
	# Keep all flight inputs identical to isolate the terrain response.
	var fast := 0
	var slow := 0
	for n in range(1,200):
		var angle := Moon.slope(Moon.region(n,Course.fix(38.88,82.80)))
		if angle<0.7: fast = n
		if angle>7.5: slow = n
		if fast*slow>0: break
	var gentle := launch(fast)
	var steep := launch(slow)
	arrive(gentle)
	arrive(steep)
	var a: Dictionary = gentle.flight.s.lander
	var b: Dictionary = steep.flight.s.lander
	check(Flight.Lander.surface_margin(gentle.flight.s)>Flight.Lander.surface_margin(steep.flight.s),"a steep approach leaves less fuel for the return")
	check(a.phase=="surface" and b.phase=="surface" and a.touch>b.touch+0.12 and a.fuel>b.fuel+1.0,"steep touchdown slows the approach and burns fuel")
	print("Gentle / steep · %.2f / %.2f m/s · %.1f / %.1f kg left" % [a.touch,b.touch,a.fuel,b.fuel])


func planning() -> void:
	var h := launch(1831)
	var f := h.flight
	var polar := Course.fix(90.0,12.0)
	var same_plane := Course.fix(0,95)
	var margin := Flight.Lander.margin(f.s,polar)
	check(margin>0 and Flight.Lander.margin(f.s,same_plane)>margin+400,"plane change costs both ways")
	f.s.oru.seed += 5169
	check(Flight.Lander.margin(f.s,polar)==margin,"forecast leaks no geology")
	Navigation.position(f,0,25900.0)
	check(Flight.Lander.margin(f.s,polar)<0,"warn about heavy polar flight from high orbit")
	Navigation.position(f,0,6000.0)
	check(Flight.Lander.margin(f.s,polar)>margin,"lower orbit allays the shortfall")


func _initialize() -> void:
	geography()
	failed_plane_change(false)
	failed_plane_change(true)
	restore_before_landing()
	restore_direct()
	discovery()
	planning()
	compare_slopes()
	print(checks," discovery checks: ",failures," failures")
	quit(int(failures>0))
