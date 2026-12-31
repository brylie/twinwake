# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Pilot := preload("res://tests/expeditions.gd")
const FreightPilot := preload("res://tests/freight_pilot.gd")
const FreightPlan := preload("res://game/model/freight_plan.gd")


class SurveyPilot extends Pilot:
	func prepare(id: String) -> void:
		if id=="grid":
			var desk := Session.new(folder)
			# Branch at the actual Waystation recovery. Fly the first two
			# construction jobs separately here and together on the copy.
			var branch := Archive.new(folder+"-heavy")
			check(branch.write(Archive.PROGRAM,desk.archive.read(Archive.PROGRAM))=="","Save pre-construction fork")
			desk.join()
			check(desk.outpost.cores==[0,2] and desk.outpost.sensors==[2],"Samples and station survive two recoveries")
			var cmd := {"op":"plan_site","kind":"habitat","spec":[8.5,-2.5,-PI/4],"revision":desk.outpost.revision}
			check(desk.command(2,cmd)=="","Plan the next habitat on the guest desk")
			check(desk.command(1,cmd)!="","Stale campus plan refused")
			check(Session.new(folder).outpost.layout.habitat[0]==8.5,"Plan persisted to the host")
		super(id)
		if id in ["grid","habitat","garden","sustain","crew"]:
			check(f.s.expedition.layout.habitat[0]==8.5 and f.s.expedition.sensors==[2],"Next launch carries layout and instruments")

	func operations() -> void:
		var e: Dictionary = f.s.expedition
		if e.job!="scout":
			super()
			if e.job in Driver.Commission.JOBS:
				var work_log := f.events.map(func(ev: Dictionary): return ev.id).filter(func(id: String): return id in ["kit","foundation","anchors","seams","built","delivery"])
				check(work_log==["kit","foundation","anchors","seams","built","delivery"],"Assembly milestones in order")
				var events := f.events.map(func(ev: Dictionary): return ev.id)
				check(events.count("sinter")==2 and events.count("survey_pad")==1,"One survey and exactly two charges per ground project")
				check(events.count("regolith")==int(e.job!="garden"),"Greenhouse uses stored soil without another cut")
			return
		var hiker := Driver.Hiker
		act("deploy_rover",{},2)
		for i: int in [0,2]:
			check(Driver.travel(host,Ground.site_at(i,e)),"Rover reaches field site")
			act("step_out",{},2)
			var point := hiker.Walk.rock(i,e)
			check(hiker.go(host,2,point+Vector2.RIGHT*1.52),"Guest approaches the outcrop")
			check(hiker.work(host,2,"core",i),"Hand core counts as survey")
			check(i in e.samples and i in e.cores,"Light, ice and geology logged")
			if i==2:
				check(hiker.go(host,2,hiker.Walk.sensor(2,e)+Vector2(0,1.21)),"Walk to sensor pad")
				check(hiker.work(host,2,"sensor",2),"Start the instrument")
			check(hiker.board(host,2),"Board for next leg")
			if failures: return
		check(f.events.filter(func(ev: Dictionary): return ev.id=="core").size()==2,"Each core in the flight log")
		check(f.events.any(func(ev: Dictionary): return ev.id=="sensor"),"Station recorded in the flight log")
		act("claim_site",{},2)
		act("plan_site",{"kind":"grid","spec":[-7.5,-1.5,PI/6],"revision":e.plan_revision},2)
		check(host.outpost.cores.is_empty() and host.outpost.layout.grid[0]!=-7.5,"New field work is pending")
		check(Driver.travel(host,Ground.HOME),"Return to Lark")
		act("park_rover")


func _initialize() -> void:
	var pilot := SurveyPilot.new()
	pilot.certify()
	if not pilot.failures:
		# Finish the terminal before surveying. The other branch below
		# flies the rover first and combines loads on a heavy rocket.
		var before := Pilot.new()
		var branch := Pilot.Archive.new(before.folder)
		pilot.check(branch.write(Pilot.Archive.PROGRAM,pilot.host.archive.read(Pilot.Archive.PROGRAM))=="","Fork after first Oru landing")
		before.reach_oru("platform")
		if not before.failures:
			before.satellite_flight("platform")
			before.come_home("platform")
		if not pilot.failures and not before.failures:
			var supply := FreightPilot.new()
			supply.folder = before.folder
			for id: String in ["depot","truss","pier"]:
				var live := Pilot.Session.new(before.folder, false, true)
				var desk := FreightPlan.new()
				desk.start(live.snapshot(),id)
				supply.check(desk.project==id and desk.stack=="keep" and not FreightPilot.Cargo.wide(desk.plan),"Plan a single rack on the recovered vehicle for "+id)
				supply.check(live.outpost.site<0 and not Pilot.Program.available("heavy",live.records),"no survey or XL yet")
				supply.fly(id,desk.plan)
				if supply.failures: break
				supply.check(id in supply.host.records and not Pilot.Program.available("ferry",supply.host.records),"only the orbital branch advances")
			pilot.count += supply.count
			pilot.failures += supply.failures
		if not pilot.failures and not before.failures:
			before.reach_oru("scout")
			if not before.failures: before.landing(before.operations)
			if not before.failures: before.come_home("scout")
			var joined := Pilot.Session.new(before.folder)
			before.check(joined.outpost.freight.pier and Pilot.Program.available("ferry",joined.records),"survey joins the station route")
			before.check("heavy" not in joined.records and "courier" not in joined.records,"no credit for heavy lift or lab deliveries")
		pilot.count += before.count
		pilot.failures += before.failures
	if not pilot.failures: pilot.build_outpost()
	if not pilot.failures:
		var done := Pilot.Session.new(pilot.folder)
		pilot.check(done.outpost.layout.grid[0]==-7.5 and done.outpost.layout.habitat[0]==8.5 and done.outpost.sensors==[2],"All launches preserve custom foundations")
		pilot.check(done.command(1,{"op":"plan_site","kind":"grid","spec":[-6.5,-1.5,0.0],"revision":done.outpost.revision})!="","A finished station no longer moves")
	if not pilot.failures:
		var freight := FreightPilot.new()
		freight.folder = pilot.folder+"-heavy"
		freight.fly("heavy",FreightPilot.Cargo.plan("grid","habitat"))
		if not freight.failures:
			var loaded := Pilot.Session.new(freight.folder)
			freight.check(loaded.outpost.grid and loaded.outpost.habitat and loaded.outpost.freight.flights==1,"Power and habitat in one return")
			freight.check("heavy" in loaded.records and "habitat" in loaded.records and "grid" in loaded.records,"Earn all three milestones")
			freight.check(Pilot.Program.available("crew",loaded.records) and Pilot.Program.available("fuel",loaded.records),"Residents and fuel available")
		pilot.count += freight.count
		pilot.failures += freight.failures
	print(pilot.count," mission series checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
