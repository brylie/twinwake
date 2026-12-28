# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/field.gd"
## A scripted duet in the two surface labs. Both seats use normal commands
## on a disposable host. A few wide shots put the camera between the suits.
const Driver := preload("res://tests/driver.gd")
const Hiker := Driver.Hiker
const Walk := Hiker.Walk
const Ground := Hiker.Ground
const Tools := Hiker.Tools
const Plan := Tools.Plan
const DT := 1.0/30.0
var host := Driver.Session.new(work)
var e := {}
var centre := Vector2.ZERO
var focus := Vector2.ZERO


class FilmSeat extends Link:
	# Leave the two scripted controls in charge while the window is hidden.
	func send(cmd: Dictionary) -> void:
		if cmd.op=="plan_site": super(cmd)


func order(seat: int, cmd: Dictionary) -> void:
	var reason := host.command(seat,cmd)
	check(reason=="","Seat %d %s  %s" % [seat,cmd.op,reason])


func step() -> void:
	host.advance(DT)
	game.link.sync()
	if frame%30==0: check(Link.valid_snapshot(game.link.state),"Valid surface telemetry")


func lab(name: String) -> void:
	soundtrack.cut()
	if host.flight: order(1,{"op":"hangar"})
	order(1,{"op":"rover_lab","exercise":name,"site":0})
	e = host.flight.s.expedition
	step()
	game.link.seat = 1
	game.change_page()
	scene = game.view.scene
	# Set the camera between world update and draw on each movie frame.
	game.view.set_process(false)
	game.view.present(DT,false)
	await draw_frames(3)


func watch(seat: int) -> void:
	game.link.seat = seat
	scene.local_seat = str(seat)
	scene.center_camera()


func aim(yaw: float, pitch: float) -> Basis:
	return Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)


func shot(tag: String, n: int, input: Callable, angle: Vector3, zoom: float, hud: bool=false,
		at: Vector2=Vector2.INF, height: float=1.03) -> void:
	game.view.clean = not hud
	scene.center_camera()
	for i in range(n):
		if input.is_valid(): input.call(i)
		step()
		var pan := angle.x+angle.z*float(i)/n
		if angle!=Vector3.ZERO:
			scene.view_mode = "free"
			scene.rotation_frame = aim(pan,angle.y)
		scene.zoom = zoom if at==Vector2.INF else 1.0
		game.view.present(DT,false)
		if at!=Vector2.INF:
			var site := scene.operations.site
			scene.camera.basis = aim(pan,angle.y)
			scene.camera.position = site.to_global(site.ground.point(at,height))+scene.camera.basis.z*zoom
		if i==0: await draw_frames(2)
		await expose(tag,i,n)
		if tag=="air" and e.phase!="commission": break


func walk_to(seat: int, point: Vector2, pace: float=0.96) -> void:
	var d := point-Walk.position(e.walkers[str(seat)])
	if d.length()<1.45: pace = minf(pace,0.43)
	order(seat,Hiker.stride(d.limit_length(pace/2.0)*2.0 if d.length()>0.082 else Vector2.ZERO))


func use(seat: int, tool: String, index: int, tick: int) -> void:
	var w: Dictionary = e.walkers[str(seat)]
	if tick==0 or (w.tool!="" and tick%2==0):
		order(seat,{"op":"use_tool","tool":tool,"index":index})


func drive(goal: Vector2) -> void:
	order(2,Driver.steer(e.rover,goal,3.8))


func rock_hike(i: int) -> void:
	walk_to(1,Walk.PAD_ROCK+Vector2.RIGHT*1.41,0.73)
	if i>29: drive(Vector2(-1.5,-15))


func drill(i: int) -> void:
	drive(Vector2(-1.5,-15))
	use(1,"core",3,i)


func cross(i: int) -> void:
	drive(Vector2(-1.5,-15))
	walk_to(1,Vector2(-5.95,-5.06) if i<32 else Walk.sensor(3)+Vector2(0,1.3))


func install(i: int) -> void:
	drive(Vector2(-1.5,-15))
	use(1,"sensor",3,i)


func homeward(i: int) -> void:
	drive(Ground.HOME)
	order(1,Hiker.stride(Vector2(-0.88,0.21) if i<59 else Vector2.ZERO))
	if i==6: order(1,{"op":"hop"})


func field_science() -> void:
	await lab("practice")
	mark("Two seats on Trail")
	await shot("trail",79,Callable(),Vector3(2.62,0.147,-0.75),1.3)
	order(1,{"op":"step_out"})
	mark("Walk to landing basalt")
	await shot("depart",102,rock_hike,Vector3(-0.17,0.25,-0.69),7.2,false,Vector2(-2.6,-6.8))
	check(Walk.position(e.walkers["1"]).distance_to(Walk.PAD_ROCK)<Tools.REACH,"Arrive near the outcrop")
	mark("Core the rock while the other seat drives")
	await shot("core",81,drill,Vector3(-0.7,0.29,-0.34),1.25,true)
	check(3 in e.cores and e.rover.odometer>2.0,"Drill from a stationary suit as Trail moves")
	await shot("cross",116,cross,Vector3(0.7,0.32,-0.89),1.0)
	check(absf(Walk.position(e.walkers["1"]).distance_to(Walk.sensor(3))-1.3)<0.24,"Arrive by sensor")
	mark("Install a seismometer")
	await shot("station",63,install,Vector3(-1.05,0.22,-0.46),1.3)
	check(e.sensors==[3],"Leave equipment on Oru")
	mark("Read the vibration as Trail returns")
	await shot("signal",114,func(_i): drive(Ground.HOME),Vector3(-1.395,0.215,0.38),0.87,true)
	await shot("bound",83,homeward,Vector3(0.03,0.104,-0.52),1.12)
	check(e.walkers["1"].grounded,"Land on both boots")


func revise(i: int) -> void:
	var board = game.view.field.board
	if i==36: board.key(game.view,KEY_RIGHT)
	if i==64: board.key(game.view,KEY_E)
	if i==114: board.key(game.view,KEY_ENTER)


func across(i: int) -> void:
	walk_to(1,centre+Vector2(-1.88,-1.38) if i<57 else Tools.point(e,"level",0,true))
	if i>=70: walk_to(2,Tools.point(e,"level",1,true),0.72)


func bolt(i: int) -> void:
	for seat in [1,2]:
		var tick: int = i-(9 if seat==1 else 21)
		if tick<0: continue
		if tick<45: use(seat,"driver",seat-1,tick)
		if tick==45: order(seat,{"op":"release_tool"})


func weld(i: int) -> void:
	if i>=7: use(1,"welder",0,i-7)
	if i>=23: use(2,"welder",1,i-23)


func walk_pair(tool: String) -> void:
	for i in 2:
		check(Hiker.go(host,i+1,Tools.point(e,tool,i,true)),"Reach "+tool+" "+str(i))
	soundtrack.cut()


func fit_parts(tick: int) -> void:
	var tool := "take" if e.walkers["1"].bundle<0 and tick==0 else "mount"
	for i in 2:
		if tick==0 or e.walkers[str(i+1)].tool!="":
			use(i+1,tool if tick==0 else e.walkers[str(i+1)].tool,i,tick)


func regulate(i: int) -> void:
	if i>29 and e.phase=="commission":
		order(1,Driver.adjust(e,0))
		if i>42: order(2,Driver.adjust(e,1))


func build_habitat() -> void:
	await lab("builder")
	centre = Ground.site_at(e.site)
	mark("Move and rotate the habitat")
	game.view.field.board.open(game.view,true)
	await shot("plan",133,revise,Vector3.ZERO,0.82,true)
	check(e.layout.habitat[0]==7.5 and e.plan_revision==1,"Crew laid out the habitat")
	check(Hiker.gather(host),"Gather local material")
	focus = centre+Plan.offset(e.layout,"habitat")
	mark("Meet at opposite sides of the pad")
	order(1,{"op":"step_out"})
	order(2,{"op":"step_out"})
	await shot("approach",249,across,Vector3(0.61,0.48,-1.69),10.85,false,centre+Vector2(3.12,-1))
	for id in ["1","2"]:
		check(Walk.position(e.walkers[id]).distance_to(Tools.point(e,"level",int(id)-1,true))<0.24,"Reached socket "+id)
	mark("Set the foundation")
	await shot("level",72,func(i): use(1,"level",0,i),Vector3.ZERO,1.04,true)
	check(e.build.stage=="pave","Site surveyed")
	for seat in [1,2]: check(Hiker.pave(host,seat,seat-1),"Place the footings")
	soundtrack.cut()
	check(e.build.stage=="anchor","New footings")
	mark("Release each driver in the torque band")
	await shot("torque",82,bolt,Vector3(-1.41,0.35,0.27),6.9,true,focus,0.8)
	check(e.build.stage=="frame","Two seated anchors")
	await shot("skeleton",109,Callable(),Vector3(-1.26,0.26,0.39),8.65,false,focus,1.56)
	mark("Carry a case to each side")
	walk_pair("take")
	await shot("cases",50,fit_parts,Vector3(-0.43,0.32,0.60),6.87,false,centre+Ground.STORES,0.9)
	for step_id in Tools.STOPS:
		walk_pair("mount")
		await shot("walls"+str(step_id),ceili(Tools.SECONDS.mount*30)+11,fit_parts,Vector3(-1.06+1.93*step_id,0.48,0.62),9.38,false,focus,1.79)
		check(e.build.courses==[step_id+1,step_id+1],"Fittings seated")
	walk_pair("welder")
	watch(2)
	mark("Weld the frame")
	await shot("seams",100,weld,Vector3.ZERO,1.16,true)
	check(e.build.stage=="ready","Two seams")
	await shot("truss",68,Callable(),Vector3(-1.16,0.43,-0.5),8.65,false,focus,1.53)
	order(2,{"op":"test_kit"})
	mark("Test pressure and airflow")
	await shot("pressure",70,regulate,Vector3(-1.41,0.2,0.52),8.79,false,focus,1.84)
	await shot("air",120,func(i): regulate(i+70),Vector3.ZERO,0.91,true)
	check(e.phase=="build" and "habitat" in e.modules,"Cabin online")
	await shot("habitat",72,Callable(),Vector3(-0.49,0.2,-0.67),8.7,false,focus,1.64)


func finish_base() -> void:
	mark("Power, ice and food")
	# Skip the repeated tool work, still using the same walking and work
	# commands as the two crew players. Record the resulting tests.
	check(Hiker.board(host,2),"Return to the passenger seat")
	watch(1)
	for kind in ["grid","garden"]:
		check(e.project==kind and Hiker.assemble(host,1,false),"Build "+kind)
		focus = centre+Plan.offset(e.layout,kind)
		await shot(kind,98,regulate,Vector3(0.68 if kind=="grid" else -0.81,0.27,-0.59),8.34,false,focus,1.36)
		if e.phase=="commission": check(Driver.configure(host),"Finish "+kind)
	check(e.modules.size()==3 and e.phase=="return","All three systems online")
	mark("Sunrise Shelf")
	await shot("field",147,Callable(),Vector3(0.36,0.49,-0.75),17.85,false,centre+Vector2(0,-3.15),1.31)
	check(Driver.Session.new(work).building.modules.size()==3,"Lab progress on disk")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up movie folder")
	game.link = FilmSeat.new()
	game.link.authority = host
	game.link.seat = 1
	host.join()
	root.add_child(game)
	game.effects.enabled = not stills
	game.set_physics_process(false)
	soundtrack.listen(game.effects)
	await field_science()
	if not failures: await build_habitat()
	if not failures: await finish_base()
	if not stills: check(soundtrack.save(output,frame),"Synchronized effects")
	write_chapters("Twinwake • Building together on Oru")
	print(frame," frames, ",snappedf(frame/30.0,0.01)," s: ",failures," failures")
	game.queue_free()
	await draw_frames(3)
	quit(int(failures>0))
