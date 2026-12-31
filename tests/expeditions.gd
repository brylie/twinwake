# SPDX-License-Identifier: Apache-2.0
extends "res://tests/pilot.gd"
const Driver := preload("res://tests/driver.gd")
const Ground := Driver.Ground
const Outpost := Session.Outpost


func equal_ledger(a: Dictionary,b: Dictionary) -> bool:
	if a.size()!=b.size(): return false
	for k: String in a:
		if k not in b: return false
		if a[k] is Dictionary:
			if not equal_ledger(a[k],b[k]): return false
		elif a[k] is float:
			if absf(a[k]-b[k])>1.0e-8: return false
		elif a[k]!=b[k]:
			return false
	return true


func operations() -> void:
	var e: Dictionary = f.s.expedition
	var start := host.outpost.duplicate(true)
	var kg := Flight.Lander.dry(f.s.lander)
	check(host.command(1,{"op":"deploy_rover"})!="","The engineer loads Trail even in free flight")
	act("deploy_rover",{},2)
	check(is_equal_approx(kg-Flight.Lander.dry(f.s.lander),Assembly.freight_kg(e.cargo,e)),"Cargo transferred once")
	check(host.command(2,{"op":"deploy_rover"})!="","No duplicate transfer")
	check(Link.valid_snapshot(host.snapshot()),"Rover telemetry")
	if e.job=="scout":
		for index: int in [0,2]:
			check(Driver.travel(host,Ground.site_at(index,e)),"Survey traverse")
			if failures: return
			check(Driver.scan(host,index),"Site scan")
		act("claim_site",{},2)
	else:
		var prior := Driver.Rover.mass(e.rover)
		check(Driver.travel(host,Ground.site_at(e.site,e)),"Haul to outpost")
		if failures: return
		check(Driver.scan(host,e.site,false),"Confirm delivery")
		if e.job in Driver.Commission.JOBS:
			check(e.phase=="commission" and Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))),"Replicated plant settings")
			if failures: return
			check(host.command(1,Driver.adjust(e,1))!="" and host.command(2,Driver.adjust(e,0))!="","Consoles have different operators")
			check(host.command(1,{"op":"tow"})!="" and host.command(1,Driver.steer(e.rover,Ground.HOME))!="","Interlocked during startup")
			check(host.command(1,Driver.adjust(e,0))=="","Adjust driver dial")
			host.advance(0.8)
			check(e.setup.steady==0 and e.setup.rates[0]==0 and e.setup.setting[1]==0,"Independent settings and timeout")
			check(Driver.configure(host),"Start up both instruments")
		var delta := prior-Driver.Rover.mass(e.rover)
		var released: float = Assembly.CARGO_KG[e.cargo]+(Driver.Rover.SEATED if e.job=="crew" else 0)
		check(is_equal_approx(delta,released),"Empty rover for return")
		check(f.s.ops.remote==(e.job=="crew"),"Two residents disembark only once")
		if f.s.ops.remote: check(f.eva_reason().contains("remote"),"No EVA from empty capsule")
	check(e.phase=="return" and Link.valid_snapshot(host.snapshot()),"Shared return leg")
	check(Driver.travel(host,Ground.HOME),"Drive back to Lark")
	if failures: return
	act("park_rover")
	check(host.outpost==start,"Keep shipment pending until splashdown")
	check(Link.valid_snapshot(host.snapshot()),"Parked rover restored")
	print("  Drove %.1f m with %s" % [e.rover.odometer,e.cargo])


func earlier_delivery() -> void:
	# Rebuild the previous on-disk shape on a copy of a completed mission.
	var old := host.archive.read(Archive.FINISH)
	var flight: Dictionary = old.vessel.expedition
	flight.erase("regolith")
	for key in ["scoop","depth","stopped_cut","hopper","unload"]: flight.rover.erase(key)
	old.format = 8
	var other := Archive.new(folder+"-old-foundation")
	check(other.write(Archive.FINISH,old)=="","Prepare pre-collector recovery")
	var restored := other.restore(Archive.FINISH)
	check(not restored.is_empty(),"Import a format 8 surface return")
	if restored.is_empty(): return
	var migrated: Dictionary = restored.flight.s.expedition
	check(migrated.regolith==Outpost.Soil.initial() and migrated.rover.hopper==0 and "grid" in migrated.modules,"Keep the installed grid with no retroactive resource credit")
	check(other.read(Archive.FINISH).format==8,"Viewing earlier recovery preserves the file")


func build_outpost() -> void:
	for id: String in ["scout","platform","grid","habitat","crew","garden","sustain","sustain"]:
		if failures: return
		reach_oru(id)
		if failures: return
		if id=="platform":
			satellite_flight(id)
			check(f.s.ops.deployed.body==Orbit.MOON,"Independent lunar waypoint")
		else:
			landing(operations)
		if failures: return
		come_home(id)
		if failures: return
		var ledger := host.outpost.duplicate(true)
		var reopened := Session.new(folder)
		var stored := reopened.outpost
		check(Program.valid_records(reopened.records) and Outpost.valid(stored,reopened.records),"Reload program")
		check(equal_ledger(stored,ledger),"Ledger survives reload")
		check(host.command(1,{"op":"hangar"})=="","Return to campus")
		check(host.command(1,{"op":"record"})!="","Orbiter save cannot duplicate credit")
		if id!="platform": check(host.command(1,{"op":"resume"})!="","No replaying deliveries")
		host.award()
		check(host.outpost==ledger,"Award once per flight")
		match id:
			"scout":
				check(stored.site==2 and stored.samples==[0,2],"Survey and selection persist")
				check(not Program.available("grid",reopened.records),"Construction also needs platform")
			"platform":
				check(not stored.platform.is_empty() and Program.available("grid",reopened.records),"Unlock field construction")
			"grid":
				check(stored.regolith=={"kg":60.0,"pads":["grid"]},"First load leaves sixty kilograms at the press")
				earlier_delivery()
			"habitat":
				check(stored.regolith=={"kg":120.0,"pads":["grid","habitat"]},"Second load supplies a complete garden foundation")
			"crew":
				check(stored.crew and not stored.garden and stored.stock.food>0,"Sustain two residents")
				check(stored.regolith.kg==120,"Residents leave the regolith stock untouched")
				check(host.command(1,{"op":"shift","crop":"beans","revision":stored.revision})!="","Need a garden")
			"garden":
				check(stored.regolith=={"kg":0.0,"pads":["grid","habitat","garden"]},"Three pads from two trips to the cut")
				act("shift",{"revision":stored.revision,"crop":"beans"})
				check(host.outpost.days==4 and host.outpost.harvest>5.0,"First hydroponics result")
				check(host.command(2,{"op":"shift","revision":host.outpost.revision,"crop":"idle"})!="","Only host advances program clock")
				check(host.command(1,{"op":"shift","revision":stored.revision,"crop":"idle"})!="","Reject duplicate shift")
		print("  Ledger ",stored)
	check(host.outpost.runs==2 and host.outpost.days==12,"Repeat supply line")
	check(host.records.size()==Program.FLIGHTS.size()-Program.Cargo.PROJECTS.size(),"Flight school and original outpost")
	for project: String in Program.Cargo.PROJECTS:
		check(Program.available(project,host.records)==(project in Program.Cargo.FREIGHT and project!="returns"),"Freight prerequisites for "+project)
