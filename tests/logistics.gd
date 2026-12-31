# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Exercise the same moving rendezvous target from multiple parking
## orbits, plus ledger, packing and mission-planning boundary conditions.
const Pilot := preload("res://tests/freight_pilot.gd")
const Flight := Pilot.Flight
const Orbit := Pilot.Orbit
const Meet := Pilot.Rendezvous
const Program := Pilot.Program
const Assembly := Pilot.Assembly
const Cargo := Assembly.Cargo
const Outpost := Pilot.Outpost
const Logistics := Outpost.Logistics
const Draft := preload("res://game/model/freight_plan.gd")
const Coach := preload("res://game/ui/coach.gd")
const Navigation := preload("res://tests/landing_course.gd")
var pilot := Pilot.new()


func geometry(o: Dictionary, phases: int=63) -> void:
	var p := Cargo.plan("loft")
	p.slots[0].route = "store"
	var design := Program.freighter(1,p,"standard")
	var period: float = Orbit.metrics(o.platform).period
	var largest := Vector2.ZERO
	for i in range(phases):
		var f := Flight.new(design,true,"depot",o)
		var s: Dictionary = f.s
		var r := 29000.0+500*(i%3-1)
		s.merge({"time":1800.0+i*period/phases,"x":r,"y":0.0,"z":0.0,"vx":0.0,"vy":sqrt(Orbit.LUNAR_MU/r),
			"vz":0.0,"body":Orbit.MOON,"mode":"manual","stage":f.stages.size()-1},true)
		s.ops.target = "waystation"
		for j in range(s.stage): s.fuel[j] = 0.0
		var first := Meet.plan(s,f.stages,"waystation")
		var title := " at phase "+str(i)
		pilot.check("error" not in first,"phasing burn"+title+" "+str(first.get("error","")))
		if "error" in first: continue
		pilot.check(Orbit.stable(first.departure) and first.start>s.time and first.arrival>first.departure.time,"safe coast"+title)
		var point := Meet.at(s,"waystation",first.arrival,Meet.START,Meet.lane(s,"waystation"))
		var coast := Orbit.after(first.departure,first.arrival-first.departure.time)
		var miss := Meet.distance(coast,point)
		pilot.check(miss<0.035,"intercept precision"+title)
		s.merge(first.departure,true)
		var second := Meet.match_burn(s,f.stages,"waystation",first.arrival)
		pilot.check("error" not in second,"braking burn"+title)
		if "error" in second: continue
		s.merge(second.departure,true)
		var expected := Meet.at(s,"waystation",s.time,Meet.START,Meet.lane(s,"waystation"))
		largest.x = maxf(largest.x,miss)
		largest.y = maxf(largest.y,Meet.relative_speed(s,expected))
		pilot.check(Meet.engage(s,f.events,0.0) and s.ops.state=="hold","capture corridor"+title)
	print(phases," Waystation phases at ",snappedf(Orbit.distance(o.platform)/1000.0,0.1)," km radius   worst approach error ",largest.x," m   final speed difference ",largest.y," m/s")


func lanes(o: Dictionary) -> void:
	for r: float in [19200.0,22000.0,35500.0,38800.0]:
		var service := o.duplicate(true)
		var speed := sqrt(Orbit.LUNAR_MU/r)
		service.platform = {"time":0.0,"body":Orbit.MOON,"x":r,"y":0.0,"z":0.0,"vx":0.0,"vy":speed*cos(0.055),"vz":speed*sin(0.055)}
		service.freight.elapsed = 480*86400
		pilot.check(Logistics.serviceable(service.platform),"support alternative low lunar orbit")
		geometry(service,15)


func packing(o: Dictionary) -> void:
	for bad: Variant in [null,true,{"slots":[]},{"slots":[0],"back":0,"top_up":false},
			{"slots":[{"kind":"shell","route":"drop"}],"back":0,"top_up":false},
			{"slots":[Cargo.slot("food")],"back":1.5,"top_up":false}]:
		pilot.check(not Cargo.valid(bad),"reject malformed manifest")
	var order := Cargo.plan("habitat","loft")
	order.slots[1].route = "store"
	pilot.check(Cargo.capacity_issue(order).contains("43 kg"),"enforce pad limit")
	order.slots[0].route = "fetch"
	pilot.check(Cargo.capacity_issue(order).contains("43 kg"),"enforce intermediate rail limit")
	order.slots.reverse()
	pilot.check(Cargo.capacity_issue(order)=="","unload before picking up")
	pilot.check(Cargo.loaded(order)==["loft","empty"] and Cargo.loaded(order,1)==["empty","empty"] and Cargo.loaded(order,2)==["empty","habitat"],"retain physical berth")
	pilot.check(Logistics.issue(o,Cargo.plan("shell","shell"))!="","unique lab part")
	pilot.check(Logistics.issue(o,Cargo.plan("empty"))!="","empty round trip")
	pilot.check(Logistics.issue(o,Cargo.plan("fuel","fuel"))=="","two full canisters")
	pilot.check(Logistics.issue(o,Cargo.plan("empty","",1))!="","no samples yet")
	var test := o.duplicate(true)
	test.freight.depot = true
	test.freight.rack = ["food","food","water","bench"]
	order = Cargo.plan("fuel","food")
	order.slots[0].route = "store"
	order.slots[1].route = "fetch"
	pilot.check(Logistics.issue(test,order).contains("full"),"full orbit rack")
	order.slots.reverse()
	pilot.check(Logistics.issue(test,order)=="","make room with first bay")
	pilot.check(Logistics.issue(test,Cargo.plan("bench")).contains("orbit"),"one copy of staged kit")
	pilot.check(Logistics.proposal(test,"annex").slots[1].route=="fetch","collect staged part by default")
	test.freight.fuel = 241.0
	pilot.check(Logistics.issue(test,Cargo.plan("fuel")).contains("360"),"surface tank limit")
	var empty := Outpost.initial()
	pilot.check(Logistics.issue(empty,Cargo.plan("grid"))!="","relay required")
	empty.platform = o.platform
	pilot.check(Logistics.issue(empty,Cargo.plan("grid"))!="","site required")
	empty.site = 0
	pilot.check(Logistics.issue(empty,Cargo.plan("habitat","grid"))!="","power before air")
	pilot.check(Logistics.issue(empty,Cargo.plan("grid","habitat"))=="","build consecutively")
	pilot.check(Logistics.issue(empty,Cargo.plan("grid","fuel"))=="","pumps powered on arrival")


func planning() -> void:
	var state := pilot.host.snapshot()
	var desk := Draft.new()
	desk.start(state,"annex")
	var heavy := desk.report(state)
	desk.stack = "standard"
	var light := desk.report(state)
	pilot.check(heavy.pad==436 and heavy.down==436 and heavy.home==0,"whole laboratory")
	pilot.check(heavy.problem=="" and light.problem=="" and heavy.dv>light.dv and heavy.wet>light.wet,"learn heavy stack tradeoff")
	pilot.check(heavy.cost>0 and light.cost>0,"loaded carrier loses delta-v")
	var twin: Dictionary = heavy.compare.split
	desk.plan = Cargo.plan("shell")
	var hull := desk.report(state)
	desk.plan = Cargo.plan("bench")
	var bench := desk.report(state)
	pilot.check(is_equal_approx(twin.wet,hull.wet+bench.wet) and twin.wet>heavy.wet,"one heavy saves a launch and hardware")
	pilot.check(is_equal_approx(twin.dv,minf(hull.dv,bench.dv)) and "split" not in hull.compare,"do not add independent rockets' delta-v")
	desk.plan = Cargo.plan("fuel")
	var single := desk.report(state)
	desk.plan.slots[0].route = "fetch"
	var delayed := desk.report(state)
	pilot.check(delayed.pad==0 and delayed.down==156 and delayed.cost==0,"pickup changes launch mass")
	pilot.check(is_equal_approx(delayed.lander,single.lander) and delayed.dv>single.dv,"same descent mass")
	pilot.check(delayed.problem!="","no pickup without habitat")
	var before := state.duplicate(true)
	desk.start(state,"sustain")
	var chosen: String = desk.plan.slots[0].kind
	var supply := Outpost.endurance(state.outpost,state.outpost.crop,chosen)
	for other: String in Cargo.STORES:
		pilot.check(Outpost.endurance(state.outpost,state.outpost.crop,other).days<=supply.days,"resupply advice accounts for crop and site")
	var pickup: Dictionary = state.outpost.duplicate(true)
	pickup.freight.depot = true
	pickup.freight.rack = [chosen]
	pilot.check(desk.suggest_provisions(pickup).slots[0].route=="fetch","use existing stores in a tie")
	pilot.check(Logistics.proposal(pickup,"depot").slots[0].kind==chosen,"return to orbital stock")
	for id: String in Cargo.PROJECTS:
		var plan := Logistics.proposal(state.outpost,id)
		pilot.check(Cargo.valid(plan),"valid proposed load "+id)
	pilot.check(state==before,"planning cannot debit host stock")


func older_lane() -> void:
	var o := pilot.host.outpost.duplicate(true)
	var good: Dictionary = o.platform
	var r := 18000.0
	o.platform = {"time":0.0,"body":Orbit.MOON,"x":r,"y":0.0,"z":0.0,"vx":0.0,"vy":sqrt(Orbit.LUNAR_MU/r),"vz":0.0}
	pilot.check(Outpost.valid(o,pilot.host.records),"earlier near-surface relay still loads")
	var p := Logistics.proposal(o,"depot")
	pilot.check(Logistics.issue(o,p).contains(Program.FLIGHTS.platform.name) and Logistics.issue(o,Cargo.plan("fuel"))=="","only docking needs a different orbit")
	var s := {"time":5300.0,"ops":{"signal":true,"cargo":"platform","deployed":good},"expedition":{"job":"platform","base":o.revision}}
	pilot.check(Outpost.complete(o,s) and Logistics.issue(o,p)=="","a replacement deployment restores station access")
	pilot.check(o.platform==good and o.freight.elapsed==s.time,"replacement starts its own service clock")


func legacy_beacon() -> void:
	var d := Program.freighter(1,Cargo.plan("fuel"),"standard")
	var f := Flight.new(d,true,"fuel",pilot.host.outpost)
	Navigation.position(f)
	var state := {"vessel":f.s,"stages":f.stages,"rate":1,"suits":{}}
	pilot.check(f.control({"op":"sync_base"})=="" and f.s.oru.target.is_empty(),"old beacon has no chart coordinate")
	pilot.check(f.control({"op":"aim_landing","latitude":0,"longitude":0})!="","the old beacon still fixes the destination")
	var prompt := Coach.separate_lark(state,"Delivery","Follow the beacon.")
	pilot.check(prompt.action=="detach" and prompt.detail.contains("beacon"),"no manual targeting prompt for a fixed delivery")
	f.s.training.id = ""
	prompt = Coach.separate_lark(state,"Free flight","Descend.")
	pilot.check(prompt.action=="detach" and prompt.detail.contains("Press G"),"sandbox pilots can still pick a coordinate")


func replace_rover() -> void:
	# A crew may build Waystation before researching Trail. Their
	# unrestricted hangar already has a rover on this carrier.
	var host := Pilot.Session.new(pilot.folder)
	host.join()
	host.research.erase("trail")
	host.design = Program.blueprint("scout",1)
	host.design.lander.rover_kit = Assembly.TrailKit.STOCK.duplicate()
	var original := host.design.duplicate(true)
	var draft := Draft.new()
	draft.start(host.snapshot(),"depot")
	pilot.check(draft.stack=="keep" and draft.report(host.snapshot()).problem=="","offer the carrier after unloading Trail")
	pilot.check(host.design==original and Program.hardware_issue(original,host.research)!="","preview leaves the locked rover in Free flight")
	draft.stack = "keep"
	var order := draft.command()
	host.design.parts[3].motor = "petrel"
	pilot.check(not draft.can_keep(host.snapshot()) and host.command(1,order)!="","a locked engine stays on the carrier and still blocks dispatch")
	pilot.check(host.assignment=="" and host.design.lander==original.lander,"failed replacement preserves the rover")
	host.design = original.duplicate(true)
	var issue := host.command(1,order)
	pilot.check(issue=="" and host.assignment=="depot","replace the unresearched rover with freight · "+issue)
	if issue!="": return
	pilot.check(host.design.lander.get("manifest")==draft.plan and not "rover_kit" in host.design.lander and Pilot.Link.valid_snapshot(host.snapshot()),"guest sees only the new cargo")
	pilot.check(false not in host.rover_drafts,"the unresearched rover stays out of the program workshop")
	pilot.check(host.command(1,{"op":"assignment","id":""})=="" and host.design.lander==original.lander,"sandbox keeps its own rover")
	# The same replacement applies when the order precedes the refit.
	host.archive = Pilot.Archive.new(pilot.folder.path_join("replacement"))
	pilot.check(host.command(1,{"op":"save_design"})=="","save the sandbox carrier")
	pilot.check(host.command(1,{"op":"pin_design","slot":"A","revision":host.design.revision})=="","pin the same rover on the shelf")
	for op: String in ["load_design","recall_design"]:
		draft.start(host.snapshot(),"depot")
		draft.stack = "pod"
		pilot.check(host.command(1,draft.command())=="" and host.pending_freight==draft.plan,"plan cargo before "+op)
		pilot.check(host.command(1,{"op":op,"slot":"A","revision":host.design.revision})=="","install a saved carrier for "+op)
		pilot.check(host.design.get("lander",{}).get("manifest")==draft.plan and host.pending_freight.is_empty(),"apply only the new cargo on "+op)
		pilot.check(host.shelf.slots.A.lander==original.lander and Pilot.Link.valid_snapshot(host.snapshot()),"preserve saved rover and guest after "+op)


func fleet() -> void:
	var host := pilot.host
	host.join()
	var draft := Draft.new()
	draft.start(host.snapshot(),"annex")
	for preset in ["standard", "heavy"]:
		draft.stack = preset
		pilot.check(host.command(1,draft.command())!="","Program cannot dispatch a prefab carrier")
	draft.stack = "pod"
	pilot.act("dispatch",draft.command())
	pilot.assemble(Program.freighter(1,draft.plan,"heavy"))
	var tank: Dictionary = host.design.parts[2]
	pilot.act("reserve",{"id":tank.id})
	pilot.act("resize",{"id":tank.id,"length":3.4,"diameter":2.5})
	pilot.act("finish_part",{"id":tank.id,"finish":"Graphite"})
	pilot.act("release")
	pilot.act("save_design")
	var custom: Array = host.design.parts.duplicate(true)
	# Orders made before fitting Lark must survive importing a design.
	var restart := Pilot.Session.new(pilot.folder,false,true)
	restart.join()
	draft.start(restart.snapshot(),"fuel")
	draft.stack = "pod"
	pilot.check(restart.command(1,draft.command())=="" and restart.pending_freight==Cargo.plan("fuel"),"Hold the order for the crew's stage")
	pilot.check(Pilot.Link.valid_snapshot(restart.snapshot()),"Guest can see an order before Lark is installed")
	var bad := restart.snapshot().duplicate(true)
	bad.pending_freight.back = 0.5
	pilot.check(not Pilot.Link.valid_snapshot(bad),"Reject a fractional return load")
	pilot.check(restart.command(1,{"op":"assignment","id":""})=="" and restart.pending_freight.is_empty(),"Sandbox starts without the program order")
	var back := {"op":"return_program","revision":restart.design.revision}
	pilot.check(restart.command(2,back)!="" and restart.assignment=="","Guest cannot displace the shared draft")
	pilot.check(restart.command(1,back)=="" and restart.assignment=="fuel" and restart.pending_freight==draft.plan,"Return to the same program order")
	pilot.check(Pilot.Link.valid_snapshot(restart.snapshot()) and restart.command(1,back)!="","One return restores both seats and rejects repeated clicks")
	pilot.check(restart.command(1,{"op":"load_design"})=="","Load the crew's carrier onto a pending order")
	pilot.check(restart.assignment=="fuel" and restart.pending_freight.is_empty() and restart.design.lander.manifest==draft.plan,"Fit the planned cargo instead of the saved load")
	pilot.check(restart.saved_revision==0 and Pilot.Link.valid_snapshot(restart.snapshot()),"Both seats see the newly loaded, unsaved carrier")
	var rehearsal := {"op":"dispatch","id":"","stack":"keep","plan":Cargo.plan("grid","habitat"),"base":restart.outpost.revision,"revision":restart.design.revision}
	pilot.check(restart.command(1,rehearsal)=="" and restart.design.lander.manifest==rehearsal.plan,"Rehearse with different cargo on a copy of the carrier")
	pilot.check(restart.command(1,{"op":"return_program","revision":restart.design.revision})=="" and restart.design.lander.manifest==draft.plan,"Rehearsal cannot replace program cargo")
	var stage: int = restart.design.lander.id
	pilot.check(restart.command(1,{"op":"reserve","id":stage})=="" and restart.command(1,{"op":"delete","id":stage})=="","Remove the lander while refitting")
	pilot.check(restart.pending_freight==draft.plan and Pilot.Link.valid_snapshot(restart.snapshot()),"Order remains on the desk")
	pilot.check(restart.command(1,{"op":"attach","kind":"lander","revision":restart.design.revision})=="" and restart.design.lander.manifest==draft.plan,"Fit the same order on a replacement lander")
	for op: String in ["empty","starter"]:
		pilot.check(restart.command(1,{"op":op,"revision":restart.design.revision})=="","Replace the rocket during a shipment")
		pilot.check(restart.pending_freight==draft.plan and restart.design.parts.size()==int(op=="starter") and Pilot.Link.valid_snapshot(restart.snapshot()),"Preserve the order independently of rocket parts")
	draft.start(host.snapshot(),"fuel")
	pilot.check(draft.stack=="keep" and draft.plan==Cargo.plan("fuel"),"suggest new load on custom stack")
	pilot.check(host.command(2,draft.command())!="" and host.assignment=="annex","host approves the next project")
	pilot.act("dispatch",draft.command())
	pilot.check(host.design.parts==custom and host.assignment=="fuel","carry custom tanks between projects")
	pilot.host = Pilot.Session.new(pilot.folder)
	pilot.act("load_design")
	pilot.check(pilot.host.assignment=="" and pilot.host.design.parts==custom,"reload in free flight")
	draft.start(pilot.host.snapshot(),"depot")
	pilot.act("dispatch",draft.command())
	pilot.check(pilot.host.design.parts==custom and pilot.host.assignment=="depot","restore saved design to a career")
	pilot.act("launch",{"revision":pilot.host.design.revision,"guided":true})
	pilot.check(pilot.host.flight.s.ops.manifest.slots[0].kind=="loft","reused stack reaches pad with correct load")


func chapter() -> void:
	# The main slot already has a mature outpost and a customised vehicle.
	var root_path := pilot.folder
	var archive := pilot.host.archive
	var original := {}
	for file: String in [Pilot.Archive.PROGRAM,Pilot.Archive.DESIGN,Pilot.Archive.COAST,Pilot.Archive.FINISH]:
		original[file] = archive.read(file)
	var fresh := Pilot.Session.new(root_path,true)
	pilot.check(fresh.records.size()==16 and fresh.lunar_start and not fresh.damaged_program,"read the bundled checkpoint")
	pilot.check(fresh.outpost.site==2 and fresh.outpost.sensors==[2] and not fresh.outpost.grid,"surveyed Copper Ridge with empty building plots")
	pilot.check(not fresh.snapshot().has_design and fresh.archive.root!=archive.root,"separate lunar save including designs")
	pilot.check(Program.available("heavy",fresh.records) and Program.available("depot",fresh.records),"surface and orbital branches both open")
	var desk := Draft.new()
	desk.start(fresh.snapshot(),"heavy")
	pilot.check(desk.plan==Cargo.plan("grid","habitat") and desk.report(fresh.snapshot()).problem=="","initial heavy delivery")
	fresh.join()
	var place := {"op":"plan_site","kind":"habitat","spec":[8.5,-2.5,-PI/4],"revision":fresh.outpost.revision}
	pilot.check(fresh.command(2,place)=="" and fresh.program_error=="","persist guest layout in separate chapter")
	var voyage := Pilot.new()
	voyage.folder = fresh.archive.root
	voyage.fly("heavy",desk.plan)
	pilot.count += voyage.count
	pilot.failures += voyage.failures
	var reopened := Pilot.Session.new(root_path,true)
	pilot.check(reopened.outpost.grid and reopened.outpost.habitat and reopened.outpost.layout.habitat[0]==8.5,"lunar progress resumes on disk")
	pilot.check(reopened.records.size()==19 and reopened.snapshot().has_finish,"three milestones and playback saved in this chapter")
	for file: String in original:
		pilot.check(original[file]==archive.read(file),"preserve main slot "+file)
	pilot.check(fresh.archive.write(Pilot.Archive.PROGRAM,{"format":-1})=="","prepare damaged chapter test")
	var path := fresh.archive.root.path_join(Pilot.Archive.PROGRAM)
	var damaged := FileAccess.get_file_as_bytes(path)
	var link := Pilot.Link.new()
	pilot.check(not link.host(0,"127.0.0.1",root_path,true) and link.seat==0,"never restart over a damaged chapter")
	pilot.check(not damaged.is_empty() and FileAccess.get_file_as_bytes(path)==damaged,"keep unreadable chapter intact")


func _initialize() -> void:
	pilot.resume_program()
	if not pilot.failures:
		geometry(pilot.host.outpost)
		lanes(pilot.host.outpost)
		packing(pilot.host.outpost)
		planning()
		older_lane()
		legacy_beacon()
		replace_rover()
		if not pilot.failures: fleet()
		if not pilot.failures: chapter()
	print(pilot.count," logistics checks: ",pilot.failures," failures")
	quit(int(pilot.failures>0))
