# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/yard.gd"
## Portrait tour. Run the same crew, rocket and program over two local TCP
## endpoints. A few quiet stretches of climb or descent are skipped or sped up.
const Assembly := Pilot.Assembly
const Program := Pilot.Program
const Technology := Program.Technology
const Orbit := Pilot.Orbit
const Recovery := Pilot.Recovery
const Hangar := preload("res://game/ui/hangar.gd")
const Studio := preload("res://game/world/studio.gd")
var bay := Studio.new()
var monitor := TextureRect.new()
var console := SubViewport.new()
var display := Control.new()
var desk: Hangar
var seat: Seat
var planned := 0.0


class Instruments extends Overlay:
	var panel: Texture2D
	var panel_kind := ""
	var action := ""
	var tone := Color("71e8cf")

	func _draw() -> void:
		super()
		if state.is_empty(): return
		if panel_kind=="engines":
			draw_texture_rect_region(panel,Rect2(165,969,750,639),Rect2(913,146,335,285))
			return
		if panel_kind=="nose":
			draw_texture_rect_region(panel,Rect2(134,1171,812,400),Rect2(913,177,335,165))
			return
		if panel_kind=="map":
			draw_texture_rect_region(panel,Rect2(36,1163,1008,468),Rect2(7,8,854,397))
			return
		if panel_kind=="tech":
			draw_texture_rect_region(panel,Rect2(36,918,1008,713),Rect2(10,6,857,606))
			return
		if panel_kind=="choice":
			draw_texture_rect_region(panel,Rect2(36,1030,1008,601),Rect2(15,96,427,255))
			return
		if panel_kind=="plot":
			draw_texture_rect_region(panel,Rect2(34,1072,1012,563),Rect2(28,98,787,438))
			return
		var text := ""
		var value := ""
		var fill := -1.0
		if "vessel" in state:
			var s: Dictionary = state.vessel
			var a := Orbit.metrics(s)
			if action=="kestrel":
				text = "Altitude"
				value = "%.0f m   /   1,500 m" % a.alt
				fill = a.alt/1500.0
			elif action=="coast":
				text = "Vertical speed"
				value = "%+.1f m/s" % a.vr
			elif action in ["burn","call"]:
				text = "Peak if cut now"
				value = "%.2f km" % (state.coast_peak/1000.0)
				fill = maxf(0,s.time-s.release_at)/13.0
			elif action=="return":
				text = "Descent"
				value = "%.1f m/s   ·   %.0f m" % [a.speed,maxf(0,a.alt)]
			elif action=="sea" and s.recovery.phase=="splash":
				text = "Water contact"
				value = "%.2f m/s" % s.recovery.speed
			elif action=="sea":
				text = "Final descent"
				value = "%.2f m/s" % a.speed
			elif action=="pipit":
				text = "Pipit   /   Full power"
				value = "%.1f s left" % (s.fuel[0]/state.stages[0].flow)
				fill = s.fuel[0]/state.stages[0].fuel
			else:
				text = Assembly.motor(state.stages[s.stage]).name
				value = "%.0f m   ·   %.0f m/s" % [a.alt,a.speed]
		else:
			var g := Assembly.geometry(state.design)
			text = "%.0f kg of fuel" % g.fuel
			value = "Lift / weight    %.2f" % Assembly.stages(state.design)[0].twr
		plate(Rect2(36,1497,1008,134),INK)
		var y := 1562 if fill>=0 else 1579
		line(Vector2(62,y),text,40,CREAM,true,493)
		line(Vector2(556,y),value,40,tone,true,457,HORIZONTAL_ALIGNMENT_RIGHT)
		if fill>=0:
			draw_rect(Rect2(63,y+24,953,16),Color("476178"))
			draw_rect(Rect2(63,y+24,953*clampf(fill,0.0,1.0),16),tone)


func desk_command(action: Dictionary, who: int=1) -> void:
	var link := host if who==1 else guest
	link.send(action)
	for i in range(10):
		guest.tick(0)
		host.tick(0)
		OS.delay_msec(2)
	check(guest.agreed and guest.state.phase==host.state.phase and guest.state.design.revision==host.state.design.revision,"Shared "+action.op)
	check(link.notice=="",action.op)
	effects.click()


func hangar() -> void:
	if seat:
		seat.queue_free()
		seat = null
		await settle(2)
		desk_command({"op":"hangar","refit":true})
		soundtrack.cut()
	monitor.visible = true
	bay.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	f = null
	desk = Hangar.new()
	desk.link = host
	desk.effects = effects
	display.add_child(desk)
	desk.scene.render_target_update_mode = SubViewport.UPDATE_DISABLED


func fly() -> void:
	desk.free()
	monitor.visible = false
	bay.render_target_update_mode = SubViewport.UPDATE_DISABLED
	desk_command({"op":"launch","guided":false,"revision":host.state.design.revision})
	f = host.authority.flight
	seat = Seat.new()
	seat.link = host
	seat.effects = effects
	boxes[0].add_child(seat)
	seat.set_process(false)
	seat.clean = true
	seat.scene.center_camera()
	seat.scene.view_mode = "free"
	seat.present(STEP,false)
	await settle(4)


func snapshot_panel(kind: String) -> void:
	console.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	desk.prepare_hangar()
	if kind=="map":
		desk.open_program(true)
	elif kind in ["plot","tech","choice"]:
		desk.bench.open(desk,"range" if kind=="plot" else "tech")
		if kind=="choice" and host.state.proposal=="": desk.bench.tree.select("pipit")
	await settle(5)
	var panel := slate as Instruments
	panel.panel = ImageTexture.create_from_image(console.get_texture().get_image())
	if kind=="plot": planned = desk.bench.trace.peak
	console.render_target_update_mode = SubViewport.UPDATE_DISABLED


func shot(tag: String, count: int, speed: float, title: String, detail: String, lens: Vector3, sweep: float, action: String, kind: String="") -> void:
	if failed: return
	var hud := slate as Instruments
	hud.title = title
	hud.subtitle = detail
	hud.action = action
	hud.tone = hud.GOLD if action in ["call","kestrel","pipit"] else hud.SEA
	hud.panel_kind = kind
	if kind!="": await snapshot_panel(kind)
	if not f:
		bay.show_design(host.state.design,host.state.design.parts.size())
		bay.zoom = lens.z
		bay.bay_offset = -1.46 if kind!="" else -0.24
		bay.elevation = lens.y
	var i := 0
	while i<count and not failed:
		var step := mini(6,count-i) if stills else 1
		var yaw_angle := lens.x+sweep*i/count
		if f:
			host.authority.advance(STEP*speed*step)
			route()
			seat.scene.rotation_frame = Basis(Vector3.UP,yaw_angle)*Basis(Vector3.RIGHT,lens.y)
			seat.scene.zoom = lens.z
			seat.present(STEP,false)
		else:
			guest.tick(0)
			host.tick(0)
			bay.yaw = yaw_angle
			bay.orbit_camera()
		hud.state = host.state
		hud.queue_redraw()
		await settle(3 if i==0 else 1)
		if not stills:
			soundtrack.append(host.state)
			save("")
		if i<=count/2 and i+step>count/2: save(tag)
		frame += step
		i += step
	save(tag+"-end")


func first_try() -> void:
	chapter("Two builders, one launch")
	slate.module = "First splash"
	desk_command({"op":"assignment","id":"hop"})
	slate.model = "VEHICLE ASSEMBLY"
	await shot("choose",104,0,"Your first rocket","Start with a pod and a tank. Which engine?",Vector3(0.78,-0.05,1.35),-1.27,"bay","engines")
	desk_command({"op":"insert","kind":"engine","slot":3,"motor":"kestrel","revision":host.state.design.revision})
	desk_command({"op":"attach","kind":"chute","revision":host.state.design.revision},2)
	var tank: int = host.state.design.parts[2].id
	desk_command({"op":"reserve","id":tank},2)
	desk_command({"op":"fill","id":tank,"fill":20},2)
	var nose: int = host.state.design.parts[0].id
	desk_command({"op":"reserve","id":nose})
	desk_command({"op":"profile","id":nose,"profile":"dome"})
	slate.model = "DOME    /    26 kg"
	await shot("dome",80,0,"Start with a lighter nose","The dome saves mass but creates more drag.",Vector3(-0.88,0.03,1.55),0.58,"bay","nose")
	desk_command({"op":"profile","id":nose,"profile":"point"})
	slate.model = "POINT    /    86 kg"
	await shot("point",83,0,"Trade weight for speed","The point has less drag. Try both in the range.",Vector3(-0.30,0.03,1.55),0.83,"bay","nose")
	desk_command({"op":"profile","id":nose,"profile":"ogive"})
	desk_command({"op":"pin_design","slot":"A","revision":host.state.design.revision})
	slate.model = "KESTREL    /    28 kN"
	await shot("kestrel",84,0,"Try the middle option","Ogive and 20% fuel. Can it clear 1.5 km?",Vector3(0.53,-0.09,1.78),-1.02,"bay")
	await shot("risk",87,0,"The test predicts a miss","Even burning all the fuel leaves us short.",Vector3(-0.49,0.035,1.48),0.64,"bay","plot")
	check(planned<1500,"Predicted shortfall")
	await fly()
	slate.model = "FIRST ATTEMPT"
	do_work(1,"ignite")
	await shot("first",120,2,"Try the flight anyway","The pilot leaves the engine at full power.",Vector3(-0.71,-0.11,1.06),0.7,"kestrel")
	await shot("empty",107,8.7,"Out of fuel","Momentum keeps the rocket climbing.",Vector3(0.0,0.09,0.95),0.57,"kestrel")
	check(f.s.fuel[0]==0 and f.s.training.peak<1500,"No fuel and too low")
	slate.model = "PEAK    /    %.0f m" % f.s.training.peak
	await shot("miss",60,1,"Just short of 1,500 m","Keep the airframe. Change the engine.",Vector3(0.57,0.09,0.95),0.26,"coast")
	skip(65.0)
	check(f.s.impacted and host.state.records.is_empty(),"No credit")
	await hangar()


func try_again() -> void:
	chapter("Refit and test the same rocket")
	slate.module = "Flight workshop"
	var d: Dictionary = host.state.design
	var motor: int = d.parts[3].id
	var tank: int = d.parts[2].id
	desk_command({"op":"reserve","id":motor})
	desk_command({"op":"motor","id":motor,"motor":"swift"})
	desk_command({"op":"reserve","id":tank},2)
	desk_command({"op":"fill","id":tank,"fill":25},2)
	desk_command({"op":"pin_design","slot":"B","revision":host.state.design.revision})
	desk_command({"op":"mark_cutoff","revision":host.state.design.revision,"seconds":13.0,"turn":0},2)
	slate.model = "SWIFT    /    12 kN"
	await shot("refit",77,0,"A lighter, more efficient engine","Keep the tank. Load it to 25% this time.",Vector3(0.68,-0.15,1.92),-0.95,"bay")
	await shot("plan",121,0,"Compare with the last flight","Blue shows our first try. Plan a 13 s burn.",Vector3(-0.27,0.04,1.48),0.68,"bay","plot")
	check(absf(planned-2000)<350,"Precision plan")
	await fly()
	chapter("Call the cutoff")
	slate.module = "Hand flight"
	slate.model = "PILOT    /    IGNITION"
	do_work(1,"ignite")
	await shot("lift",150,3,"Aim for a 2 km peak","The cue is timed from clamp release.",Vector3(-0.65,-0.13,1.05),0.76,"burn")
	do_work(2,"call_cut")
	slate.model = "ENGINEER    /    CUTOFF"
	await shot("call",39,0.8*30.0/39.0,"The engineer calls cutoff","The pilot still has the throttle.",Vector3(0.11,-0.13,1.05),0.15,"call")
	do_work(1,"cut")
	slate.model = "PILOT    /    CUT AT 13 s"
	await shot("coast",113,7.8,"Thrust stops. The climb continues.","Watch the vertical speed fall toward zero.",Vector3(0.26,-0.13,1.05),0.51,"coast")
	for tick in range(100):
		if Recovery.can_release(f.s): break
		skip(0.3)
	check(Recovery.can_release(f.s),"Reached apex")
	slate.model = "PEAK    /    %.0f m" % f.s.training.peak
	chapter("Recover the capsule")
	do_work(1,"release_pod")
	await shot("pod",51,1.0,"Drop the engine on descent","The capsule turns its base into the airflow.",Vector3(-0.76,-0.27,0.77),0.24,"return")
	do_work(2,"deploy")
	await shot("drogue",68,1.45,"Open the drogue","The engineer steadies the capsule.",Vector3(-0.48,-0.14,0.84),0.25,"return")
	for tick in range(110):
		if Recovery.can_deploy(f.s): break
		skip(0.5)
	do_work(2,"deploy")
	await shot("mains",81,1.95,"Unfurl the mains","More canopy area slows the fall.",Vector3(-0.2,-0.04,0.63),0.44,"return")
	for tick in range(450):
		if Orbit.metrics(f.s).alt<28: break
		skip(0.5)
	await shot("sea",112,1.41,"Touch down below 12 m/s","A safe return earns research points.",Vector3(-0.35,-0.16,1.05),0.45,"sea")
	check(Technology.balance(host.state.records,host.state.research)==5,"First recovery with both bonuses")
	await hangar()


func expand() -> void:
	chapter("Choose a mission and research new parts")
	slate.module = "Mission map"
	slate.model = "ONE FLIGHT RECOVERED"
	await shot("roadmap",93,0,"Next stop, the edge of space","The map shows where we can fly next.",Vector3(-0.45,0.06,1.45),0.68,"bay","map")
	slate.module = "Technology"
	slate.model = "1 START   +   2 FLIGHT   +   2 BONUS"
	await shot("earned",114,0,"Five research points to spend","A light launch and precise cutoff earned two extra.",Vector3(0.23,0.05,1.60),0.65,"bay","tech")
	desk_command({"op":"propose","node":"decoupler","revision":0},2)
	check(host.state.proposal=="decoupler","Guest proposes staging")
	slate.model = "CREW SUGGESTION"
	await shot("choice",91,0,"An engine or a stage ring?","The engineer suggests staging first.",Vector3(0.88,0.07,1.58),-0.8,"bay","choice")
	for node in ["decoupler","pipit"]:
		desk_command({"op":"research","node":node,"revision":host.state.research.size()})
	check(guest.state.research==["decoupler","pipit"] and Technology.balance(host.state.records,host.state.research)==3,"Two shared purchases")
	slate.model = "3 RP LEFT"
	await shot("invest",89,0,"Research the ring, then Pipit","Now we can add solid boosters.",Vector3(0.08,-0.07,1.58),-0.68,"bay","choice")
	chapter("Build on the first flight")
	desk_command({"op":"assignment","id":"edge","keep":true,"revision":host.state.design.revision})
	desk_command({"op":"attach","kind":"shield","revision":host.state.design.revision})
	desk_command({"op":"attach","kind":"radial","motor":"pipit","revision":host.state.design.revision},2)
	slate.module = "Edge of space"
	slate.model = "PIPIT    /    2 × 14.5 kN"
	await shot("pair",86,0,"Keep the rocket for the next flight","Fit a shield and two solid boosters.",Vector3(-0.6,-0.06,1.67),0.96,"bay")
	await fly()
	do_work(1,"ignite")
	await shot("solids",120,2.50,"Solids burn until empty","Their length sets the burn time.",Vector3(-0.59,-0.14,0.97),0.56,"pipit")
	check(f.s.fuel[0]==0,"Solid burnout")
	slate.model = "PILOT    /    STAGE"
	do_work(1,"stage")
	await shot("separate",30,0.50,"Release the pair","Start the liquid core with Z.",Vector3(-0.03,-0.14,0.97),0.16,"core")
	input_to(1,{"op":"throttle","value":1.0})
	slate.model = "SWIFT    /    CORE LIT"
	await shot("core",92,1.08,"Same core, higher target","This time the crew needs to reach 6.5 km.",Vector3(0.13,-0.14,0.97),0.49,"core")
	check(f.s.stage==1 and f.s.throttle>0,"Manual staging worked")


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	film_name = "Design, test and fly"
	slate.free()
	slate = Instruments.new()
	layout()
	boxes[0].size.y = HERO
	boxes[1].visible = false
	boxes[0].add_child(bay)
	bay.setup(Vector2i(1080,HERO))
	monitor.texture = bay.get_texture()
	monitor.size = boxes[0].size
	boxes[0].add_child(monitor)
	check(host.host(0,"127.0.0.1",pilot.folder),"Loopback host")
	pilot.host = host.authority
	guest.join("127.0.0.1",host.server.get_local_port())
	for i in range(20):
		guest.tick(0)
		host.tick(0)
		OS.delay_msec(2)
	check(guest.agreed,"Crew connected")
	host.notice = ""
	guest.notice = ""
	console.size = Vector2i(1280,800)
	console.disable_3d = true
	root.add_child(console)
	display.size = console.size
	console.add_child(display)
	await hangar()
	await first_try()
	if not failed: await try_again()
	if not failed: await expand()
	if failed: return
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	metadata()
	# The final shot ends under thrust. Stop the live audio channels and
	# let the driver release its last buffer after collecting the film mix.
	if effects.enabled: effects.toggle()
	views.append(seat)
	await close_crew()
	await settle(4)
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
