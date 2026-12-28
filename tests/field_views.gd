# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
const Driver := preload("res://tests/driver.gd")


func hold(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func control_steps(steps: int, focused: bool=true) -> void:
	for i in range(steps):
		game.view.clock += 0.1
		game.view.s = game.link.state.vessel
		game.view.field.read_controls(game.view,focused)
		advance(0.1)
		var ops = game.view.scene.operations
		ops.tracks.update(ops.site.ground,f.s.expedition.rover,f.s.time)


func drive_keys() -> void:
	var r: Dictionary = f.s.expedition.rover
	hold(KEY_W,true)
	hold(KEY_D,true)
	hold(KEY_Q,true)
	control_steps(14)
	check(r.speed>1 and r.yaw>0.1 and r.angle< -0.5,"Wheel and instrument keyboard inputs")
	control_steps(1,false)
	check(r.brake and r.gas==0 and r.pan==0,"Focus loss cuts wheel and mast inputs")
	hold(KEY_W,false)
	hold(KEY_D,false)
	hold(KEY_Q,false)
	hold(KEY_SPACE,true)
	control_steps(18)
	hold(KEY_SPACE,false)
	check(Driver.Expedition.stopped(r),"Hand brake")
	game.link.send({"op":"tow"})
	advance(0.45)


func check_tracks() -> void:
	# Measure the straight run after the tow. A fixed number of seconds
	# covers different ground when acceleration or landing time changes.
	var tracks = game.view.scene.operations.tracks
	var r: Dictionary = f.s.expedition.rover
	var before: int = tracks.printed
	var start: float = r.odometer
	var dust_before: int = tracks.lifted
	for tick in range(80):
		control_steps(1)
		if r.odometer-start>=16: break
	var metres: float = r.odometer-start
	check(metres>=16.0,"Drive 16 metres with the keyboard")
	var lanes := [0,0]
	for i in range(before,tracks.printed):
		var mark: Vector3 = tracks.marks.get_instance_transform(i).origin
		check(absf(absf(mark.x)-Assembly.Size.TRACK*0.5)<0.01,"Tread at the rear tyre centre")
		lanes[0 if mark.x<0 else 1] += 1
	print("Rear tyre patches ",lanes," over ",metres," m    grains ",tracks.lifted-dust_before)
	# Short gaps are expected over crests. Each wheel must imprint most
	# of the traverse and the two straight tracks must be equal in length.
	check(mini(lanes[0],lanes[1])*tracks.SPAN>metres*0.5 and lanes[0]==lanes[1],"Two matching tracks")
	check(tracks.lifted>dust_before and tracks.dust.visible,"Fresh dust is airborne")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.link.send({"op":"rover_lab"})
	game.change_page()
	f = game.link.authority.flight
	advance(0.4)
	await capture("ramp",6)
	var scene = game.view.scene
	key(KEY_F2)
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,2.52)*Basis(Vector3.RIGHT,-0.226)
	scene.zoom = 1.46
	await capture("rover")
	scene.rotation_frame = Basis(Vector3.UP,-1.571)*Basis(Vector3.RIGHT,-0.067)
	await capture("axles")
	key(KEY_F2)
	scene.center_camera()
	drive_keys()
	hold(KEY_W,true)
	check_tracks()
	await capture("driving")
	key(KEY_F2)
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,0.597)*Basis(Vector3.RIGHT,-0.226)
	scene.zoom = 1.24
	await capture("wheel-dust")
	key(KEY_F2)
	scene.center_camera()
	hold(KEY_W,false)
	hold(KEY_SPACE,true)
	control_steps(32)
	hold(KEY_SPACE,false)
	var r: Dictionary = f.s.expedition.rover
	check(Driver.Expedition.stopped(r) and r.odometer>15,"Drive straight and brake at %s   %.2f m/s" % [Driver.Rover.position(r),r.speed])
	check(not scene.operations.tracks.dust.visible,"Grains settle when stopped")
	await capture("approach")
	check(Driver.travel(game.link.authority,Driver.Ground.site_at(0)),"Climb")
	game.link.sync()
	await capture("crest")
	key(KEY_T)
	await capture("top")
	check(scene.view_mode=="aerial","Aerial navigation")
	key(KEY_F)
	advance(1.2)
	await capture("survey")
	check(f.s.expedition.work>0,"Live survey command")
	advance(1.5)
	check(0 in f.s.expedition.samples,"Read light and ice")
	await capture("readings")
	key(KEY_M)
	await capture("sites")
	key(KEY_3)
	await draw_frames()
	check(f.s.expedition.waypoint==2 and not game.view.field.chart,"Set route to Copper Ridge")
	key(KEY_ESCAPE)
	await capture("choose-load")
	click("field:lab_habitat")
	game.change_page()
	f = game.link.authority.flight
	advance(0.35)
	await capture("heavy")
	var e: Dictionary = f.s.expedition
	check(Driver.Rover.mass(e.rover)==781 and game.view.scene.operations.rover.cargo.visible,"Loaded exercise uses the new model")
	key(KEY_M)
	await capture("route-out")
	check(game.view.field.section.destination==e.site,"Loaded route to the marked site")
	key(KEY_M)
	check(Driver.travel(game.link.authority,Driver.Ground.site_at(e.site)),"Haul habitat")
	check(Driver.scan(game.link.authority,e.site,false),"Unpack habitat")
	game.link.sync()
	await draw_frames(4)
	hold(KEY_D,true)
	hold(KEY_E,true)
	control_steps(16)
	hold(KEY_E,false)
	control_steps(5)
	hold(KEY_D,false)
	control_steps(3)
	await capture("air-loop",36)
	check(e.phase=="commission" and e.setup.steady>0,"Reach both bands via real keyboard inputs")
	control_steps(21)
	await capture("ready")
	check(e.phase=="return" and e.rover.cargo=="empty","Cabin passed and rover empty")
	key(KEY_M)
	await capture("route-back")
	check(game.view.field.section.destination==-1,"Return profile for empty rack")
	key(KEY_M)
	key(KEY_ESCAPE)
	await draw_frames()
	click("field:exit")
	game.change_page()
	await draw_frames()
	check(game.page=="hangar" and game.view.on_campus,"Leave the lab for the campus")
	print(shots," field views: ",failures," failures")
	quit(int(failures>0))
