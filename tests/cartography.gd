# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Live shader, surface projection, map controls, marker placement and removal.
const Atlas := preload("res://game/ui/surface_atlas.gd")
const Survey := preload("res://game/model/survey.gd")


func tap(position: Vector2) -> void:
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = game.view.get_global_transform() * position
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse,true)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output) == OK, "Create capture directory")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.change_page()
	await draw_frames()
	click("part:6")
	await draw_frames()
	click("paint:Oxide")
	await capture("oxide")
	check(game.link.state.design.parts[5].finish == "Oxide","Tank paint")
	click("kit:mapper")
	await capture("mapper")
	click("launch")
	game.change_page()
	f = game.link.authority.flight
	await draw_frames()
	key(KEY_G)
	await capture("empty-chart",9)
	var atlas: Atlas = game.view.atlas
	check(atlas.visible and Atlas.data and Atlas.data.get_size() == Atlas.RES, "Terrain baked")
	click("atlas:course:60")
	await capture("choose-course")
	check(f.s.course == 60, "Select a survey flight")
	click("atlas:course:0")
	await draw_frames()
	key(KEY_G)
	await draw_frames()
	click("guide:ignite")
	advance(137.0)
	await draw_frames()
	click("guide:stage")
	advance(4)
	await draw_frames()
	key(KEY_N)
	await capture("science")
	click("atlas")
	await capture("first-pass")
	check(atlas.visible and atlas.active and f.survey.coverage > 0.0, "Radar collecting")
	var fuel: Array = f.s.fuel.duplicate()
	for aim: int in [0,1,-1]:
		click("atlas:beam:%d" % aim)
		click("warp:200")
		check(f.rate == 200 and f.s.beam == aim, "Control beam and warp")
		advance((Orbit.metrics(f.s).period + 2.0) / 200.0)
		await draw_frames()
		click("warp:1")
		await capture("beam-%d" % aim)
	click("atlas:world")
	await capture("world")
	var sites := {}
	var regions := {}
	for y in range(-100,101):
		for x in range(-600,600):
			var p := Vector2(x*0.005,y*0.005)
			if not Survey.known(f.survey.mask,Survey.cell(p)):
				continue
			var sample := Atlas.reading(p)
			regions[sample.name] = regions.get(sample.name,0) + 1
			if sample.name in ["Coral reef","Grassland","Highlands","Desert"] and (not sample.name in sites or absf(sites[sample.name].x - 0.12) > absf(p.x - 0.12)):
				sites[sample.name] = p
	print("Survey raster ", regions," sites ",sites)
	check(sites.size() == 4 and regions.size() >= 9, "Biome and bathymetry channels")
	for nameplate: String in ["Grassland","Highlands","Coral reef"]:
		var here: Vector2 = sites[nameplate]
		atlas.center = here
		atlas.zoom = 6.0
		await draw_frames()
		var pointer := atlas.project(here)
		check(atlas.unproject(pointer).distance_to(here) < 0.00001,"Projection inverse")
		var before := f.survey.pins.size()
		tap(pointer)
		await draw_frames()
		check(f.survey.pins.size() == before + 1, "Mark " + nameplate)
	click("atlas:world")
	await capture("radar")
	var last: int = f.survey.pins.back().id
	click("atlas:site:%d" % last)
	await capture("site")
	check(atlas.target == last and atlas.zoom > 3.0,"Revisit site")
	click("atlas:remove")
	await draw_frames()
	check(f.survey.pins.size() == 2, "Remove site")
	key(KEY_F)
	await draw_frames()
	check(atlas.follow and fuel == f.s.fuel, "Follow while coasting")
	key(KEY_ESCAPE)
	await draw_frames()
	check(not atlas.visible and game.view.drawer == "", "Exit chart")
	for course: int in [30,60,-60,-30,90]:
		await new_route(course)
	check(f.survey.coverage > 0.999999 and f.survey.pins.size() == 2, "All cells, retained pins")
	await maneuver("align")
	check(Orbit.metrics(f.s).inclination < 0.001, "Match Oru’s plane after polar survey")
	await maneuver("transfer")
	warp_to_guard()
	advance(7.0)
	await draw_frames()
	await maneuver("capture")
	check(game.view.progress == 4 and game.link.state.has_record, "Oru after surveying both poles")
	await inbound()
	print("Polar survey recovery at %.3f m/s" % f.s.recovery.speed)
	game.queue_free()
	await draw_frames(4)
	print(shots, " live cartography views: ", failures, " failures")
	quit(1 if failures else 0)


func new_route(course: int) -> void:
	key(KEY_ESCAPE)
	await draw_frames()
	click("hangar")
	click("hangar")
	game.change_page()
	await draw_frames()
	click("launch")
	game.change_page()
	f = game.link.authority.flight
	await draw_frames()
	key(KEY_G)
	await draw_frames()
	click("atlas:course:%d" % course)
	if course == 30:
		await capture("next-course")
	key(KEY_G)
	await draw_frames()
	click("guide:ignite")
	advance(140.0)
	await draw_frames()
	click("guide:stage")
	advance(4)
	await draw_frames()
	key(KEY_G)
	await draw_frames()
	click("atlas:world")
	await draw_frames()
	for aim: int in [0,1,-1]:
		click("atlas:beam:%d" % aim)
		click("warp:200")
		advance((Orbit.metrics(f.s).period + 5.0) / 200.0)
		await draw_frames()
		click("warp:1")
		await draw_frames()
	await capture("survey-%d" % course)
	key(KEY_G)
	await draw_frames()
