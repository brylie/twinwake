# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/duet.gd"
## Two seats on one TCP session. Render the views side by side so the
## independent cameras, simultaneous tasks and shared state can be checked.
const Driver := preload("res://tests/driver.gd")
const Hiker := Driver.Hiker
const Walk := Hiker.Walk
const Ground := Hiker.Ground
const Tools := Hiker.Tools
var e := {}
var base := Ground.site_at(0)


func scene(name: String, n: int, controls: Callable=Callable(), record: bool=true) -> void:
	for i in range(n):
		if controls.is_valid(): controls.call(i)
		if failed: return
		host.authority.advance(STEP)
		route()
		if failed: return
		for view in views: view.present(STEP,true)
		var keep := i==n/2 or i==n-3
		if record and (not stills or keep or i%7==0):
			await settle(1)
			if not stills:
				soundtrack.append(host.state)
				save("")
			if keep: save(name+("-end" if i>n/2 else ""))
		if record: frame += 1


func go(desk: Link, goal: Vector2, pace: float=0.93) -> void:
	var w: Dictionary = desk.state.vessel.expedition.walkers[str(desk.seat)]
	var delta := goal-Walk.position(w)
	if delta.length()<1.45: pace = minf(0.43,pace)
	var cmd := Hiker.stride((delta*2.0).limit_length(pace) if delta.length()>0.083 else Vector2.ZERO)
	desk.send(cmd)


func held(seat: int, id: String="") -> void:
	var view := views[seat-1]
	view.pressed_id = ("field:"+id) if id!="" else ""


func face(seat: int, yaw: float, pitch: float, zoom: float) -> void:
	var view := views[seat-1].scene
	view.view_mode = "free"
	view.rotation_frame = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	view.zoom = zoom


func hike(i: int) -> void:
	if i==10:
		views[0].key(KEY_1,false)
		views[1].key(KEY_B,false)
	if i==31: views[1].key(KEY_RIGHT,false)
	if i==54: views[1].key(KEY_E,false)
	if i==83: press(2,"plan:apply")
	if i>=13: go(host,Walk.rock(0)+Vector2.LEFT*1.52)


func core(i: int) -> void:
	held(1,"tool" if i>=6 and i<70 else "")
	held(2,"reverse" if i<49 else "brake")
	if i==38:
		var w: Dictionary = guest.state.vessel.expedition.walkers["1"]
		check(w.tool=="core" and e.rover.speed< -1.0,"One seat drives during hand sampling")


func return_drive(i: int) -> void:
	go(host,Walk.sensor(0)+Vector2(0,1.34))
	held(2,"go" if i<50 else "brake")


func approach(i: int) -> void:
	# Leave room for the unpacked materials on the south-east side.
	go(guest,base+Vector2(3.42,-0.28) if i<70 else Tools.point(e,"level",1,true))


func setup(i: int) -> void:
	held(1,"tool" if i>=8 and i<63 else "")
	held(2,"tool" if i>=17 and i<66 else "")
	if i==39:
		check(e.walkers["1"].tool=="sensor" and e.walkers["2"].tool=="level","Separate tools in the same frame")


func work(i: int) -> void:
	go(host,base+Vector2(2.54,-2.36) if i<82 else base+Vector2(2.84,-5.58))
	held(2,"tool" if i>=25 and i<71 else "")


func start(i: int) -> void:
	if i%2==0 and e.phase=="commission":
		host.send(Driver.adjust(e,0))
		guest.send(Driver.adjust(e,1))


func walk_pair(tool: String) -> void:
	for i in 2:
		check(Hiker.go(pilot.host,i+1,Tools.point(e,tool,i,true)),"Reach "+tool+" "+str(i))
	route()
	soundtrack.cut()
	for view in views:
		view.scene.center_camera()
		view.present(STEP,true)


func fittings() -> void:
	describe("Lift case A","Lift case B","SUPPLIES","SUPPLIES")
	walk_pair("take")
	await scene("take",54,func(i):
		for seat in [1,2]: held(seat,"tool" if i>=6 and i<36 else ""))
	for step_id in Tools.STOPS:
		walk_pair("mount")
		describe(Tools.fitting_name(e,0),Tools.fitting_name(e,1),"CONSTRUCTION","CONSTRUCTION")
		var press_frames := ceili(Tools.SECONDS.mount*30)+10
		await scene("mount"+str(step_id),press_frames+14,func(i):
			for seat in [1,2]: held(seat,"tool" if i>=6 and i<press_frames else ""))
		check(e.build.courses==[step_id+1,step_id+1],"Shared panel progress")
		if failed: return
	walk_pair("welder")


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	pilot.host = Pilot.Session.new(pilot.folder)
	check(pilot.host.command(1,{"op":"rover_lab","exercise":"builder","site":0})=="","Open build lab")
	pilot.f = pilot.host.flight
	e = pilot.f.s.expedition
	layout()
	await connect_crew()
	if failed: return
	for view in views: view.set_process(false)
	check(guest.state.crew==[1,2],"Two seats")
	check(Hiker.gather(pilot.host),"Collect soil before crossing the site")
	route()
	for view in views: view.present(STEP,true)
	describe("Walk to the amber breccia","Choose a habitat footprint","FIELD SCIENCE","SITE PLANNING")
	press(1,"field:step_out")
	await scene("stop",9)
	face(1,0.12,0.195,0.96)
	await scene("route",158,hike)
	check(e.layout.habitat[0]==7.5,"Guest plan shared")
	check(Walk.position(e.walkers["1"]).distance_to(Walk.rock(0))<Tools.REACH,"Arrive near the rock")
	if failed: return
	describe("Drill a core","Back away from the work site","FIELD SCIENCE","TRAIL")
	views[0].scene.center_camera()
	face(2,-0.47,0.272,0.77)
	await scene("core",100,core)
	check(e.cores==[0],"Collect a sample")
	if failed: return
	describe("Reach the instrument site","Return to the beacon","FIELD SCIENCE","TRAIL")
	views[0].key(KEY_1,false)
	face(1,1.42,0.21,0.94)
	views[1].scene.center_camera()
	await scene("drive",104,return_drive)
	held(2)
	check(Walk.stopped(e.rover),"The engineer can exit safely")
	press(2,"field:step_out")
	await scene("walk",9)
	describe("Stand at the instrument mark","Walk to foundation B","SEISMOLOGY","CONSTRUCTION")
	views[1].key(KEY_5,false)
	face(2,-1.13,0.21,0.86)
	await scene("approach",198,approach)
	check(Tools.issue(e,"2","level",1)=="","Reach the foundation "+Tools.issue(e,"2","level",1))
	if failed: return
	views[1].key(KEY_5,false)
	for view in views: view.scene.center_camera()
	describe("Install the seismometer","Level the foundation","SEISMOLOGY","CONSTRUCTION")
	await scene("different",83,setup)
	check(e.sensors==[0] and e.build.stage=="pave","New sensor and survey")
	held(1)
	held(2)
	describe("Fire side A","Fire side B","SOLAR PRESS","SOLAR PRESS")
	walk_pair("sinter")
	await scene("sinter",118,func(i):
		for seat in [1,2]: held(seat,"tool" if i>=6 and i<75 else ""))
	check(e.build.fired.size()==2,"Each suit fired six blocks")
	describe("Carry stack A","Carry stack B","FOOTINGS","FOOTINGS")
	await scene("stacks",65,func(i):
		for seat in [1,2]: held(seat,"tool" if i>=6 and i<56 else ""))
	walk_pair("lay")
	describe("Feed side A","Feed side B","FOOTINGS","FOOTINGS")
	var lay_frames := ceili(Tools.SECONDS.lay*30)+11
	await scene("footings",lay_frames+10,func(i):
		for seat in [1,2]: held(seat,"tool" if i>=6 and i<lay_frames else ""))
	check(e.build.stage=="anchor","Both halves of the footing")
	# Return to the science marker for the approach to the torque driver.
	check(Hiker.go(pilot.host,1,Walk.sensor(0)+Vector2(0,1.34)),"Leave the first socket clear")
	route()
	soundtrack.cut()
	if failed: return
	describe("Approach anchor A","Set torque at B","SITE CREW","SITE CREW")
	face(1,-1.15,0.26,0.75)
	views[0].key(KEY_5,false)
	await scene("ratchet",112,work)
	check(e.build.anchors==[1],"Guest driver release")
	# Skip the last few metres of the cross-site walk.
	await scene("skip",174,func(i): go(host,base+Vector2(2.84,-5.58) if i<34 else Tools.point(e,"driver",0,true)),false)
	check(Tools.issue(e,"1","driver",0)=="","Reach other side "+str(Walk.position(e.walkers["1"]))+" "+Tools.issue(e,"1","driver",0))
	if failed: return
	describe("Secure the opposite anchor","Check the other suit on the map","SITE CREW","SITE CREW")
	views[0].scene.center_camera()
	views[0].key(KEY_5,false)
	views[1].key(KEY_6,false)
	views[1].key(KEY_M,false)
	await scene("pair",74,func(i): held(1,"tool" if i>=8 and i<53 else ""))
	check(e.build.stage=="frame","Second anchor")
	if failed: return
	views[1].key(KEY_M,false)
	views[1].key(KEY_6,false)
	await fittings()
	if failed: return
	describe("Seal joint A","Seal joint B","WELDING","WELDING")
	await scene("weld",ceili(Tools.SECONDS.welder*30)+10,func(_tick):
		for seat in [1,2]: held(seat,"tool"))
	for seat in [1,2]: held(seat)
	await scene("ready",27)
	check(e.build.stage=="ready","Welded frame")
	if failed: return
	press(2,"field:test_kit")
	describe("Pressurise the cabin","Set the air circulation","PILOT","ENGINEER")
	await scene("test",153,start)
	check(e.phase=="build" and "habitat" in e.modules,"Installed the habitat")
	check(guest.state.vessel.expedition.modules==e.modules,"Same base at both ends")
	await close_crew()
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
