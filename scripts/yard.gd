# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/duet.gd"
## Portrait cut of two networked players. Recorded programs supply the
## beginnings of visits. Once outside, both players work in the live sim.
## The instrument strips below are enlarged for a phone, using host data.
const Crew := preload("res://scripts/freight.gd").CameraPilot
const Yard := Pilot.Flight.Yard
const Cargo := Yard.Cargo
const Beam := Yard.Beam
const Install := Yard.Install
const Art := preload("res://game/ui/art.gd")
const SIZE := Vector2i(1080,1920)
const HEADER := 100
const PANE := 804
const MIDDLE := 166
const HERO := 1584
var slate := Overlay.new()
var chapters := []
var camera_mode := ""
var take_count := 0
var film_name := "Building Waystation"


class Overlay extends Control:
	const NIGHT := Color("071425")
	const INK := Color("071425e9")
	const CREAM := Color("fffff8")
	const SKY := Color("acceef")
	const SEA := Color("68edd2")
	const GOLD := Color("ffc169")
	var state := {}
	var split := false
	var module := ""
	var title := ""
	var subtitle := ""
	var model := ""
	var font := ThemeDB.fallback_font
	var bold := FontVariation.new()

	func _ready() -> void:
		bold.base_font = font
		bold.variation_embolden = 0.72

	func line(at: Vector2, value: String, px: int, tint: Color, heavy: bool=false, width: float=-1, align: HorizontalAlignment=HORIZONTAL_ALIGNMENT_LEFT) -> void:
		var face: Font = bold if heavy else font
		if width>0:
			px = mini(px,floori(px*width/maxf(1,face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)))
		draw_string(face,at,value,align,width,px,tint)

	func plate(box: Rect2, color: Color) -> void:
		var base := StyleBoxFlat.new()
		base.set_corner_radius_all(14)
		base.bg_color = color
		draw_style_box(base,box)

	func telemetry(who: String, y: int) -> void:
		if not who in state.suits: return
		var suit: Dictionary = state.suits[who]
		var f: Dictionary = state.vessel.ops.fit
		var first := who=="1"
		var tint := GOLD if first else SEA
		var role := "RIGGER" if first else "MECHANIC"
		var text: String = Yard.PART[f.kind] if first else "Torque driver"
		var display := "%.2f m/s" % Yard.Walk.velocity(suit).length()
		var value := -1.0
		var centre := 0.0
		var band := 0.0
		if "beam" in f:
			var b: Dictionary = f.beam
			var i := int(who)-1
			var end: Dictionary = b.ends[i]
			role = Beam.SIDE[i].to_upper()
			text = "Grip"+(" locked" if end.held else " range")
			display = "%.2f m" % suit.range
			if b.phase in ["bolts","fixed"]:
				text = "Bolt secure" if end.done else "Aim for %d N·m" % Beam.TORQUE[i]
				var torque := Beam.torque(end,state.vessel.time)
				display = "Locked" if end.done else "%.1f N·m" % torque
				if not end.done:
					value = torque/44.0
					centre = Beam.TORQUE[i]/44.0
					band = Beam.BAND/44.0
			elif end.held:
				text = "Caught" if b.pin==i else "To catch"
		elif "install" in f:
			var i := int(who)-1
			var end: Dictionary = f.install.ends[i]
			role = Beam.SIDE[i].to_upper()
			if end.driver:
				var torque := Install.load_at(f,i,state.vessel.time)
				text = "Aim for %d N·m" % Install.torque(f,i)
				display = "%.1f N·m" % torque
				value = torque/44.0
				centre = Install.torque(f,i)/44.0
				band = Beam.BAND/44.0
			else:
				text = "Fittings secure"
				display = "%d / %d" % [end.step,Install.count(f)]
		elif f.verified:
			text = "Service line" if first else "Frame secure"
			display = Yard.TESTED[f.kind] if first else "2 / 2 bolts"
		elif f.checker and first:
			text = Yard.CHECK[f.kind]
			display = "%d%%" % roundi(clampf((state.vessel.time-f.testing)/Yard.TEST_TIME,0,1)*100)
		elif f.item=="fitted" and first:
			display = "Latched"
		elif f.driver and not first:
			text = "%.0f N·m" % Yard.requested(f)
			var torque := Yard.torque(f,state.vessel.time)
			display = "%.1f N·m" % torque
			value = torque/44.0
			centre = Yard.requested(f)/44.0
			band = Yard.BAND/44.0
		elif not first and f.bolts:
			text = "Upper bolt secure" if f.bolts==1 else "Frame secure"
			display = "%d / 2 bolts" % f.bolts
		elif f.holder and first and not suit.auto:
			var error := Yard.Walk.position(f.part)-Yard.socket(f.kind)
			if suit.angle>0.20:
				text = "Key alignment"
				display = "%.0f°" % rad_to_deg(suit.angle)
				value = clampf(0.5+rad_to_deg(suit.roll)/120.0,0,1)
				centre = 0.5
				band = 0.10
			elif absf(error.z)<0.76:
				text = "Socket"
				display = "%+.0f cm" % (100*error.z)
				value = clampf(0.5+error.z/1.5,0,1)
				centre = 0.5
				band = Yard.CAPTURE/1.5
		elif f.item=="loose" and first:
			text = "Free drift"
			display = "%.2f m/s" % Yard.Walk.velocity(f.part).length()
		elif f.item=="reeling" and first: text = "Retrieval line"
		plate(Rect2(36,y+30,266 if first else 327,68),INK)
		draw_circle(Vector2(68,y+64),10,tint,true,-1,true)
		line(Vector2(94,y+77),role,38,tint,true)
		plate(Rect2(36,y+PANE-111,1008,78),INK)
		line(Vector2(64,y+PANE-59),text,40,CREAM,true,383)
		line(Vector2(687,y+PANE-59),display,40,tint,true,328,HORIZONTAL_ALIGNMENT_RIGHT)
		if value>=0:
			var rect := Rect2(450,y+PANE-79,313,14)
			draw_rect(rect,Color("3b536d"))
			draw_rect(Rect2(rect.position.x+(centre-band)*313,rect.position.y-4,band*626,22),SEA)
			var x := rect.position.x+value*rect.size.x
			draw_rect(Rect2(x-5,rect.position.y-16,10,46),CREAM)

	func _draw() -> void:
		if state.is_empty(): return
		draw_rect(Rect2(0,0,SIZE.x,HEADER),NIGHT)
		Art.logo(self,Vector2(66,50),1.37)
		line(Vector2(119,66),"TWINWAKE",42,CREAM,true)
		line(Vector2(423,65),module.to_upper(),36,SEA,true,605,HORIZONTAL_ALIGNMENT_RIGHT)
		var y := HEADER+PANE if split else HEADER+HERO
		draw_rect(Rect2(0,y,SIZE.x,MIDDLE if split else SIZE.y-y),NIGHT)
		draw_rect(Rect2(0,y,8,MIDDLE if split else SIZE.y-y),SEA)
		var baseline := y+(65 if split else 89)
		line(Vector2(0,baseline),title,53,CREAM,true,SIZE.x,HORIZONTAL_ALIGNMENT_CENTER)
		line(Vector2(0,baseline+66),subtitle,41,SKY,false,SIZE.x,HORIZONTAL_ALIGNMENT_CENTER)
		if split:
			telemetry("1",HEADER)
			telemetry("2",HEADER+PANE+MIDDLE)
			draw_rect(Rect2(0,HEADER+2*PANE+MIDDLE,SIZE.x,64),NIGHT)
		elif model!="":
			plate(Rect2(37,HEADER+38,591,77),INK)
			line(Vector2(66,HEADER+90),model,39,GOLD,true,535)


func layout() -> void:
	effects.enabled = not stills
	root.add_child(effects)
	soundtrack.listen(effects)
	screen.size = SIZE
	screen.disable_3d = true
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(screen)
	for i in range(2):
		var box := Control.new()
		box.position = Vector2(0,HEADER+(PANE+MIDDLE)*i)
		box.size = Vector2(SIZE.x,PANE)
		box.clip_contents = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(box)
		boxes.append(box)
	slate.size = SIZE
	slate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(slate)
	var preview := TextureRect.new()
	preview.texture = screen.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = Vector2(450,800)
	preview.position.x = 415
	root.add_child(preview)


func chapter(name: String) -> void:
	chapters.append([frame,name])
	print("CHAPTER ",frame," | ",name)


func metadata() -> void:
	var file := FileAccess.open(folder.path_join("chapters.ffmeta"),FileAccess.WRITE)
	check(file!=null,"Create video chapters")
	if not file: return
	file.store_line(";FFMETADATA1")
	file.store_line("title=Twinwake • "+film_name)
	for i in range(chapters.size()):
		var end: int = chapters[i+1][0] if i+1<chapters.size() else frame
		file.store_line("[CHAPTER]\nTIMEBASE=1/30\nSTART=%d\nEND=%d\ntitle=%s" % [chapters[i][0],end,chapters[i][1]])
	file.close()


func load_visit(snapshot: Dictionary) -> void:
	if not views.is_empty(): await close_crew()
	var state := snapshot.duplicate(true)
	var session := Pilot.Session.new()
	for name: String in ["phase","assignment","design","crew","pilot","outpost","records","guided"]:
		session.set(name,state[name])
	session.flight = Pilot.Flight.new(state.design,true,state.assignment,state.outpost)
	session.flight.s = state.vessel
	session.flight.debris.pieces = state.get("detached",{})
	session.flight.events = state.events
	pilot.host = session
	pilot.f = session.flight
	await connect_crew()
	for view in views:
		view.set_process(false)
		view.clean = true
		view.scene.center_camera()
	camera_mode = ""


func do_work(who: int, action: String) -> void:
	input_to(who,{"op":action})


func input_to(who: int, action: Dictionary) -> void:
	if failed: return
	var endpoint := host if who==1 else guest
	endpoint.send(action)
	route()
	if who==2:
		# Flush the guest's command, even when both seats are advanced
		# in the same display frame.
		for _i in range(3):
			host.tick(0)
			guest.tick(0)
	check(endpoint.notice=="","Seat %d %s" % [who,action.op])


func both(op: String) -> void:
	for seat in [1,2]: do_work(seat,op)


func skip(seconds: float) -> void:
	pilot.host.advance(seconds)
	route()
	soundtrack.cut()


func cameras(pair: bool, mode: String) -> void:
	boxes[0].size.y = PANE if pair else HERO
	boxes[1].visible = pair
	views[1].scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS if pair else SubViewport.UPDATE_DISABLED
	for view in views:
		if camera_mode!=mode or slate.split!=pair: view.present(0.001,false)
		view.scene.view_mode = "free"
		if camera_mode!=mode or slate.split!=pair: view.scene.last_span = -1
	camera_mode = mode
	slate.split = pair


func focus_on(scene: Node, origin: Node3D, at: Vector3, lens: Vector3, pan: float) -> void:
	var view := origin.global_basis.orthonormalized()*Basis(Vector3.UP,lens.x+pan)*Basis(Vector3.RIGHT,-lens.y)
	scene.camera.global_basis = view
	scene.camera.global_position = origin.to_global(at)+view.z*lens.z
	scene.update_sky(host.state.vessel,true)


func compose(tag: String, t: float, lens: Vector3, sweep: float, pair: bool) -> void:
	for i in range(2 if pair else 1):
		var view := views[i]
		var scene := view.scene
		if pair:
			scene.zoom = 0.98 if i==0 else 0.99
			var yaw := -1.04+0.14*t if i==0 else -0.65+0.16*t
			if tag=="depart":
				yaw = -0.62 if i==0 else 0.54
				scene.zoom = 0.79
			if tag=="grips":
				yaw = -0.97 if i==0 else 0.97
				scene.zoom = 1.18
			if tag in ["seal","drivers","locking"]:
				yaw = -0.78
				scene.zoom = 1.17
			if tag in ["brake","gloves","approach","key","twist","pulse","close","torque","hold"]:
				yaw = -1.14 if i==0 else -0.58
				scene.zoom = 1.05 if i==0 else 1.02
			scene.rotation_frame = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-0.16)
		elif tag=="ice":
			if scene.view_mode!="lockers": scene.locker_camera(host.state.vessel)
			scene.zoom = 0.79+0.12*t
		else:
			scene.zoom = lens.z if lens.z<=3.2 else 1.0
			var local := Basis(Vector3.UP,lens.x+sweep*t)*Basis(Vector3.RIGHT,-lens.y)
			var walking: bool = "1" in host.state.suits
			scene.rotation_frame = local if walking or tag=="ocean" else scene.craft.basis*local
		view.present(STEP,false)
		if not pair and lens.z>3.2:
			var hub := scene.operations.hub
			var target := Vector3(0,2.38,0)
			if tag=="towers": target += Vector3(0.16,0,0.79)
			elif tag in ["shell","windows","roof"]: target += Vector3(0.33,0,0.93)
			if tag in ["lift","transfer","store"]:
				var pose: Dictionary = hub.loader.current
				target = (pose.root+pose.elbow+pose.wrist)/3.0
			elif tag in ["pier","cold","radiators"]:
				target = Vector3(0,1.3,0)
			elif tag in ["cross","level","raise","steady","trim","shoe","swing","clamps","pin","secure"]:
				target = hub.terminal.bridge.member.position+Vector3.BACK*0.42
			elif tag=="wings": target = Vector3(0,4.0,0)
			focus_on(scene,hub,target,lens,sweep*t)
	slate.state = host.state
	slate.queue_redraw()


func controls(tag: String, tick: int) -> void:
	if tick%6: return
	if tag=="cross":
		# Opposite endpoint forces give a visible turn with no translation.
		if tick<12:
			for who in [1,2]: input_to(who,{"op":"move","x":0.0,"y":-1.0 if who==1 else 1.0,"z":0.0})
		if tick==12:
			for who in [1,2]: input_to(who,{"op":"move","x":0.0,"y":0.0,"z":0.0})
		if tick==30: both("brake")
		return
	if tag=="shoe":
		if tick<18: input_to(1,{"op":"move","x":0.0,"y":-1.0,"z":0.0})
		if tick==18: do_work(1,"brake")
		return
	if tag=="swing":
		if tick<18: input_to(1,{"op":"move","x":0.0,"y":1.0,"z":0.0})
		if tick==18:
			do_work(1,"brake")
			both("index_unit")
		return
	if tag not in ["raise","trim"]: return
	var axis := Vector3.UP if tag=="raise" else Vector3.FORWARD
	for who in [1,2]:
		input_to(who,{"op":"move","x":axis.x,"y":axis.y,"z":axis.z})


func take(tag: String, count: int, speed: float, title: String, note: String, lens: Vector3=Vector3.ZERO, sweep: float=0.0) -> void:
	if failed: return
	var pair := lens==Vector3.ZERO
	var mode := "pair" if pair else ("eva" if "1" in host.state.suits else "ship")
	cameras(pair,mode)
	slate.title = title
	slate.subtitle = note
	take_count += 1
	var left := count
	var halfway := false
	while left>0 and not failed:
		var stride := mini(6,left) if stills else 1
		controls(tag,count-left)
		pilot.host.advance(STEP*speed*stride)
		route()
		if failed: return
		var t := float(count-left)/count
		compose(tag,t,lens,sweep,pair)
		if left==count: await settle(2)
		await settle(1)
		if not stills:
			soundtrack.append(host.state)
			save("")
		frame += stride
		left -= stride
		if left==0: save(tag+"-end")
		elif not halfway and left*2<=count:
			save(tag)
			halfway = true
	print("Shot ",tag," at ",frame," frames   T+",snappedf(f.s.time,0.1))


func crew_out() -> void:
	do_work(1,"eva")
	do_work(2,"eva")
	do_work(1,"approach")
	do_work(2,"approach")


func start_tool() -> float:
	var task: Dictionary = f.s.ops.fit
	do_work(2,"drive")
	return Yard.requested(task)/Yard.RATE


func align_crew() -> void:
	crew_out()
	skip(9)
	do_work(1,"grab")
	do_work(1,"approach")
	skip(start_tool())
	do_work(2,"release_driver")
	do_work(2,"approach")
	skip(7)
	check(f.s.ops.fit.holder==1 and f.s.ops.fit.bolts==1,"ready at receiver")


func board() -> void:
	check(f.s.ops.fit.verified,"first service check")
	for i in [1,2]: do_work(i,"board")
	skip(13)
	check(f.eva.suits.is_empty(),"both astronauts back at the hatch")
	do_work(2,"commission")


func fit_hull() -> void:
	var fit: Dictionary = f.s.ops.fit
	var loft: bool = fit.kind=="loft"
	check("install" in fit,"Ready for fitting")
	if failed: return
	var tags := ["shell","windows","roof"] if loft else ["cold","radiators"]
	var labels := ["Close the lower shell","Fit the window sections","Close the top ring"] if loft else ["Build the cold berths","Mount the heat exchangers"]
	var notes := ["Each driver feeds one half of the ring.","Wait for both halves before moving up.","Lock the last two seams."] if loft else ["Fit an insulated locker on each side.","Fasten the radiators to the pier."]
	for j in Install.count(fit):
		both("approach")
		if loft and j==0:
			slate.model = "HABITAT   /   FRAME"
			await take("towers",110,1.0,"Raise the scaffold","Four sets of scissor links support the roof.",Vector3(-0.74,0.13,13.43),0.40)
			skip(5.5)
		else: skip(8)
		both("drive")
		var seconds := Install.remaining(fit,0)
		var frames := 100 if loft else 89
		var screw := j==0 and loft
		slate.model = Install.PARTS[fit.kind][j].to_upper()
		if not screw: seconds += Install.torque(fit,0)/Yard.RATE
		var lens := Vector3(0.73 if j%2 else -0.81,0.29 if j!=1 else -0.11,12.6 if loft else 14.6)
		await take(tags[j],frames,seconds*30/frames,labels[j],notes[j],lens,-0.43 if j%2 else 0.56)
		if screw:
			await take("seal",71,Install.torque(fit,0)/Yard.RATE*30/71,"Lock each half separately","Release the driver at your own mark.")
		do_work(1,"release_driver")
		skip(3.0/Yard.RATE)
		do_work(2,"release_driver")
		check(fit.install.ends[0].step==j+1 and fit.install.ends[1].step==j+1,"Both sides fitted")
		if failed: return


func daylight() -> void:
	# Coast together to the daylight side before opening the hatch.
	var solar := preload("res://game/model/solar.gd")
	for i in range(170):
		var sun := solar.star(f.s)
		var elevation := wrapf(atan2(sun.y,sun.x)-atan2(f.s.y,f.s.x),-PI,PI)
		if sun.visible>0.95 and elevation>0.49 and elevation<0.58: break
		pilot.host.advance(8)
	route()


func habitat(first: Dictionary) -> void:
	await load_visit(first)
	daylight()
	chapter("Transfer the habitat to Waystation")
	slate.module = "Waystation"
	slate.model = "ORU   /   HARD DOCK"
	await take("core",78,1.0,"Building a lunar terminal","Two crew members share one ship.",Vector3(-1.22,0.19,1.54),0.46)
	do_work(2,"transfer_pallet")
	slate.model = "298 KG   /   2× SPEED"
	await take("lift",190,2.0,"Bring the habitat across","The shoulder slides along a rail.",Vector3(2.19,0.27,10.5),0.46)
	check(f.s.ops.fit.stage=="work","boom in position")
	chapter("Connect and test the manifold")
	slate.module = "Orbital habitat"
	crew_out()
	skip(5.2)
	await take("rack",96,1.0,"Take separate jobs","The mechanic lines up on the upper bolt.")
	check(host.state.suits["1"].ready and host.state.suits["2"].ready,"both in position")
	do_work(1,"grab")
	do_work(1,"approach")
	var seconds := start_tool()
	await take("first",62,seconds*30/62,"Work in parallel","Carry the manifold as the driver tightens.")
	do_work(2,"release_driver")
	do_work(2,"approach")
	skip(6.7)
	do_work(1,"pulse_in")
	await take("close",82,2.6*30/82,"One short pulse to close","Latch within 15 cm at low speed.")
	do_work(1,"seat")
	seconds = start_tool()
	await take("torque",70,seconds*30/70,"Now secure the lower bolt","Release the driver in the green band.")
	do_work(2,"release_driver")
	check(f.s.ops.fit.bolts==2,"two fasteners")
	do_work(1,"test_joint")
	await take("probe",61,Yard.TEST_TIME*30/61,"Check the pressure seal","Keep the probe steady until the test passes.")
	skip(0.03)
	chapter("Build the pressure shell, ring by ring")
	await fit_hull()
	if failed: return
	board()
	slate.model = "ORBITAL HABITAT"
	await take("expand",93,2.9,"Bring the habitat online","The loft now holds four pallets.",Vector3(-1.14,0.27,12.4),0.55)
	check(f.s.expedition.trip.depot,"habitat deployed")


func lift_beam() -> void:
	chapter("Two people, one crossbeam")
	slate.module = "Team lift"
	slate.model = "84 KG   /   3.84 M"
	var b: Dictionary = f.s.ops.fit.beam
	both("approach")
	skip(6.5)
	await take("grips",71,1.0,"Take opposite ends","Fly to your handholds. Press G to grab.")
	both("grab")
	check(b.phase=="flight","Both crew holding")
	await take("cross",75,1.0,"Two packs move one beam","Opposite thrust turns it on the spot.",Vector3(0.36,0.12,10.4),-0.42)
	check(Yard.Walk.attitude(b.body).angle_to(Quaternion.IDENTITY)>0.34 and Yard.Walk.position(b.body).distance_to(Beam.Motion.RACK)<0.02,"Turn around mass centre")
	both("index_unit")
	await take("level",79,1.0,"Level the beam together","Both players tap Z for roll control.",Vector3(-0.06,0.12,10.4),-0.21)
	slate.model = "RCS   /   BOTH ↑"
	await take("raise",96,1.0,"Fire both packs together","Match thrust to keep the beam level.",Vector3(-0.27,0.12,10.0),-0.39)
	both("brake")
	slate.model = "RCS   /   BRAKING"
	await take("steady",50,1.0,"Brake before the catches","X slows each end separately.",Vector3(-0.66,0.12,10.0),-0.28)
	slate.model = "RCS   /   INWARD"
	await take("trim",32,1.0,"Nudge both ends inward","Use Q to close the last metre.",Vector3(-0.94,0.12,10.0),-0.22)
	both("brake")
	await take("pin",50,1.0,"Slow to 22 cm/s or less","Each player must catch their own end.",Vector3(-1.16,0.12,10.0),-0.06)
	check(Beam.can_pin(b,0) and Beam.can_pin(b,1),"Both catches in reach "+str(b.body))
	if failed: return
	do_work(2,"seat")
	both("index_unit")
	slate.model = "RIGHT   /   CAUGHT"
	await take("shoe",57,1.0,"The first catch is a pivot","The other astronaut can still steer.",Vector3(0.51,0.17,10.0),-0.49)
	check(not Beam.can_pin(b,0),"Free end off axis")
	await take("swing",65,1.0,"Swing the free end up","Brake with X, then press F to catch.",Vector3(0.02,0.17,10.0),-0.38)
	check(Beam.can_pin(b,0),"Crew corrected the last end")
	do_work(1,"seat")
	slate.model = "BOTH   /   CAUGHT"
	await take("clamps",44,0.76,"Both clamps pull tight","The crew lets go when the beam seats.",Vector3(-0.36,0.17,10.0),-0.31)
	check(b.phase=="bolts","Grips released")
	chapter("Torque both ends")
	both("approach")
	skip(7.5)
	both("drive")
	await take("drivers",73,Beam.TORQUE[0]/Beam.RATE*30/73,"Drive the two bolts","The left side needs less torque.")
	do_work(1,"release_driver")
	await take("locking",31,15.0/31.0,"Right side still turning","Release at 36 N·m.")
	do_work(2,"release_driver")
	check(f.s.ops.fit.verified,"beam secured")
	slate.model = "28 N·m   /   36 N·m"
	await take("secure",57,1.0,"Both fasteners secure","Return to the hatch to power up.",Vector3(0.39,0.1,10.7),0.33)


func power() -> void:
	chapter("Fit the power bus")
	slate.module = "Power truss"
	slate.model = "LARK XL   /   SECOND RACK"
	do_work(2,"transfer_pallet")
	await take("transfer",100,3.8,"A second pallet on this flight","Lark XL also brought a folding solar array.",Vector3(-2.87,0.28,12.4),0.42)
	align_crew()
	do_work(1,"index_unit")
	await take("twist",65,1.0,"Match the keyed socket","Roll the bus bar through 45°.")
	do_work(1,"pulse_in")
	skip(2.6)
	do_work(1,"seat")
	skip(start_tool())
	do_work(2,"release_driver")
	do_work(1,"test_joint")
	await take("power",65,1.0,"Check electrical continuity","Both bolts are seated. The bus is live.")
	await lift_beam()
	if failed: return
	board()
	slate.model = "POWER TRUSS   /   188 KG"
	await take("wings",156,1.77,"Unfold the solar wings","The next module needs this power.",Vector3(-0.89,0.23,27.0),0.35)
	check(f.s.expedition.trip.truss,"power truss deployed")


func pier(next: Dictionary) -> void:
	chapter("Build the cold pier on a later visit")
	await load_visit(next)
	daylight()
	do_work(2,"transfer_pallet")
	slate.module = "Ferry pier"
	slate.model = "RETURN VISIT   /   236 KG"
	await take("second",101,3.76,"A later crew returns","The habitat and solar array are still here.",Vector3(0.83,0.40,1.47),-0.42)
	align_crew()
	do_work(1,"index_unit")
	skip(2.1)
	do_work(1,"pulse_in")
	await take("pump",80,2.6*30/80,"Connect the coolant pump","Its 32 kg mass slows the rigger’s pack.")
	do_work(1,"seat")
	skip(start_tool())
	do_work(2,"release_driver")
	do_work(1,"test_joint")
	await take("coolant",68,0.99,"Verify coolant flow","The pier can now keep samples cold.")
	await fit_hull()
	if failed: return
	board()
	slate.model = "FERRY PIER"
	await take("pier",115,2.4,"Extend the ferry pier","Four cold lockers and folding radiators.",Vector3(-0.18,0.18,17.4),-0.40)
	check(f.s.expedition.trip.pier,"pier deployed")
	do_work(2,"transfer_pallet")
	slate.model = "MIXED SUPPLIES   /   108 KG"
	await take("store",106,3.6,"Store supplies in orbit","A ferry will take them down to Oru.",Vector3(2.45,0.4,11.6),0.38)


func relay(cache: Dictionary, courier: Dictionary) -> void:
	chapter("The next two crews")
	slate.module = "Surface ferry"
	await load_visit(cache)
	slate.model = "SAMPLE CASE   /   32 KG"
	await take("ice",108,1.15,"The ferry brings back a sample","Mint means the case is safely stored.",Vector3.ONE)
	check(f.s.expedition.trip.cached,"frozen case at Waystation")
	slate.module = "Sample courier"
	await load_visit(courier)
	slate.model = "ORBITER   /   NO LANDER"
	await take("collect",100,1.32,"A lighter ship collects it","No lunar landing needed this time.",Vector3(0.57,0.24,1.33),-0.46)
	check(f.s.ops.cases==1,"case on orbiter")
	do_work(1,"depart")
	slate.model = "WAYSTATION   /   ONLINE"
	await take("farewell",107,0.85,"Next stop, Ardin","The terminal stays in orbit for your crew.",Vector3(-0.63,0.22,1.14),-0.34)


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	# The same saved station is used across the visits. Capture docked
	# arrivals, then replay each construction from inside the cockpit.
	var flights := Crew.new()
	flights.resume_program()
	flights.recording = true
	var a := Cargo.plan("loft","truss")
	var b := Cargo.plan("pier","mixed")
	for p: Dictionary in [a,b]:
		for slot: Dictionary in p.slots: slot.route = "store"
	flights.fly("depot",a)
	check(not flights.failures,"first delivery")
	if failed: return
	var first: Dictionary = flights.moments.locked
	flights.moments = {}
	flights.fly("pier",b)
	check(not flights.failures,"second delivery")
	if failed: return
	var next: Dictionary = flights.moments.locked
	flights.moments = {}
	flights.fly("annex",Cargo.plan("shell","bench"))
	check(not flights.failures,"laboratory built")
	if failed: return
	var ferry := Cargo.plan("mixed","",1)
	ferry.slots[0].route = "fetch"
	ferry.cache = true
	flights.fly("ferry",ferry)
	check(not flights.failures,"surface ferry")
	if failed: return
	var cache: Dictionary = flights.moments.tunnel
	flights.moments = {}
	flights.fly("courier",{})
	check(not flights.failures and flights.host.outpost.freight.relayed==1,"sample recovered")
	if failed: return
	var courier: Dictionary = flights.moments.tunnel
	layout()
	await habitat(first)
	if failed: return
	await power()
	if failed: return
	await pier(next)
	if failed: return
	await relay(cache,courier)
	if failed: return
	await close_crew()
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	metadata()
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
