# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
const CourseTest := preload("res://tests/landing_course.gd")
const Moon := Link.Session.Moon
const Driver := preload("res://tests/driver.gd")


func check_surface_swap() -> void:
	# Keep the renderer alive while feeding it a different actual fix.
	# The existing model must not be used by the new field's physics.
	var scene = game.view.scene
	var ops = scene.operations
	var first = ops.site
	var old_rover = ops.rover
	var vessel := f.s.duplicate(true)
	var point := Moon.Course.fix(-48.0,12.0)
	vessel.oru.target = {}
	vessel.oru.landed = point
	vessel.expedition.region = Moon.region(vessel.oru.seed,point)
	var region: Dictionary = vessel.expedition.region
	ops.update_ship(vessel,scene.craft,Orbit.horizon(vessel),vessel.time,1)
	check(ops.site!=first and first.is_queued_for_deletion(),"New field retires preloaded terrain")
	check(ops.site.ground.stations==Driver.Ground.new(region).stations,"Renderer uses actual landing region")
	check(ops.rover!=old_rover and ops.rover.get_parent()==ops.site and ops.camp.get_parent()==ops.site and ops.tracks.get_parent()==ops.site,"No rover or structures reference retired terrain")
	var next = ops.site
	vessel.oru.landed = point.duplicate()
	ops.update_ship(vessel,scene.craft,Orbit.horizon(vessel),vessel.time,1)
	check(ops.site==next,"New snapshot of the same field preserves the terrain")


func check_additional_assay() -> void:
	# Make the newest visit the home beacon. Only a later, extra reading
	# warrants its own survey page, separate from the live outpost feed.
	var c = game.view
	var saved: Dictionary = game.link.state
	game.link.state = saved.duplicate(true)
	var state: Dictionary = game.link.state
	var logged: Dictionary = state.moon.places.back()
	state.assignment = "scout"
	state.outpost = Link.Session.Outpost.initial()
	state.outpost.site = 0
	state.outpost.samples = [0,1]
	state.outpost.region = Moon.region(state.moon.seed,logged.point)
	logged.mask = 3
	c.desk.landing_log(c)
	check(c.desk.log_entries.size()==2,"Home visit without extra assays appears once")
	logged.mask = 7
	c.desk.landing_log(c)
	check(c.desk.log_entries.size()==3 and c.desk.log_entries[0].is_empty(),"Keep an extra reading without duplicating inventory")
	c.desk.show_visit(c,1)
	c.desk.inspect_sample(c,2)
	check(c.desk.survey_view.inspection==2 and state.outpost.samples==[0,1],"Inspect new survey data without committing a beacon")
	game.link.state = saved
	c.desk.landing_log(c)
	c.desk.show_visit(c)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up photos")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host on loopback")
	var host := game.link.authority
	host.free_moon.seed = 159373
	host.design = Flight.Program.blueprint("scout",1)
	game.link.send({"op":"launch","guided":true,"revision":host.design.revision})
	f = host.flight
	CourseTest.position(f)
	Flight.Objectives.record(f.events,f.s,"launch","Departed Ardin")
	game.link.sync()
	game.change_page()
	await draw_frames(6)
	check("landing" in game.view.regions,"Show the destination picker in lunar orbit")
	click("landing")
	await capture("charted-orbit")
	var picker = game.view.landing_chart
	CourseTest.position(f,0.0,25900.0)
	game.link.sync()
	await draw_frames()
	click_at(picker.plot.position+Vector2(picker.plot.size.x*0.5,0))
	await capture("polar-margin")
	check(Flight.Lander.margin(f.s,picker.pin)<0,"A risky course stays selectable")
	CourseTest.position(f)
	game.link.sync()
	await draw_frames()
	click_at(picker.plot.position+picker.plot.size*Vector2(0.348,0.204))
	await draw_frames()
	var point: Dictionary = picker.pin
	check(not point.is_empty() and f.s.oru.target.is_empty() and host.moon_chart().places.is_empty(),"A pin is local and earns no discovery")
	key(KEY_DOWN)
	await capture("choose-landing")
	check(picker.pin.lat<point.lat,"Nudge a pin with the keyboard")
	click("landing:set")
	await draw_frames()
	check(f.s.oru.target==picker.pin and game.view.drawer=="","Set shared landing course")
	key(KEY_G)
	await draw_frames()
	click("landing:direct")
	check(f.s.oru.target.is_empty(),"A crew can clear the course")
	key(KEY_G)
	await draw_frames()
	click_at(picker.plot.position+picker.plot.size*Vector2(0.73,0.284))
	await draw_frames()
	key(KEY_ENTER)
	await draw_frames()
	check(not f.s.oru.target.is_empty(),"Enter accepts a selected point")
	key(KEY_SPACE)
	advance(0.4)
	game.link.send({"op":"gear"})
	advance(12.0)
	await capture("plane-crossing")
	check(host.free_moon.places.is_empty() and not game.view.scene.operations.site,"No surface preview during the plane change")
	for i in 650:
		if f.s.impacted or f.s.lander.phase=="surface": break
		if f.s.lander.phase in Flight.Lander.Course.OUTBOUND and f.restriction()=="" and f.rate==1:
			game.link.send({"op":"warp","rate":200})
		advance(1.0)
	check(f.s.lander.phase=="surface" and host.free_moon.places.size()==1,"Land to log a discovery")
	await capture("new-discovery",12)
	key(KEY_O)
	await capture("touchdown-margin",4)
	check(game.view.drawer=="ops" and Flight.Lander.surface_margin(f.s)>0.0,"show the return budget and measured slope after touchdown")
	key(KEY_O)
	await draw_frames()
	game.link.send({"op":"sample_rock"})
	advance(3.0)
	game.link.send({"op":"deploy_rover"})
	advance(0.25)
	await capture("landing-field",6)
	var e: Dictionary = f.s.expedition
	check(game.view.scene.operations.site.ground.stations==f.field.ground.stations,"Shared generated ground")
	check_surface_swap()
	await draw_frames(4)
	check(game.view.field.mapped_ground==game.view.scene.operations.site.ground and game.view.field.mapped_ground.stations==f.field.ground.stations,"Reset the cached field chart with the terrain")
	key(KEY_M)
	await capture("signals")
	key(KEY_M)
	check(Driver.travel(host,Driver.Ground.site_at(0,e)) and Driver.scan(host,0),"Drive to the first signal and survey")
	advance(0.2)
	key(KEY_M)
	await capture("first-assay",5)
	check(e.samples==[0] and host.free_moon.places[0].mask==1,"Log only the measured deposit")
	click("field:finish_survey")
	await draw_frames()
	check(e.phase=="survey","Unclaimed return requires confirmation")
	click("field:finish_survey")
	await draw_frames()
	check(e.phase=="return" and e.chosen==-1,"Survey only leaves the field unclaimed")
	key(KEY_M)
	await capture("survey-home",4)
	check(game.view.field.section.get("destination")==-1 and e.site==-1,"Unclaimed route points back to Lark")
	key(KEY_M)
	game.link.send({"op":"hangar"})
	game.change_page()
	await draw_frames()
	click("campus")
	await draw_frames()
	click("network")
	await draw_frames()
	# The oldest landing has no assays. Confirm the crew can browse
	# that entry without borrowing the sample from the current one.
	host.free_moon.places.push_front({"point":Moon.Course.fix(-48.0,12.0),"mask":0})
	game.link.sync()
	await draw_frames()
	click("site_feed")
	await capture("return-to-field",6)
	check(game.view.desk.scope.soil.ground.stations==f.field.ground.stations,"Tracking revisits the same field")
	check(game.view.desk.survey_view.inspection==0,"Only the first reading is visible")
	game.view.press("assay:2")
	check(game.view.desk.survey_view.inspection==0,"Must have measured a signal to inspect its data")
	click("visit:1")
	await capture("prior-landing",6)
	check(game.view.desk.survey_view.inspection==-1 and game.view.desk.survey_view.mapped==0,"Survey-free landing page")
	click("visit:-1")
	await draw_frames()
	check(game.view.desk.survey_view.inspection==0,"Returning to this landing restores its measurements")
	check_additional_assay()
	await stop_renderer()
	print(shots," landing views: ",failures," failures")
	quit(int(failures>0))
