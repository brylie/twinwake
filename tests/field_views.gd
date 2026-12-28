# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
const Driver := preload("res://tests/driver.gd")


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
	check(Driver.travel(game.link.authority,Driver.Ground.site_at(0)),"Climb")
	game.link.sync()
	await capture("crest")
	scene.view_mode = "aerial"
	await capture("top")
	check(Driver.scan(game.link.authority,0),"Read light and ice")
	game.link.sync()
	await capture("readings")
	key(KEY_M)
	await capture("sites")
	print(shots," field views: ",failures," failures")
	quit(int(failures>0))
