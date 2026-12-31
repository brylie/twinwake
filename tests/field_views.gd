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


func level_camera(tag: String) -> void:
	var scene = game.view.scene
	var camera: Camera3D = scene.camera
	var start: Basis = scene.rotation_frame
	for step: Vector2 in [Vector2(96,0),Vector2(-28,58),Vector2(137,-40),Vector2(-98,-43)]:
		drag_view(MOUSE_BUTTON_RIGHT,step)
		await draw_frames(2)
		check(absf(camera.basis.x.y)<0.0001 and camera.basis.y.y>0,tag+" right drag keeps the horizon up")
		check(absf(scene.rotation_frame.x.y)<0.0001,tag+" movement stays level")
	check(scene.view_mode=="free" and scene.rotation_frame.x.distance_to(start.x)>0.1,tag+" right drag orbits")
	drag_view(MOUSE_BUTTON_LEFT,Vector2(46,27))
	await draw_frames(2)
	check(absf(camera.basis.x.y)<0.0001,tag+" left drag stays level too")
	var manual: Basis = scene.rotation_frame
	scene.roll(PI/2)
	check(scene.rotation_frame.is_equal_approx(manual),tag+" roll buttons cannot tilt a surface camera")
	key(KEY_C)
	await draw_frames(4)
	check(scene.view_mode=="horizon" and absf(camera.basis.x.y)<0.0001,tag+" level chase restored")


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


func solo_drive() -> void:
	var host := game.link.authority
	host.join()
	check(host.command(2,{"op":"step_out"})=="","Partner steps out on Sunrise Shelf")
	var e: Dictionary = f.s.expedition
	var r: Dictionary = e.rover
	check(Driver.Rover.mass(r)==361 and r.hopper==0,"One driver and an empty rack")
	advance(0.2)
	key(KEY_C)
	await draw_frames(3)
	var worst := 0.0
	var crossed := false
	var out_of_range := false
	hold(KEY_W,true)
	for step in 1550:
		var before: float = r.speed
		control_steps(1)
		worst = maxf(worst,before-r.speed)
		if not crossed and r.z<Driver.Ground.outcrop(0).y-1.6:
			check(r.speed>3.0 and r.blocked=="","W drives across the sample in a single pass")
			crossed = true
			await capture("past-sample")
			hold(KEY_W,true)
		if not out_of_range and r.z< -Driver.Ground.RADIO_RANGE-15:
			check(r.speed>5 and r.blocked=="","No brake at the old perimeter")
			out_of_range = true
			await capture("beyond-radio")
			hold(KEY_W,true)
		if r.blocked!="" or r.z< -1040.0: break
	hold(KEY_W,false)
	check(out_of_range and crossed and worst<0.39,"No abrupt stops on the outward traverse "+str(worst))
	check(r.z< -1040 and r.speed>5.0,"One kilometre out with a partner back on the shelf")
	if failures: return
	hold(KEY_SPACE,true)
	control_steps(45)
	hold(KEY_SPACE,false)
	await capture("highlands",36)
	check(Driver.Expedition.stopped(r),"Park in the highlands")
	var here := Driver.Rover.position(r)
	var patch = game.view.scene.operations.site.patch
	check(here.distance_to(Vector2(patch.centre))<45.5,"High resolution terrain follows the seated player")
	check(not game.view.field.relief.charts.is_empty(),"Height samples become chart relief")
	key(KEY_V)
	advance(0.35)
	await draw_frames(4)
	check("1" in e.walkers,"Can dismount off site")
	if failures: return
	var walker: Dictionary = e.walkers["1"]
	var scene = game.view.scene
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.RIGHT,-0.16)
	hold(KEY_W,true)
	control_steps(60)
	hold(KEY_W,false)
	control_steps(12)
	await capture("far-walk",6)
	check(walker.z<here.y-7.5 and walker.grounded,"Keep walking in the same direction")
	check(Driver.Expedition.map_radius(e)>Driver.Hiker.Walk.position(walker).length(),"Map fits both walkers")
	check(Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))),"Long-range crew snapshot survives the wire")
	key(KEY_M)
	await capture("far-map")
	key(KEY_M)
	scene.local_seat = "2"
	await draw_frames(3)
	check(Driver.Hiker.Walk.position(e.walkers["2"]).distance_to(Vector2(patch.centre))<45.5,"Partner keeps their own detailed ground")
	scene.local_seat = "1"
	await draw_frames(3)
	check(Driver.Hiker.Walk.position(walker).distance_to(Vector2(patch.centre))<45.5,"Distant actor still has local terrain")
	check(Driver.Hiker.board(host,1),"Walk back and board beyond the old radius")
	advance(0.25)
	await draw_frames(4)
	hold(KEY_S,true)
	control_steps(22)
	hold(KEY_S,false)
	check(r.speed< -1 and r.blocked=="","Start the return trip")
	host.leave()
	advance(0.4)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.link.authority.debug_shortcuts = true
	game.link.sync()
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
	await level_camera("Rover")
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
	await solo_drive()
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
