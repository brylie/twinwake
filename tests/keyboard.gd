# SPDX-License-Identifier: Apache-2.0
extends "res://tests/operations.gd"
## Play both repairs with the alternate keyboard controls. F follows
## the visible prompt. Held keys go through Godot's frame input state.
var frames := 0


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	pilot.basics()
	pilot.branch("eva")
	pilot.branch("relay")
	check(pilot.failures==0,"Flight prerequisites")
	if failures: return
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	guest.join("127.0.0.1",game.link.server.get_local_port())
	exchange()
	check(guest.agreed,"Crewmate joined")
	await mount("eva")
	await push("power",2.65)
	await work_together("wing")
	if not failures:
		await mount("service")
		await push("power",2.65)
		await push("link",0.5)
		await visit("service")
	set_keys([])
	check(pilot.failures==0,"Both flights set up")
	guest.stop()
	game.queue_free()
	await draw_frames(4)
	print(frames," keyboard frames: ",failures," failures")
	quit(1 if failures else 0)


func set_keys(want: Array) -> void:
	for code: int in [KEY_CTRL,KEY_A,KEY_D,KEY_S,KEY_W]:
		if Input.is_key_pressed(code)==(code in want): continue
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = code in want
		event.ctrl_pressed = KEY_CTRL in want
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func step_keys(buttons: Array) -> void:
	set_keys(buttons)
	# Deliver held keys as a focused seat even on the minimized renderer.
	game.view.set_process(false)
	game.view.present(1.0/30,true)
	await draw_frames(1)
	game.view.set_process(true)
	exchange()
	advance(1.0/30)
	exchange()
	frames += 1


func interact(seat: int, op: String) -> void:
	await choose(seat)
	await draw_frames(3)
	var advice := preload("res://game/ui/worksite.gd").advise(game.view.link.state,seat)
	check(advice.action==op,"Expected "+op+", got "+str(advice))
	key(KEY_F)
	exchange()
	advance(10 if op=="approach" else 1)
	exchange()
	await draw_frames(3)


func directions(delta: Vector2, dead_zone: float) -> Array:
	var result := [KEY_CTRL]
	if absf(delta.x)>dead_zone: result.append(KEY_D if delta.x>0 else KEY_A)
	if absf(delta.y)>dead_zone: result.append(KEY_W if delta.y>0 else KEY_S)
	return result


func work_together(kind: String) -> void:
	var kite := kind=="kite"
	await push("eva",0.25,1)
	await push("eva",0.25,2)
	await interact(1,"approach")
	await interact(2,"approach")
	var w: Dictionary = f.s.work
	var spots := [Spacewalk.position(f.eva.suits["1"]),Spacewalk.position(f.eva.suits["2"])]
	await interact(2,"inspect")
	await interact(1,"reserve_power")
	await interact(2,"fit_tool")
	check(w.fitted and w.kind==kind,"Fit tool with F at the worksite")
	if kite:
		for i in range(60):
			if w.routed: break
			await step_keys([KEY_CTRL,KEY_W])
		await step_keys([])
		check(w.routed,"Keyboard cable clip")
	await choose(1)
	for i in range(120):
		if Work.aligned(w): break
		# Release before the centre to allow for motor coast.
		var v := Vector2(w.vx,w.vy)
		await step_keys(directions(Work.error(w)-v*(v.length()/6.5+0.044),0.039))
	await step_keys([])
	check(Work.aligned(w),"Keyboard alignment")
	if failures: return
	await interact(1,"brace")
	await choose(2)
	for i in range(150):
		if w.fastened: break
		if kite:
			await step_keys(directions(Work.JACK-Work.plug(w),0.017))
		else:
			# One viewport handles keys. The other seat follows the load.
			if i%2==0: game.link.send(ServicePilot.pulse(w))
			await step_keys([KEY_CTRL,KEY_D])
	await step_keys([])
	check(w.fastened and w.fitted,"Connection seated for "+kind)
	if failures: return
	await interact(2,"remove_tool")
	if kite:
		for i in range(84):
			if absf(w.aim-w.bearing)<0.054: break
			await step_keys([KEY_CTRL,KEY_A if w.bearing<w.aim else KEY_D])
		await step_keys([])
		advance(2)
		exchange()
		check(Work.aimed(w),"Aim dish")
	await interact(1,"restore_power")
	check(w.packed and w.tested and not w.fitted,"Stow tool and test "+kind)
	check(spots==[Spacewalk.position(f.eva.suits["1"]),Spacewalk.position(f.eva.suits["2"])],"Tool controls do not thrust")
	await push("board",0.2,1)
	await push("board",8,2)
	check(f.eva.suits.is_empty(),"Both boarded")
