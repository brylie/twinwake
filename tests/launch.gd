# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Verify the rising plume and fast trails with the native renderer.
func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output) == OK,"Temp view directory")
	root.add_child(game)
	game.set_physics_process(false)
	await capture("lobby",9)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	var host := game.link.authority
	host.command(1,{"op":"launch","revision":1,"guided":true})
	f = host.flight
	game.link.sync()
	game.change_page()
	await draw_frames(6)
	key(KEY_F2)
	check(not game.view.mapping and game.view.clean,"Ship visible for the launch sequence")
	await capture("pad")
	host.command(1,{"op":"ignite"})
	var scene = game.view.scene
	var lengths := 0.0
	var wisps := false
	var shots_at := {12:"start",27:"hold",34:"release",43:"clear",58:"liftoff",75:"tower",89:"trail",110:"coastline",137:"drag",172:"turn",201:"shock",227:"split",249:"core"}
	for i in range(1,253):
		advance(1.0/12.0)
		await draw_frames(1)
		if i in shots_at:
			print(f.s.time, " s ", Orbit.metrics(f.s).alt," m ",Orbit.speed(f.s)," m/s")
			await capture(shots_at[i],1)
		if i == 100:
			scene.view_mode = "free"
			scene.rotation_frame = Basis(Vector3.UP,-0.65)*Basis(Vector3.RIGHT,-0.49)
			scene.zoom = 0.72
		if i == 139:
			scene.center_camera()
		if i > 50 and i < 204:
			for layer: MultiMeshInstance3D in scene.craft.condensation:
				if layer.visible:
					wisps = true
					check(layer.multimesh.mesh is QuadMesh and layer.multimesh.instance_count==132,
						"Individual wisps around the nose")
			for jet in scene.craft.side_plumes:
				if not jet.streaks:
					check(false,"Launch plumes have live trail emitters")
					return
				for path: Trail3D in jet.streaks.paths:
					lengths = maxf(lengths,path.get_current_length())
	print("Hot trails up to ",lengths," m")
	check(lengths > 0.25, "Trail heads move")
	check(wisps,"Condensation in dense air")
	check(f.s.stage == 1 and scene.craft.flame.jets.emitting,"Core takes over")
	advance(32.0)
	await capture("cutoff")
	for layer: MultiMeshInstance3D in scene.craft.condensation:
		check(not layer.visible,"No current above the atmosphere")
	check(not scene.craft.flame.visible and not scene.craft.flame.jets.emitting,"Particles stop at cutoff")
	print(shots, " launch and plume views: ",failures," failures")
	quit(1 if failures else 0)
