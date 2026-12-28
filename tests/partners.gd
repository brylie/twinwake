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


func select(id: String) -> void:
	await seat(1)
	check(game.view.browsing and game.view.lessons.selected==id,"Next flight "+id)
	await press(1,"prepare")
	check(game.link.state.assignment==id and second.state.assignment==id,"Shared assignment")
	if id=="hop":
		await press(engineer,"kit:chute")
	elif id=="edge":
		await press(engineer,"kit:shield")
		await seat(pilot)
		check("launch" not in game.view.regions,"Pilot needs the longer tank")
		await press(engineer,"part:"+str(second.state.design.parts[2].id))
		for _i in range(6):
			await press(engineer,"plus:length")
		await capture("engineer-tank")
		await press(engineer,"release")
	elif id=="arc":
		await press(pilot,"pass")
		pilot = 2
		engineer = 1
		check(second.state.pilot==pilot,"Guest takes over in the workshop")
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
	check(game.link.host(0,"127.0.0.1",work),"Host on loopback")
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
		if failures: return
		await press(1,"guide:debrief")
		await capture(id+"-report")
		await press(1,"flight_program")
	await seat(1)
	await capture("three-branches")
	check(second.state.records.size()==4 and game.view.browsing,"First branches unlocked")
	second.stop()
	game.queue_free()
	await draw_frames(4)
	print(shots," two-seat lesson views: ",failures," failures")
	quit(1 if failures else 0)
