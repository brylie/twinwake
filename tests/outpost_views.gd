# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Capture unmodified snapshots of a program earned entirely by flying.
## The last resupply then uses the actual desk and assembly controls.
const Pilot := preload("res://tests/expeditions.gd")
const Ground := Pilot.Ground
const Space := preload("res://game/world/space.gd")
var pilot := FieldPilot.new()


class FieldPilot extends Pilot:
	var moments := {}

	func act(op: String, data: Dictionary={}, seat: int=0) -> void:
		if host and host.assignment in Outpost.JOBS and host.flight:
			if op in ["detach","ascend","deploy_rover","signal","claim_site","sync_base","rejoin","park_rover"]:
				moments[host.assignment+"-"+op] = host.snapshot()
		super(op,data,seat)
		if op=="deploy_rover": moments[host.assignment+"-at-home"] = host.snapshot()

	func operations() -> void:
		var e: Dictionary = f.s.expedition
		var id: String = e.job
		if id=="scout":
			super()
			return
		act("deploy_rover")
		check(Driver.travel(host,Ground.site_at(e.site,e)),"Site arrival")
		moments[id+"-loaded"] = host.snapshot()
		check(Driver.scan(host,e.site,false),"Delivery")
		if e.phase=="commission":
			for i in range(12):
				for seat in range(2): host.command(seat+1,Driver.adjust(e,seat))
				host.advance(0.1)
			moments[id+"-plant"] = host.snapshot()
			check(Driver.configure(host),"Start plant")
		host.advance(4.0)
		moments[id+"-unloaded"] = host.snapshot()
		check(Driver.travel(host,Ground.HOME),"Return drive")
		act("park_rover")


func view_moment(id: String, heading: float, pitch: float, zoom: float, clean: bool=true) -> void:
	var state: Dictionary = pilot.moments[id]
	check(Link.valid_snapshot(state),"Live snapshot "+id)
	if game.view:
		game.remove_child(game.view)
		game.view.queue_free()
		game.view = null
		game.page = ""
	# Passive guest replay has no command channel to the live VAB.
	game.link.seat = 2
	game.link.state = state
	game.change_page()
	await draw_frames(2)
	game.view.clean = clean
	var scene: Space = game.view.scene
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,-pitch)
	scene.zoom = zoom
	await capture(id,4)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	pilot.certify()
	if not pilot.failures: pilot.build_outpost()
	check(not pilot.failures,"Outpost earned in real flights")
	if failures: return
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.link.authority = pilot.host
	game.link.sync()
	game.link.show_campus = true
	game.change_page()
	await capture("completed-campus",6)
	click("network")
	await capture("platform-view",5)
	click("site_feed")
	await capture("site-view",5)
	var feed = game.view.desk.scope
	check(feed.stage.regolith==pilot.host.outpost.regolith and feed.stage.regolith.pads.size()==3,"Tracking reads the recovered local foundations")
	for id: String in feed.stage.regolith.pads:
		var pad = feed.base.construction[id]
		check(pad.local_base and pad.slabs.all(func(s): return s.is_visible_in_tree()),"Twelve fired blocks at "+id)
	click("research")
	await capture("resident-shift")
	click("crop:greens")
	await capture("greens")
	click("run_shift")
	await capture("confirm-shift")
	click("run_shift")
	await capture("harvest")
	check(pilot.host.outpost.days==16,"Desk advanced one shift")
	click("pack:cells")
	await draw_frames()
	var existing := pilot.host.design.duplicate(true)
	click("load_supply")
	await capture("choose-carrier")
	check(pilot.host.design==existing and "ship:stack:pod" in game.view.regions,"Flight planning leaves the shared design intact")
	click("ship:stack:keep")
	await draw_frames()
	click("ship:dispatch")
	await capture("dispatch")
	check(pilot.host.assignment=="sustain" and pilot.host.design.parts==existing.parts and pilot.host.design.lander.get("manifest",{})==Assembly.Cargo.plan("cells"),"Load the selected batteries on the crew's rocket")
	click("kit:lander")
	await capture("freight")
	click("program")
	await capture("completed-map")
	await view_moment("platform-signal",2.5,0.22,1.66,false)
	await view_moment("scout-deploy_rover",1.01,0.167,1.74,false)
	await view_moment("scout-claim_site",0.855,0.446,1.10,false)
	await view_moment("grid-sync_base",-0.45,0.51,0.85,false)
	await view_moment("grid-detach",-0.955,0.2,0.95,false)
	await view_moment("grid-at-home",2.534,0.243,1.17)
	await view_moment("grid-plant",0.183,0.247,0.456,false)
	await view_moment("habitat-loaded",0.627,0.142,0.861)
	await view_moment("habitat-plant",-0.36,0.31,0.477,false)
	await view_moment("crew-unloaded",-0.557,0.188,0.667)
	await view_moment("garden-unloaded",0.154,0.134,0.47)
	await view_moment("garden-plant",0.54,0.28,0.427,false)
	await view_moment("sustain-loaded",-0.332,0.311,0.424)
	await view_moment("sustain-unloaded",0.563,0.146,0.669,false)
	await view_moment("sustain-park_rover",2.585,0.308,1.08)
	check(pilot.host.outpost.days==16,"Read-only views leave stores alone")
	print(shots," outpost views: ",failures," failures")
	quit(int(failures>0))
