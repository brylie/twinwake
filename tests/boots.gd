# SPDX-License-Identifier: Apache-2.0
extends "res://tests/field_views.gd"
## Follow campus links and keyboard controls and inspect both cameras.
const Hiker := Driver.Hiker
const Walk := Hiker.Walk
const Tools := Hiker.Tools
const Materials := preload("res://game/ui/regolith_hud.gd")
var holding_tool := false


func hold(code: Key, pressed: bool) -> void:
	if code==KEY_F: holding_tool = pressed
	super(code,pressed)


func keep_trigger() -> void:
	# Opening another game window can clear Godot's synthetic key state
	# between screenshots. This seat is simulating an uninterrupted hold.
	if holding_tool and not Input.is_key_pressed(KEY_F): hold(KEY_F,true)


# Simulate a foreground seat even if the build machine is running another
# window. Test the actual focus-loss transition separately below.
func draw_frames(count: int=2) -> void:
	if game.page!="flight":
		await super(count)
		return
	game.view.set_process(false)
	for i in range(count):
		keep_trigger()
		game.view.present(1.0/30.0,true)
		await process_frame
	await RenderingServer.frame_post_draw
	keep_trigger()


func key_steps(code: Key, ticks: int, release: bool=true) -> void:
	hold(code,true)
	control_steps(ticks)
	if release:
		hold(code,false)
		control_steps(1)


func inspect_gloves(phase: String) -> void:
	var suit = game.view.scene.operations.ground_crew["1"]
	for i in 2:
		var d := -1.0 if i==0 else 1.0
		var hand: Basis = suit.global_basis.inverse()*suit.gloves[i].global_basis
		check(-d*hand.z.x>0.76,phase+" palm faces thigh "+str(i))
		check(d*hand.x.z>0.30,phase+" thumb points forward "+str(i))
		check(hand.y.dot((suit.global_basis.inverse()*suit.elbows[i].global_basis).y)>0.98,phase+" straight wrist "+str(i))


func inspect_suit(tool: String) -> void:
	var model = game.view.scene.operations.ground_crew["1"]
	var site = game.view.scene.operations.site
	check(model.implement.visible,"Visible "+tool)
	for i in range(2):
		var grip: Vector3 = model.gloves[i].to_global(model.Glove.HANDLE)
		var bar: Vector3 = model.implement.to_global(Vector3(0.188*(-1 if i==0 else 1),0,0))
		var gap := grip.distance_to(bar)
		var foot: Vector3 = site.to_local(model.boots[i].to_global(Vector3.DOWN*model.Size.SOLE))
		var height: float = foot.y-site.ground.elevation(Vector2(foot.x,foot.z))
		print("Glove gap ",tool," ",i," ",snappedf(gap,0.001)," m, sole height ",snappedf(height,0.001)," m")
		check(gap<0.042 and absf(height)<0.046,"Contact with "+tool+" and ground")


func manual_work(tool: String, slot: int, frames: int) -> void:
	var e: Dictionary = f.s.expedition
	check(Hiker.go(game.link.authority,1,Tools.point(e,tool,slot,true)),"Walk to "+tool)
	advance(0.13)
	await draw_frames(3)
	key(KEY_C)
	await draw_frames()
	if tool=="driver" and slot==0:
		key_steps(KEY_F,13,false)
		check(e.walkers["1"].age>=Tools.LOW,"Inside torque band")
		game.view.present(1.0/30.0,false)
		advance(0.1)
		check(e.walkers["1"].tool=="" and e.build.anchors.is_empty(),"Focus loss aborts without applying torque")
		hold(KEY_F,false)
		control_steps(1)
	key_steps(KEY_F,frames,false)
	check(e.walkers["1"].tool==tool,"Use "+tool)
	var name := tool+"-"+str(slot)
	if tool=="mount": name += "-"+str(e.build.courses[slot])
	await capture(name,15)
	inspect_suit(tool)
	if slot==0:
		key(KEY_F2)
		var scene = game.view.scene
		scene.orbit_drag(Vector2(-148,-16))
		scene.zoom = 1.48
		await capture(name+"-close" if tool=="mount" else tool+"-close")
		key(KEY_F2)
	if tool not in ["driver","sinter"]: control_steps(maxi(13,ceili(10*Tools.SECONDS[tool])-frames+2))
	hold(KEY_F,false)
	control_steps(1)
	await draw_frames(3)
	check(e.walkers["1"].tool=="","Stow "+tool)


func finish_tools() -> void:
	var host := game.link.authority
	var e: Dictionary = f.s.expedition
	var tool: String = Tools.FINISH[e.project]
	check(Hiker.gather(host),"Collect remaining stock from Trail")
	for job: Array in Hiker.steps(e):
		var i: int = job[1]
		check(Hiker.go(host,1,Tools.point(e,job[0],i,true)),"On site "+str(job))
		if failures: return
		if job[0]!=tool:
			check(Hiker.work(host,1,job[0],i),"Install "+str(job))
			continue
		advance(0.13)
		await draw_frames(3)
		key(KEY_C)
		key_steps(KEY_F,roundi(Tools.mark(tool,i)*10)+(6 if tool=="pressure" else 0),false)
		var w: Dictionary = e.walkers["1"]
		check(w.tool==tool,"Trigger at "+str(job))
		if failures: return
		if tool=="pressure":
			await capture("overpressure-"+str(i),8)
			check(not Tools.matched(tool,i,w.age),"Beyond the pressure window")
			key_steps(KEY_SHIFT,12,false)
			check(w.reverse and Tools.matched(tool,i,w.age),"Shift vents into the green sector")
		await capture(tool+"-"+str(i),12)
		inspect_suit(tool)
		var model = game.view.scene.operations.ground_crew["1"]
		check(model.implement.valve.visible==(tool=="pressure") and model.implement.shoe.visible==(tool=="crimp"),"Distinct working head")
		hold(KEY_F,false)
		hold(KEY_SHIFT,false)
		control_steps(1)
		check(w.result==Tools.SEALED[tool],"Release "+str(job)+" "+w.result)
	check(e.build.stage=="ready" and host.command(1,{"op":"test_kit"})=="","Tool work completed")


func excavate() -> void:
	var host := game.link.authority
	var e: Dictionary = f.s.expedition
	var r: Dictionary = e.rover
	check(Materials.drive_keys(r,Vector2.DOWN)=="S" and Materials.drive_keys({"yaw":PI},Vector2.DOWN)=="W","Approach the south cut from either heading")
	check(Materials.drive_keys({"yaw":0.5},Vector2.DOWN)=="S + D" and Materials.drive_keys({"yaw":0.5},Vector2.UP)=="W + A","Reverse steering cue")
	host.leave()
	advance(0.25)
	await capture("soil-guide")
	key(KEY_R)
	key_steps(KEY_S,44,false)
	await capture("soil-cut",8)
	check(r.scoop and r.hopper>15 and r.hopper<180,"Drum takes soil only after leaving the apron")
	var rig = game.view.scene.operations.rover.collector
	check(rig.visible and rig.powder.visible and rig.drums.size()==2,"Two exposed rotors and loaded hopper")
	check(game.view.scene.operations.tracks.furrows>5,"Cuts under the drums")
	hold(KEY_S,true)
	control_steps(55)
	hold(KEY_S,false)
	control_steps(3)
	await capture("soil-full")
	check(not r.scoop and r.hopper==180 and r.speed==0,"Trip interlock with a full load")
	var surface = game.view.scene.operations.site.terrain
	var gate := Driver.Ground.site_at(e.site)
	check(surface.get_shader_parameter("receiving")==Vector3(gate.x,gate.y,Tools.Soil.DROP),"Ground guide matches the unloading radius")
	hold(KEY_W,true)
	var warned := false
	for i in 100:
		control_steps(1)
		var delta := Driver.Rover.position(r)-Driver.Ground.site_at(e.site)
		if Materials.brake_now(r,delta):
			warned = true
			check(not Materials.brake_now(r,-delta),"No brake cue when leaving the worksite")
			break
	check(warned,"Brake cue before reaching the site with a loaded rover")
	await capture("soil-brake")
	hold(KEY_W,false)
	key_steps(KEY_SPACE,34)
	await capture("soil-stop")
	check("field:tip_hopper" in game.view.regions,"Beacon transfer in range")
	click("field:tip_hopper")
	control_steps(14)
	await capture("soil-unload")
	check(r.unload>0 and rig.bin.rotation.x>0.83 and game.view.scene.operations.camp.press.hose.visible,"Tip bed and feed the site")
	control_steps(17)
	check(r.hopper==0 and e.regolith.kg==180,"Load transferred to stock once")
	var camp = game.view.scene.operations.camp
	await draw_frames(3)
	check(camp.cargo_pad.visible and camp.bin_reading==180 and camp.bin_bars[2].visible and not camp.bin_bars[3].visible,"Three visible charges in the receiving bin")
	host.join()
	advance(0.2)
	await capture("soil-ready")
	check(surface.get_shader_parameter("receiving")==Vector3.ZERO,"Transfer guide clears after delivery")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up photos")
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host on loopback")
	game.link.authority.debug_shortcuts = true
	var host := game.link.authority
	host.join()
	game.link.show_campus = true
	game.link.sync()
	game.change_page()
	await capture("campus-builder",5)
	click("builder_lab")
	game.change_page()
	f = host.flight
	advance(0.4)
	await capture("yard",8)
	key(KEY_H)
	await capture("driver-help")
	check(not game.view.regions["field:step_out"].intersects(game.view.regions["field:controls"]),"Exit remains accessible with help open")
	key(KEY_H)
	var e: Dictionary = f.s.expedition
	check(e.job=="builder","Building exercise")
	key(KEY_B)
	await capture("plan")
	var board = game.view.field.board
	check(board.showing,"Open site plan")
	key(KEY_RIGHT)
	key(KEY_E)
	await capture("move")
	check(board.warning=="","Valid footprint")
	var drawing: Dictionary = board.draft.duplicate(true)
	key(KEY_I)
	await capture("parts-locked")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(board.showing and board.listing and board.draft==drawing and e.layout!=drawing,"Parts do not edit or apply the drawing")
	click("plan:parts")
	await draw_frames()
	check(not board.listing and board.draft==drawing,"Back to pending drawing")
	click("plan:apply")
	await draw_frames()
	check(e.layout.habitat[0]==7.5,"Applied shared plan")
	key(KEY_B)
	await draw_frames()
	var invalid: Vector2 = board.centre
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = invalid
		root.push_input(mouse,true)
	await capture("red")
	check(board.warning!="" and not game.view.regions.has("plan:apply"),"Cannot block unloading zone")
	key(KEY_ESCAPE)
	await draw_frames()
	await excavate()
	if failures: return
	key(KEY_V)
	advance(0.18)
	await capture("out",6)
	if not e.walkers.has("1"): check(false,"Suit left rover"); return
	var scene = game.view.scene
	check(scene.on_foot and not scene.operations.rover.riders[0].visible and scene.operations.rover.riders[1].visible,"One seated, one outside")
	inspect_gloves("Standing")
	await level_camera("Moonwalk")
	var chase = scene.rotation_frame
	var face: Vector3 = scene.operations.ground_crew["1"].global_basis.z
	scene.view_mode = "free"
	scene.rotation_frame = Basis(Vector3.UP,atan2(face.x,face.z)+0.18)*Basis(Vector3.RIGHT,-0.10)
	scene.zoom = 1.06
	await capture("gloves-front",11)
	key(KEY_C)
	await draw_frames(4)
	check(scene.rotation_frame.is_equal_approx(chase),"Restore moonwalk heading after inspection")
	check(scene.operations.rover.driver==2,"Right-hand sticks take over when left seat steps out")
	key(KEY_SPACE)
	advance(0.62)
	await capture("hop")
	check(not e.walkers["1"].grounded,"Low gravity")
	inspect_gloves("Jumping")
	advance(0.98)
	key_steps(KEY_D,5,false)
	await capture("stride",5)
	inspect_gloves("Mid-stride")
	key_steps(KEY_D,2)
	control_steps(3)
	await capture("walk")
	check(e.walkers["1"].metres>0.42,"Walk with keyboard")
	inspect_gloves("Walking")
	key(KEY_M)
	await capture("walk-map")
	click("field:route_2")
	await capture("bearing")
	var nav = game.view.field.boots
	check(nav.route==2 and not nav.show_map and e.waypoint==-1,"Private navigation preserves the driver's route")
	key(KEY_0)
	await capture("find-trail")
	check(nav.route==0 and nav.destination(e,"1",0).at==Driver.Rover.position(e.rover),"Return bearing")
	key(KEY_5)
	await draw_frames()
	check(nav.route==5 and nav.destination(e,"1",5).name=="Habitat","Guide to the current project")
	click("field:clear_bearing")
	check(nav.route==-1,"Clear bearing")
	key(KEY_H)
	await capture("help")
	key(KEY_H)
	key(KEY_T)
	await capture("above")
	key(KEY_C)
	await draw_frames()
	var other_board := preload("res://game/ui/site_board.gd").new()
	other_board.open(game.view,true)
	await manual_work("level",0,10)
	await capture("pad")
	check(e.build.stage=="pave","Finished levelling before testing the partner's drawing")
	check(other_board.revision!=other_board.rev(game.view),"Partner drawing becomes stale after levelling")
	other_board.select(game.view,"grid")
	other_board.select(game.view,"habitat")
	other_board.move_to(Vector2(8,-2))
	check("habitat" in other_board.locked and other_board.draft==e.layout,"Changing kits restores both plan and foundation locks")
	for i in 2:
		await manual_work("sinter",i,roundi(10*Tools.mark("sinter",i)*93.0/Driver.Ground.SITES[e.site].sun))
		check(i in e.build.fired,"Fire one stack per side")
		var camp = game.view.scene.operations.camp
		var sled = camp.bundles[i]
		var inside: float = sled.position.z
		advance(0.54)
		await capture("sled-"+str(i),4)
		check(sled.visible and camp.press.shrouds[i].rotation.x < -1.49 and sled.position.z>inside+0.15,"Door swings clear and stack emerges")
		advance(0.47)
		await capture("blocks-"+str(i))
		check(is_equal_approx(sled.position.z,Tools.point(e,"lift",i).y),"Block tray at handle position")
		await manual_work("lift",i,7)
		await capture("carrying-"+str(i),10)
		await manual_work("lay",i,21)
		await capture("footings-"+str(i))
		if i==0:
			key(KEY_B)
			await capture("materials")
			check(board.listing,"After surveying, the site board opens on the material ledger")
			key(KEY_B)
			await draw_frames()
	check(e.build.stage=="anchor" and e.regolith.kg==60,"Twelve blocks down before anchoring")
	await manual_work("driver",0,14)
	check(e.build.anchors==[0],"Correct release pressure")
	await manual_work("driver",1,14)
	await capture("frame")
	key(KEY_B)
	await capture("parts")
	check(board.listing and game.view.regions.has("plan:parts"),"Two cases and targets on the active site plan")
	key(KEY_B)
	await draw_frames()
	for i in [1,0]:
		check(Hiker.stock(host,1,i),"Carry a pack across the site")
		advance(0.13)
		key(KEY_C)
		await capture("pack-"+str(i),16)
		var model = game.view.scene.operations.ground_crew["1"]
		check(model.pack_case.visible and not model.implement.visible,"Carrying a single physical case")
		for j in 2:
			var palm: Vector3 = model.gloves[j].to_global(model.Glove.HANDLE)
			var grip: Vector3 = model.pack_case.to_global(Vector3.RIGHT*(j*2-1)*model.Case.WIDTH)
			check(palm.distance_to(grip)<0.042,"Glove on case handle")
		for step in Tools.STOPS:
			await manual_work("mount",i,15)
			check(e.build.courses[i]==step+1,"One set of fittings per trigger at "+str(step))
			if i==0 and step==0:
				key(KEY_B)
				await capture("parts-used")
				check(board.listing and e.build.courses==[1,3] and Tools.carried(e,0)=="1","View the held and empty cases together")
				key(KEY_ESCAPE)
				await draw_frames()
		await manual_work("welder",i,13)
	check(e.build.stage=="ready","Made both seams")
	await capture("ready")
	key(KEY_B)
	await capture("parts-done")
	key(KEY_B)
	await draw_frames()
	key(KEY_F)
	advance(2.4)
	await capture("test",42)
	check(e.phase=="commission","Start instruments from the ground")
	check(e.walkers["1"].fade==0.0,"Last weld notice clears before the next task")
	check(Driver.configure(host),"Pressurise cabin")
	advance(0.5)
	await capture("habitat")
	check(scene.on_foot and scene.operations.camp.habitat.position.x==7.5,"Return to suit at hand placed base")
	for k in range(2):
		await finish_tools()
		if failures: return
		check(Driver.configure(host),"Build rest of base")
		advance(0.32)
		await draw_frames(2)
	key(KEY_T)
	scene.zoom = 0.62
	await capture("colony")
	key(KEY_C)
	key(KEY_0)
	await capture("return-bearing")
	check("field:stop_route" in game.view.regions,"Choose a route after finishing the base")
	check(Hiker.board(host,1),"Find Trail")
	advance(0.3)
	await capture("back-aboard")
	check(not scene.on_foot and scene.operations.rover.riders[0].visible and scene.operations.rover.driver==1,"Driver at wheel")
	key(KEY_H)
	key(KEY_M)
	await capture("explore")
	check("field:brake" in game.view.regions and game.view.field.section.destination==e.site,"Controls and return route to the finished outpost")
	key(KEY_H)
	key(KEY_M)
	key(KEY_ESCAPE)
	await draw_frames()
	click("field:lab_practice")
	game.change_page()
	f = host.flight
	scene = game.view.scene
	advance(0.45)
	await draw_frames(5)
	click("field:step_out")
	advance(0.44)
	await capture("collect")
	check(Hiker.go(host,1,Walk.PAD_ROCK+Vector2.RIGHT*1.52),"Hike beside Lark")
	advance(0.5)
	await draw_frames()
	key(KEY_C)
	scene.zoom = 1.31
	await draw_frames()
	key_steps(KEY_F,4,false)
	game.view.present(1.0/30.0,false)
	advance(0.1)
	hold(KEY_F,false)
	control_steps(1)
	check(f.s.expedition.walkers["1"].tool=="" and f.s.expedition.cores.is_empty(),"Focus loss releases corer")
	key_steps(KEY_F,12,false)
	await capture("sampling")
	inspect_suit("core")
	control_steps(11)
	hold(KEY_F,false)
	control_steps(1)
	await capture("sealed")
	check(host.flight.s.expedition.cores==[3],"Sample logged")
	check(Hiker.go(host,1,Walk.sensor(3)+Vector2(0,1.31)),"Approach station")
	advance(0.4)
	await draw_frames(3)
	key(KEY_C)
	key_steps(KEY_F,4,false)
	await capture("lower-sensor")
	var sensor = scene.operations.camp.sensors[3]
	check(sensor.visible and sensor.stand.position.y>0.15 and sensor.legs[0].rotation.x>0.1,"Lower folded tripod with the setting tool")
	control_steps(6)
	await capture("install")
	inspect_suit("sensor")
	var tool = scene.operations.ground_crew["1"].implement
	var local: Vector3 = sensor.stand.to_local(tool.tip.global_position)
	check(absf(local.y-sensor.COLLAR)<0.012 and absf(Vector2(local.x,local.z).length()-sensor.BODY)<0.012,"Setting tool contacts sensor collar")
	check(sensor.stand.position.y<0.01 and sensor.legs[0].rotation.x<0.01,"Unfold before extending receiver")
	control_steps(9)
	hold(KEY_F,false)
	control_steps(1)
	await capture("sensor")
	check(host.flight.s.expedition.sensors==[3] and sensor.dish.position.y>0.84 and not tool.visible,"Station powered, mast extended and tool stowed")
	for step in range(27):
		check(host.command(2,{"op":"drive_rover","gas":0.86,"turn":-0.18,"brake":false})=="","Second seat drives")
		advance(0.09)
		game.view.s = game.link.state.vessel
		game.view.field.read_controls(game.view,false)
		await draw_frames(1)
	await capture("passing")
	check(game.view.field.boots.trace[-1]>0.05,"Rover sensed by field equipment")
	check(host.command(2,{"op":"drive_rover","gas":0,"turn":0,"brake":true})=="","Partner brakes")
	advance(6.0)
	check(host.command(2,{"op":"step_out"})=="","Partner exits")
	advance(0.45)
	await draw_frames()
	key(KEY_T)
	key(KEY_6)
	await capture("both-out")
	check(game.view.field.boots.route==6,"Follow the partner")
	key(KEY_M)
	await capture("two-routes")
	key(KEY_M)
	var actors: Dictionary = scene.operations.ground_crew
	check(actors["1"].visible and actors["2"].visible and actors["1"].position.distance_to(actors["2"].position)>3.0,"Independent models and seats")
	game.effects.toggle()
	await create_timer(0.55).timeout
	print(shots," boots views: ",failures," failures")
	quit(int(failures>0))
