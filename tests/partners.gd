# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Play through Close the orbit from an empty ledger through real clicks, with the guest
## taking over as pilot after Edge of space. Keep native controls and TCP in the loop.
var second := Link.new()
var pilot := 1
var engineer := 2


func exchange() -> void:
	for _i in range(8):
		second.tick(0)
		game.link.tick(0)
		OS.delay_msec(2)


func seat(who: int) -> void:
	game.link.sync()
	exchange()
	game.change_page()
	game.view.link = game.link if who==1 else second
	if game.page=="flight":
		game.view.scene.local_seat = str(who)
	await draw_frames(3)
	check(second.agreed and second.state.phase==game.page and second.state.pilot==game.link.state.pilot,"Current seat and shared clock")
	if game.page=="flight":
		check(absf(second.state.vessel.time-game.link.state.vessel.time)<0.00001,"Training clocks agree")


func press(who: int, id: String) -> void:
	if failures: return
	await seat(who)
	click(id)
	exchange()
	game.change_page()
	await draw_frames(2)


func buy(nodes: Array) -> void:
	await press(1,"bench:tech")
	for node: String in Flight.Program.Technology.missing(nodes,game.link.state.research):
		await press(1,"bench:node:"+node)
		await press(1,"bench:research:"+node)
		await press(1,"bench:research:"+node)
		check(node in second.state.research,"Crew shares the purchase of "+node)
	await press(1,"bench:close")


func select(id: String) -> void:
	await seat(1)
	check(game.view.browsing and game.view.lessons.selected==id,"Next flight "+id)
	if id=="edge":
		check("keep_rocket" not in game.view.regions and "bench:tech:shield" in game.view.regions,"Both players review missing equipment")
		await buy(["shield","guidance"])
	if id=="orbit": await buy(["heron","decoupler","wide"])
	await press(1,"keep_rocket" if id=="edge" else "prepare")
	check(game.link.state.assignment==id and second.state.assignment==id,"Shared assignment")
	if id != "edge":
		check(second.state.design.parts.size()==1 and second.state.design.parts[0].kind=="command","Both seats start from the same pod")
		await press(pilot,"add:nose")
		await press(pilot,"socket:0")
		await press(engineer,"add:tank")
		await press(engineer,"socket:2")
		check(second.state.locks.size()==2, "Two builders hold their own new parts")
		await press(engineer,"release")
		await press(pilot,"release")
		if id!="hop":
			await press(pilot,"add:engine")
			await press(pilot,"socket:3")
			await press(engineer,"kit:chute")
			await press(engineer,"kit:shield")
			await press(engineer,"release")
			await press(pilot,"release")
	if id=="hop":
		await press(engineer,"bench:tech")
		await press(engineer,"bench:node:sensors")
		await press(engineer,"bench:research:sensors")
		check(game.link.state.proposal=="sensors" and second.state.research.is_empty(),"Suggestion without spending")
		await seat(1)
		await capture("suggest")
		await press(1,"bench:research:sensors")
		await press(1,"bench:research:sensors")
		check(second.state.research==["sensors"] and second.state.proposal=="","Host approves science before the first flight")
		await press(1,"bench:close")
		await press(pilot,"fit_motor:swift")
		await press(engineer,"kit:chute")
		await press(engineer,"kit:gravity")
		await press(engineer,"kit:light")
		await press(engineer,"part:"+str(second.state.design.parts[2].id))
		await press(engineer,"fuel:25")
		await press(engineer,"bench:range")
		await press(engineer,"bench:mark")
		await press(engineer,"bench:close")
		check(game.link.state.timing.seconds==13,"Engineer shares a cue from the test range")
		if not second.state.locks.is_empty() and 2 in second.state.locks.values(): await press(2,"release")
		await press(1,"program")
		await press(1,"free_flight")
		check(second.state.assignment=="" and second.state.timing.is_empty(),"Both seats set the program aside")
		await press(1,"program")
		await press(1,"return_program")
		check(second.state.assignment=="hop" and second.state.timing.get("seconds")==13 and second.state.timing.revision==second.state.design.revision,"Both seats recover the planned cutoff")
		check(second.state.design.parts[2].fill==25 and Assembly.kit(second.state.design,"radial").is_empty(),"Keep the crew’s tank and equipment")
	elif id=="edge":
		await press(engineer,"kit:shield")
		await seat(pilot)
		check("launch" in game.view.regions,"Crew may test an underfuelled rocket")
		await press(engineer,"part:"+str(second.state.design.parts[2].id))
		await press(engineer,"fuel:30")
		for _i in range(6):
			await press(engineer,"plus:length")
		await capture("engineer-tank")
		await press(engineer,"release")
	elif id=="arc":
		await press(engineer,"kit:gravity")
		await press(engineer,"release")
		await press(pilot,"pass")
		pilot = 2
		engineer = 1
		check(second.state.pilot==pilot,"Guest takes over in the workshop")
	elif id=="orbit":
		for kind: String in ["decoupler","tank","engine"]:
			var slot: int = second.state.design.parts.size()
			await press(pilot,"add:"+kind)
			await press(pilot,"socket:"+str(slot))
			await press(pilot,"release")
		await press(engineer,"part:"+str(second.state.design.parts[5].id))
		for i in 14: await press(engineer,"plus:length")
		for i in 4: await press(engineer,"plus:diameter")
		await press(engineer,"release")
		await press(pilot,"fit")
		await capture("two-stage-build")
	if id in ["edge","arc"]: await press(pilot,"guidance")
	await press(pilot,"launch")
	f = game.link.authority.flight
	if f==null:
		check(false,"Flight created")
		return
	await seat(engineer)
	check("guide:ignite" not in game.view.regions,"Only pilot can ignite")
	await capture(id+"-engineer-pad")
	await press(pilot,"guide:ignite")
	check(f.s.mode=="spool","Pilot started engine")
	if id=="hop":
		game.link.authority.advance(Flight.Vehicle.HOLD+12.1)
		await seat(engineer)
		await capture("engineer-call")
		await press(engineer,"guide:call_cut")
		await seat(pilot)
		check(f.s.throttle>0 and Flight.cutoff_called(f.s,f.events),"Engineer advises without cutting power")
		await capture("pilot-respond")
		game.link.authority.advance(0.9)
		key(KEY_X)
		await seat(engineer)
		check(second.state.vessel.throttle==0 and not second.state.vessel.guided,"Pilot cuts by keyboard")
		check(second.state.profile.size()==f.climb_log.size() and f.climb_log.size()>20,"Engineer receives the measured climb from liftoff")
		for i in range(f.climb_log.size()):
			check(second.state.profile[i]==f.climb_log[i],"Shared altitude at %.1f s"%(0.5*i))
		key(KEY_M)
		await draw_frames(4)
		check(game.view.chart.profile and game.view.chart.trace.history.size()>=second.state.profile.size(),"Engineer can check the profile while pilot flies")
		key(KEY_M)
		game.link.authority.advance(6.0)
		await science(id)


func science(id: String) -> void:
	check(game.link.authority.command(pilot,{"op":"sample"})!="","Only the engineer logs the coast")
	await press(engineer,"guide:science")
	await press(engineer,"sample")
	game.link.authority.advance(3.0)
	await seat(engineer)
	await capture(id+"-science")
	var sample: Dictionary = second.state.vessel.science.get(Orbit.HOME,{})
	var source: Dictionary = f.s.science.get(Orbit.HOME,{})
	check(sample.get("body")==Orbit.HOME and sample.get("gravity",5)<4 and sample.get("altitude",0)>=500,"Coast reading")
	check(sample.size()==source.size(),"Same sensors on both seats")
	for key: String in source:
		if key!="body": check(absf(sample.get(key,-50)-source[key])<1e-8,"Shared coast reading "+key)
	if id=="hop": check(sample.get("flux",0)>0,"Measure sunlight on a first flight")
	if id=="arc": check("coast_survey" in Flight.Program.marks(f.events,f.s),"Above-air survey")
	await press(engineer,"close")


func until_release() -> void:
	for _i in range(850):
		if Flight.Recovery.can_release(f.s) or f.s.impacted: break
		game.link.authority.advance(0.25)
	await seat(engineer)
	check("guide:release_pod" not in game.view.regions and Flight.Recovery.can_release(f.s),"Pilot times release")
	await press(pilot,"guide:release_pod")
	check(Flight.Recovery.capsule(f.s),"Capsule separated")


func chutes(id: String) -> void:
	for chute: String in ["drogue","mains"]:
		for _j in range(1000):
			if Flight.Recovery.can_deploy(f.s) or f.s.impacted: break
			game.link.authority.advance(0.2)
		await seat(pilot)
		check("guide:deploy" not in game.view.regions and not f.s.recovery.auto,"Engineer deploys "+chute)
		await seat(engineer)
		await capture(id+"-deploy-"+chute)
		await press(engineer,"guide:deploy")
		check(f.s.recovery.phase==chute,"Engineer deployed "+chute)
		if id=="hop" and chute=="drogue":
			game.link.authority.advance(5.3)
			await seat(engineer)
			var key := str(f.s.stage)+"service"
			check(key in second.state.get("detached",{}),"Both seats still see the service section")
			check(absf(second.state.detached[key].x-f.debris.pieces[key].x)<0.00001,"The host supplies the same trajectory to both seats")
			var invalid := second.state.duplicate(true)
			invalid.detached[key].stage = invalid.stages.size()
			check(not Link.valid_snapshot(invalid),"Reject a release from an unknown stage")
			var late := preload("res://game/ui/flight_profile.gd").new()
			late.observe(second.state)
			check(late.history.size()>f.climb_log.size() and late.history[-1].y<late.highest.y,"A fresh chart includes the measured descent")
			invalid = second.state.duplicate(true)
			invalid.profile.append(0)
			check(not Link.valid_snapshot(invalid),"Reject measurements before they happen")


func classroom() -> void:
	for _i in range(560):
		if f.s.ascent=="coast": break
		game.link.authority.advance(0.2)
	await seat(pilot)
	check("guide:queue" not in game.view.regions,"Pilot does not program insertion")
	await press(engineer,"guide:queue")
	check(f.s.training.insert,"Engineer authorizes circularization")
	advance(137-f.s.time)
	await press(pilot,"guide:stage")
	advance(3.0)
	await press(pilot,"guide:retrograde")
	await press(engineer,"guide:entry_lab")
	for _i in range(4):
		await press(engineer,"trial:-5")
		advance(1.2)
	await capture("host-entry-chart")
	await press(engineer,"guide:deorbit")
	check(not f.s.plan.is_empty() and absf(f.s.plan.dv-20.0)<0.0001,"Host engineer sends 20 m/s")
	await seat(pilot)
	await capture("guest-entry-review")
	await press(pilot,"guide:arm")
	check(f.s.plan.armed,"Guest pilot armed it")
	advance(5.5)
	await press(engineer,"warp:200")
	check(f.rate==1,"Waiting for pilot vote")
	await press(pilot,"warp:200")
	check(f.rate==200,"Both agreed")
	advance(10)
	check(f.rate==1 and f.s.plan.is_empty(),"Clock protected actual burn")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work,false,true),"Program host on loopback")
	second.join("127.0.0.1",game.link.server.get_local_port())
	game.link.show_program = true
	for id: String in ["hop","edge","arc","orbit"]:
		await select(id)
		if failures: return
		if id=="arc":
			for _i in range(160):
				if Orbit.metrics(f.s).alt>230: break
				game.link.authority.advance(0.25)
			await press(pilot,"guide:tip")
			check(f.s.training.turn,"Guest commands turn")
			for _i in range(600):
				if f.s.throttle==0 and Orbit.metrics(f.s).alt>Orbit.AIR: break
				game.link.authority.advance(0.25)
			await science(id)
		if id=="orbit": await classroom()
		if failures: return
		await until_release()
		if id!="orbit": await chutes(id)
		for _i in range(900):
			if f.s.impacted or f.s.recovery.phase=="splash": break
			game.link.authority.advance(1.0)
		await seat(engineer)
		print(id," at T+",f.s.time,"  ",f.s.recovery.phase,"  missing ",Flight.Program.remaining(f.s,f.events))
		check(id in second.state.records and id in game.link.state.records and Flight.Program.passed(f.s,f.events),"Shared result "+id)
		if id=="arc": check(Flight.Program.Technology.achieved("survey",second.state.records),"Extra point after recovery")
		if failures: return
		await press(1,"guide:debrief")
		await capture(id+"-report")
		if id=="hop":
			await press(1,"review_tech")
			await capture("review")
			check(game.view.bench.page=="tech" and game.view.lessons.selected=="edge","Review the crew budget above the next briefing")
			await press(1,"bench:close")
		else: await press(1,"flight_program")
	await seat(1)
	await capture("three-branches")
	check(second.state.records.size()==4 and game.view.browsing,"First branches unlocked")
	second.stop()
	game.queue_free()
	await draw_frames(4)
	print(shots," two-seat lesson views: ",failures," failures")
	quit(1 if failures else 0)
