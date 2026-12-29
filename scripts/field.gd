# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Capture a real program on the host. Replay the recorded telemetry at
## 30 fps through the same flight view, changing only camera and overlays.
## No network peers, player files or audio device recording are required.
const Pilot := preload("res://tests/expeditions.gd")
const Space := preload("res://game/world/space.gd")
var stills := "stills" in OS.get_cmdline_user_args()
var soundtrack := preload("res://scripts/movie_audio.gd").new()
var pilot := ExpeditionPilot.new()
var frame := 0
var scene: Space
var live_id := ""
var chapters := []


# A small lower third on exterior shots. Flight controls and desk text
# are always the game's own. No external compositor or assets required.
class Caption extends Control:
	var section := ""
	var title := ""

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var length := maxf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x,
			font.get_string_size(section,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+48.0
		draw_rect(Rect2(0,0,length,78),Color("08182be4"))
		draw_rect(Rect2(0,0,4,78),Color("56e8d0"))
		draw_string(font,Vector2(22,27),section,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("65e4d1"))
		draw_string(font,Vector2(22,57),title,HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("f6f7ed"))


class ExpeditionPilot extends Pilot:
	var clips := {}
	var orbital_desk: Session

	func photograph(id: String, dt: float=1.0/30) -> void:
		if id not in clips: clips[id] = []
		host.advance(dt)
		var state := host.snapshot()
		if clips[id].size()%30==0: check(Link.valid_snapshot(state),"Live telemetry in "+id)
		clips[id].append(state)

	func linger(id: String, count_frames: int) -> void:
		for i in range(count_frames): photograph(id)

	func drive(id: String, index: int, speed: float) -> void:
		var r: Dictionary = f.s.expedition.rover
		var goal := Ground.site_at(index)
		for tick in range(600):
			if tick%2==0:
				check(host.command(host.pilot,Driver.steer(r,goal))=="","Rover steering")
			photograph(id,speed/30.0)
			if Driver.Rover.position(r).distance_to(goal)<1.55 and Driver.Expedition.stopped(r): break
		host.command(host.pilot,{"op":"drive_rover","turn":0,"gas":0,"brake":true})
		linger(id,9)
		check(Driver.Rover.position(r).distance_to(goal)<1.6 and Driver.Expedition.stopped(r),"Stop at site")

	func align(index: int, clip: String="") -> void:
		var r: Dictionary = f.s.expedition.rover
		for tick in range(96):
			if absf(Driver.Expedition.error_angle(r,index))<0.03: break
			check(host.command(2,Driver.aim(r,index))=="","Aim the mast")
			if clip!="": photograph(clip)
			else: host.advance(1.0/30)
		act("pan",{"value":0.0})
		act("field_work")

	func install(id: String) -> void:
		align(f.s.expedition.site)
		host.advance(2.61)
		var e: Dictionary = f.s.expedition
		if e.phase=="build": check(Driver.Hiker.assemble(host,2),"Anchor and seal "+id)
		for tick in range(215):
			if e.phase=="commission" and tick>=20:
				for seat in range(2):
					if seat==1 and tick<37: continue
					check(host.command(seat+1,Driver.adjust(e,seat))=="","Operate console")
			photograph(id)
			if e.phase=="return": break
		check(e.phase=="return","Plant online")
		linger(id,10)

	func operations() -> void:
		var e: Dictionary = f.s.expedition
		if e.job=="scout": linger("landing",56)
		act("deploy_rover")
		match e.job:
			"scout":
				linger("seats",63)
				act("waypoint",{"index":0})
				drive("shelf",0,1.3)
				align(0)
				linger("ice",86)
				act("waypoint",{"index":2})
				drive("ridge",2,1.6)
				align(2,"aim")
				linger("aim",83)
				linger("compare",77)
				act("claim_site")
				linger("beacon",52)
			"grid","habitat","garden":
				if e.job=="habitat": drive("loaded",e.site,1.47)
				else: check(Driver.travel(host,Ground.site_at(e.site)),"Haul to outpost")
				install(e.job)
			"crew":
				check(Driver.travel(host,Ground.site_at(e.site)),"Move in")
				align(e.site)
				host.advance(1.31)
				linger("remote",88)
			"sustain":
				check(Driver.travel(host,Ground.site_at(e.site)),"Supply run")
				if host.outpost.runs==1:
					align(e.site)
					host.advance(1.25)
					linger("pallet",83)
				else: check(Driver.scan(host,e.site),"Unload supplies")
		if failures: return
		check(Driver.travel(host,Ground.HOME),"Return to Lark")
		act("park_rover")

	func recover(id: String) -> void:
		super(id)
		if id=="platform":
			orbital_desk = Session.new(folder)
			orbital_desk.join()


func mark(title: String) -> void:
	print("CHAPTER ",frame," | ",title)
	chapters.append([frame,title])


func write_chapters(title: String="Twinwake • The Oru outpost") -> void:
	var file := FileAccess.open(output.path_join("chapters.ffmeta"),FileAccess.WRITE)
	check(file!=null,"Create video chapters")
	if not file: return
	file.store_line(";FFMETADATA1")
	file.store_line("title="+title)
	for i in range(chapters.size()):
		var stop: int = chapters[i+1][0] if i+1<chapters.size() else frame
		file.store_line("[CHAPTER]")
		file.store_line("TIMEBASE=1/30")
		file.store_line("START=%d" % chapters[i][0])
		file.store_line("END=%d" % stop)
		file.store_line("title="+chapters[i][1])
	file.close()


func expose(tag: String, index: int, count: int) -> void:
	var keep := index==count/2 or index==count-3
	if not stills or keep or index%10==0:
		await draw_frames(1)
		if keep or not stills:
			var pixels := root.get_texture().get_image()
			if keep:
				var name := tag+("-end" if index==count-3 else "")
				check(pixels.save_png(output.path_join(name+".png"))==OK,"Save "+name)
			if not stills:
				soundtrack.append(game.link.state,game.link.seat)
				check(pixels.save_jpg(output.path_join("%05d.jpg" % frame),0.955)==OK,"Save frame")
	frame += 1


func show_desk(host: Pilot.Session) -> void:
	soundtrack.cut()
	game.link.seat = 1
	game.link.authority = host
	game.link.show_campus = true
	game.link.sync()
	game.link.notice = ""
	game.page = ""
	game.change_page()
	await draw_frames(4)


func desk(tag: String, frames: int, rotation: float=0.0) -> void:
	await draw_frames(2)
	for i in range(frames):
		if game.view.section:
			game.view.section.yaw += rotation
			game.view.section.orbit_camera()
		if game.view.desk.tracking:
			var tracking = game.view.desk.scope
			tracking.rotation_frame = Basis(Vector3.UP,rotation)*tracking.rotation_frame
		await expose(tag,i,frames)


func introduction(start: Pilot.Session) -> void:
	await show_desk(start)
	mark("Ardin Space Centre")
	await desk("campus",77)
	click("hangar_view")
	await draw_frames()
	key(KEY_U)
	mark("Two seats at full scale")
	await desk("capsule",83,0.0045)
	click("section:rover")
	await desk("rover",42,-0.003)
	click("fit_load")
	await desk("springs",57,-0.003)
	click("section:habitat")
	mark("A place to live")
	await desk("berths",73,0.002)
	key(KEY_U)
	await draw_frames()
	click("program")
	await draw_frames()
	click("program:oru")
	mark("The next seven missions")
	await desk("program",85)
	check(start.records.size()==14,"Outpost branch available")


func play(tag: String, yaw: float, pitch: float, zoom: float, drift: float, hud: bool=false, chase: bool=false) -> void:
	var frames: Array = pilot.clips[tag]
	var first: Dictionary = frames.front()
	if first.assignment!=live_id:
		soundtrack.cut()
		game.link.seat = 2
		game.link.state = first
		live_id = first.assignment
		game.page = ""
		game.change_page()
		await draw_frames(4)
		scene = game.view.scene
	# A passive guest sees real pilot and engineer inputs in these snapshots.
	game.view.clean = not hud
	game.view.field.chart = tag=="compare"
	scene.center_camera()
	if not chase: scene.view_mode = "free"
	scene.zoom = zoom
	for i in range(frames.size()):
		game.link.state = frames[i]
		var phase := i/float(frames.size())
		if tag=="loaded":
			game.view.field.chart = phase>0.43 and phase<0.82
			game.view.clean = not game.view.field.chart
		if not chase:
			var azimuth := yaw+drift*phase
			if tag in ["shelf","loaded","ridge"]:
				azimuth -= float(frames[i].vessel.expedition.rover.yaw)
			scene.rotation_frame = Basis(Vector3.UP,azimuth)*Basis(Vector3.RIGHT,-pitch)
		if i==0: await draw_frames(4)
		await expose(tag,i,frames.size())
	pilot.clips.erase(tag)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up movie folder")
	pilot.certify()
	var start := Pilot.Session.new(pilot.folder)
	start.join()
	if not pilot.failures: pilot.build_outpost()
	check(not pilot.failures,"Complete real flights")
	if failures: return
	root.add_child(game)
	game.effects.enabled = not stills
	game.set_physics_process(false)
	soundtrack.listen(game.effects)
	check(game.link.host(0,"127.0.0.1",work),"Local host")
	await introduction(start)
	if failures: return
	mark("Board Trail on Oru")
	await play("landing",0.908,0.22,1.26,0.39)
	await play("seats",2.659,0.203,1.197,-0.59)
	mark("Drive to Sunrise Shelf")
	await play("shelf",0.0,0.0,0.94,0.0,true,true)
	mark("Scan for sunlight and ice")
	await play("ice",1.922,0.248,0.94,0.38,true)
	mark("Cross the crater field")
	await play("ridge",0.772,0.289,0.986,-1.34)
	await play("aim",0.462,0.362,0.72,-0.35,true)
	mark("Pick a site together")
	await play("compare",0.124,0.362,0.72,0.14,true)
	await play("beacon",-0.342,0.194,0.866,-0.18)
	await show_desk(pilot.orbital_desk)
	click("network")
	mark("Waystation in lunar orbit")
	await desk("waystation",81,-0.003)
	mark("Set array tilt and ice depth")
	await play("grid",0,0,0.962,0,true,true)
	mark("Haul the 285 kg habitat")
	await play("loaded",-0.92,0.32,0.852,1.29)
	mark("Pressurise and circulate air")
	await play("habitat",0,0,0.947,0,true,true)
	mark("Two residents stay on Oru")
	await play("remote",-0.572,0.256,0.616,-0.22)
	mark("Start the greenhouse")
	await play("garden",0,0,0.94,0,true,true)
	mark("Return with supplies")
	await play("pallet",-0.52,0.284,0.453,0.486)
	await show_desk(pilot.host)
	click("research")
	mark("Choose a crop for four days")
	await desk("beans",56)
	click("crop:greens")
	await desk("greens",45)
	click("run_shift")
	await desk("confirm",26)
	click("run_shift")
	await desk("yield",62)
	check(pilot.host.outpost.days==16,"Harvest a new crop")
	click("site_feed")
	mark("Copper Ridge from Tracking")
	await desk("base",121,0.0045)
	if not stills: check(soundtrack.save(output,frame),"Synchronized effects")
	write_chapters()
	print(frame," frames, ",snappedf(frame/30.0,0.01)," s: ",failures," failures")
	game.queue_free()
	await draw_frames(3)
	quit(int(failures>0))
