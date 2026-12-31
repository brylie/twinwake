# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Driver := preload("res://tests/driver.gd")
const Session := Driver.Session
const Outpost := Session.Outpost
const Ground := Driver.Ground
const Rover := Driver.Rover
const Link := preload("res://game/net/link.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)


func exercise(host: Session, site: int) -> void:
	var issue := host.command(1,{"op":"rover_lab"})
	check(issue=="","Enter lab "+issue)
	if issue!="": return
	check(Link.valid_snapshot(host.snapshot()),"Initial lab snapshot")
	var e: Dictionary = host.flight.s.expedition
	var r: Dictionary = e.rover
	check(host.command(2,Driver.steer(r,Ground.site_at(site)))!="","Engineer cannot drive")
	check(host.command(1,Driver.aim(r,site))!="","Pilot cannot use scanner")
	check(host.command(2,{"op":"field_work"})!="","No scans at pad")
	check(host.command(1,{"op":"ascend"})!="","No launch in simulator")
	check(host.command(1,{"op":"save"})!="","No checkpoint in simulator")
	check(host.command(1,Driver.steer(r,Ground.site_at(site)))=="","Take wheel")
	host.advance(0.12)
	host.leave()
	check(r.brake and r.gas==0,"Auto-stop after disconnect")
	host.join()
	for id: int in [0,site]:
		print("Driving to ",Ground.SITES[id].name)
		check(Driver.travel(host,Ground.site_at(id)),"Drive to "+str(id))
		if failures: return
		if id==0:
			check(host.command(2,{"op":"claim_site"})!="","Cannot claim without data")
			check(host.command(2,{"op":"field_work"})=="","Aim north")
			host.advance(0.4)
			check(e.work>0,"Survey progress")
			host.command(2,{"op":"pan","value":1})
			host.advance(0.5)
			check(e.work==0 and e.samples.is_empty(),"Moving mast cancels scan")
		check(Driver.scan(host,id),"Engineer survey")
		check(Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))),"Network JSON")
		if id==0:
			check(host.command(2,{"op":"claim_site"})!="","Must survey two sites")
			host.command(1,{"op":"pass"})
	check(host.command(1,{"op":"claim_site"})=="","Select measured site")
	check(host.command(2,{"op":"park_rover"})!="","No parking at site")
	print("Driving back ",Rover.position(r))
	check(Driver.travel(host,Ground.HOME),"Return to pad")
	check(host.command(2,{"op":"park_rover"})=="","Park")
	check(Link.valid_snapshot(host.snapshot()),"Parked snapshot")
	check(e.phase=="done" and host.records.is_empty() and host.outpost==Outpost.initial(),"Lab never scores")
	check(host.command(1,{"op":"restart_lab"})=="","Reset exercise")
	check(host.command(1,{"op":"hangar"})=="","Restore previous flight desk")
	host.command(2,{"op":"pass"})


func freight(task: String, site: int) -> void:
	var host := Session.new()
	host.debug_shortcuts = true
	host.join()
	check(host.command(1,{"op":"rover_lab","exercise":task,"site":site})=="","Open "+task)
	if not host.flight: return
	var e: Dictionary = host.flight.s.expedition
	check(Link.valid_snapshot(host.snapshot()),"Ready for "+task)
	check(Driver.travel(host,Ground.site_at(site)),"Loaded approach to "+str(site)+" with "+task)
	if failures: return
	check(Driver.scan(host,site,false),"Unload "+task)
	check(e.phase=="commission" and Link.valid_snapshot(host.snapshot()),"Operate instruments")
	if failures: return
	check(host.command(2,Driver.adjust(e,1))=="","Adjust second instrument")
	host.advance(0.2)
	host.leave()
	var after: float = e.setup.setting[1]
	host.advance(0.4)
	check(after==e.setup.setting[1] and e.setup.rates[1]==0.0,"Disconnect preserves the dial but cuts power to its motor")
	check(Driver.configure(host),"Finish both instruments solo")
	check(Driver.travel(host,Ground.HOME),"Return to Lark")
	check(host.command(1,{"op":"park_rover"})=="","Park empty")
	host.join()
	check(Link.valid_snapshot(host.snapshot()) and host.outpost==Outpost.initial(),"Exercise stays local to the lab")


func progression() -> void:
	for host in [Session.new(),Session.new("",false,true)]:
		check(host.snapshot().practices.is_empty(),"A new crew has no exercises")
		for task in Session.Program.PRACTICE_MISSIONS:
			var cmd := {"op":"rover_lab","exercise":task} if task in Session.Expedition.EXERCISES else {"op":"eva_lab","kind":task}
			cmd.debug_shortcuts = true
			check(host.command(1,cmd).contains("Recover") and host.phase=="hangar","Wait for the mission before "+task)
	var flown := Session.new("",true)
	check(flown.practice_options()==["practice"],"A recovered survey unlocks driving only")
	check(flown.command(1,{"op":"rover_lab"})=="","Revisit a flown survey")
	var before := flown.flight
	check(flown.command(1,{"op":"restart_lab","exercise":"builder"}).contains("Recover") and before==flown.flight and flown.phase=="flight","Keep the active exercise on a locked restart")
	check(flown.command(1,{"op":"hangar"})=="","Return from earned practice")
	for id in ["depot","truss","pier","grid","habitat","garden"]:
		flown.records[id] = {}
		for task in Session.Program.PRACTICE_MISSIONS:
			check((task in flown.practice_options())==(Session.Program.PRACTICE_MISSIONS[task] in flown.records),"Earn "+task+" at the right milestone")


func _initialize() -> void:
	progression()
	var host := Session.new()
	host.debug_shortcuts = true
	host.join()
	host.command(1,{"op":"assignment","id":"hop"})
	var before := host.design.duplicate(true)
	check(host.command(2,{"op":"rover_lab"})!="","Guest cannot start")
	for site in [1,2]:
		exercise(host,site)
		if failures: break
		check(host.design==before and host.assignment=="hop" and host.phase=="hangar","Keep design")
	var solo := Session.new()
	solo.debug_shortcuts = true
	solo.command(1,{"op":"rover_lab"})
	check(Driver.travel(solo,Ground.site_at(0)) and Driver.scan(solo,0),"Solo can drive and scan")
	check(solo.command(1,{"op":"tow"})=="","Recover by tow")
	check(solo.flight.s.expedition.samples==[0],"Tow preserves measurements")
	for task: String in Outpost.Plan.KINDS:
		for i in range(3):
			freight(task,i)
			if failures: break
		if failures: break
	print(checks," lab checks: ",failures," failures")
	quit(int(failures>0))
