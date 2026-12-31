# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Optional live renderer and UI regression test. The pilot operates the
## real controls. Only the simulation clock is stepped by the test.
const ServicePilot := preload("res://tests/tools.gd")
const Main := preload("res://game/main.gd")
const Link := preload("res://game/net/link.gd")
const Flight := preload("res://game/model/flight.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Spacewalk := preload("res://game/model/spacewalk.gd")
const Assembly := preload("res://game/model/assembly.gd")

var work := OS.get_temp_dir().path_join("twinwake-views-%d" % OS.get_process_id())
var output: String = work if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
var game: Main = preload("res://game/main.tscn").instantiate()
var failures := 0
var f: Flight
var shots := 0


func _initialize() -> void:
	preload("res://tests/offscreen.gd").setup(self)
	exercise.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message, "   ", game.link.notice)
		quit(1)


func draw_frames(count: int = 2) -> void:
	for i in range(count):
		await process_frame
	await RenderingServer.frame_post_draw


func stop_renderer() -> void:
	# Leave the audio server time to retire the last sound before the
	# fixed-rate test destroys its window and exits the process.
	if game.effects.enabled: game.effects.toggle()
	var retire := Time.get_ticks_msec()+200
	await draw_frames(6)
	# --fixed-fps can finish six rendered frames before the dummy
	# audio thread has consumed the stop command.
	while Time.get_ticks_msec()<retire: await process_frame
	game.queue_free()
	await draw_frames(4)


func capture(page: String, wait: int = 3) -> void:
	await draw_frames(wait)
	var filename := output.path_join("twinwake-" + page + ".png")
	var pixels := root.get_texture().get_image()
	check(pixels.save_png(filename) == OK, "Could not capture " + page)
	if game.page == "flight":
		var screen: Vector2 = game.view.size
		var render: Vector2 = game.view.scene.size
		check(screen.is_equal_approx(game.size), "Window is not filled in " + page)
		if not game.view.mapping:
			check(absf(screen.aspect() - render.aspect()) < 0.004, "Viewport aspect in " + page)
		# A black star-field pixel can occur at a corner. A letterbox or
		# pillarbox blanks a whole edge, including all 33 samples along it.
		var span := pixels.get_size()-Vector2i(3,3)
		for side in range(4):
			var lit := 0
			for i in range(33):
				var p := Vector2i(span.x*i/32,span.y*(side%2)) if side < 2 else Vector2i(span.x*(side%2),span.y*i/32)
				var c := pixels.get_pixelv(p+Vector2i.ONE)
				if c.a > 0.95 and c.get_luminance() > 0.0005:
					lit += 1
			check(lit > 16, "Black bar on edge %d in %s" % [side, page])
	shots += 1
	print("View ", page, "  ", pixels.get_size())


func click(id: String) -> void:
	if not game.view.regions.has(id):
		check(false, "Missing control " + id + " in " + str(game.view.regions.keys()))
		return
	click_at(game.view.regions[id].get_center())


func click_at(point: Vector2) -> void:
	var position: Vector2 = game.view.get_global_transform() * point
	for down: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = position
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, true)


func drag_view(button: MouseButton, delta: Vector2, free_rotation: bool=false) -> void:
	var position := game.view.size*Vector2(0.58,0.42)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.alt_pressed = free_rotation
		event.position = position
		event.pressed = down
		root.push_input(event,true)
		if down:
			var motion := InputEventMouseMotion.new()
			position += delta
			motion.position = position
			motion.relative = delta
			motion.alt_pressed = free_rotation
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT if button==MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
			root.push_input(motion,true)


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func advance(seconds: float) -> void:
	game.link.authority.advance(seconds)
	game.link.sync()
	game.effects.observe(game.link.state)


func warp_to_guard() -> void:
	click("warp:200")
	check(f.rate == 200, "Time acceleration did not start")
	for i in range(500):
		f.advance(0.1)
		if f.rate == 1:
			break
	check(f.rate == 1, "Automatic slowdown did not happen")
	game.link.sync()


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output) == OK, "Create capture directory")
	print("Viewport captures in ", output)
	root.add_child(game)
	game.set_physics_process(false)
	await capture("lobby")
	click("audio")
	check(not game.effects.enabled, "Local mute")
	click("audio")
	check(game.link.host(0, "127.0.0.1", work), "Loopback host")
	game.change_page()
	await capture("hangar")
	click("part:6")
	await capture("tank")
	var original: float = game.view.scene.camera.size
	var width := tank_width()
	click("plus:length")
	await capture("long")
	check(is_equal_approx(game.view.scene.camera.size, original) and absf(tank_width() - width) < 0.01, "Length changed apparent diameter")
	click("minus:length")
	await draw_frames()
	click("kit:radial")
	await capture("boosters")
	click("plus:length")
	await draw_frames()
	check(is_equal_approx(game.view.scene.camera.size, original), "Resizing a side booster changed zoom")
	click("minus:length")
	await draw_frames()
	click("kit:shield")
	await capture("shield")
	click("delete")
	await capture("no-shield")
	check(Assembly.kit(game.link.state.design, "shield").is_empty(), "Shield removed")
	click("kit:shield")
	await draw_frames()
	check(not Assembly.kit(game.link.state.design, "shield").is_empty(), "Shield attached")
	click("add:tank")
	await capture("sockets")
	click("cancel")
	await draw_frames()
	click("launch")
	game.change_page()
	f = game.link.authority.flight
	await capture("pad", 8)
	check(f.s.mode == "pad" and f.s.time == 0.0 and f.events.is_empty(), "Launch waits for pilot")
	click("guide:ignite")
	advance(1.3)
	await capture("spool")
	check(f.s.mode == "spool" and Orbit.speed(f.s) == 0.0, "Clamps hold on startup")
	advance(3.2)
	await capture("liftoff")
	advance(5.1)
	await capture("climb")
	while f.s.stage == 0 and f.s.time < 28.0:
		advance(0.25)
	advance(0.95)
	await capture("side-release")
	var released: Dictionary = game.view.scene.discarded
	check(f.s.stage==1 and "0left" in released and "0right" in released,"Two booster meshes separate")
	var across: Vector3 = released["0right"].position-released["0left"].position
	check(across.length()>2.0*Assembly.geometry(game.link.state.design).offset,"Pair widens beyond its mounts")
	advance(34.0)
	await capture("coast")
	click("warp:10")
	advance(8.0)
	await capture("insertion")
	advance(25.0)
	await capture("orbit")
	check(Orbit.stable(f.s), "Guided parking orbit")
	click("guide:stage")
	advance(0.6)
	await capture("core-release")
	advance(2.4)
	key(KEY_C)
	await capture("upper")
	await controls()
	await cameras()
	await joint_eva()
	await outbound()
	await inbound()
	await guest_views()
	await empty_bay()
	print(shots, " live desktop views: ", failures, " failures")
	quit(1 if failures else 0)


func tank_width() -> float:
	var camera: Camera3D = game.view.scene.camera
	var right: Vector3 = camera.basis.x * (game.link.state.design.parts[5].diameter / 2.0)
	return camera.unproject_position(right).distance_to(camera.unproject_position(-right))


func controls() -> void:
	key(KEY_I)
	await capture("instruments")
	var initial: float = f.s.heading
	click("retrograde")
	check(is_equal_approx(initial, f.s.heading) and Flight.Attitude.turning(f.s), "Retrograde accelerated from rest")
	advance(1.4)
	await capture("turn")
	advance(4.0)
	await draw_frames()
	check(not Flight.Attitude.turning(f.s), "Retrograde stabilized")
	click("prograde")
	advance(5.5)
	await draw_frames()
	check(not Flight.Attitude.turning(f.s), "Prograde stabilized")
	key(KEY_I)
	key(KEY_ESCAPE)
	await capture("menu")
	click("save")
	await draw_frames()
	check(game.link.state.has_campaign, "Save from flight menu")
	click("lightning")
	await draw_frames()
	check(not game.view.scene.weather, "Local lightning toggle")
	key(KEY_F6)
	key(KEY_ESCAPE)
	await draw_frames()


func cameras() -> void:
	var scene = game.view.scene
	for button: MouseButton in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		var before: Basis = scene.rotation_frame
		for i in 12:
			drag_view(button,Vector2(45,28 if i%2 else -28))
		await draw_frames()
		check(before.z.distance_to(scene.camera.basis.z)>0.3,"Drag orbits the ship")
		check(absf(scene.camera.basis.x.y)<0.0001 and scene.camera.basis.y.y>0,"Orbit stays level on either button")
	key(KEY_C)
	await draw_frames()
	var start: Basis = scene.rotation_frame
	for i in range(8):
		drag_view(MOUSE_BUTTON_LEFT,Vector2(0,TAU/(8*0.0065)),true)
		if i == 3:
			check(start.y.dot(scene.rotation_frame.y) < -0.999, "Alt-drag passes over a pole")
	check(start.y.dot(scene.rotation_frame.y) > 0.9999, "Full camera rotation")
	key(KEY_C)
	key(KEY_T)
	await capture("system")
	key(KEY_M)
	key(KEY_B)
	await capture("surface")
	key(KEY_C)
	key(KEY_F2)
	for dims: Vector2i in [Vector2i(1280,720), Vector2i(1024,768), Vector2i(1365,585)]:
		root.size = dims
		await capture("window-%dx%d" % [dims.x,dims.y], 8)
		check(game.view.regions.is_empty(), "Clean camera hides UI")
	root.size = Vector2i(1280,800)
	await draw_frames(6)
	key(KEY_F2)
	for kind: String in ["storm", "lightning", "aurora", "reefs", "sunrise"]:
		key(KEY_N)
		await draw_frames()
		click("watch:" + kind)
		await capture("watch-" + kind)
		check(f.watch.get("kind") == kind,"View stop " + kind)
		warp_to_guard()
		advance(f.watch.time - f.s.time + (1.7 if kind == "sunrise" else 0.0))
		key(KEY_F2)
		await capture(kind, 8)
		key(KEY_F2)
		await draw_frames()
		click("guide:end_watch")
		await draw_frames()
		check(f.watch.is_empty() and game.view.scene.view_mode == "horizon","Back to ship")


func joint_eva() -> void:
	click("eva")
	game.link.authority.join()
	check(game.link.authority.command(2, {"op":"eva"}) == "", "Guest EVA")
	advance(0.1)
	await capture("eva")
	key(KEY_I)
	await capture("pack")
	var suit: Dictionary = f.eva.suits["1"]
	var before := Spacewalk.position(suit)
	game.view.pressed_id = "suit:left"
	game.view.present(0.1,true)
	advance(0.2)
	game.view.pressed_id = ""
	game.view.present(0.1,true)
	await draw_frames()
	advance(1.5)
	check(Spacewalk.position(suit).distance_to(before) > 0.4, "Thruster release continues to drift")
	key(KEY_X)
	advance(1.0)
	check(Spacewalk.velocity(suit).length() < 0.01, "EVA brake")
	key(KEY_I)
	await draw_frames()
	click("guide:approach")
	game.link.authority.command(2, {"op":"approach"})
	advance(5.5)
	await capture("inspect", 10)
	await shared_repair()
	await capture("repair")
	click("guide:restore_power")
	await capture("fixed")
	check(f.s.panel == "fixed" and f.s.science.has(Orbit.HOME), "Repaired instruments sample Ardin")
	click("board")
	game.link.authority.command(2, {"op":"board"})
	advance(5.0)
	game.link.authority.leave()
	game.link.sync()
	await draw_frames()
	key(KEY_N)
	await capture("science")
	click("sample")
	key(KEY_N)
	await draw_frames()
	check(f.eva.suits.is_empty(), "Both astronauts aboard")


func shared_repair() -> void:
	var h := game.link.authority
	var w: Dictionary = f.s.work
	click("guide:reserve_power")
	check(h.command(2,{"op":"inspect"})=="","Remote trace")
	check(h.command(2,{"op":"fit_tool"})=="","Remote socket")
	check(ServicePilot.align(h,1),"Motor aligned")
	advance(0.1)
	await draw_frames()
	click("guide:brace")
	check(ServicePilot.use(h,1,2),"Remote technician turns crank")
	check(h.command(2,{"op":"remove_tool"})=="","Remote tool removed")
	advance(0.52)
	await draw_frames()
	check(w.fastened and w.packed,"Joint seated")


func maneuver(kind: String) -> void:
	click("guide:plan")
	await capture(kind)
	check(f.s.plan.get("kind") == kind and game.view.mapping, "Maneuver preview " + kind)
	click("guide:arm")
	advance(5.5)
	await capture(kind + "-armed")
	check(f.s.plan.armed and not game.view.mapping, "Armed and returned to vessel")
	warp_to_guard()
	advance(5.1)
	await capture(kind + "-burn")
	check(f.s.mode == "burn", "Burn started at normal time")
	advance(f.s.plan.duration + 1.0)
	await draw_frames()
	check(f.s.plan.is_empty() and f.s.throttle == 0.0, "Automatic burn cutoff")


func outbound() -> void:
	await maneuver("transfer")
	await capture("cruise")
	warp_to_guard()
	advance(7.0)
	key(KEY_C)
	await capture("encounter")
	check(f.s.body == Orbit.MOON, "Oru encounter")
	await maneuver("capture")
	await capture("moon")
	check(game.view.progress == 4 and game.link.state.has_record, "Oru record")
	key(KEY_N)
	await capture("lunar-science")
	check(f.s.science.has(Orbit.MOON), "Repaired sensors sampled Oru")
	key(KEY_N)
	key(KEY_L)
	await capture("log")
	click("earlier")
	await capture("history")
	key(KEY_L)
	await draw_frames()


func inbound() -> void:
	await maneuver("return")
	warp_to_guard()
	advance(11.0)
	await capture("inbound")
	click("guide:release_pod")
	advance(0.65)
	await capture("capsule-release")
	advance(3.0)
	key(KEY_C)
	await capture("capsule")
	key(KEY_I)
	await draw_frames()
	click("auto_chutes")
	await draw_frames()
	check(not f.s.recovery.auto, "Manual chute control")
	click("auto_chutes")
	key(KEY_I)
	await draw_frames()
	warp_to_guard()
	advance(6.0)
	await capture("entry")
	var seen := {}
	for i in range(400):
		advance(0.5)
		var phase: String = f.s.recovery.phase
		if phase == "splash" or f.s.impacted:
			break
		if f.s.recovery.heat > 0.1 and "heat" not in seen:
			seen.heat = true
			await capture("plasma")
		if phase in ["drogue","mains"] and phase not in seen and f.s.time - f.s.recovery[phase] > 4.5:
			seen[phase] = true
			key(KEY_C)
			await capture(phase)
		if Orbit.metrics(f.s).alt < 69.0 and "sea" not in seen:
			seen.sea = true
			await capture("sea")
	check(seen.size() == 4 and not f.s.impacted, "Heat, drogue, mains and sea " + str(seen))
	await capture("splash", 9)
	check(game.view.progress == 6 and game.link.state.has_finish, "Recovery complete")
	click("guide:log")
	await capture("complete")
	key(KEY_L)
	await draw_frames()


func sync_remote(server: Link) -> void:
	for i in range(10):
		server.tick(1.0 / 60.0)
		game.link.tick(1.0 / 60.0)
		OS.delay_msec(2)
	game.change_page()


func guest_views() -> void:
	game.link.stop()
	game.change_page()
	var server := Link.new()
	check(server.host(0, "127.0.0.1", work), "Guest view server")
	game.link.join("127.0.0.1", server.server.get_local_port())
	sync_remote(server)
	await capture("guest-hangar")
	click("part:3")
	sync_remote(server)
	await capture("guest-reserve")
	click("plus:diameter")
	sync_remote(server)
	server.send({"op": "launch", "guided": true, "revision": 2})
	sync_remote(server)
	await capture("guest-pad")
	server.send({"op": "ignite"})
	server.tick(31.0)
	sync_remote(server)
	await capture("guest-ascent")
	server.tick(105.0)
	server.send({"op": "pass"})
	sync_remote(server)
	await capture("guest-pilot")
	click("guide:stage")
	sync_remote(server)
	server.tick(3.0)
	sync_remote(server)
	await capture("guest-upper")
	click("eva")
	sync_remote(server)
	server.send({"op": "eva"})
	server.send({"op": "approach"})
	sync_remote(server)
	await capture("guest-eva")
	for i in range(10):
		game.link.send({"op":"move", "x":1.0, "y":-0.35, "z":0.0})
		sync_remote(server)
		server.tick(0.1)
	sync_remote(server)
	await capture("guest-drift", 14)
	var scene = game.view.scene
	var suit_position: Vector3 = scene.walkers["2"].global_position
	var aim: Vector2 = scene.camera.unproject_position(suit_position)
	check(not scene.camera.is_position_behind(suit_position) and Rect2(Vector2.ZERO, scene.size).grow(-80).has_point(aim), "Camera tracks local guest")
	check(game.link.state.suits["2"].distance > 1.45 and "guide:inspect" not in game.view.regions, "Latch out of reach")
	click("guide:approach")
	sync_remote(server)
	server.tick(9.0)
	sync_remote(server)
	await capture("guest-hull", 12)
	server.send({"op":"inspect"})
	sync_remote(server)
	await capture("guest-inspected")
	click("guide:reserve_power")
	sync_remote(server)
	server.send({"op":"fit_tool"})
	var w: Dictionary = server.authority.flight.s.work
	for tick in range(55):
		if Flight.Maintenance.aligned(w): break
		game.link.send(ServicePilot.pulse(w))
		sync_remote(server)
		server.tick(0.1)
	sync_remote(server)
	await draw_frames()
	click("guide:brace")
	sync_remote(server)
	for tick in range(55):
		if w.fastened: break
		game.link.send(ServicePilot.pulse(w))
		sync_remote(server)
		if Flight.Maintenance.error(w).length()<=Flight.Maintenance.MAX_LOAD:
			server.send(ServicePilot.advance_crank(w))
		server.tick(0.1)
		sync_remote(server)
	server.send({"op":"remove_tool"})
	server.tick(0.5)
	sync_remote(server)
	await draw_frames()
	click("guide:restore_power")
	sync_remote(server)
	await capture("guest-fixed")
	check(server.state.vessel.panel == "fixed", "Guest completes host inspection")
	click("board")
	sync_remote(server)
	server.tick(7.0)
	sync_remote(server)
	await capture("guest-aboard-alone",10)
	check(not scene.walking and not game.view.outside and game.view.any_outside,"Aboard seat has a ship camera")
	check(scene.last_target.length()<0.1 and scene.walkers["1"].visible,"Partner still outside, camera on the ship")
	key(KEY_M)
	await draw_frames()
	check(game.view.mapping and "trial:toggle" in game.view.regions,"Aboard seat can plot a local trial during a spacewalk")
	var fuel: Array = server.authority.flight.s.fuel.duplicate()
	click("trial:toggle")
	await draw_frames()
	click("trial:-5")
	await capture("guest-coast-trial")
	check(game.view.chart.change()==-5 and server.authority.flight.s.plan.is_empty() and server.authority.flight.s.fuel==fuel,"Trial did not fly the ship")
	key(KEY_M)
	await draw_frames()
	scene.orbit_drag(Vector2(75,20))
	var look: Basis = scene.rotation_frame
	server.send({"op":"board"})
	server.tick(5.0)
	sync_remote(server)
	await capture("guest-board")
	check(scene.rotation_frame.is_equal_approx(look),"A remote return preserves the onboard camera")
	click("guide:plan")
	sync_remote(server)
	await capture("guest-plan")
	check(server.state.vessel.plan.kind == "transfer", "Guest pilot plan")
	server.stop()


func pick_boosters() -> void:
	var bay := game.view
	var scene = bay.scene
	var d: Dictionary = game.link.state.design
	var pair := Assembly.kit(d, "radial")
	var shape := Assembly.geometry(d)
	var core: Array = d.parts.duplicate(true)
	var original := Vector3(scene.yaw, scene.elevation, scene.zoom)
	click("modules")
	await draw_frames()
	# Click the actual 3D tank centres, independent of the UI's hit rectangles.
	for angle: float in [0.30, PI - 0.30, -0.65]:
		scene.yaw = angle
		scene.elevation = -0.18
		scene.zoom = 1.24
		scene.pan_bay(-75.0)
		await draw_frames()
		for side: int in [-1, 1]:
			var centre := Vector3(side * shape.offset, -shape.carrier / 2 + 1.15 + pair.length / 2, 0)
			var point: Vector2 = bay.BAY.position + scene.camera.unproject_position(centre)
			check(bay.hit(point) == "booster:%d:%d" % [pair.id, side], "Booster follows rotated, panned and zoomed model")
			click_at(point)
			await draw_frames()
			check(bay.selected.get("id") == pair.id and "delete" in bay.regions, "Either casing reserves both boosters")
			click("release")
			await draw_frames()
		click("part:6")
		await draw_frames()
		check(bay.selected.get("id") == 6, "Lower core stays selectable between boosters")
		scene.bay_offset = 0.0
	scene.yaw = PI / 2
	scene.elevation = 0.0
	scene.zoom = 1.0
	scene.orbit_camera()
	await draw_frames()
	check(bay.hit(bay.regions["part:6"].get_center()) == "booster:%d:1" % pair.id, "Front casing wins at edge-on yaw")
	click("booster:%d:label" % pair.id)
	await capture("pair-edge")
	check(bay.selected.get("id") == pair.id, "Pair label works edge on, even with Modules open")
	click("delete")
	await draw_frames()
	d = game.link.state.design
	check(Assembly.kit(d, "radial").is_empty() and d.parts == core, "Remove pair keeps the complete core")
	check(bay.regions.keys().all(func(id: String) -> bool: return not id.begins_with("booster:")), "No stale booster targets")
	scene.yaw = original.x
	scene.elevation = original.y
	scene.zoom = original.z
	scene.orbit_camera()
	click("equipment")
	await draw_frames()
	click("kit:radial")
	await capture("pair-refit")
	check(not Assembly.kit(game.link.state.design, "radial").is_empty(), "Reattach the pair through Equipment")
	key(KEY_BACKSPACE)
	await draw_frames()
	d = game.link.state.design
	check(Assembly.kit(d, "radial").is_empty() and d.parts == core, "Mac delete key removes only the pair")


func empty_bay() -> void:
	game.link.stop()
	game.change_page()
	check(game.link.host(0, "127.0.0.1", work), "Restore from host save")
	game.change_page()
	await capture("reset")
	await pick_boosters()
	click("empty")
	click("empty")
	await capture("empty")
	click("add:nose")
	await capture("empty-socket")
	click("socket:0")
	await capture("nose")
	check(game.link.state.design.parts.size() == 1, "Empty stack accepts nose")
	click("starter")
	click("starter")
	await capture("starter")
	click("guidance")
	await capture("manual")
	check(not game.link.state.guided, "Manual launch setting")
	for slot: String in ["record", "finish"]:
		click(slot)
		click(slot)
		game.change_page()
		await capture("restored-" + slot)
		check(game.view.progress == (4 if slot == "record" else 6), "Restore " + slot)
		if slot == "record":
			key(KEY_ESCAPE)
			await draw_frames()
			click("hangar")
			click("hangar")
			game.change_page()
			await draw_frames()
