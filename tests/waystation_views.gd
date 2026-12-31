# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Render stations, on-site equipment and both command roles from
## snapshots of real launches through the shared session command path.
const Pilot := preload("res://tests/freight_pilot.gd")
const Cargo := Assembly.Cargo
var pilot := Pilot.new()


func observe(id: String, seat: int=2, dt: float=0.0, action: String="", tag: String="") -> void:
	var state: Dictionary = pilot.moments[id].duplicate(true)
	if dt>0:
		var step := Flight.new(state.design)
		step.s = state.vessel
		step.debris.pieces = state.get("detached",{})
		step.events = state.events
		step.advance(dt)
		state.vessel = step.s
	check(Link.valid_snapshot(state),"valid "+id)
	if game.view:
		game.remove_child(game.view)
		game.view.queue_free()
		game.view = null
		game.page = ""
	game.link.seat = seat
	# Field controls send an initial brake command even in a passive
	# replay. Give those inputs their own host, isolated from the pilot.
	var replay := Pilot.Session.new()
	for field: String in ["phase","assignment","design","crew","pilot","outpost","records","research","guided"]:
		replay.set(field,state[field])
	replay.program_moon = pilot.host.program_moon.duplicate(true)
	replay.scored = state.vessel.recovery.phase=="splash"
	replay.flight = Flight.new(state.design)
	replay.flight.s = state.vessel
	replay.flight.debris.pieces = state.get("detached",{})
	replay.flight.events = state.events
	game.link.authority = replay
	game.link.notice = ""
	game.link.state = state
	game.change_page()
	await draw_frames(4)
	await capture(id if tag=="" else tag,5)
	if action!="": check(game.view.regions.has("guide:"+action),"guide action "+action+" at "+id)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	pilot.resume_program()
	pilot.recording = true
	var p := Cargo.plan("loft","fuel")
	for line: Dictionary in p.slots: line.route = "store"
	pilot.fly("depot",p)
	check(not pilot.failures,"depot")
	if failures: return
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	pilot.act("hangar")
	game.link.authority = pilot.host
	game.link.sync()
	game.link.show_campus = true
	game.change_page()
	await draw_frames(8)
	click("network")
	await capture("orbital-stock",6)
	key(KEY_J)
	await draw_frames()
	click("ship:stores")
	await capture("inventory")
	await observe("arrival",2,0.0,"meet_waystation")
	await observe("phase-plan",1,0.0,"arm")
	await observe("match-plan",1,0.0,"arm")
	await observe("hold")
	await observe("aligned",1,0.0,"final")
	await observe("locked",2,0.0,"transfer_pallet")
	await observe("rail-loft",2,Cargo.TRANSFER*0.46)
	await observe("rail-fuel",2,Cargo.TRANSFER*0.52)
	await observe("sent-fuel",1,0.0,"depart")
	await observe("unused-lark",1,0.72)
	var scene = game.view.scene
	check(is_instance_valid(scene.forward_debris) and scene.forward_debris.lander.visible,"orbital deliveries leave the intact Lark stage behind")
	check(scene.debris.position.dot(scene.forward_debris.position)<0,"capsule separates from both ends of the stack")
	p = Cargo.plan("shell","bench")
	pilot.fly("annex",p)
	check(not pilot.failures,"two components in one flight")
	if failures: return
	await observe("landed",2,0.0,"deploy_rover")
	await observe("start-shell",1)
	await observe("home-shell",1)
	await observe("start-bench",1)
	await observe("test-annex",1,2.5)
	await observe("recovered",1)
	pilot.act("hangar")
	pilot.act("shift",{"crop":"greens","revision":pilot.host.outpost.revision})
	p = Cargo.plan("fuel","mixed",2)
	p.slots[0].route = "fetch"
	pilot.fly("returns",p)
	check(not pilot.failures,"fetch, land and return")
	if failures: return
	await observe("sent-fuel",1,0.0,"depart")
	await observe("start-fuel",1)
	await observe("collect",2)
	await observe("cases",1)
	await observe("service",1,0.0,"ascend")
	await observe("recovered",1)
	key(KEY_P)
	await capture("results")
	pilot.act("hangar")
	game.link.seat = 1
	game.link.authority = pilot.host
	game.link.sync()
	game.link.show_campus = true
	game.change_page()
	await draw_frames(8)
	click("network")
	await draw_frames(5)
	click("site_feed")
	await capture("outpost-lab",6)
	key(KEY_J)
	await draw_frames()
	click("ship:stores")
	await capture("site-stores")
	await stop_renderer()
	print(shots," station views: ",failures," failures")
	quit(int(failures>0))
