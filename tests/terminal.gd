# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## A shipping program with two independent branches, including a flight
## that docks again after ascent, then a different ship with no lander.
const Pilot := preload("res://tests/freight_pilot.gd")
const Cargo := Pilot.Cargo
const Session := Pilot.Session
const Program := Pilot.Program
const Logistics := Pilot.Logistics


func orbital(kind: String, extra: String="") -> Dictionary:
	var p := Cargo.plan(kind,extra)
	for slot: Dictionary in p.slots: slot.route = "store"
	return p


func import_habitat(pilot: Pilot) -> void:
	# Real saves from 0.7.0. The XL carries a folded habitat and a
	# fuel pallet. The crew leaves both at the station and returns.
	var path := pilot.folder.path_join("previous")
	var archive := Session.Archive.new(path)
	var slots := {Session.Archive.PROGRAM:"program-v4",Session.Archive.FINISH:"recovery-v7",Session.Archive.COAST:"approach-v7"}
	for slot: String in slots:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+slots[slot]+".json"))
		pilot.check(archive.write(slot,data)=="","install "+slots[slot])
	var coast := archive.restore(Session.Archive.COAST)
	var finish := archive.restore(Session.Archive.FINISH)
	pilot.check(not coast.is_empty() and not finish.is_empty(),"restore active rendezvous and recovery")
	if pilot.failures: return
	pilot.check(coast.flight.s.plan.kind=="match" and not coast.flight.s.expedition.trip.depot,"old approach still needs assembly")
	pilot.check(finish.flight.s.expedition.trip.depot and not finish.flight.s.expedition.trip.truss,"old flight retained the depot")
	pilot.check(Program.feedback(finish.flight.events)=="Earned   Heavy lift  ·  Orbital harbour","receipt uses names only")
	pilot.check(finish.flight.events[-2].title=="Earned Orbital harbour","no stale order in the flight log")
	pilot.check(archive.read(Session.Archive.FINISH).events[-2].title=="Earned 23  Orbital harbour","original archive unchanged")
	var migrated := Session.new(path)
	var d: Dictionary = migrated.outpost.freight
	pilot.check(not migrated.damaged_program and d.rack==["fuel"] and d.depot,"retain existing storage")
	pilot.check(d.cold==0 and not d.pier and not d.truss and Program.available("truss",migrated.records),"no auto award during import")
	pilot.check(Logistics.issue(migrated.outpost,orbital("truss","pier"))=="","can add both new components")
	pilot.check(Logistics.issue(migrated.outpost,orbital("pier"))!="","no pier without power")
	d.pier = true
	pilot.check(not Logistics.station_ok(d),"reject orphan pier")
	d.pier = false
	d.cold = 1
	pilot.check(not Logistics.station_ok(d),"reject unpowered refrigeration")


func program(pilot: Pilot) -> void:
	pilot.resume_program()
	var o := pilot.host.outpost
	pilot.check(Logistics.issue(o,orbital("pier"))!="" and Logistics.issue(o,orbital("truss"))!="","no bare pier or array")
	pilot.check(Logistics.issue(o,orbital("loft","loft"))!="","one habitation module")
	pilot.check(Logistics.issue(o,orbital("truss","loft"))!="","assembly order matters")
	pilot.fly("depot",orbital("loft","truss"))
	if pilot.failures: return
	var latest := Session.new(pilot.folder)
	pilot.check(latest.outpost.freight.truss and "truss" in latest.records and "depot" in latest.records,"two modules from one launch")
	pilot.check("heavy" in latest.records and Program.available("pier",latest.records),"heavy lift opens the next branch")
	pilot.check(not Program.available("ferry",latest.records),"unprepared terminal")
	pilot.fly("pier",orbital("pier","mixed"))
	if pilot.failures: return
	latest = Session.new(pilot.folder)
	pilot.check(latest.outpost.freight.rack==["mixed"] and latest.outpost.freight.pier,"pier holds supplies")
	import_habitat(pilot)
	pilot.check(Program.available("ferry",latest.records) and not Program.available("courier",latest.records),"cargo route before lab activation")
	pilot.fly("annex",Cargo.plan("shell","bench"))
	if pilot.failures: return
	latest = Session.new(pilot.folder)
	pilot.check(Program.available("courier",latest.records),"research and station routes converge")
	var courier := Program.blueprint("courier",1,latest.outpost)
	pilot.check(not "lander" in courier and Program.preflight("courier",courier,latest.records,latest.outpost,latest.research)!="","empty cold store cannot launch a courier")
	var route := Logistics.proposal(latest.outpost,"ferry")
	pilot.check(Cargo.mass(Cargo.loaded(route))==0.0 and route.slots[0].route=="fetch","light ferry starts with empty rack")
	route.back = 1
	route.cache = true
	var full := latest.outpost.duplicate(true)
	full.freight.cold = Cargo.COLD
	pilot.check(Logistics.issue(full,route).contains("cold lockers full"),"no overbooking")
	full.freight.cold -= 1
	pilot.check(Logistics.issue(full,route)=="","last locker can be booked")
	full.freight.cold = 0
	full.freight.pier = false
	pilot.check(Logistics.issue(full,route).contains("pier"),"no storage booked before pier")
	pilot.fly("ferry",route)
	if pilot.failures: return
	latest = Session.new(pilot.folder)
	pilot.check(latest.outpost.freight.ferries==1 and "ferry" in latest.records,"finish ferry")
	pilot.check(latest.outpost.freight.rack.is_empty() and latest.outpost.freight.cold==1,"one pallet unloaded and a sample waiting")
	pilot.check(latest.outpost.freight.returned==0 and "courier" not in latest.records,"no early credit")
	pilot.check(Program.preflight("courier",courier,latest.records,latest.outpost,latest.research)=="","courier ready")
	# A second crew can add to the same freezer without an outbound load.
	var empty := Logistics.proposal(latest.outpost,"courier")
	pilot.fly("returns",empty)
	if pilot.failures: return
	latest = Session.new(pilot.folder)
	pilot.check(latest.outpost.freight.cold==2 and latest.outpost.freight.returned==0,"two cases, no double credit")
	pilot.fly("courier",{})
	if pilot.failures: return
	latest = Session.new(pilot.folder)
	pilot.check("returns" in latest.records and "courier" in latest.records,"both science awards on actual recovery")
	pilot.check(latest.outpost.freight.cold==0 and latest.outpost.freight.returned==2,"locker conservation")
	pilot.check(Program.valid_records(latest.records) and Pilot.Outpost.valid(latest.outpost,latest.records),"persistent terminal is valid")


func _initialize() -> void:
	var pilot := Pilot.new()
	program(pilot)
	print(pilot.count," terminal checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
