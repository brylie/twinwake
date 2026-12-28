# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Render the repair from both seats and verify that the two independent
## suit cameras see only physical geometry on the partner layer.
const Suit := preload("res://game/world/suit.gd")


func detail(label: String, frame: Transform3D, at: Vector3, offset: Vector3) -> void:
	# Move only the inspection camera. Keep the actual joint and skin pose.
	game.view.set_process(false)
	var camera: Camera3D = game.view.scene.camera
	var saved := camera.global_transform
	camera.global_position = frame*(at+offset)
	camera.look_at(frame*at, frame.basis.y)
	await capture(label,3)
	camera.global_transform = saved
	game.view.set_process(true)


# Approximate each sleeve as a chain of spheres in the console frame.
# Check the entire action, including the instant the latch is released.
static func clearance(suit: Suit) -> float:
	var console := Transform3D(Basis(Vector3.RIGHT,-0.14),Vector3(0,0.229,0.184))
	var bounds := AABB(Vector3(-0.132,-0.089,-0.034),Vector3(0.264,0.178,0.111))
	var min_gap := 1.0
	for i in range(2):
		var shoulder := suit.arms[i].transform
		var elbow := shoulder*suit.elbows[i].transform
		var wrist := elbow*suit.gloves[i].transform
		for j in range(25):
			var t := j/12.0
			var axis := shoulder.origin.lerp(elbow.origin,t) if t <= 1.0 else elbow.origin.lerp(wrist.origin,t-1.0)
			var p := console.affine_inverse()*axis
			var radius := lerpf(0.102,0.078,t*0.5)
			min_gap = minf(min_gap,p.distance_to(p.clamp(bounds.position,bounds.end))-radius)
	return min_gap


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output) == OK,"Temp view directory")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	var host := game.link.authority
	host.join()
	host.command(1,{"op":"launch","revision":1,"guided":true})
	f = host.flight
	f.control({"op":"ignite"})
	f.advance(137)
	f.control({"op":"stage"})
	advance(3)
	game.change_page()
	await draw_frames(6)
	key(KEY_F2)
	for who in [1,2]:
		check(host.command(who,{"op":"eva"}) == "","Exit")
	advance(0.1)
	await capture("two",10)
	var scene = game.view.scene
	for who in ["1","2"]:
		var model: Suit = scene.walkers[who]
		var probe := model.reflection.get_texture().get_image()
		check(probe.save_png(output.path_join("twinwake-probe"+who+".png")) == OK,"Save probe")
		var visible := 0
		for i in range(probe.get_width()):
			for j in range(probe.get_height()):
				if probe.get_pixel(i,j).a > 0.1:
					visible += 1
		print("Suit ",who," reflects ",visible," pixels")
		check(visible > 200 and visible < probe.get_width()*probe.get_height()*0.72,"Live reflection")
	scene.zoom = 2.12
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,0.82)*Basis(Vector3.RIGHT,-0.27)
	await capture("visor",20)
	for who in ["1","2"]:
		var model: Suit = scene.walkers[who]
		for i in range(2):
			var facing := model.global_basis.inverse()*model.gloves[i].global_basis
			var d := -1.0 if i == 0 else 1.0
			print("Seat ",who," hand ",i," palm ",facing.z," thumb ",facing.x*d)
			check(facing.z.x*d < -0.5,"Palms face in at rest")
			check(facing.x.x < 0.1 and facing.x.y*d > 0.2,"Thumb side rolls in")
			check(model.shells[i].get_blend_shape_value(0)>0.98,"Closed fingers at rest")
			var frame := model.gloves[i].global_transform
			var aim := Vector3(0,-0.096,0.013)
			await detail("hand-"+who+"-"+str(i),frame,aim,Vector3(d*0.13,-0.036,-0.32))
			await detail("palm-"+who+"-"+str(i),frame,aim,Vector3(d*0.13,-0.063,0.34))
	scene.center_camera()
	for who in [1,2]:
		host.command(who,{"op":"approach"})
	advance(5.5)
	await capture("work",19)
	var frame: Transform3D = scene.craft.global_transform
	var at: Vector3 = scene.craft.to_local(scene.craft.latch.global_position)
	await detail("grasp",frame,at,Vector3(0,0.095,0.61))
	key(KEY_F2)
	await draw_frames()
	await shared_repair()
	click("guide:restore_power")
	key(KEY_F2)
	check(f.s.panel=="fixed","Completed the work before meeting")
	check(host.command(1,{"op":"meet"})=="","First crew requests greeting")
	advance(5.0)
	check(f.eva.greeting<0,"No greeting without partner consent")
	check(host.command(2,{"op":"meet"})=="","Second crew accepts greeting")
	for j in range(240):
		advance(1.0/60)
		if f.eva.greeting>=0: break
	check(f.eva.greeting>=0,"Meet at the hull")
	await draw_frames(16)
	var gap := 1.0
	for i in range(27):
		advance(1.0/26.0)
		await draw_frames(1)
		for model: Suit in scene.walkers.values():
			gap = minf(gap,clearance(model))
		if i in [3,14,20]:
			await capture("rise"+str(i),1)
	await capture("contact",5)
	var a: Suit = scene.walkers["1"]
	var b: Suit = scene.walkers["2"]
	var d := (a.gloves[0].global_transform*Suit.KNUCKLE).distance_to(b.gloves[1].global_transform*Suit.KNUCKLE)
	print("Knuckle separation ",d," m")
	check(d < 0.025,"Fists meet")
	check(a.gloves[0].global_basis.y.dot(b.gloves[1].global_basis.y) < -0.999,"Knuckles oppose")
	check(a.gloves[0].global_position.distance_to(b.gloves[1].global_position)>0.127,"Cuffs clear")
	for shell: MeshInstance3D in [a.shells[0],b.shells[1]]:
		check(shell.get_blend_shape_value(2)>0.98,"Hands closed on contact")
	frame = scene.craft.global_transform
	at = scene.craft.to_local(a.gloves[0].global_transform*Suit.KNUCKLE)
	for hand: Node3D in [a.gloves[0],b.gloves[1]]:
		print("Contact wrist flex ",rad_to_deg(hand.basis.y.angle_to(Vector3.UP)))
		check(hand.basis.y.dot(Vector3.UP)>0.96,"Wrist follows forearm")
	await detail("hands",frame,at,Vector3(0,0.16,0.46))
	await detail("elbows",frame,at-Vector3(0,0,0.24),Vector3(0,1.85,0.66))
	await detail("stance",frame,at-Vector3(0,0,0.17),Vector3(0.155,0.167,1.55))
	await detail("reverse",frame,at,Vector3(0.11,0.15,-0.4))
	scene.local_seat = "2"
	scene.zoom = 1.28
	await capture("contact-guest",11)
	scene.center_camera()
	for i in range(36):
		advance(1.0/26.0)
		await draw_frames(1)
		for model: Suit in scene.walkers.values():
			gap = minf(gap,clearance(model))
	print("Minimum sleeve clearance ",gap," m")
	check(gap>0.0,"Both sleeves stay clear of both chest consoles throughout the repair and tap")
	advance(1.2)
	await capture("fixed",14)
	host.leave()
	advance(0.1)
	await capture("solo")
	check(not a.reflective and not b.reflective,"Probe cameras off after guest leaves")
	print(shots, " live EVA views: ",failures," failures")
	quit(1 if failures else 0)
