# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/yard.gd"
## Portrait tour of the two surface training grounds. Only controls cross
## the network. Cuts skip uneventful walks using the test pilot's pathfinding.
const Driver := preload("res://tests/driver.gd")
const Hiker := Driver.Hiker
const Walk := Hiker.Walk
const Ground := Hiker.Ground
const Tools := Hiker.Tools
const Plan := Tools.Plan
const Rover := Hiker.Rover
var e := {}
var centre := Ground.site_at(0)
var focus := Vector2.ZERO
var alt := 1.5
var active := ""
var airborne := false
var height := 0.0


# A larger version of the two pilots' instruments, sampled after the
# host accepts each command. A seated fitting stays green on release.
class FieldOverlay extends Overlay:
	var operation := ""

	func _draw() -> void:
		super()
		if state.is_empty() or (operation not in Tools.TARGET and operation not in ["driver","welder"]): return
		var site: Dictionary = state.vessel.expedition
		var anchor := operation=="driver"
		var arc := operation=="welder"
		var done: Array = site.build.anchors if anchor else site.build.seams
		if operation=="sinter": done = site.build.fired
		var baseline := HEADER+HERO-224
		plate(Rect2(36,baseline,1008,188),INK)
		for i in 2:
			var suit: Dictionary = site.walkers[str(i+1)]
			var age: float = suit.age if suit.tool==operation else 0.0
			var y := baseline+51+86*i
			var label := "A" if i==0 else "B"
			line(Vector2(62,y+13),label,43,GOLD if i==0 else SEA,true)
			if i in done:
				var finish: String = "Anchor set" if anchor else ("Six blocks" if operation=="sinter" else Tools.SEALED[operation])
				line(Vector2(136,y+13),finish,39,SEA,true,344)
				draw_rect(Rect2(510,y-7,497,14),SEA)
				continue
			var gauge := Rect2(510,y-7,497,14)
			draw_rect(gauge,Color("3b536d"))
			if arc:
				var bead: float = site.build.feed[i]
				line(Vector2(136,y+13),"Seam  %d%%" % roundi(bead*100),39,CREAM,true)
				draw_rect(Rect2(510,y-7,497*bead,14),SEA)
				continue
			var dial := Tools.dial(operation,i,age)
			var value := "Torque" if anchor else Tools.instrument(operation,i,age)
			if not anchor and operation!="sinter": value += "   /   "+Tools.instrument(operation,i,Tools.mark(operation,i))
			var hit := Tools.matched(operation,i,age)
			line(Vector2(136,y+13),value,39,SEA if hit else CREAM,true,344)
			draw_rect(Rect2(510+dial.y*497,y-11,(dial.z-dial.y)*497,22),SEA)
			var x := 510+clampf(dial.x,0,1)*497
			draw_rect(Rect2(x-5,y-23,10,46),GOLD if suit.reverse else CREAM)


func simulator(name: String) -> void:
	if not views.is_empty(): await close_crew()
	pilot.host = Pilot.Session.new(pilot.folder)
	var result := pilot.host.command(1,{"op":"rover_lab","exercise":name,"site":0})
	check(result=="","Start surface practice "+result)
	pilot.f = pilot.host.flight
	e = pilot.f.s.expedition
	await connect_crew()
	for view in views:
		view.set_process(false)
		view.clean = true
		view.scene.center_camera()
	camera_mode = ""


func compose(tag: String, t: float, lens: Vector3, sweep: float, _pair: bool) -> void:
	var scene := views[0].scene
	scene.size = Vector2i(SIZE.x,HERO)
	scene.update_world(host.state,frame*STEP)
	var site := scene.operations.site
	var target := site.ground.point(focus,alt)
	match tag:
		"drive","launch","landing":
			var r: Dictionary = e.rover
			target = Vector3(r.x,r.h+0.97,r.z-0.18)
			if not r.grounded: airborne = true
		"stride","leap","step","carry":
			var w: Dictionary = e.walkers["1"]
			var p := Walk.position(w)
			var floor_y := site.ground.elevation(p)
			height = maxf(height,w.h-floor_y)
			target = Vector3(w.x,floor_y+1.10,w.z)
			if tag=="carry": target.x = lerpf(w.x,e.walkers["2"].x,0.5)
		"welder":
			var socket := Tools.point(e,tag,0)
			var stance := Walk.position(e.walkers["1"])
			target = site.ground.point(stance.lerp(socket,0.47),0.98)
	focus_on(scene,site,target,lens,sweep*t)
	slate.state = host.state
	(slate as FieldOverlay).operation = active
	slate.queue_redraw()


func controls(tag: String, tick: int) -> void:
	if tick%6: return
	if tag in ["drive","launch","landing"]:
		input_to(1,{"op":"drive_rover","gas":1.0,"turn":0.0,"brake":false})
	elif tag in ["stride","leap","step"]:
		var pace := 0.39 if tag=="step" else 1.0
		input_to(1,Hiker.stride(Vector2(-0.94,0.34)*pace,tag=="leap"))
	elif tag=="carry":
		for who in [1,2]: input_to(who,Hiker.stride(Vector2.UP*0.85))
	elif tag in ["pressurise","wings","nursery"] and e.phase=="commission":
		for i in 2: input_to(i+1,Driver.adjust(e,i))
	elif active!="":
		for i in 2:
			if i==1 and active=="level": continue
			var start := 12*i
			if tick<start: continue
			var w: Dictionary = e.walkers[str(i+1)]
			if tick>start and w.tool=="": continue
			if active=="pressure" and i==0:
				# Intentionally overshoot the first seal. Shift vents the line
				# at half speed while the other pilot finishes independently.
				if tick>=90 and w.age<=Tools.mark(active,i)+0.04:
					do_work(i+1,"release_tool")
					continue
				input_to(i+1,{"op":"use_tool","tool":active,"index":i,"reverse":tick>=90})
				continue
			elif active in Tools.TARGET or active=="driver":
				var wanted := Tools.mark(active,i)
				if w.age>=wanted-0.09:
					do_work(i+1,"release_tool")
					continue
			input_to(i+1,{"op":"use_tool","tool":active,"index":i})


func hike(tool: String) -> void:
	if failed: return
	for i in 2:
		var goal := Tools.point(e,tool,i,true)
		var arrived := Hiker.go(pilot.host,i+1,goal)
		check(arrived,"Reach "+e.project+" "+tool+" "+str(i))
		if failed: return
	skip(0.3)


func fit(tool: String, tag: String, count: int, title: String, note: String, lens: Vector3, sweep: float) -> void:
	if failed: return
	active = tool
	await take(tag,count,1.0,title,note,lens,sweep)
	active = ""


func crossing() -> void:
	await simulator("practice")
	chapter("Over the lip of a crater")
	slate.module = "Trail   /   Oru"
	slate.model = "LUNAR DRIVING"
	await take("drive",108,1.0,"Accelerate toward the rim","The suspension loads up on the climb.",Vector3(-2.51,0.17,8.0),0.84)
	slate.model = "¼ SPEED"
	await take("launch",136,0.25,"All four wheels leave the ground","The tyres can steer again after contact.",Vector3(-1.67,0.027,7.63),0.23)
	check(airborne,"Leave the ground")
	slate.model = "REAL TIME"
	await take("landing",62,1.0,"Back on the surface","The springs absorb the landing.",Vector3(-1.44,0.17,8.43),1.25)
	await simulator("practice")
	chapter("Footfalls on Oru")
	slate.module = "On foot"
	slate.model = "WALK   /   3.06 m/s²"
	do_work(1,"step_out")
	await take("stride",102,1.0,"Push off with alternate feet","Each step carries you through a short arc.",Vector3(-0.49,0.06,5.08),0.54)
	slate.model = "SHIFT   /   BOUND"
	await take("leap",119,1.0,"Take a longer bound","Your next footfall sets the direction.",Vector3(0.05,0.06,5.08),0.34)
	check(height>0.19 and e.walkers["1"].touches>=4,"Alternate ballistic steps "+str(height))
	slate.model = "CTRL   /   SHORT STEPS"
	await take("step",76,1.0,"Slow down near a work site","Keep a boot planted for small adjustments.",Vector3(0.39,0.06,5.08),-0.44)


func raise_frame(part: String, tag: String, label: String, angle: float) -> void:
	if failed: return
	if Tools.Soil.need(e)>0:
		check(Hiker.board(pilot.host,2) and Hiker.gather(pilot.host),"Replenish loose soil for "+part)
		do_work(2,"step_out")
	focus = centre+Plan.offset(e.layout,part)
	alt = 1.54
	hike("level")
	if part=="habitat":
		slate.model = "FOUNDATION"
		await fit("level","pad",67,"Set out the foundation","Level the site to lock in the plan.",Vector3(angle,0.62,13.07),0.25)
		hike("sinter")
		focus = centre+Ground.STORES
		alt = 1.03
		slate.model = "SOLAR PRESS   /   1 050 °C"
		await fit("sinter","fire",118,"Fire six blocks per side","Release each press in the teal band.",Vector3(-0.25,0.23,7.81),0.43)
		await fit("lift","blocks",68,"Collect the blocks","Trail delivered the soil for both stacks.",Vector3(0.18,0.23,7.81),0.32)
		hike("lay")
		focus = centre+Plan.offset(e.layout,part)
		slate.model = "LOCAL FOOTINGS"
		await fit("lay","lay",ceili(Tools.SECONDS.lay*30)+27,"Lay the footings side by side","Both sides support the imported frame.",Vector3(angle,0.67,13.25),0.39)
		alt = 1.54
		slate.model = "ANCHORS   /   A + B"
		await fit("driver","anchor",63,"Tighten both anchors","Release each driver inside the green band.",Vector3(angle+0.25,0.31,13.72),-0.26)
	else:
		check(Hiker.work(pilot.host,1,"level",0),"Level "+part)
		for i in 2: check(Hiker.pave(pilot.host,i+1,i),"Lay "+part+" "+str(i))
		for i in 2: check(Hiker.work(pilot.host,i+1,"driver",i),"Secure "+part+" "+str(i))
		route()
	check(e.build.stage=="frame","Anchored "+part)
	if failed: return
	slate.model = "FRAME   /   HINGES"
	await take(tag,113,1.0,label,"The second anchor releases the hinges.",Vector3(angle,0.28,13.87),0.57)


func install(part: String) -> void:
	if failed: return
	hike("take")
	if part=="habitat":
		chapter("Carry the fittings and close the shell")
		slate.model = "SUPPLY PALLET"
		focus = centre+Ground.STORES
		alt = 0.97
		await fit("take","cases",67,"Pick up one case each","Every case holds three sets of fittings.",Vector3(-0.3,0.26,7.96),0.41)
		check(e.walkers["1"].bundle==0 and e.walkers["2"].bundle==1,"Cases lifted")
		slate.model = "WALL FITTINGS   /   A + B"
		await take("carry",72,1.0,"Carry both cases to the pad","Use G to leave a case for your partner.",Vector3(-0.49,0.28,8.55),0.46)
		for who in [1,2]: input_to(who,Hiker.stride(Vector2.ZERO))
		skip(0.92)
	else:
		for i in 2: check(Hiker.work(pilot.host,i+1,"take",i),"Collect "+part+" case")
	var detail := {
		"habitat":["Fit the hatch rails","Seat the window seals","Finish the rear insulation"],
		"grid":["Connect the motor and drill","Fit the tank straps","Connect the power and ice lines"],
		"garden":["Fit the first four panes","Glaze the sides of the dome","Clip the last panes into place"]
	}
	var yaw: float = e.layout[part][2]
	alt = 1.69
	focus = centre+Plan.offset(e.layout,part)
	for j in Tools.STOPS:
		hike("mount")
		slate.model = ["FRONT","SIDES","REAR"][j]+"   /   A + B"
		var note := ["Work from opposite sides of the frame.","Move round to the next pair of sockets.","Each case is empty after its third stop."]
		var lens := Vector3(yaw+[1.09,2.09,3.54][j],0.52 if j!=2 else 0.42,13.55)
		await fit("mount",part+str(j),ceili(Tools.SECONDS.mount*30)+22,detail[part][j],note[j],lens,-0.77 if j!=2 else -0.61)
		check(e.build.courses==[j+1,j+1],part+" both courses "+str(j))
		if failed: return


func complete(part: String) -> void:
	if failed: return
	var tool: String = Tools.FINISH[part]
	hike(tool)
	var title := {"habitat":"Weld the two seams","grid":"Crimp each connection","garden":"Pressure test the seals"}
	var hint := {"habitat":"Hold F to run a bead up each joint.","grid":"Release F at the right width for each lead.","garden":"Hold Shift + F to vent an overfilled seal."}
	var yaw: float = e.layout[part][2]
	slate.model = Tools.ACTION[tool].to_upper()
	var close := tool=="welder"
	var lens := Vector3(yaw-5*Plan.TURN+1.00,0.26,4.93) if close else Vector3(yaw+0.33,0.48,13.72)
	await fit(tool,tool,147 if tool=="pressure" else 100,title[part],hint[part],lens,0.31 if close else -0.7)
	check(e.build.stage=="ready","Finish "+part+" "+str(e.build))
	if failed: return
	do_work(2,"test_kit")
	match part:
		"habitat":
			slate.model = "CABIN   /   AIRFLOW"
			await take("pressurise",137,1.0,"Bring the cabin online","Set pressure and airflow at the two desks.",Vector3(yaw-0.71,0.18,10.87),0.83)
		"grid":
			slate.model = "TILT   /   DRILL DEPTH"
			await take("wings",139,1.0,"Open the solar wings","Set the tilt while your partner drills for ice.",Vector3(-0.48,0.32,14.18),0.89)
		"garden":
			slate.model = "WATER   /   LIGHTS"
			alt = 1.79
			await take("nursery",152,1.0,"Stock the nursery beds","Set the water and lighting for the seedlings.",Vector3(-0.84,0.4,8.71),1.32)
	check(part in e.modules,part+" operational")


func build_base() -> void:
	await simulator("builder")
	chapter("Build a home at Sunrise Shelf")
	slate.module = "Habitat"
	input_to(2,{"op":"plan_site","kind":"habitat","revision":0,"spec":[7.5,-3.0,-PI/4]})
	check(Hiker.gather(pilot.host),"Supply the solar press")
	both("step_out")
	await raise_frame("habitat","ribs","Raise the habitat ribs",-1.02)
	await install("habitat")
	await complete("habitat")
	if failed: return
	chapter("Wire the solar plant and drill")
	slate.module = "Power and ice"
	await raise_frame("grid","tank","Stand up the service frame",-0.6)
	await install("grid")
	await complete("grid")
	if failed: return
	chapter("Glaze and commission the greenhouse")
	slate.module = "Greenhouse"
	await raise_frame("garden","dome","Assemble the dome",-0.54)
	await install("garden")
	await complete("garden")
	check(e.phase=="return" and e.modules.size()==3,"Three buildings in service")
	if failed: return
	focus = centre+Vector2(0,-3.6)
	alt = 1.61
	slate.model = "THREE SYSTEMS ONLINE"
	slate.module = "Sunrise Shelf"
	await take("shelf",132,1.0,"An outpost on Oru","All three buildings stay on the shared site.",Vector3(0.54,0.83,32.0),-0.93)


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	film_name = "Building together on Oru"
	slate.free()
	slate = FieldOverlay.new()
	layout()
	await crossing()
	if not failed: await build_base()
	if failed: return
	await close_crew()
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	metadata()
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
