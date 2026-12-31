# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Pilot := preload("res://tests/freight_pilot.gd")
const Cargo := Pilot.Cargo
const Previous := preload("res://tests/expeditions.gd")


func migrate(pilot: Previous) -> void:
	# Both files came from one v0.5.0 two-seat campaign immediately
	# before its second delivery. Resume and finish on the new engine.
	var archive := Pilot.Archive.new(pilot.folder)
	for slot: String in ["program","oru"]:
		var fixture := "program-v3" if slot=="program" else "supply-v5"
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+fixture+".json"))
		pilot.check(archive.write(slot+".json",data)=="","install "+fixture)
	pilot.host = Pilot.Session.new(pilot.folder)
	pilot.host.join()
	var saved := pilot.host.outpost
	pilot.check(not pilot.host.damaged_program and saved.cores==[0,2] and saved.sensors==[2] and saved.layout.grid[0]==-7.5,"actual v3 layout and field science")
	pilot.check(saved.freight==Pilot.Logistics.initial() and saved.runs==1,"v3 receives new inventory")
	pilot.act("record")
	pilot.f = pilot.host.flight
	if pilot.failures or not pilot.f: return
	pilot.check(pilot.host.assignment=="sustain" and pilot.f.s.expedition.base==saved.revision,"open corresponding v5 orbital save")
	pilot.host.advance(4.0)
	pilot.landing(pilot.operations)
	if pilot.failures: return
	pilot.come_home("sustain")
	var desk := Pilot.Session.new(pilot.folder)
	pilot.check(not desk.damaged_program and desk.outpost.runs==2 and desk.outpost.freight.flights==0,"legacy delivery committed once")
	pilot.check(archive.read(Pilot.Archive.PROGRAM).format==Pilot.Program.FORMAT,"current ledger saved")
	pilot.check(desk.command(1,{"op":"record"})!="","prior orbit cannot duplicate old delivery")


func itinerary(pilot: Pilot) -> void:
	pilot.resume_program()
	var first := Cargo.plan("loft","fuel")
	first.slots[0].route = "store"
	first.slots[1].route = "store"
	pilot.fly("depot",first)
	if pilot.failures: return
	pilot.check("heavy" in pilot.host.records and "depot" in pilot.host.records,"one launch, two milestones")
	pilot.check(pilot.host.outpost.freight.rack==["fuel"],"pallet left in orbit")
	var pickup := Cargo.plan("fuel")
	pickup.slots[0].route = "fetch"
	pilot.fly("fuel",pickup)
	if pilot.failures: return
	pilot.check(pilot.host.outpost.freight.rack.is_empty(),"orbital stock consumed once")
	pilot.check(pilot.host.outpost.freight.pallets==2,"an orbital pickup cannot count as another launch from Ardin")
	pilot.check(pilot.host.outpost.freight.fuel==120 and "fuel" not in pilot.host.records,"halfway to reserve")
	var supply := Cargo.plan("fuel","bench")
	supply.top_up = true
	pilot.fly("fuel",supply)
	if pilot.failures: return
	pilot.check("fuel" in pilot.host.records and pilot.host.outpost.freight.fuel==120,"reserve qualified before pumping")
	pilot.check("annex" not in pilot.host.records and pilot.host.outpost.freight.parts==["bench"],"lab in progress")
	pilot.fly("annex",Cargo.plan("shell"))
	if pilot.failures: return
	pilot.check("annex" in pilot.host.records and pilot.host.outpost.freight.cases==1,"lab activated on second load")
	pilot.act("hangar")
	pilot.act("shift",{"crop":"greens","revision":pilot.host.outpost.revision})
	pilot.fly("returns",Cargo.plan("mixed","food",2))
	if pilot.failures: return
	pilot.check(pilot.host.outpost.freight.returned==2 and "returns" in pilot.host.records,"return science qualifies plant")
	pilot.act("hangar")
	var base := pilot.host.outpost
	pilot.act("convert",{"recipe":"split","revision":base.revision})
	pilot.check(base.freight.fuel==129,"electrolysis")
	pilot.act("convert",{"recipe":"cell","revision":base.revision})
	pilot.check(base.freight.fuel==119,"fuel cell")
	pilot.fly("returns",Cargo.plan("empty","",1))
	if pilot.failures: return
	pilot.check(pilot.host.outpost.freight.returned==3,"dedicated return flight")
	var recovered := Pilot.Session.new(pilot.folder,false,true).design
	pilot.fly("",Cargo.plan("grid","habitat"))
	pilot.check(Pilot.Session.new(pilot.folder,false,true).design==recovered,"Free flight recovery leaves the program's last flown rocket intact")


func _initialize() -> void:
	var old := Previous.new()
	migrate(old)
	var pilot := Pilot.new()
	itinerary(pilot)
	pilot.count += old.count
	pilot.failures += old.failures
	print(pilot.count," freight checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
