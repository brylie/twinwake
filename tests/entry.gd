# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Render fast particles with a real inbound trajectory and one-second
## close-ups, including the ablating shield and the water contact.
func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output) == OK,"Temp view directory")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	var host := game.link.authority
	host.command(1,{"op":"launch","revision":1,"guided":false})
	f = host.flight
	f.control({"op":"ignite"})
	f.manual()
	f.separate()
	f.separate()
	f.s.throttle = 0.0
	f.s.merge({"time":1500.0, "x":Orbit.R + 6630.0, "vx":-162.0, "vy":748.0, "panel":"loose"}, true)
	f.s.recovery.phase = "inbound"
	f.control({"op":"retrograde"})
	f.control({"op":"release_pod"})
	advance(0.61)
	game.change_page()
	await draw_frames(6)
	key(KEY_F2)
	await capture("release")
	var scene = game.view.scene
	advance(4.0)
	await capture("entry",18)
	key(KEY_F7)
	await draw_frames(3)
	check(not scene.shake and scene.camera.basis.is_equal_approx(scene.rotation_frame),"F7 removes vibration")
	key(KEY_F7)
	await draw_frames()
	check(scene.shake and not scene.camera.basis.is_equal_approx(scene.rotation_frame),"F7 restores vibration")
	var longest := 0.0
	for i in range(90):
		advance(0.145)
		await draw_frames(1)
		for path: Trail3D in scene.landing.streaks.paths:
			longest = maxf(longest,path.get_current_length())
		if i in [9,40,81]:
			await capture("hot-%d" % i)
	check(longest > 0.15,"Moving shield fragments")
	print("Longest fragment trail ",longest)
	for i in range(350):
		advance(0.5)
		if Orbit.metrics(f.s).alt <= 41.0:
			break
	check(f.s.recovery.phase == "mains","Main chute inflation")
	await capture("mains",14)
	for i in range(190):
		advance(1.0/30.0)
		await draw_frames(1)
		if f.s.recovery.phase == "splash":
			break
	check(f.s.recovery.phase == "splash","Water contact")
	await capture("splash",10)
	await capture("crest",12)
	await capture("spray",20)
	await capture("settle",50)
	check(not scene.landing.fragments.emitting and not scene.landing.plasma.visible,"Cool after entry")
	await check_stage_spray()
	print(shots, " reentry and water views: ",failures," failures")
	quit(1 if failures else 0)


func check_stage_spray() -> void:
	# Stage a second water contact alongside the recovered capsule.
	var scene = game.view.scene
	var stopped: float = f.s.time
	var key := str(f.s.stage)+"service"
	f.debris.add(f.s,"service",Vector3.ZERO,Vector3.ZERO,1000,2.2)
	var piece: Dictionary = f.debris.pieces[key]
	piece.z += 6.0
	piece.impact = stopped
	advance(0.1)
	await draw_frames(3)
	check(key in scene.impacts,"Spent stage spray visible after recovery")
	if key not in scene.impacts: return
	var droplets: MultiMesh = scene.impacts[key].spray.multimesh
	var start := droplets.get_instance_transform(0).origin
	advance(0.4)
	await draw_frames(3)
	check(f.s.time==stopped and start.distance_to(droplets.get_instance_transform(0).origin)>0.5,"Stage droplets move with the capsule clock stopped")
	advance(2.6)
	await draw_frames(3)
	check(key not in scene.impacts and key not in scene.discarded,"Clear spray and discarded model together")
