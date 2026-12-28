# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/field.gd"
## Three complete launches on one disposable program. Each cut resumes
## a recorded state, then runs the actual game simulation at movie rate.
const Freight := preload("res://tests/freight_pilot.gd")
const Cargo := Assembly.Cargo
const Driver := Freight.Driver
const DT := 1.0/30.0
var crew := CameraPilot.new()
var host: Pilot.Session
var shots_now := {}


class CameraPilot extends Freight:
	func act(op: String, data: Dictionary={}, seat: int=0) -> void:
		if op=="dock": moment("contact")
		super(op,data,seat)
		if op=="ignite": moment("liftoff")
		if op=="slower": moment("approach")
		if op=="arm" and not f.s.plan.is_empty(): moment("armed-"+f.s.plan.kind)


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


func cue_desk(id: String) -> void:
	click(id)
	await draw_frames(3)


func prepare(tag: String, seat: int) -> void:
	var state: Dictionary = shots_now[tag].duplicate(true)
	soundtrack.cut()
	game.link.seat = seat
	host = Pilot.Session.new()
	for name: String in ["phase","assignment","design","crew","pilot","outpost","records","guided"]:
		host.set(name,state[name])
	host.flight = Flight.new(state.design,true,state.assignment,state.outpost)
	host.flight.s = state.vessel
	host.flight.events = state.events
	game.link.authority = host
	game.link.sync()
	game.link.notice = ""
	game.page = ""
	game.change_page()
	game.view.set_process(false)
	game.view.present(DT,false)
	scene = game.view.scene
	scene.center_camera()


func input_for(tag: String, i: int) -> void:
	var e: Dictionary = host.flight.s.expedition
	if tag in ["start-shell","start-bench","cases","start-fuel"]:
		var goal := Driver.Ground.HOME if tag=="cases" else Driver.Ground.site_at(e.site)
		var cmd := Driver.steer(e.rover,goal,4.0)
		check(host.command(1,cmd)=="","Drive to waypoint")
	if tag=="contact" and i==22: check(host.command(2,{"op":"dock"})=="","Lock ring")
	if tag=="test-annex" and e.phase=="commission":
		for n in range(2):
			if i>7+n*15: check(host.command(n+1,Driver.adjust(e,n))=="","Calibrate lab")
	if tag=="collect" and i==7: check(host.command(2,{"op":"field_work"})=="","Collect samples")
	if tag=="phase-plan" and i==34: check(host.command(1,{"op":"arm"})=="","Arm phasing burn")
	if tag=="service" and i==10: check(host.command(1,{"op":"ascend"})=="","Take off")


func clip(tag: String, frames: int, seat: int=1, title: String="", angle: Vector3=Vector3.ZERO,
		zoom: float=1.0, speed: float=1.0, start: float=0.0) -> void:
	prepare(tag,seat)
	if tag=="armed-match":
		host.advance(5.5)
		for i in [1,2]: check(host.command(i,{"op":"warp","rate":200})=="","Vote for warp")
		var wait: float = host.flight.s.plan.start-host.flight.s.time
		host.advance((wait-5.0)/200.0+4.0)
	if start>0: host.advance(start)
	var label := Caption.new()
	if title!="":
		var names := {"depot":"01     /     WAYSTATION","annex":"02     /     FIELD LAB","returns":"03     /     SAMPLE RETURN"}
		label.section = "FLIGHT  "+names[host.assignment]
		label.title = title
		label.position = Vector2(32,game.size.y-110)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		game.view.add_child(label)
	else: label.free()
	game.view.clean = title!=""
	if tag=="phase-plan": game.view.show_map(true)
	for i in range(frames):
		input_for(tag,i)
		host.advance(DT*speed)
		game.link.sync()
		var s: Dictionary = game.link.state.vessel
		var progress := i/float(frames)
		if title!="": label.modulate.a = smoothstep(0,7,i)*smoothstep(0,7,frames-i)
		if angle!=Vector3.ZERO:
			scene.view_mode = "free"
			var yaw := angle.x+progress*angle.z
			if tag in ["start-shell","start-bench","cases","start-fuel"]:
				yaw -= s.expedition.rover.yaw
			scene.rotation_frame = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-angle.y)
		scene.zoom = zoom
		game.view.present(DT,false)
		if i==0: await draw_frames(4)
		if i%30==0: check(Link.valid_snapshot(game.link.state),"Telemetry during "+tag)
		await expose(tag,i,frames)
	print("Shot ",tag," at ",frame," frames")


func first_flight(office: Pilot.Session, stock: Pilot.Session) -> void:
	await show_desk(office)
	mark("Choose a project and compare rockets")
	key(KEY_P)
	await draw_frames(4)
	await cue_desk("program:freight")
	await cue_desk("brief:depot")
	await desk("projects",69)
	await cue_desk("logistics:depot")
	await desk("one",32)
	await cue_desk("ship:bay:add")
	await cue_desk("ship:item:fuel")
	await cue_desk("ship:route:store")
	await cue_desk("ship:stack:heavy")
	await desk("both",65)
	await cue_desk("ship:review")
	await desk("review",84)
	await cue_desk("ship:dispatch")
	check(Assembly.kit(office.design,"lander").manifest==shots_now.liftoff.vessel.ops.manifest,"Launch matches plan")
	await cue_desk("kit:lander")
	await desk("heavy",52)
	mark("Launch a two-bay carrier")
	await clip("liftoff",128,1,"454 kg of cargo bound for Oru",Vector3(-0.49,0.12,0.27),0.84,1.42)
	mark("Arm the phasing burn and match speeds")
	await clip("phase-plan",77)
	await clip("armed-match",61,1,"Brake to match the station’s orbit",Vector3(-0.4,0.24,0.27),0.89)
	check(host.flight.s.ops.state=="hold","Real matching burn complete")
	await clip("approach",63,1,"Line up the two collars",Vector3(-0.38,0.29,0.13),0.81,2.4,7.5)
	await clip("contact",64,2)
	mark("Fit the habitat and store propellant")
	await clip("rail-loft",104,2,"Install the orbital habitat",Vector3(2.57,0.52,0.31),0.875)
	await clip("rail-fuel",104,2)
	await show_desk(stock)
	await cue_desk("network")
	await desk("stored",74,-0.003)


func second_flight(office: Pilot.Session) -> void:
	mark("Two loads on a single landing")
	await show_desk(office)
	key(KEY_J)
	await draw_frames(3)
	await cue_desk("ship:stores")
	await cue_desk("ship:project:annex")
	await cue_desk("ship:review")
	await desk("laboratory",79)
	await clip("landed",47,2,"Two lab modules on one lander",Vector3(-0.59,0.26,0.44),0.87)
	await clip("start-shell",93,1,"First trip  /  252 kg lab hull",Vector3(-1.0,0.32,0.86),0.87,1.65)
	await clip("start-bench",81,1,"Second trip  /  184 kg instruments",Vector3(0.96,0.31,-0.68),0.87,1.63)
	mark("Calibrate the lab together")
	await clip("test-annex",140,1)
	check(host.flight.s.expedition.phase=="return","Successful calibration")


func third_flight(office: Pilot.Session, final_desk: Pilot.Session) -> void:
	mark("Pick up fuel and take provisions to the crew")
	await show_desk(office)
	key(KEY_J)
	await draw_frames(3)
	await cue_desk("ship:stores")
	await desk("cases-ready",62)
	await cue_desk("ship:project:returns")
	await cue_desk("ship:item:fuel")
	await cue_desk("ship:route:fetch")
	await cue_desk("ship:bay:1")
	await cue_desk("ship:item:mixed")
	await desk("pickup",65)
	await cue_desk("ship:review")
	await desk("estimate",68)
	await clip("rail-fuel",104,2,"Retrieve the pallet left on flight 01",Vector3(2.84,0.42,-0.38),0.894)
	await clip("start-fuel",79,1,"Deliver 120 kg of usable propellant",Vector3(-0.83,0.275,0.73),0.82,1.6)
	mark("Collect research and fly home")
	await clip("collect",55,2)
	await clip("cases",71,1,"Two sealed cases for the return",Vector3(-1.15,0.32,0.73),0.88,1.51)
	await clip("service",76,1,"Lift off with 64 kg of samples",Vector3(-0.86,0.20,0.69),0.88,1.59)
	await clip("ocean",124,1,"Recover the crew and cargo on Ardin")
	check(host.flight.s.recovery.phase=="splash","Safe return")
	mark("Review the shared outpost")
	await show_desk(final_desk)
	await cue_desk("network")
	await cue_desk("site_feed")
	await desk("base",84,0.0045)
	key(KEY_J)
	await draw_frames(3)
	await cue_desk("ship:stores")
	await desk("result",100)


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Set up movie folder")
	crew.resume_program()
	crew.recording = true
	var before := Pilot.Session.new(crew.folder)
	before.join()
	var p := Cargo.plan("loft","fuel")
	for line: Dictionary in p.slots: line.route = "store"
	crew.fly("depot",p)
	check(not crew.failures,"Waystation flight")
	if failures: return
	var first := crew.moments
	crew.moments = {}
	var stock := Pilot.Session.new(crew.folder)
	stock.join()
	crew.fly("annex",Cargo.plan("shell","bench"))
	check(not crew.failures,"Laboratory flight")
	if failures: return
	var second := crew.moments
	crew.moments = {}
	crew.act("hangar")
	crew.act("shift",{"crop":"greens","revision":crew.host.outpost.revision})
	var samples := Pilot.Session.new(crew.folder)
	samples.join()
	p = Cargo.plan("fuel","mixed",2)
	p.slots[0].route = "fetch"
	crew.fly("returns",p)
	check(not crew.failures,"Sample flight")
	if failures: return
	crew.act("hangar")
	root.add_child(game)
	game.effects.enabled = not stills
	game.set_physics_process(false)
	soundtrack.listen(game.effects)
	check(game.link.host(0,"127.0.0.1",work),"Local host")
	shots_now = first
	await first_flight(before,stock)
	shots_now = second
	await second_flight(stock)
	shots_now = crew.moments
	await third_flight(samples,crew.host)
	if not stills: check(soundtrack.save(output,frame),"Synchronized effects")
	write_chapters("Twinwake • Lunar freight")
	print(frame," frames, ",snappedf(frame/30.0,0.01)," s: ",failures," failures")
	game.queue_free()
	await draw_frames(3)
	quit(int(failures>0))
