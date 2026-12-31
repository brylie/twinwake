# SPDX-License-Identifier: Apache-2.0
extends "res://tests/partners.gd"
## Play through both roles using actual local TCP, two camera positions,
## keyboard presses, held clicks, a module change and a return to the map.
const Yard := Flight.Yard
const LocalHost := preload("res://tests/freight_views.gd").LocalHost
const Frame := preload("res://game/world/service_frame.gd")
const AssemblyPilot := preload("res://tests/assembly_pilot.gd")
const HUD := preload("res://game/ui/yard_hud.gd")
# The harness alternates between two clients in one native viewport.
# Each client keeps its own key-down state across the other's inputs.
var drivers := [HUD.new(),HUD.new()]


func seat(who: int) -> void:
	await super(who)
	if game.page=="flight": game.view.yard = drivers[who-1]


func push_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event,true)
	exchange()


func push_button(id: String, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = down
	mouse.position = game.view.get_global_transform()*game.view.regions[id].get_center() if down else Vector2(26,212)
	root.push_input(mouse,true)
	exchange()


func pilot_key(who: int, code: Key) -> void:
	await seat(who)
	key(code)
	exchange()
	await draw_frames(3)


func still(who: int, title: String, dt: float=0.0, count: int=12) -> void:
	if dt>0: advance(dt)
	await seat(who)
	await capture(title,count)


func extend_module(kind: String) -> void:
	f = game.link.authority.flight
	await press(2,"guide:transfer_pallet")
	advance(Yard.LIFT+0.2)
	await pilot_key(1,KEY_V)
	await pilot_key(2,KEY_V)
	await pilot_key(2,KEY_F)
	await pilot_key(1,KEY_F)
	advance(8.5)
	await pilot_key(1,KEY_G)
	if kind=="truss":
		await pilot_key(1,KEY_F)
		await still(1,"transport",1.3,18)
		await pilot_key(1,KEY_G)
		await still(1,"loose",0.35)
		check(f.s.ops.fit.item=="loose" and not f.eva.suits["1"].auto,"inertial release cancels guided approach")
		await pilot_key(1,KEY_X)
		await pilot_key(2,KEY_T)
		await still(2,"reel",1.0,20)
		advance(9.0)
		await pilot_key(1,KEY_F)
		advance(8.0)
		await pilot_key(1,KEY_G)
	await pilot_key(1,KEY_F)
	await seat(2)
	push_key(KEY_F,true)
	await still(2,kind+"-upper",Yard.requested(f.s.ops.fit)/Yard.RATE)
	push_key(KEY_F,false)
	await pilot_key(2,KEY_F)
	await still(1,kind+"-align",6.5,26)
	check("guide:index_unit" in game.view.regions,"key alignment prompt")
	await pilot_key(1,KEY_Z)
	await still(1,kind+"-roll",0.44)
	await still(1,kind+"-match",1.8)
	check("guide:pulse_in" in game.view.regions,"prompt to give one pulse")
	await pilot_key(1,KEY_J)
	advance(2.6)
	await pilot_key(1,KEY_F)
	check(f.s.ops.fit.item=="fitted","seat "+kind)
	await seat(2)
	push_key(KEY_F,true)
	await still(2,kind+"-lower",Yard.requested(f.s.ops.fit)/Yard.RATE,22)
	push_key(KEY_F,false)
	await pilot_key(1,KEY_R)
	await pilot_key(1,KEY_F)
	await still(1,kind+"-test",1.3,39)
	check_probe(kind)
	advance(0.9)
	if kind=="truss":
		var crew := AssemblyPilot.new(game.link.authority)
		crew.beam()
		check(crew.error=="","Lift after service test "+crew.error)
		await still(2,"truss-secure")
	else: await fit_sections(kind)
	await pilot_key(1,KEY_V)
	await pilot_key(2,KEY_V)
	advance(13)
	await press(2,"guide:commission")
	await still(2,kind+"-opening",Yard.UNFOLD*0.52,20)
	await still(2,kind+"-online",Yard.UNFOLD,32)
	check(f.s.expedition.trip[kind],kind+" installed")
	var terminal = game.view.scene.operations.hub.terminal
	check(terminal.wings[0].is_visible_in_tree() and terminal.wings[5].is_visible_in_tree(),"solar wings unfolded")
	check(terminal.modules[0].is_visible_in_tree()==(kind=="pier"),"service berths")


func fit_sections(kind: String) -> void:
	var fit: Dictionary = f.s.ops.fit
	check("install" in fit and not fit.verified,"the test leaves physical sections to build")
	if failures: return
	await pilot_key(1,KEY_H)
	await still(1,"fit-guide-"+kind)
	await pilot_key(1,KEY_H)
	for step in Yard.Install.count(fit):
		var tag := kind+"-section-"+str(step)
		await pilot_key(1,KEY_F)
		await pilot_key(2,KEY_F)
		if step==0: await still(1,kind+"-skeleton",1.44,25)
		await still(2,tag+"-start",8.0,22)
		for who in [1,2]:
			await seat(who)
			check("guide:drive" in game.view.regions,"Both banks reachable "+tag+" "+str(who))
			if failures: return
			if who==1: push_key(KEY_F,true)
			else: push_button("guide:drive",true)
		var time := Yard.Install.travel(fit,0)
		await still(1,tag+"-feeding",time*0.56,28)
		check(fit.install.ends[0].driver==1 and fit.install.ends[1].driver==2,"Simultaneous feed screws")
		var one := Yard.Install.torque(fit,0)
		var two := Yard.Install.torque(fit,1)
		await still(1,tag+"-driver",time*0.44+one/Yard.RATE)
		var terminal = game.view.scene.operations.hub.terminal
		for i in 2:
			var screw: Node3D = terminal.screws[kind][i*Yard.Install.count(fit)+step]
			var tool: Node3D = game.view.scene.walkers[str(i+1)].gear
			check(tool.global_position.distance_to(screw.global_position)<0.012,tag+" tool seated "+str(i))
		push_key(KEY_F,false)
		await still(2,tag+"-closing",(two-one)/Yard.RATE)
		push_button("",false)
		check(fit.install.ends[0].step==step+1 and fit.install.ends[1].step==step+1,
			"Both sides of "+tag+" "+str(fit.install.ends)+" · held "+str([drivers[0].driving,drivers[1].driving]))
		if failures: return
	check(fit.verified,"all "+kind+" sections fitted")


func check_probe(kind: String) -> void:
	var rig = game.view.scene.walkers["1"]
	var unit: Node3D = game.view.scene.operations.hub.terminal.frames[kind].unit
	check(rig.gear.kind=="probe","tester in hand")
	var at := unit.to_global(Frame.TEST_PORT)
	check(rig.gear.global_position.distance_to(at)<0.01,"probe contacts "+kind)
	var grip: Vector3 = rig.gear.to_global(rig.gear.grip)
	var palm: Vector3 = rig.gloves[0].to_global(rig.Glove.HANDLE)
	check(grip.distance_to(palm)<0.035,"palm meets tester at "+str(grip.distance_to(palm)))


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	var local := LocalHost.new()
	local.folder = work
	game.link = local
	root.add_child(game)
	game.set_physics_process(false)
	await draw_frames()
	check(game.start_debug("loft"),"Start a developer exercise explicitly")
	game.change_page()
	f = local.authority.flight
	second.join("127.0.0.1",local.server.get_local_port())
	exchange()
	await still(2,"ready")
	check("assembly_lab" in second.state.vessel.expedition,"guest joins a ready exercise")
	await pilot_key(2,KEY_P)
	await capture("guide")
	check(game.view.drawer=="yard_help","EVA guide replaces empty training milestones")
	await press(2,"close")
	await press(2,"guide:transfer_pallet")
	await still(1,"lift",Yard.LIFT*0.60)
	await still(2,"boom",Yard.LIFT*0.40+0.2)
	await pilot_key(1,KEY_V)
	await still(1,"hatch")
	await press(2,"guide:eva")
	await pilot_key(1,KEY_F)
	await pilot_key(2,KEY_F)
	await still(1,"rack",7.5)
	check("guide:grab" in game.view.regions,"grab prompt")
	click("yard:target")
	exchange()
	await still(1,"held")
	check(f.s.ops.fit.holder==1 and f.eva.suits["1"].load_kg>0,"unit picked up")
	var rig = game.view.scene.walkers["1"]
	var unit: Node3D = game.view.scene.operations.hub.terminal.frames.loft.unit
	for i in range(2):
		var grip: Vector3 = unit.to_global(Vector3(Frame.HANDLE_X*(1 if i==0 else -1),0,Frame.HANDLE_Z))
		var glove: Vector3 = rig.gloves[i].to_global(rig.Glove.HANDLE)
		check(glove.distance_to(grip)<0.035,"handles meet gloves at "+str(glove.distance_to(grip)))
	await pilot_key(1,KEY_F)
	await still(2,"bolt",1.3,25)
	push_key(KEY_F,true)
	await still(2,"upper",Yard.requested(f.s.ops.fit)/Yard.RATE)
	check(f.s.ops.fit.driver==2,"guest driver engaged")
	push_key(KEY_F,false)
	check(f.s.ops.fit.bolts==1,"clutch on release")
	await pilot_key(2,KEY_F)
	await still(1,"standoff",5,26)
	await pilot_key(1,KEY_J)
	await still(1,"closing",1.25)
	await still(1,"aligned",1.33)
	await pilot_key(1,KEY_F)
	check(f.s.ops.fit.item=="fitted","seat on mark")
	await still(2,"lower")
	push_button("guide:drive",true)
	await still(2,"socket",Yard.requested(f.s.ops.fit)/Yard.RATE,18)
	var tech = game.view.scene.walkers["2"]
	check(tech.gear.kind=="driver","wears portable driver")
	var pin: Node3D = game.view.scene.operations.hub.terminal.frames.loft.heads[1]
	check(tech.gear.global_position.distance_to(pin.global_position)<0.01,"tool contacts bolt")
	push_button("",false)
	check(f.s.ops.fit.bolts==2,"dragging off the button still ends the pull")
	await pilot_key(1,KEY_R)
	await still(1,"joint")
	await pilot_key(1,KEY_F)
	await still(1,"testing",0.9,39)
	check_probe("loft")
	await still(1,"tested",1.3)
	await fit_sections("loft")
	await pilot_key(2,KEY_V)
	await pilot_key(1,KEY_V)
	await still(1,"boarding",2)
	await still(2,"inside",10)
	await press(2,"guide:commission")
	await still(1,"expand",2)
	await still(1,"installed",Yard.UNFOLD-1.6)
	check(f.s.expedition.trip.depot,"habitat enters service")
	await press(1,"guide:menu")
	await capture("choose")
	await press(1,"restart_eva:truss")
	await still(2,"truss")
	check(second.state.vessel.ops.manifest.slots[0].kind=="truss","new lab on both computers")
	await extend_module("truss")
	await press(1,"menu")
	await press(1,"restart_eva:pier")
	await still(1,"pier")
	await extend_module("pier")
	await press(1,"menu")
	await press(1,"hangar")
	await press(1,"program")
	await press(1,"program:waystation")
	await capture("map")
	await press(2,"brief:courier")
	await capture("locked")
	await press(2,"need:annex")
	await capture("branch")
	check(game.view.lessons.selected=="annex" and local.state.records.is_empty(),"browse prerequisites without touching saves")
	second.stop()
	game.view.link = local
	await stop_renderer()
	print(shots," EVA assembly views: ",failures," failures")
	quit(int(failures>0))
