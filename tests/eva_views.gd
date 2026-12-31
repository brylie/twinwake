# SPDX-License-Identifier: Apache-2.0
extends "res://tests/yard_views.gd"
## Fly a free suit through the real keyboard, viewport and two TCP seats.
## The station lab has no launch or mission prerequisites.
const Pack := preload("res://game/ui/eva_controls.gd")


func draw_frames(count: int=2) -> void:
	if game.is_queued_for_deletion() or game.page!="flight":
		await super(count)
		return
	game.view.set_process(false)
	# The harness pushes every key and relative-motion sample between
	# renders. While awaiting native frames, ignore unrelated pointer
	# movements that can still arrive on a minimized Mac window.
	var isolate := "minimized" in OS.get_cmdline_user_args()
	if isolate: root.set_disable_input(true)
	for i in count:
		game.view.present(1.0/30,true)
		await process_frame
	await RenderingServer.frame_post_draw
	if isolate: root.set_disable_input(false)


func hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event,true)


func fly(ticks: int, focused: bool=true) -> void:
	for i in ticks:
		game.view.clock += 0.1
		game.view.jets.sample(game.view,focused)
		exchange()
		advance(0.1)
	exchange()


func mouse_motion(delta: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = delta
	motion.position = game.view.size*0.5
	root.push_input(motion,true)


func glance(down: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	button.pressed = down
	button.position = game.view.size*0.5
	root.push_input(button,true)


func fly_by_mouse(suit: Dictionary, remote: bool) -> void:
	var scene = game.view.scene
	var view = game.view
	check(view.jets.mouse_flight and scene.suit_chase,"Mouse flight on EVA entry")
	var before := Spacewalk.attitude(suit)
	var swipe := Vector2(-105,88) if remote else Vector2(158,-97)
	var desired := before*Quaternion(Vector3.UP,-swipe.x*Pack.SENSITIVITY)*Quaternion(Vector3.RIGHT,swipe.y*Pack.SENSITIVITY)
	var forward := desired*Vector3.BACK
	mouse_motion(swipe)
	await draw_frames(1)
	var lens: Vector3 = scene.craft.basis.transposed()*-scene.camera.basis.z
	check(lens.dot(forward)>0.99999,"First frame shows the new bearing before the host advances   "+str([lens,forward,view.jets.mouse_flight,view.jets.aiming,view.jets.rotation(view),view.jets.translation(view)]))
	check(Spacewalk.attitude(suit).angle_to(before)<0.001,"The wearer needs time to turn")
	exchange()
	if not remote: await capture("lead",3)
	var drift := Spacewalk.velocity(suit)
	hold(KEY_W,true)
	fly(1)
	var command: Dictionary = f.eva.inputs.get(str(view.link.seat),{})
	check(not command.get("local",true) and forward.dot(command.axis)>0.999,"Pack receives the sight direction   "+str(command))
	hold(KEY_W,false)
	fly(1)
	var gained := Spacewalk.velocity(suit)-drift
	check(gained.normalized().dot(forward)>0.999,"Forward fires along the sight as the suit turns   "+str([gained,forward,Spacewalk.position(suit)]))
	advance(2.1)
	await draw_frames(6)
	check(Spacewalk.attitude(suit).angle_to(desired)<0.003,"Pilot and engineer each catch up to their own camera")
	glance(true)
	mouse_motion(Vector2(133,29))
	await draw_frames(3)
	check(scene.camera.basis.z.dot(scene.craft.basis*Spacewalk.flight_frame(suit).z)<0.85,"Free look moves the camera")
	check(not f.eva.attitudes.has(str(view.link.seat)) and Spacewalk.attitude(suit).angle_to(desired)<0.003,"Free look commands no turn")
	glance(false)
	await draw_frames(18)
	check(scene.camera.basis.z.dot(scene.craft.basis*Spacewalk.flight_frame(suit).z)>0.999,"Release returns to the shoulder")
	key(KEY_X)
	exchange()
	advance(0.52)
	key(KEY_Y)
	exchange()
	advance(2.5)
	await capture("shoulder-guest" if remote else "shoulder",18)
	key(KEY_TAB)
	await draw_frames()
	check(not view.jets.mouse_flight and not view.captured_pointer,"Tab releases the pointer")
	key(KEY_C)
	await draw_frames()
	check(view.jets.mouse_flight,"C resumes flight without a click")
	if root.mode==Window.MODE_MINIMIZED:
		view._process(0.01)
		check(not view.jets.mouse_flight and not view.captured_pointer,"A minimized window cannot steer the suit")
		key(KEY_C)
		await draw_frames()
		check(view.jets.mouse_flight,"Resume after restoring the play window")
	view.present(0.01,false)
	check(not view.jets.mouse_flight and not view.captured_pointer,"Switching apps releases the pointer")
	await draw_frames()
	check(not view.jets.mouse_flight,"Refocusing leaves the pointer free")
	key(KEY_C)
	key(KEY_I)
	await draw_frames()
	check(view.drawer=="instruments" and not view.jets.mouse_flight,"Instruments release the pointer")
	key(KEY_I)
	await draw_frames()


func verify_controls(suit: Dictionary) -> void:
	var keys := [KEY_W,KEY_S,KEY_A,KEY_D,KEY_SPACE,KEY_SHIFT]
	var axes := [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT,Vector3.UP,Vector3.DOWN]
	for i in keys.size():
		var frame := Spacewalk.flight_frame(suit)
		hold(keys[i],true)
		fly(2)
		hold(keys[i],false)
		fly(1)
		var drift := Spacewalk.velocity(suit)
		check(drift.distance_to(frame*axes[i]*Spacewalk.ACCEL*0.2)<0.001,"Suit thrust "+OS.get_keycode_string(keys[i])+" "+str(drift))
		check(f.eva.inputs.is_empty() and not suit.auto,"Release to coast")
		key(KEY_X)
		advance(0.36)
		check(Spacewalk.velocity(suit).is_zero_approx(),"Brake without changing seats")
	for pair: Array in [[KEY_LEFT,Vector3.UP],[KEY_RIGHT,Vector3.DOWN],[KEY_UP,Vector3.LEFT],[KEY_DOWN,Vector3.RIGHT],[KEY_Q,Vector3.FORWARD],[KEY_E,Vector3.BACK]]:
		hold(pair[0],true)
		fly(2)
		check(Spacewalk.angular(suit).dot(pair[1])>0.6,"Rotational jets "+OS.get_keycode_string(pair[0]))
		hold(pair[0],false)
		fly(4)
		check(Spacewalk.angular(suit).length()<0.0001,"Jets counterfire on release")
	hold(KEY_ALT,true)
	hold(KEY_D,true)
	hold(KEY_SPACE,true)
	fly(2)
	check(absf(Spacewalk.velocity(suit).length()-Spacewalk.ACCEL*0.2*Pack.TRIM)<0.001,"Fine diagonal thrust is bounded")
	fly(1,false)
	check(f.eva.inputs.is_empty(),"Focus loss cuts off the thrusters")
	for code: Key in [KEY_D,KEY_SPACE,KEY_ALT]: hold(code,false)
	key(KEY_X)
	advance(0.4)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	var local := LocalHost.new()
	local.folder = work
	game.link = local
	root.add_child(game)
	game.set_physics_process(false)
	await draw_frames(4)
	check(game.start_debug("beam"),"Start a developer exercise explicitly")
	game.change_page()
	f = local.authority.flight
	second.join("127.0.0.1",local.server.get_local_port())
	exchange()
	await pilot_key(2,KEY_V)
	game.view.scene.orbit_drag(Vector2(96,44))
	await pilot_key(1,KEY_V)
	advance(0.4)
	await capture("at-hatch",20)
	var suit: Dictionary = f.eva.suits["1"]
	var initial := Spacewalk.attitude(suit)
	var guest: Dictionary = f.eva.suits["2"]
	var partner := Spacewalk.position(guest)
	var q := Spacewalk.attitude(guest)
	hold(KEY_S,true)
	fly(14)
	hold(KEY_S,false)
	fly(1)
	key(KEY_X)
	advance(1.2)
	check(Spacewalk.position(suit).length()>4.2 and Spacewalk.velocity(suit).is_zero_approx(),"Back off to inspect the hull")
	await capture("free-pack",14)
	check(initial.angle_to(Spacewalk.attitude(suit))<0.001 and not game.view.jets.aiming,"Backing away leaves the visor at the original bearing")
	await fly_by_mouse(suit,false)
	click("pack_controls")
	await capture("controls")
	check(game.view.drawer=="instruments" and "suit:down" in game.view.regions,"Pack opens all axes")
	click("pack_controls")
	await draw_frames()
	# Look around the astronaut without disturbing their orientation.
	var scene = game.view.scene
	var start := Spacewalk.attitude(suit)
	drag_view(MOUSE_BUTTON_RIGHT,Vector2(107,-65))
	await capture("orbit-camera")
	check(scene.view_mode=="free" and "center" in game.view.regions,"Right-drag orbits the suit")
	check(absf(scene.camera.basis.x.y)<0.0001 and scene.camera.basis.y.y>0,"Look around the suit with a level horizon")
	check(Spacewalk.attitude(suit).angle_to(start)<0.001 and f.eva.attitudes.is_empty(),"Looking around fires no jets")
	click("center")
	await draw_frames(3)
	check(game.view.jets.mouse_flight,"C reconnects the view after orbiting")
	key(KEY_TAB)
	var swipe := Vector2(189,-121)
	drag_view(MOUSE_BUTTON_LEFT,swipe)
	await draw_frames(3)
	check(f.eva.attitudes.has("1") and scene.view_mode=="horizon","A completed flick reaches the host")
	advance(2.4)
	await capture("looking-up",18)
	var wanted := start*Quaternion(Vector3.UP,-swipe.x*Pack.SENSITIVITY)*Quaternion(Vector3.RIGHT,swipe.y*Pack.SENSITIVITY)
	check(Spacewalk.attitude(suit).angle_to(wanted)<0.003,"Left-drag yaws right and pitches up")
	var follow: Basis = scene.craft.basis*Spacewalk.flight_frame(suit)
	check(scene.camera.basis.z.dot(follow.z)>0.999 and scene.camera.basis.y.dot(follow.y)>0.999,"Camera follows the visor")
	verify_controls(suit)
	var p := Spacewalk.position(suit)
	key(KEY_Y)
	advance(2.8)
	await capture("face-ship",18)
	check((Spacewalk.attitude(suit)*Vector3.BACK).dot(-p.normalized())>0.999,"Y faces the ship")
	check(p.distance_to(Spacewalk.position(suit))<0.001,"Facing the ship does not start an approach")
	check(q.angle_to(Spacewalk.attitude(guest))<0.001 and partner.distance_to(Spacewalk.position(guest))<0.001,"No input leaks between packs")
	# The remote pilot uses the same keys in their own body frame.
	await seat(2)
	await fly_by_mouse(guest,true)
	hold(KEY_E,true)
	hold(KEY_S,true)
	fly(6)
	hold(KEY_E,false)
	hold(KEY_S,false)
	fly(1)
	check(Spacewalk.angular(guest).z>0.7 and Spacewalk.velocity(guest).length()>0.9,"Guest rolls while backing out")
	key(KEY_X)
	exchange()
	advance(0.94)
	await still(2,"guest-bank",0.0,12)
	check(Spacewalk.velocity(guest).is_zero_approx() and Spacewalk.angular(guest).is_zero_approx(),"Guest stabilised")
	check(Spacewalk.position(suit).distance_to(p)<0.001,"Guest controls leave the host alone")
	click("face_ship")
	exchange()
	advance(2.3)
	check((Spacewalk.attitude(guest)*Vector3.BACK).dot(-Spacewalk.position(guest).normalized())>0.999,"Guest Face ship button reaches the host")
	key(KEY_C)
	await draw_frames()
	check(game.view.jets.mouse_flight,"Guest can return to mouse flight")
	await pilot_key(2,KEY_V)
	check(not game.view.jets.mouse_flight and not game.view.captured_pointer,"Boarding releases the pointer")
	await pilot_key(1,KEY_V)
	advance(10)
	check(f.eva.suits.is_empty(),"Both return to their hatches")
	second.stop()
	game.view.link = local
	await stop_renderer()
	print(shots," EVA control views: ",failures," failures")
	quit(int(failures>0))
