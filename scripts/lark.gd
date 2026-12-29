# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/field.gd"
## Follow one real two-seat free flight. The camera and playback speed
## change between shots. No orbital positions or vehicle states are set.
const STEP := 1.0/30.0


func assembly_shot(tag: String, frames: int) -> void:
	await draw_frames(3)
	for i in range(frames):
		game.view.scene.yaw += 0.0038
		game.view.scene.orbit_camera()
		await expose(tag,i,frames)


func roll(tag: String, count: int, speed: float, lens: Vector3, sweep: float, title: String="", continuous: bool=false) -> void:
	if not continuous:
		scene.center_camera()
		soundtrack.cut()
	var note := Caption.new()
	if title!="":
		note.section = "ARDIN     /     CARRIER" if f.s.body==Orbit.HOME else "ORU     /     LARK"
		note.title = title
		note.position = Vector2(32,game.size.y-110)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		game.view.add_child(note)
	game.view.clean = title!=""
	for i in range(count):
		if tag=="depart" and i==37: pilot.act("gear",{},2)
		if tag=="deploy" and i==21: pilot.act("deploy_sat",{},2)
		if tag=="launch" and i==11: pilot.act("ignite")
		if tag=="climb" and i==9: pilot.act("ascend")
		if tag=="aim" and i==74: pilot.act("stop_slide",{},2)
		if tag=="creep" and i in [77,86]: pilot.act("slower")
		pilot.host.advance(speed*STEP)
		game.link.sync()
		var t := i/float(count)
		if title!="": note.modulate.a = smoothstep(0,7,i)*smoothstep(0,7,count-i)
		scene.view_mode = "port" if tag in ["aim","creep"] else "free"
		scene.rotation_frame = Basis(Vector3.UP,lens.x+sweep*t)*Basis(Vector3.RIGHT,-lens.y)
		scene.zoom = lerpf(1.54,lens.z,smoothstep(0.0,0.44,t)) if tag=="depart" else lens.z
		game.view.present(STEP,false)
		if i==0: await draw_frames(3)
		if i%30==0: check(Link.valid_snapshot(game.link.state),"Telemetry "+tag)
		await expose(tag,i,count)
	note.free()
	check(not f.s.impacted and not pilot.failures,"Flight "+tag)
	print("Shot ",tag," at ",frame," frames   T+",snappedf(f.s.time,0.1),"   ",snappedf(Orbit.metrics(f.s).alt,0.1)," m")


func assemble() -> void:
	game.change_page()
	await draw_frames(4)
	click("modules")
	await draw_frames()
	for kind: String in ["solar","radio","port","bay"]:
		click("kit:"+kind)
		await draw_frames()
	click("cargo:relay")
	game.view.scene.yaw = -0.75
	game.view.scene.orbit_camera()
	mark("An independent bay and lunar stage")
	await assembly_shot("bay",44)
	click("kit:lander")
	await assembly_shot("lark",72)
	click("fairing")
	await assembly_shot("cover",50)
	click("launch")
	game.change_page()
	pilot.host = game.link.authority
	pilot.host.join()
	f = pilot.host.flight
	pilot.f = f
	game.link.sync()
	game.view.set_process(false)
	game.view.present(STEP,false)
	scene = game.view.scene


func carrier() -> void:
	mark("Clamps, boosters and split fairing")
	await roll("launch",139,1.51,Vector3(-0.49,0.11,1.05),0.264,"Lark rides above the return pod")
	for i in range(400):
		if Orbit.metrics(f.s).alt>6230: break
		pilot.host.advance(0.20)
	await roll("split",119,1.37,Vector3(-0.29,0.235,1.23),0.55,"The cover opens above the atmosphere")
	check(f.s.ops.fairing_at>0.0,"Fairing separation")
	for i in range(600):
		if f.s.mode=="manual": break
		pilot.host.advance(0.25)
	if f.s.stage+1<f.stages.size():
		pilot.act("stage")
		pilot.host.advance(3.0)
	check(Orbit.stable(f.s),"Ardin orbit")
	pilot.power()
	mark("Release a relay without separating Lark")
	game.view.toggle_drawer("ops")
	await roll("manifests",64,1.0,Vector3(2.97,0.51,0.96),-0.18)
	game.view.toggle_drawer("")
	pilot.act("open_bay",{},2)
	await roll("doors",58,1.04,Vector3(2.98,0.36,0.70),-0.33,"The engineer opens the orbiter bay")
	await roll("deploy",106,1.31,Vector3(2.65,0.36,0.70),-0.51,"Kite stays in orbit around Ardin",true)
	pilot.act("signal",{},2)
	pilot.act("close_bay",{},2)
	pilot.host.advance(2.1)
	check(f.s.ops.signal and not f.s.ops.lander_gone,"Independent satellite")
	pilot.act("plan")
	pilot.go_plan()
	pilot.coast_to_guard()
	pilot.act("plan")
	pilot.go_plan()
	pilot.host.advance(4.0)
	check(f.s.body==Orbit.MOON and Orbit.stable(f.s),"Oru orbit")


func lunar() -> void:
	mark("Separate Lark above Oru")
	await roll("joined",83,1.42,Vector3(2.78,1.01,1.54),0.40)
	key(KEY_SPACE)
	check(not f.s.lander.is_empty(),"Pilot releases Lark")
	if failures: return
	var l: Dictionary = f.s.lander
	await roll("depart",162,1.35,Vector3(3.18,1.01,1.03),-0.40,"Small jets move Lark clear of the orbiter",true)
	await roll("braking",111,1.58,Vector3(2.78,1.01,1.03),0.51,"Twin engines brake against orbital motion",true)
	await roll("engines",62,1.47,Vector3(0.49,1.05,1.10),-0.62)
	mark("Touch down and fly back with a sample")
	for i in range(1200):
		if Orbit.metrics(f.s).alt<7.7 or l.phase!="descent": break
		pilot.host.advance(0.24)
	await roll("landing",126,2.38,Vector3(-0.91,0.21,0.99),0.64,"Four feet down on Oru")
	check(l.phase=="surface","Soft touchdown")
	pilot.act("sample_rock",{},2)
	await roll("drill",66,1.43,Vector3(0.29,0.072,1.21),-0.22,"A rock sample for the trip home")
	check(l.sample,"Sample sealed")
	await roll("climb",83,1.4,Vector3(-0.64,0.17,0.98),0.62)
	for i in range(250):
		if l.phase=="parking": break
		pilot.host.advance(1.0)
	pilot.host.advance(6.0)
	pilot.act("plot_join")
	for i in range(2): pilot.coast_to_guard()
	check(l.phase=="berth","Matched orbiter")
	mark("Fly the approach together")
	await roll("choice",48,1.3,Vector3(2.81,0.38,1.01),0.23)
	pilot.act("fly_join")
	pilot.host.advance(1.0)
	pilot.act("close")
	pilot.act("slide_in",{},2)
	await roll("aim",108,3.8,Vector3(0,0,1.0),0)
	check(l.approach.state=="ready" and Flight.Rendezvous.aligned(l.approach),"Engineer brakes at the centreline")
	if failures: return
	pilot.act("final")
	await roll("creep",102,4.0,Vector3(0,0,1.0),0,"",true)
	check(Flight.Rendezvous.setting(l.approach)==0.10,"Pilot sets contact speed")
	for i in range(600):
		if l.approach.gap<0.346: break
		pilot.host.advance(0.1)
	mark("Capture, lock and transfer the crew")
	await roll("contact",93,1.35,Vector3(2.67,0.24,2.02),0.3,"The spring ring catches at 0.10 m/s")
	check(l.approach.state=="capture","Soft capture")
	pilot.act("dock",{},2)
	await roll("latch",55,1.09,Vector3(2.97,0.24,1.37),0.24)
	await roll("dock",123,1.74,Vector3(3.21,0.24,1.15),0.63,"Crew and sample cross into the orbiter")
	check(f.s.lander.is_empty(),"Crew reunited")


func recovery() -> void:
	mark("Bring the pod home")
	pilot.act("plan")
	pilot.go_plan()
	pilot.coast_to_guard()
	check(f.s.body==Orbit.HOME,"Returned to Ardin")
	pilot.act("release_pod")
	await roll("capsule",64,1.42,Vector3(-0.32,0.33,1.08),0.36,"Only the capsule comes through the air")
	pilot.coast_to_guard()
	await roll("entry",88,2.1,Vector3(-0.34,0.14,0.96),0.52,"Heat shield first")
	for i in range(1100):
		if Orbit.metrics(f.s).alt<18.0 or f.s.impacted: break
		pilot.host.advance(0.25)
	await roll("splash",118,1.0,Vector3(-0.4,0.13,0.87),0.46,"Both seats home with the sample")
	check(f.s.recovery.phase=="splash" and f.s.ops.signal and not f.s.ops.spent.is_empty(),"One launch, separate missions, safe recovery")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up movie folder")
	root.add_child(game)
	game.effects.enabled = not stills
	game.set_physics_process(false)
	soundtrack.listen(game.effects)
	check(game.link.host(0,"127.0.0.1",work),"Local host")
	await assemble()
	if not failures: await carrier()
	if not failures: await lunar()
	if not failures: await recovery()
	if not stills: check(soundtrack.save(output,frame),"Synchronized effects")
	write_chapters("Twinwake • Lark above Oru")
	print(frame," frames, ",snappedf(frame/30.0,0.01)," s: ",failures," failures")
	game.queue_free()
	await draw_frames(3)
	quit(int(failures>0))
