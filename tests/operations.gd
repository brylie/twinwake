# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Play late lessons through the same buttons the pilot sees. The shared
## flight driver earns every prerequisite in a disposable host directory.
const Pilot := preload("res://tests/pilot.gd")
const Crew := preload("res://tests/crew.gd")
var pilot := Pilot.new()
var guest := Link.new()


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	pilot.certify()
	check(pilot.failures==0,"All prerequisites earned in a fresh program")
	if failures: return
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	guest.join("127.0.0.1",game.link.server.get_local_port())
	exchange()
	check(guest.agreed,"Crewmate joined")
	process_frame.connect(poll_seats)
	for id: String in ["orbit","eva","service","relay","imager","supply","rescue","land"]:
		if failures: break
		await mount(id)
		if id=="orbit":
			await entry_chart()
		elif id=="land":
			await surface()
		else:
			await push("power",1.24)
			if id=="relay": await shot("unfolding")
			advance(1.3)
			if id=="eva":
				await work_together("wing")
				continue
			await push("link",0.5)
			if id in ["relay","imager"]:
				await deploy(id)
			else:
				await visit(id)
	check(pilot.failures==0,"No failures in setup flights")
	process_frame.disconnect(poll_seats)
	guest.stop()
	await stop_renderer()
	print(shots," operations views: ",failures," failures")
	quit(1 if failures else 0)


func mount(id: String) -> void:
	if game.view:
		game.remove_child(game.view)
		game.view.queue_free()
		game.view = null
		game.page = ""
	if id=="land":
		pilot.reach_oru(id)
	else:
		pilot.launch(id)
	f = pilot.f
	game.link.authority = pilot.host
	game.link.sync()
	exchange()
	game.change_page()
	await draw_frames(3)
	check(f.s.training.id==id and pilot.failures==0,"Setup "+id)


func poll_seats() -> void:
	# Only the scripted flight clock is paused. Keep both TCP peers
	# polling while a minimized renderer draws a long animation.
	guest.tick(0)
	game.link.tick(0)


func exchange() -> void:
	for i in range(10):
		poll_seats()
		OS.delay_msec(2)


func choose(seat: int) -> void:
	game.link.sync()
	exchange()
	check(guest.agreed and guest.state.get("assignment")==pilot.host.assignment,"Partner snapshot")
	game.view.link = game.link if seat==1 else guest
	game.view.scene.local_seat = str(seat)
	await draw_frames(3)


func shot(label: String) -> void:
	game.link.sync()
	exchange()
	game.view.scene.last_span = -1.0
	await capture(label,4)


func push(action: String, wait: float=0.0, seat: int=0) -> void:
	if seat==0:
		seat = 2 if action in Pilot.Program.SYSTEMS else 1
	await choose(seat)
	if game.view.jets.mouse_flight:
		key(KEY_TAB)
		await draw_frames()
		check(not game.view.jets.mouse_flight,"Release the cursor before clicking the crew controls")
	click(action if action.begins_with("work:") or action in Pilot.Program.SLIDE or action in Flight.Rendezvous.PILOT else "guide:"+action)
	exchange()
	if wait>0.0: advance(wait)
	game.link.sync()
	exchange()
	await draw_frames(2)
	check(Link.valid_snapshot(game.link.state) and guest.agreed,"Valid "+action+" snapshot")


func entry_chart() -> void:
	var fuel: Array = f.s.fuel.duplicate()
	await push("entry_lab",0.0,2)
	await shot("trial-coast")
	click("trial:5")
	exchange()
	await shot("trial-forward")
	check(f.s.training.trial==5 and guest.state.vessel.training.trial==5,"Shared prograde trial")
	await push("retrograde",0.2,1)
	await choose(2)
	for _i in range(5):
		click("trial:-5")
		exchange()
		advance(0.35)
		exchange()
		await draw_frames(2)
	await shot("trial-entry")
	check(f.s.training.trial==-20 and f.s.fuel==fuel,"Engineer sets a speed change while pilot turns")
	await choose(1)
	check("trial:-1" not in game.view.regions,"Pilot reviews without editing")
	advance(4.0)
	await shot("trial-review")
	await push("deorbit",0.1,2)
	await shot("trial-proposed")
	await push("arm",0.2,1)
	check(f.s.plan.armed and absf(f.s.plan.dv-20.0)<0.001,"Pilot commits the engineer’s chosen change")


const Touch := preload("res://game/ui/eva_tools.gd")
const Work := Flight.Maintenance


func point(p: Vector2, kind: int=0) -> void:
	var pos: Vector2 = game.view.get_global_transform()*p
	if kind==0:
		var motion := InputEventMouseMotion.new()
		motion.position = pos
		root.push_input(motion,true)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.position = pos
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = kind>0
		root.push_input(mouse,true)


func work_frame(seat: int) -> Transform3D:
	return Touch.plane(game.view,game.link.state.suits[str(seat)],f.s.work)


func grip(seat: int) -> Vector2:
	return Touch.hit_point(game.view,game.link.state.suits[str(seat)],f.s.work)


func aim_tool(op: String, seat: int, save_as: String="") -> void:
	await choose(seat)
	await draw_frames(14)
	var p := grip(seat)
	point(p)
	if save_as!="": await shot(save_as)
	check(Touch.action(game.link.state,seat)==op,"Direct action "+op)
	point(p,1)
	check(game.view.tools.drag==op,"Grab "+op+" on 3D equipment")
	point(p,-1)
	exchange()
	advance(0.55)
	exchange()
	check(game.link.agreed and guest.agreed,"Both seats after "+op+" · "+guest.notice)
	await draw_frames(30 if op=="remove_tool" else 16)


func steer_frame(pos: Vector2) -> void:
	point(pos)
	advance(1.0/30)
	exchange()
	await draw_frames(1)


func close_tool(label: String, seat: int) -> void:
	var scene = game.view.scene
	await draw_frames(2)
	var frame := work_frame(seat)
	var model: Crew.Suit = scene.walkers[str(seat)]
	var tech := seat==2
	var point: Vector3 = model.gear.to_global(model.gear.grip) if tech else frame.origin
	var hand: Node3D = model.gloves[0 if tech else 1]
	var distance := point.distance_to(hand.to_global(Crew.Suit.Glove.HANDLE))
	print(label," handle separation ",distance," m, wrist ",rad_to_deg(hand.basis.y.angle_to(Vector3.UP))," degrees")
	check(distance<0.015,"Glove holds "+label)
	game.view.set_process(false)
	var camera: Camera3D = scene.camera
	var saved := camera.global_transform
	camera.global_position = point+frame.basis*Vector3(-0.25 if tech else 0.25,0.12,0.59)
	camera.look_at(point,frame.basis.y)
	game.view.queue_redraw()
	await capture(label,3)
	camera.global_transform = saved
	game.view.set_process(true)


func work_together(kind: String) -> void:
	await push("eva",0.25,1)
	await push("eva",0.25,2)
	await push("approach",0.3,1)
	await push("approach",7.8,2)
	var scene = game.view.scene
	var w: Dictionary = f.s.work
	var kite := kind=="kite"
	check(w.kind==kind,"Repair target")
	await draw_frames(14)
	var occupants := [Spacewalk.position(f.eva.suits["1"]),Spacewalk.position(f.eva.suits["2"])]
	check(f.eva.on_site(w,"desk","1") and f.eva.on_site(w,"site","2"),"Both workers settled")
	var one: Vector3 = scene.walkers["1"].position
	var two: Vector3 = scene.walkers["2"].position
	check(one.distance_to(two)>3.5,"Separate work stations")
	await aim_tool("inspect",2,kind+"-fault")
	await aim_tool("reserve_power",1,kind+"-backup")
	await aim_tool("fit_tool",2,kind+"-tool")
	check(w.fitted and scene.walkers["2"].gear.visible,"Visible tool seated")
	await shot(kind+"-fitted")
	key(KEY_F2)
	await close_tool(kind+"-grip",2)
	key(KEY_F2)
	if kite:
		var start := grip(2)
		point(start,1)
		for j in range(28):
			var p := Work.LOOSE.lerp(Work.CLIP,minf(1,j/21.0))
			await steer_frame(Touch.screen(game.view,work_frame(2)*Vector3(p.x,p.y,0.378)))
			if w.routed: break
		point(grip(2),-1)
		check(w.routed and not w.fastened,"Guided the lead into its clip before the arm lock")
		await shot("kite-clipped")
	var before: Vector3 = scene.craft.equipment.relay.position if kite else scene.craft.equipment.wings[5].rotation
	await choose(1)
	await draw_frames(14)
	check("work_lens" in game.view.regions,"Available remote work camera")
	key(KEY_R)
	await draw_frames(4)
	check(scene.view_mode=="work" and not Touch.over(game.view,game.link.state.suits["1"],w,grip(1)),"No invisible pod controls in work view")
	scene.roll(0.083)
	scene.orbit_drag(Vector2(-4,7))
	await draw_frames(2)
	check(scene.view_mode=="work","Free angle on work lens")
	var gauge := Touch.gauge(game.view,kite)
	var mark := gauge.get_center()+Work.goal(w)*gauge.size*Vector2(0.5,-0.5)
	point(gauge.get_center(),1)
	check(game.view.tools.drag=="drive","Operator grabs motor input")
	for i in range(91):
		await steer_frame(mark)
		if i==13: await shot(kind+"-adjusting")
		if Work.error(w).length()<0.031 and Vector2(w.vx,w.vy).length()<0.095: break
	point(mark,-1)
	advance(0.65)
	await shot(kind+"-lens")
	click("work_lens")
	await draw_frames(8)
	check(scene.view_mode=="horizon","Back to controls")
	await shot(kind+"-operator")
	key(KEY_F2)
	await close_tool(kind+"-stick",1)
	key(KEY_F2)
	check(Work.aligned(w),"Drive settled "+str(Work.error(w)))
	await aim_tool("brace",1)
	var after: Vector3 = scene.craft.equipment.relay.position if kite else scene.craft.equipment.wings[5].rotation
	check(before.distance_to(after)>0.046,"Operator physically moves the hardware")
	if not kite: check(absf(after.z)>0.082 and absf(after.z)<absf(before.z),"The motor leaves work for the crank")
	await choose(2)
	await draw_frames(12)
	await shot(kind+"-technician")
	scene.zoom = 0.43 if kite else 0.515
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,-1.47 if kite else -0.48)*Basis(Vector3.RIGHT,-0.21)
	key(KEY_F2)
	await shot(kind+"-both")
	key(KEY_F2)
	scene.center_camera()
	await draw_frames(11)
	# Exercise the projected work plane after a deliberate camera roll.
	scene.roll(-0.15)
	await draw_frames(4)
	var gap := 1.0
	var miss := 0.0
	point(grip(2),1)
	check(game.view.tools.drag==("route_lead" if kite else "turn_tool"),"Real grip input")
	var took := false
	for i in range(121):
		var frame := work_frame(2)
		var pos: Vector2
		if kite:
			var p := Work.CLIP.lerp(Work.JACK,minf(1,i/29.0))
			pos = Touch.screen(game.view,frame*Vector3(p.x,p.y,0.378))
		else:
			if i%3==0: game.link.send(ServicePilot.pulse(w))
			pos = Touch.screen(game.view,frame*Touch.handle(minf(1.0,w.stroke+0.058)))
		await steer_frame(pos)
		for model: Crew.Suit in scene.walkers.values():
			gap = minf(gap,Crew.clearance(model))
		var tech: Crew.Suit = scene.walkers["2"]
		var hand := tech.gloves[0].to_global(Crew.Suit.Glove.HANDLE)
		miss = maxf(miss,hand.distance_to(tech.gear.to_global(tech.gear.grip)))
		if not took and (i>=13 if kite else w.stroke>=0.52):
			took = true
			await shot(kind+"-turning")
		if w.fastened: break
	if not w.fastened:
		print("Grip ",game.view.tools.drag," target ",game.view.tools.goal," pointer ",game.view.tools.pointer," hand ",grip(2)," client ",guest.state.vessel.work.stroke)
	point(grip(2),-1)
	check(took and w.fastened and not w.packed,"Manual stroke completed "+str(w))
	print("Minimum ",kind," sleeve clearance ",gap," m, grip error ",miss," m")
	check(gap>0.0,"Both sleeves stay clear of both chest consoles")
	check(miss<0.015,"Glove follows moving tool throughout repair")
	await aim_tool("remove_tool",2,kind+"-remove")
	check(w.packed and not w.fitted and scene.walkers["2"].engaging==0.0,"Hand tool came away with technician")
	if kite:
		await shot("kite-aim")
		point(grip(2),1)
		check(game.view.tools.drag=="aim_dish","Dish drag is active")
		var contact := Vector2.ZERO
		for j in range(28):
			var target := Touch.aim_handle(w.bearing*minf(1,j/18.0))
			contact = Touch.screen(game.view,work_frame(2)*target)
			await steer_frame(contact)
		point(contact,-1)
		exchange()
		advance(1.4)
		await shot("kite-signal")
		print("Kite signal ",Work.strength(w)," tilt ",w.tilt," aim ",w.aim," mark ",w.bearing)
		check(absf(scene.craft.equipment.relay.dish.rotation.z-deg_to_rad(Work.DISH_LIMIT*w.bearing))<0.003,"Technician turns the real dish")
		check(Work.strength(w)==100,"Full link")
	else:
		check(is_zero_approx(scene.craft.equipment.wings[5].rotation.z),"Crank pulls wing flush")
		await shot("wing-stowed")
	# Unlike two separate windows this test reuses one viewport. After
	# the technician rolls it, the pod can be on the far side of the hull.
	await choose(1)
	if kite:
		check(not Touch.over(game.view,game.link.state.suits["1"],w,grip(1)),"Can't use a hidden stick from behind the ship")
	key(KEY_C)
	await aim_tool("restore_power",1)
	await shot(kind+"-tested")
	check(f.s.panel=="fixed" and f.eva.greeting<0,"Repair without moving either player")
	check(occupants==[Spacewalk.position(f.eva.suits["1"]),Spacewalk.position(f.eva.suits["2"])],"Both authoritative suit positions stay fixed")
	check(one.distance_to(scene.walkers["1"].position)<0.005 and two.distance_to(scene.walkers["2"].position)<0.005,"Both rendered suits stay within 5 mm of their positions")
	await push("board",0.2,1)
	await push("board",8,2)
	check(f.eva.suits.is_empty(),"Both boarded")


func deploy(id: String) -> void:
	await push("open_bay",1.94)
	await shot("bay-"+id)
	await push("deploy_sat",1.22)
	await shot("eject-"+id)
	advance(3.2)
	await shot("flight-"+id)
	await push("signal")
	key(KEY_O)
	await shot("telemetry-"+id)
	key(KEY_O)
	await push("close_bay",2.0)
	check(f.s.ops.signal and not f.s.ops.open,"Downlink and cargo doors")


func visit(id: String) -> void:
	var service := id=="service"
	await push("meet_kite" if service else "meet_harbor")
	await shot("transfer-"+id)
	check(game.view.mapping and not f.s.plan.is_empty(),"Target preview")
	for _burn in range(2):
		var end: float = f.s.plan.start+f.s.plan.duration
		await push("arm",5.5)
		if f.restriction()=="" and end-f.s.time>15:
			pilot.warp()
			advance((f.s.plan.start-f.s.time-5)/200+0.02)
		if end>f.s.time: advance(end-f.s.time+0.12)
	advance(5)
	check(f.s.ops.state=="hold","Outer hold")
	await shot("hold-"+id)
	await push("close_target",42 if service else 0.5)
	if not service:
		await push("faster",0.15,1)
		check(f.s.ops.pace==3 and "slide_in" not in game.view.regions,"Pilot speed control only")
		var line: float = f.s.ops.level
		await push("slide_in" if line>0 else "slide_out",0.26,2)
		await shot("translate-"+id)
		advance((absf(line)-Flight.Rendezvous.PORT_SIDE)/Flight.Rendezvous.SHIFT-0.26)
		await push("slide_right",1.01,2)
		key(KEY_R)
		await shot("port-"+id)
		check(game.view.scene.view_mode=="port" and "slower" not in game.view.regions,"Engineer port optics and independent side jets")
		advance(10.21)
		await shot("brake-"+id)
		await push("stop_slide",4.0,2)
		check(Flight.Rendezvous.aligned(f.s.ops),"Engineer centers the collars")
		advance(26.0)
		await choose(1)
		key(KEY_R)
	await shot("nine-"+id)
	await push("final",24 if service else 12.0)
	if not service:
		await shot("slow-"+id)
		await push("slower",6.0)
		await push("slower",10.0)
		key(KEY_R)
		await shot("axis-"+id)
		advance(12)
		check(f.s.ops.state=="capture" and f.s.ops.gap>0.1,"Soft docking spring")
	await shot("contact-"+id)
	var scene = game.view.scene
	if service:
		var at: Vector3 = scene.operations.visitor.position
		await push("open_bay",1.94)
		await push("grapple",3.9)
		await shot("arm-moving")
		check(at.distance_to(scene.craft.equipment.relay.global_position)<0.002,"No relay jump at capture")
		advance(3.2)
		await shot("grapple")
		await work_together("kite")
		await push("release_sat",7.0)
		check(f.s.ops.state=="backing","Satellite released")
		return
	await push("dock",1.03)
	await shot("locking-"+id)
	advance(1.04)
	await shot("docked-"+id)
	var collar: Vector3 = scene.craft.basis*Vector3.UP*f.port_offset()
	check(collar.distance_to(scene.operations.station.position)<0.001,"Ports aligned")
	for pawl: Node3D in scene.operations.station.collar.pawls:
		check(absf(pawl.rotation.x)<0.003,"Bolt seated")
	check(f.s.ops.state=="docked" and f.s.ops.gap==0,"Hard ring retracted")
	if id=="supply":
		await push("open_bay",2)
		await shot("food")
		await push("unload",2.66)
		await shot("supply-arm")
		advance(4.5)
		await shot("handoff")
		await push("close_bay",2.0)
		check(f.s.ops.delivered,"Delivered")
	else:
		await push("rescue")
		check(f.s.ops.passengers==2,"Two guests")
		key(KEY_O)
		await shot("passengers")
		key(KEY_O)
	await push("depart",5.0)
	await shot("leaving-"+id)


func surface() -> void:
	var scene = game.view.scene
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,2.77)*Basis(Vector3.RIGHT,-0.23)
	scene.zoom = 1.53
	await shot("lunar-stack")
	scene.center_camera()
	await push("detach",0.4)
	await shot("detach")
	advance(3.6)
	await push("gear",2.9)
	advance(5.5)
	await shot("braking")
	var l: Dictionary = f.s.lander
	for h: float in [240,52,15,4,0]:
		for i in range(1500):
			if l.phase!="descent" or (h>0.0 and Orbit.metrics(f.s).alt<h): break
			pilot.host.advance(0.2)
		await shot("alt-%d" % int(h))
	check(l.phase=="surface" and not f.s.impacted,"Landed safely")
	await push("sample_rock",1.4)
	await shot("drill")
	advance(1.7)
	await push("ascend",0.8)
	await shot("taking-off")
	for i in range(250):
		if l.phase!="ascending": break
		pilot.host.advance(1)
	advance(6.0)
	await shot("parking")
	await push("plot_join")
	key(KEY_M)
	await shot("return-path")
	key(KEY_M)
	for _burn in range(2):
		pilot.coast_to_guard()
		game.link.sync()
	await shot("orbiter")
	await push("rejoin",14)
	await shot("berth")
	advance(14)
	await shot("aboard")
	check(f.s.lander.is_empty() and Orbit.stable(f.s),"Rejoined")
