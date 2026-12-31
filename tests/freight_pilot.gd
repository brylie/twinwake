# SPDX-License-Identifier: Apache-2.0
extends "res://tests/expeditions.gd"
## Continue a real, previously flown program. The campaign ledger is
## reread from disk between sorties, including partial project flights.
const Cargo := Assembly.Cargo
const Logistics := Outpost.Logistics
const Expedition := Flight.Expedition
const Rendezvous := Flight.Rendezvous
const AssemblyPilot := preload("res://tests/assembly_pilot.gd")
var itinerary: Dictionary
var stack: String
var previous: Dictionary
var moments := {}
var recording := false


func moment(name: String) -> void:
	if recording: moments[name] = host.snapshot()


func act(op: String, data: Dictionary = {}, seat: int = 0) -> void:
	super.act(op,data,seat)
	if op=="release_pod" and not f.s.ops.lander_gone: moment("unused-lark")


func resume_program() -> void:
	var archive := Archive.new(folder)
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/program-v2.json"))
	check(archive.write(Archive.PROGRAM,old)=="","load prior career")
	host = Session.new(folder)
	check(not host.damaged_program and host.outpost.crew and host.outpost.freight.flights==0,"upgrade genuine v2 career "+host.program_error)


func prepare(id: String) -> void:
	if id=="courier":
		super.prepare(id)
		previous = host.outpost.duplicate(true)
		return
	host = Session.new(folder)
	host.join()
	research_for(id)
	if id!="" and stack=="heavy": buy(["heavy_tank"])
	previous = host.outpost.duplicate(true)
	var cmd := {"op":"dispatch","id":id,"stack":"pod" if id!="" else stack,"plan":itinerary,"base":host.outpost.revision,"revision":host.design.revision}
	check(host.command(2,cmd)!="","guest cannot overwrite shared vehicle")
	act("dispatch",cmd)
	if id!="":
		check(host.pending_freight==itinerary and host.design.parts.size()==1,"Planned cargo awaits assembly")
		assemble(Program.freighter(1,itinerary,stack))
	else:
		check(host.assignment=="" and host.design.parts.size()>1,"Free flight rehearsal uses the requested reference rocket")
	check(host.pending_freight.is_empty(),"Fitting Lark loads the order")
	if failures: return
	var d := host.design
	print("Dispatch ",id," ",itinerary," ",stack,"  Δv ",snappedf(Assembly.ideal_delta_v(d),0.1))
	check(host.command(1,cmd)!="","stale freight plan refused")
	check(Assembly.decode(JSON.parse_string(JSON.stringify(d)))==d,"Lark XL reloads")
	check(Link.valid_snapshot(host.snapshot()),"hangar replicates")
	act("launch",{"revision":d.revision,"guided":true})
	f = host.flight
	if not f: return
	check(Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))),"flight manifest replicates")
	check(f.s.ops.manifest==itinerary,"correct order on pad")


func visit() -> void:
	var s: Dictionary = f.s
	var o: Dictionary = s.ops
	check(host.command(1,{"op":"detach"})!="","no surface bypass")
	check(host.command(2,{"op":"transfer_pallet"})!="","transfer requires dock")
	act("rendezvous",{"target":"waystation"})
	if failures: return
	check(s.plan.target=="waystation" and Orbit.stable(s.plan.departure),"stable phasing ellipse")
	moment("phase-plan")
	go_plan()
	s = f.s
	if failures or s.plan.is_empty():
		check(false,"matching burn computed "+f.last_stop)
		return
	check(not s.plan.armed and s.plan.kind=="match","pilot authorizes second burn")
	moment("match-plan")
	go_plan()
	host.advance(5.0)
	s = f.s
	o = s.ops
	check(o.state=="hold" and s.body==Orbit.MOON,"matched Waystation "+f.last_stop)
	check(Link.valid_snapshot(host.snapshot()),"replicate orbital approach")
	moment("hold")
	if failures: return
	act("close")
	act("slide_in")
	host.advance(3.0)
	act("slide_right")
	host.advance(11.45)
	act("stop_slide")
	host.advance(30.0)
	check(Rendezvous.aligned(o) and o.state=="ready","brake and align "+str([o.state,o.level,o.cross]))
	moment("aligned")
	if failures: return
	act("final")
	host.advance(12)
	act("slower")
	host.advance(6)
	act("slower")
	host.advance(24)
	act("dock")
	host.advance(2)
	check(o.state=="docked" and s.body==Orbit.MOON,"hard dock at Oru")
	if failures: return
	check(host.command(1,{"op":"depart"})!="","no leaving scheduled cargo")
	moment("locked")
	for line: Dictionary in Cargo.transfers(itinerary).slice(o.get("exchanged",0)):
		var mass := Flight.Vehicle.mass(s,f.stages)
		var count: int = o.exchanged
		act("transfer_pallet")
		moment("rail-"+line.kind)
		host.advance(0.9)
		check(o.exchanged==count and Link.valid_snapshot(host.snapshot()),"transfer in progress")
		check(host.command(2,{"op":"transfer_pallet"})!="" and host.command(1,{"op":"depart"})!="","rail interlock")
		host.advance(Cargo.TRANSFER)
		if line.kind in Cargo.HARDWARE:
			check(o.exchanged==count and o.fit.stage=="work","installation awaits spacewalk")
			var team := AssemblyPilot.new(host,func(tag: String): moment(line.kind+"-"+tag))
			var result := team.assemble()
			check(result=="","construct "+line.kind+" "+result)
			if failures: return
		var delta: float = Cargo.KG[line.kind]*(1 if line.route=="fetch" else -1)
		check(is_equal_approx(Flight.Vehicle.mass(s,f.stages)-mass,delta),"one mass transfer")
		check(o.exchanged==count+1 and Link.valid_snapshot(host.snapshot()),"pallet replicated")
		moment("sent-"+line.kind)
	if Flight.Payload.waiting_cases(o):
		var before := Flight.Vehicle.mass(s,f.stages)
		var amount: float = o.get("collect",-o.cases)*Cargo.CASE_KG
		act("transfer_cases")
		host.advance(1.0)
		check(Link.valid_snapshot(host.snapshot()),"cases in tunnel")
		moment("tunnel")
		host.advance(Flight.Payload.CASE_TIME)
		check(is_equal_approx(Flight.Vehicle.mass(s,f.stages)-before,amount),"cold cargo mass")
		check(not Flight.Payload.waiting_cases(o) and Link.valid_snapshot(host.snapshot()),"cases transferred")
		check(host.command(2,{"op":"transfer_cases"})!="","cannot double spend return cases")
		moment("cold")
	check(host.command(2,{"op":"transfer_pallet"})!="","cannot double spend orbital stock")
	check(host.outpost==previous,"no persistent credit while docked")
	act("depart")
	host.advance(58)
	check(o.state=="" and s.body==Orbit.MOON and Orbit.stable(s),"clear Waystation")


func haul() -> void:
	var s: Dictionary = f.s
	var e: Dictionary = s.expedition
	check(s.lander.cargo_kg==Cargo.mass(Cargo.ground(itinerary)),"only surface freight lands")
	moment("landed")
	var start: float = s.lander.fuel
	act("deploy_rover",{},2)
	for kind: String in e.trip.queue:
		moment("start-"+kind)
		check(Link.valid_snapshot(host.snapshot()),"surface load replicates")
		check(e.rover.cargo==kind and s.lander.cargo_kg==Logistics.expected_cargo(e),"one pallet on Trail")
		check(Driver.travel(host,Ground.site_at(e.site,e)),"drive to beacon")
		if failures: return
		if kind!="empty":
			moment("parked-"+kind)
			check(Driver.scan(host,e.site,false),"deliver "+kind+" "+str([e.phase,e.project,e.build]))
			if e.phase=="commission":
				moment("test-"+e.project)
				check(Driver.configure(host),"commission "+e.project)
			if failures: return
		if e.phase=="collect":
			moment("collect")
			check(Link.valid_snapshot(host.snapshot()),"case collection replicates")
			act("field_work",{},2)
			host.advance(Expedition.WORK_TIME+0.25)
			check(e.rover.cargo==Cargo.case_name(itinerary.back),"case mass on Trail")
			moment("cases")
		check(e.phase=="return" and Link.valid_snapshot(host.snapshot()),"return to Lark")
		check(Driver.travel(host,Ground.HOME),"drive home")
		if failures: return
		moment("home-"+kind)
		act("park_rover")
		if e.phase=="haul": check(host.command(1,{"op":"ascend"})!="","second trip required")
	check(e.phase=="done" and Link.valid_snapshot(host.snapshot()),"Lark ready")
	check(s.lander.cargo_kg==Cargo.CASE_KG*itinerary.back,"case mass on ascent")
	check(is_equal_approx(s.lander.fuel-start,e.trip.taken) and (e.trip.taken>0)==itinerary.top_up,"top up at surface tank")
	check(host.outpost==previous,"no persistent credit before recovery")
	moment("service")


func recover(id: String) -> void:
	if id=="courier":
		super.recover(id)
		var count: int = mini(2,previous.freight.cold)
		var stored := Session.new(folder)
		check(stored.outpost.freight.cold==previous.freight.cold-count,"courier debits one load")
		check(stored.outpost.freight.relayed==previous.freight.relayed+count,"credit the cold chain")
		check(stored.outpost.freight.returned==previous.freight.returned+count,"credit the science once")
		check(not Outpost.complete(stored.outpost.duplicate(true),f.s),"reject duplicate courier")
		moment("recovered")
		return
	for i in range(1250):
		host.advance(0.25)
		if f.s.impacted or f.s.recovery.phase=="splash": break
		if recording and f.s.recovery.phase=="mains" and not moments.has("ocean") and Orbit.metrics(f.s).alt<19.0:
			moment("ocean")
		if Recovery.can_release(f.s): act("release_pod")
	check(f.s.recovery.phase=="splash","crew and cargo safe on Ardin")
	check(Link.valid_snapshot(host.snapshot()),"shared debrief")
	check(not host.archive.restore(Archive.FINISH).is_empty(),"playback after recovery")
	var desk := Session.new(folder)
	if id=="":
		check(host.outpost==previous and desk.outpost==previous,"free rehearsal leaves the outpost alone")
		return
	print("  Recovered ",host.outpost.freight.last,"  ",host.program_error)
	check(Program.passed(f.s,f.events),"itinerary completed "+str(Program.remaining(f.s,f.events)))
	check(host.program_error=="" and not desk.damaged_program,"ledger readable")
	check(desk.outpost.freight.flights==previous.freight.flights+1 and equal_ledger(desk.outpost,host.outpost),"atomic recovery")
	var expected := Outpost.preview(previous,itinerary)
	check(expected.after.regolith.pads==desk.outpost.regolith.pads,"Review predicts the new local foundations")
	var pads: int = desk.outpost.regolith.pads.size()-previous.regolith.pads.size()
	check(expected.soil_kg==120*pads and expected.block_kg==96*pads,"Forecast separates loose input from the dry mass of installed blocks")
	var actual: float = expected.soil_kg+desk.outpost.regolith.kg-previous.regolith.kg
	check(actual>=expected.collect and actual<=expected.loads*Outpost.Soil.HOPPER,"Hopper trips cover the planned material and actual surplus")
	check(expected.after.stock==desk.outpost.stock and expected.after.days==desk.outpost.days,"review predicted shift and stores")
	for key: String in ["parts","depot","rack","cases","returned","fuel","pallets","cold","ferries","truss","pier","relayed"]:
		check(expected.after.freight[key]==desk.outpost.freight[key],"review predicted "+key)
	for milestone: String in expected.awards: check(milestone in desk.records,"review predicted "+milestone)
	check(f.events.back().id=="receipt" and f.events.back().title==Program.feedback(f.events),"per-flight debrief in flight log")
	check(f.events.filter(func(record: Dictionary) -> bool: return record.id=="earned").size()==expected.awards.size(),"credit each award once")
	check(not Outpost.complete(desk.outpost.duplicate(true),f.s),"already recovered checkpoint refused")
	moment("recovered")


func fly(id: String, p: Dictionary, rocket: String="") -> void:
	if failures: return
	itinerary = p
	stack = rocket if rocket!="" else ("heavy" if Cargo.wide(p) else "standard")
	f = null
	reach_oru(id)
	if failures: return
	moment("arrival")
	if not Cargo.transfers(p).is_empty() or id=="courier": visit()
	if failures: return
	if Cargo.landing(p):
		landing(haul)
		if failures: return
		check(f.s.ops.cases==p.back,"case count on orbiter")
		if p.get("cache",false): visit()
	if failures: return
	come_home(id)
