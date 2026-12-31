# SPDX-License-Identifier: Apache-2.0
extends "res://tests/yard_views.gd"
## Short exercise from the title page through actual host and guest input,
## including a whole lift using only ordinary full-strength pack commands.
const Beam := Yard.Beam
const Motion := Beam.Motion
var packs := [preload("res://game/ui/eva_controls.gd").new(),preload("res://game/ui/eva_controls.gd").new()]


func hands(tag: String) -> void:
	var beam = game.view.scene.operations.hub.terminal.bridge
	check(beam.visible and not beam.tug.visible,tag+" crew carry without the solo tug")
	for i in 2:
		var wearer = game.view.scene.walkers[str(i+1)]
		for j in 2:
			var palm: Vector3 = wearer.gloves[j].to_global(wearer.Glove.HANDLE)
			var bar: Node3D = beam.handles[i*2+1-j]
			check(bar.global_position.distance_to(palm)<0.035,tag+" hand "+str([i,j,bar.global_position.distance_to(palm)]))


func jets(control: String, dt: float) -> void:
	# Two independent flight controls. Exercise the same mappings as
	# WASD / Space / Shift, even from the guest's oblique suit camera.
	for who in [1,2]:
		game.view.link = game.link if who==1 else second
		game.view.scene.local_seat = str(who)
		game.view.pressed_id = "suit:"+control if control!="" else ""
		game.view.jets = packs[who-1]
		game.view.present(0.11,true)
		exchange()
	advance(dt)
	exchange()


func brake() -> void:
	jets("",0.0)
	await pilot_key(1,KEY_X)
	await pilot_key(2,KEY_X)
	advance(1.63)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	var local := LocalHost.new()
	local.folder = work
	game.link = local
	root.add_child(game)
	game.set_physics_process(false)
	await capture("exercises")
	check(game.start_debug("beam"),"Start a developer exercise explicitly")
	game.change_page()
	f = local.authority.flight
	second.join("127.0.0.1",local.server.get_local_port())
	exchange()
	await still(2,"ready")
	check("beam" in second.state.vessel.ops.fit,"joined in the middle of construction")
	var b: Dictionary = f.s.ops.fit.beam
	await pilot_key(2,KEY_V)
	await pilot_key(1,KEY_V)
	await pilot_key(1,KEY_P)
	await capture("guide")
	await pilot_key(1,KEY_P)
	await pilot_key(2,KEY_F)
	await pilot_key(1,KEY_F)
	await still(2,"approach",8.0,28)
	await pilot_key(2,KEY_G)
	await still(2,"right",0.5)
	check(b.phase=="rack" and b.ends[1].held and not b.ends[0].held,"single end retained at rack")
	await pilot_key(1,KEY_G)
	await pilot_key(1,KEY_R)
	await still(1,"lift",0.35,27)
	hands("held")
	for who in [1,2]: await pilot_key(who,KEY_Z)
	check(b.ends[0].level and b.ends[1].level,"level assist agreed")
	for i in 32:
		jets("up",0.1)
		if i==17:
			jets("",0.0)
			await still(2,"midway",0.0,13)
			hands("interpolated")
	await brake()
	await still(1,"above")
	var miss := Motion.GOAL-Spacewalk.position(b.body)
	check(absf(miss.x)<0.01 and absf(miss.y)<0.1 and miss.z< -0.91,"matched Space then X "+str(miss))
	if failures: return
	for i in 10: jets("in",0.105)
	await brake()
	await still(2,"close")
	hands("near")
	check(Beam.can_pin(b,0) and Beam.can_pin(b,1),"matched W and X reach both catches "+str(b.body))
	if failures: return
	await pilot_key(2,KEY_F)
	await still(1,"pivot",0.28)
	check(b.pin==1 and b.phase=="flight","right end catches first")
	await pilot_key(1,KEY_F)
	await still(2,"clamps",0.32)
	await still(2,"seated",0.56)
	check(b.phase=="bolts" and not second.state.suits["2"].coupled,"lock releases both grips")
	await pilot_key(2,KEY_R)
	for who in [1,2]: await pilot_key(who,KEY_F)
	await still(2,"socket",7.5,26)
	check("guide:drive" in game.view.regions,"guest can drive the right bolt")
	push_button("guide:drive",true)
	await seat(1)
	push_key(KEY_F,true)
	await still(1,"left-torque",Beam.TORQUE[0]/Beam.RATE,38)
	check(b.ends[0].driver==1 and b.ends[1].driver==2,"two active drivers")
	for i in 2:
		var gear: Node3D = game.view.scene.walkers[str(i+1)].gear
		var head: Node3D = game.view.scene.operations.hub.terminal.bridge.heads[i]
		check(head.global_position.distance_to(gear.global_position)<0.012,"driver on its own bolt "+str(i))
	push_key(KEY_F,false)
	await still(2,"right-torque",(Beam.TORQUE[1]-Beam.TORQUE[0])/Beam.RATE)
	check(b.ends[0].done and not f.s.ops.fit.verified,"first bolt alone is insufficient")
	push_button("",false)
	await still(1,"secured")
	check(b.phase=="fixed" and second.state.vessel.ops.fit.verified,"both fasteners across TCP")
	for who in [1,2]: await pilot_key(who,KEY_V)
	advance(14.0)
	await press(2,"guide:commission")
	await still(2,"array",Yard.UNFOLD*0.68,25)
	await still(1,"online",Yard.UNFOLD,27)
	check(second.state.vessel.expedition.trip.truss,"shared success")
	await press(1,"menu")
	await press(1,"restart_eva:beam")
	await still(1,"reset")
	check(second.state.vessel.ops.fit.beam.phase=="rack","retry seats an unmodified new beam")
	second.stop()
	game.view.link = local
	await stop_renderer()
	print(shots," two-ended lift views: ",failures," failures")
	quit(int(failures>0))
