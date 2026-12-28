# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Verify the actual rendered attachment all the way from assembly
## through the change of reference frame, lunar liftoff and redocking.
const Pilot := preload("res://tests/pilot.gd")
const Rig := preload("res://game/world/rig.gd")
const Size := Assembly.Size
var pilot := Pilot.new()


func shot(tag: String) -> void:
	game.link.sync()
	game.view.scene.last_span = -1.0
	await capture(tag,4)


func envelope(craft: Rig) -> void:
	var lander := craft.lander
	var point := lander.position
	check(point==Vector3.UP*Size.LARK_ORIGIN and lander.get_parent()==craft.parts[0],"direct axial attachment")
	check(absf(point.y-Size.LARK_AFT-Size.COLLAR)<0.00001,"aft seal mates to nose")
	check(absf(craft.docking_height()-craft.ports[0]-point.y-Size.PORT)<0.00001,"exposed forward collar")
	var shell := craft.fairing
	var outer := shell.halves[0].get_child(0) as MeshInstance3D
	var profile: PackedVector3Array = outer.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var closest := INF
	var where := Vector3.ZERO
	var origin := shell.global_transform.affine_inverse()
	for item: Node3D in lander.find_children("*","Node3D",true,false):
		if not item.visible: continue
		var mesh: Mesh
		var positions := []
		if item is MeshInstance3D:
			mesh = item.mesh
			positions.append(Transform3D.IDENTITY)
		elif item is MultiMeshInstance3D:
			mesh = item.multimesh.mesh
			for i in range(item.multimesh.instance_count):
				positions.append(item.multimesh.get_instance_transform(i))
		if not mesh: continue
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for instance: Transform3D in positions:
			var local := origin*item.global_transform*instance
			for vertex: Vector3 in vertices:
				var p := local*vertex
				var j := profile.size()-49
				while j>=49 and profile[j-49].y<p.y: j -= 49
				if j<49: continue
				var above := profile[j-49]
				var below := profile[j]
				var r := remap(p.y,below.y,above.y,below.z,above.z)
				var gap := r-shell.SKIN-Vector2(p.x,p.z).length()
				if gap<closest:
					where = p
					closest = gap
	print("Fairing margin ",closest," m at ",where)
	check(closest>0.01,"all flight hardware clears the fairing liner")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	# Check the larger cover with both of the outpost's first building
	# kits aboard. Keep the two-seat flight below on the smaller cover.
	var xl := Rig.new()
	root.add_child(xl)
	var heavy := Pilot.Program.freighter(1,Assembly.Cargo.plan("grid","habitat"),"heavy")
	xl.build(heavy,heavy.parts.size())
	envelope(xl)
	check(xl.lander.berths.size()==2 and xl.lander.inventory==["grid","habitat"],"both lander racks occupied")
	xl.free()
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.change_page()
	await draw_frames(4)
	click("modules")
	await draw_frames()
	for kind: String in ["solar","radio","port","lander"]:
		click("kit:"+kind)
		await draw_frames()
	await capture("exposed")
	var d := game.link.authority.design
	envelope(game.view.scene.craft)
	click("fairing")
	await capture("covered")
	check(game.view.scene.craft.fairing.visible,"preview the launch cover")
	click("fairing")
	await draw_frames()
	click("kit:bay")
	await draw_frames()
	click("cargo:relay")
	await capture("two-loads")
	click("label:"+str(d.lander.id))
	await draw_frames()
	check(game.view.selected.id==d.lander.id,"reserve Lark by axial label")
	click("freight:scout")
	await capture("trail")
	envelope(game.view.scene.craft)
	click("freight:empty")
	await draw_frames()
	var zoom: float = game.view.scene.camera.size
	click("part:"+str(d.parts[2].id))
	await draw_frames()
	click("plus:length")
	await capture("resized")
	check(is_equal_approx(zoom,game.view.scene.camera.size),"stable VAB scale after length edit")
	click("minus:length")
	await draw_frames()
	click("launch")
	game.change_page()
	f = game.link.authority.flight
	if not f:
		check(false,"reached launch pad")
		return
	await shot("pad")
	var scene = game.view.scene
	var craft: Rig = scene.craft
	check(craft.fairing.visible and craft.fore==Size.FAIRING_TIP,"cover fitted on pad")
	click("guide:ignite")
	advance(10.0)
	await shot("climb")
	for j in range(500):
		if f.s.ops.fairing_at>=0: break
		advance(0.1)
	advance(0.87)
	await shot("split")
	check(craft.fairing.visible and craft.fairing.halves[0].position.x>1.5,"two shells part")
	advance(1.48)
	await shot("open")
	advance(9.0)
	await shot("vacuum")
	check(not craft.fairing.visible and craft.lander.visible,"Lark stays with upper stage")
	for i in range(600):
		if f.s.mode=="manual": break
		advance(0.25)
	if f.s.stage+1<f.stages.size():
		game.link.send({"op":"stage"})
		advance(3)
	pilot.host = game.link.authority
	pilot.host.join()
	pilot.f = f
	pilot.power()
	key(KEY_O)
	await shot("payloads")
	key(KEY_O)
	pilot.act("open_bay",{},2)
	advance(2.1)
	await shot("bay")
	pilot.act("deploy_sat",{},2)
	advance(3.9)
	await shot("relay")
	pilot.act("signal",{},2)
	pilot.act("close_bay",{},2)
	advance(2.1)
	pilot.act("plan")
	pilot.go_plan()
	pilot.coast_to_guard()
	pilot.act("plan")
	pilot.go_plan()
	advance(4.0)
	check(pilot.failures==0 and f.s.body==Orbit.MOON,"combined payload flight captured")
	if pilot.failures: return
	await shot("cruise")
	key(KEY_O)
	await shot("stage-budget")
	check("detach" in game.view.regions,"separation available in Operations")
	key(KEY_O)
	var pose := craft.global_transform.affine_inverse()*craft.lander.global_transform
	key(KEY_SPACE)
	check(not f.s.lander.is_empty(),"Space separates the next stage on the pilot's command")
	await shot("release")
	var module: Rig.Lark = scene.operations.module
	var detached := craft.global_transform.affine_inverse()*module.global_transform
	print("Separation change ",1000.0*detached.origin.distance_to(pose.origin)," mm, ",detached.basis.get_rotation_quaternion().angle_to(pose.basis.get_rotation_quaternion())," rad")
	check(detached.basis.is_equal_approx(pose.basis) and detached.origin.distance_to(pose.origin)<0.001,"no jump or flip at the separation plane")
	check(not craft.lander.visible and module.visible and craft.visible,"one active lander")
	advance(1.3)
	await shot("springs")
	pilot.act("gear",{},2)
	advance(3.3)
	await shot("jets")
	check(not module.plumes[0].visible and not module.plumes[1].visible,"no fire during separation")
	advance(4.9)
	await shot("brake")
	check(module.plumes[0].visible and module.plumes[1].visible,"two engines lit once clear")
	advance(3.1)
	await shot("engines")
	for i in range(1000):
		if f.s.lander.phase!="descent": break
		advance(0.3)
	await shot("surface")
	check(f.s.lander.phase=="surface" and not f.s.impacted,"landed")
	pilot.act("sample_rock",{},2)
	advance(3.2)
	pilot.act("ascend")
	advance(1.1)
	await shot("ascent")
	for i in range(200):
		if f.s.lander.phase=="parking": break
		advance(1.0)
	advance(6.0)
	pilot.act("plot_join")
	for i in range(2): pilot.coast_to_guard()
	pilot.host.leave()
	advance(3.0)
	await shot("approach")
	check("guide:rejoin" in game.view.regions,"auto docking remains available")
	click("guide:fly_join")
	advance(0.1)
	await shot("offset")
	if not "approach" in f.s.lander:
		check(false,"manual docking started")
		return
	var o: Dictionary = f.s.lander.approach
	key(KEY_R)
	await shot("port")
	check(scene.view_mode=="port" and "slide_in" in game.view.regions,"port view and solo control")
	key(KEY_DOWN)
	advance(0.2)
	await shot("translate")
	check(o.demand<0 and o.translation<0,"arrow fires local RCS")
	click("guide:close_target")
	for i in range(125):
		advance(0.1)
		if Flight.Rendezvous.stopping_point(o).length()<=0.115: break
	await shot("aim")
	key(KEY_X)
	advance(4.5)
	await shot("aligned")
	check(Flight.Rendezvous.aligned(o) and o.state=="ready","brake, hold 9 m")
	click("guide:final")
	advance(12)
	await shot("creep")
	key(KEY_S)
	advance(0.8)
	await draw_frames()
	key(KEY_S)
	advance(0.8)
	check(o.pace==0,"select gentle closing speed")
	for i in range(420):
		if f.s.lander.is_empty() or f.s.lander.gap-f.s.lander.contact<0.24: break
		advance(0.1)
	key(KEY_R)
	await shot("contact")
	var front := module.to_global(Vector3.UP*Size.PORT)
	var nose := craft.to_global(Vector3.UP*craft.docking_height())
	check(front.distance_to(nose)<0.26,"dock at front collar")
	advance(2.4)
	await shot("soft")
	check(o.state=="capture" and is_equal_approx(module.ring_slide.position.y,Size.PORT-0.02+Flight.Rendezvous.TRAVEL),"spring reaches out")
	click("guide:dock")
	advance(1.40)
	await shot("locking")
	check(module.dogs.front().rotation.x<module.dogs.back().rotation.x,"clamp sequence")
	advance(0.5)
	pilot.host.join()
	await shot("latched")
	check(f.s.lander.phase=="handover" and f.s.ops.spent.is_empty(),"latched during transfer")
	check(Link.valid_snapshot(JSON.parse_string(JSON.stringify(game.link.state))),"docked telemetry reaches both seats")
	check(module.to_global(Vector3.UP*Size.PORT).distance_to(craft.to_global(Vector3.UP*craft.docking_height()))<0.01,"port alignment during handover")
	advance(Flight.Lander.HANDOVER)
	await shot("transfer")
	check(module.visible and not craft.lander.visible and f.s.lander.is_empty(),"lander visible through handover")
	advance(4.8)
	await shot("drift")
	check(module.position.length()>11.0,"empty lander coasts away")
	key(KEY_O)
	await shot("spent")
	key(KEY_O)
	key(KEY_M)
	await shot("spent-map")
	key(KEY_M)
	pilot.come_home("")
	await shot("recovered")
	check(f.s.recovery.phase=="splash" and not module.visible and not is_instance_valid(scene.forward_debris),"only the recovery pod reaches Ardin")
	check(pilot.failures==0,"pilot commands")
	await stop_renderer()
	print(shots," Lark views: ",failures," failures")
	quit(1 if failures else 0)
