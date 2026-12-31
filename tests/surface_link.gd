# SPDX-License-Identifier: Apache-2.0
extends "res://tests/rover_link.gd"
## Host and guest each control their own astronaut over the game's TCP
## path. This includes a real disconnect with a tool trigger held down.
const Hiker := Driver.Hiker
const Walk := Hiker.Walk
const Work := Hiker.Tools


func hike_to(point: Vector2) -> void:
	for step in range(220):
		var pos := Walk.position(field(guest).walkers["2"])
		var distance := pos.distance_to(point)
		if distance<0.24 and field(guest).walkers["2"].grounded: break
		guest.send(Hiker.stride((point-pos).normalized()*minf(0.74 if distance>1.45 else 0.43,distance*1.6)))
		exchange(2,0.038)
		if not guest.agreed: return
	guest.send(Hiker.stride(Vector2.ZERO))
	exchange(9,0.048)
	check(Walk.position(field(host).walkers["2"]).distance_to(point)<0.36,"Guest reaches "+str(point))


func field_science() -> void:
	if not board(): return
	host.send({"op":"rover_lab"})
	exchange()
	guest.send({"op":"step_out","seat":1})
	exchange()
	check(field(guest).rover.away==2 and field(host).walkers.keys()==["2"],"Server selects guest's own seat")
	if failures: return
	guest.send({"op":"drive_rover","gas":1,"turn":0,"brake":false})
	exchange()
	check(field(host).rover.gas==0 and "Board" in guest.notice,"No remote driving while on foot")
	var gas := {"op":"drive_rover","gas":0.84,"turn":0,"brake":false}
	guest.send({"op":"hop"})
	for i in range(37):
		host.send(gas)
		exchange(2,0.04)
		if i==6:
			check(not field(guest).walkers["2"].grounded and field(host).rover.speed>0.3,"Hop while Trail drives off")
	check(field(guest).rover.odometer>4.0 and field(host).walkers["2"].grounded,"Stay behind on solid ground")
	hike_to(Walk.PAD_ROCK+Vector2.RIGHT*1.49)
	if failures: return
	var op := {"op":"use_tool","tool":"core","index":3}
	guest.send(op)
	exchange(4,0.037)
	check(field(host).walkers["2"].age>0,"Host sees remote corer")
	var location := Walk.position(field(guest).walkers["2"])
	guest.stop()
	exchange(8,0.061)
	check(field(host).walkers["2"].tool=="" and field(host).cores.is_empty(),"Lost guest cannot keep drilling")
	if not board(): return
	check(Walk.position(field(guest).walkers["2"])==location,"Rejoin in place")
	var before := Rover.position(field(guest).rover)
	gas.gas = 1.0 # Climb the exit slope of the near crater from rest.
	for i in range(25):
		guest.send(op)
		host.send(gas)
		exchange(2,0.04)
		if not field(host).cores.is_empty(): break
	exchange(5,0.04)
	check(guest.agreed and field(guest).cores==[3] and field(host).cores==[3],"Both receive one sealed sample")
	print("Distance during guest core ",Rover.position(field(guest).rover).distance_to(before)," m from ",before," velocity ",field(guest).rover.speed," slope ", field(guest).rover.grade)
	check(Rover.position(field(guest).rover).distance_to(before)>2 and Walk.position(field(guest).walkers["2"])==location,"Simultaneous driving and sampling")
	check(field(guest).cores[0] is int and field(guest).rover.away is int,"Normalised identifiers")
	hike_to(Walk.PAD_ROCK+Vector2(1.48,1.77))
	hike_to(Walk.sensor(3)+Vector2(0,1.34))
	if failures: return
	for i in range(20):
		guest.send({"op":"use_tool","tool":"sensor","index":3})
		exchange(2,0.042)
		if not field(guest).sensors.is_empty(): break
	check(field(guest).sensors==[3] and field(host).sensors==[3],"Both see new station")
	host.send({"op":"hangar"})
	exchange()


func distant_expedition() -> void:
	host.send({"op":"rover_lab"})
	exchange()
	host.send({"op":"step_out"})
	exchange()
	var base := Walk.position(field(host).walkers["1"])
	var drive := {"op":"drive_rover","gas":1.0,"turn":0,"brake":false}
	for i in 840:
		guest.send(drive)
		exchange(2,0.1)
		if not guest.agreed or field(guest).rover.z< -1010.0: break
	check(guest.agreed and field(host).rover.z< -1000.0,"Guest drives a kilometre beyond the home beacon")
	if failures: return
	guest.send({"op":"drive_rover","gas":0,"turn":0,"brake":true})
	exchange(50,0.1)
	guest.send({"op":"step_out"})
	exchange()
	check(field(host).walkers.size()==2,"Remote dismount")
	if failures: return
	var start := Walk.position(field(guest).walkers["2"])
	for i in 40:
		guest.send(Hiker.stride(Vector2.UP,true))
		exchange(2,0.06)
	guest.send(Hiker.stride(Vector2.ZERO))
	exchange(20,0.08)
	var far := Walk.position(field(host).walkers["2"])
	check(far.y<start.y-10 and far.distance_to(base)>1000,"Advance farther on foot")
	check(Walk.position(field(guest).walkers["1"])==base,"Stationary partner stays by Lark")
	guest.stop()
	exchange(8,0.05)
	if not board(): return
	check(Walk.position(field(guest).walkers["2"]).distance_to(far)<0.001,"Reconnect beyond a kilometre")
	check(field(guest).rover.away==3 and Expedition.map_radius(field(guest))>far.length(),"Both seats and the scaled map survive reconnection")
	hike_to(start)
	guest.send({"op":"step_in"})
	exchange()
	check(field(host).rover.away==1,"Guest boards Trail after returning to the field")
	host.send({"op":"hangar"})
	exchange()


func field_build() -> void:
	host.send({"op":"rover_lab","exercise":"builder","site":0})
	exchange(6,0.03)
	var proposal := {"op":"plan_site","kind":"habitat","revision":0,"spec":[8.5,-2.5,-PI/4]}
	guest.send(proposal)
	exchange(5,0.04)
	check(field(host).plan_revision==1 and field(guest).layout.habitat[0]==8.5,"Guest updates the footprint")
	host.send(proposal)
	check("changed" in host.notice,"No stale proposal")
	guest.send({"op":"lower_drum"})
	exchange(7,0.07)
	check(field(host).rover.scoop,"Guest operates the drum")
	for i in 124:
		host.send({"op":"drive_rover","turn":0,"gas":-1,"brake":false})
		exchange(2,0.05)
		if not field(guest).rover.scoop: break
	exchange(14,0.1)
	check(field(guest).rover.hopper==Work.Soil.HOPPER and field(host).regolith.kg==0,"Raw soil belongs to the rover")
	drive(host,Ground.site_at(0)+Vector2(0,1.3))
	guest.send({"op":"tip_hopper"})
	exchange(8,0.06)
	check(field(guest).rover.unload>0 and field(host).regolith.kg==0,"Both see the tipper before the bin fills")
	exchange(26,0.1)
	check(field(guest).regolith.kg==Work.Soil.HOPPER and field(host).rover.hopper==0,"Hopper transferred exactly once")
	if failures: return
	host.send({"op":"step_out"})
	guest.send({"op":"step_out"})
	exchange(8,0.03)
	check(field(guest).rover.away==3 and field(host).walkers.size()==2,"Two on foot")
	hike_to(Work.point(field(guest),"level",1,true))
	if failures: return
	check(Hiker.go(host.authority,1,Work.point(field(host),"level",0,true)),"Host walks to opposite fixture")
	host.sync()
	exchange()
	for i in range(18):
		guest.send({"op":"use_tool","tool":"level","index":1})
		exchange(2,0.041)
		if field(guest).build.stage=="pave": break
	check(field(guest).build.stage=="pave","Site surveyed by one suit")
	var next := proposal.duplicate(true)
	next.revision = field(guest).plan_revision
	guest.send(next)
	exchange()
	check("fixed" in guest.notice,"Host locks a foundation")
	for op: String in ["sinter","lift","lay","driver","take","mount","mount","mount","welder"]:
		if op!="driver":
			hike_to(Work.point(field(guest),op,1,true))
			check(Hiker.go(host.authority,1,Work.point(field(host),op,0,true)),"Host walks to "+op)
			host.sync()
			exchange()
			if failures: return
		if op=="sinter":
			guest.send({"op":"use_tool","tool":"sinter","index":1})
			exchange(5,0.04)
			guest.stop()
			exchange(6,0.06)
			check(field(host).regolith.kg==180 and field(host).build.fired.is_empty(),"A lost trigger leaves raw stock untouched")
			if not board(): return
		for tick in range({"sinter":29,"lift":22,"lay":ceili(Work.SECONDS.lay/0.08)+6,"driver":18,"take":12,"mount":ceili(Work.SECONDS.mount/0.08)+6,"welder":27}[op]):
			guest.send({"op":"use_tool","tool":op,"index":1})
			host.send({"op":"use_tool","tool":op,"index":0})
			exchange(2,0.04)
			if not guest.agreed:
				check(false,"Disconnected during "+op+" tick "+str(tick))
				return
			if tick==8:
				for desk: Link in [host,guest]:
					var both: Dictionary = field(desk).walkers
					check(both["1"].tool==op and both["2"].tool==op and both["1"].index!=both["2"].index,"Both hands at different sockets")
			if field(guest).build.stage=="ready" or (op in ["mount","lay","lift"] and field(host).walkers["1"].tool==""): break
		guest.send({"op":"release_tool"})
		host.send({"op":"release_tool"})
		exchange(7,0.041)
		if not guest.agreed:
			var data: Dictionary = JSON.parse_string(JSON.stringify(host.authority.snapshot()))
			var e: Dictionary = data.vessel.expedition
			print("Tools ",Work.valid(e)," raw ",Work.Soil.valid(e)," field ",Expedition.valid(data.vessel,true)," ",e.build," ",e.walkers)
			check(false,"Disconnected after "+op)
			return
		var stage := "ready" if op=="welder" else "frame"
		if op in ["sinter","lift"]: stage = "pave"
		if op=="lay": stage = "anchor"
		check(field(host).build.stage==stage and field(guest).build.stage==stage,"Both see "+stage)
		if op=="sinter":
			check(field(guest).build.fired.size()==2 and field(host).regolith.kg==60,"A separate batch for each press")
		if op=="lift":
			guest.stop()
			exchange(6,0.06)
			if not board(): return
			check(field(guest).walkers["2"].bundle==1 and field(guest).regolith.kg==60,"Rejoin with blocks still carried")
		if op=="lay":
			check(field(guest).regolith.pads==["habitat"] and field(host).regolith.kg==60,"Footings paid for once")
		if failures: return
	guest.send({"op":"test_kit"})
	exchange(5,0.03)
	check(field(guest).phase=="commission" and field(host).walkers.size()==2,"Start together on foot")
	for tick in range(69):
		host.send(Driver.adjust(field(host),0))
		guest.send(Driver.adjust(field(guest),1))
		exchange(2,0.05)
		if field(host).phase!="commission": break
	exchange()
	check(field(host).modules==["habitat"] and field(guest).project=="grid","Both return to their boots")
	check(field(host).walkers.size()==2 and guest.agreed,"No forced boarding")


func _initialize() -> void:
	var dir := OS.get_temp_dir().path_join("twinwake-grounds-%d"%OS.get_process_id())
	if host.host(0,"127.0.0.1",dir):
		host.authority.debug_shortcuts = true
		host.sync()
		field_science()
		if not failures: distant_expedition()
		if not failures: field_build()
	else: check(false,host.notice)
	guest.stop()
	host.stop()
	print(checks," live moonwalk checks: ",failures," failures")
	quit(int(failures>0))
