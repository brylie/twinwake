# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/duet.gd"
## Portrait cut of two networked players. Recorded programs supply the
## beginnings of visits. Once outside, both players work in the live sim.
## The instrument strips below are enlarged for a phone, using host data.
const Crew := preload("res://scripts/freight.gd").CameraPilot
const Yard := Pilot.Flight.Yard
const Cargo := Yard.Cargo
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
		if f.verified:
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
	file.store_line("title=Twinwake • Building Waystation")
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
	if failed: return
	var endpoint := host if who==1 else guest
	endpoint.send({"op":action})
	route()
	if who==2:
		# Flush the guest's command, even when both seats are advanced
		# in the same display frame.
		for _i in range(3):
			host.tick(0)
			guest.tick(0)
	check(endpoint.notice=="","Seat %d %s" % [who,action])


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
			if tag in ["brake","gloves","approach","key","twist","pulse","close","torque","hold"]:
				yaw = -1.14 if i==0 else -0.58
				scene.zoom = 1.05 if i==0 else 1.02
			scene.rotation_frame = Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-0.16)
		elif tag=="ice":
			if scene.view_mode!="lockers": scene.locker_camera(host.state.vessel)
			scene.zoom = 0.79+0.12*t
		else:
			scene.zoom = lens.z
			var local := Basis(Vector3.UP,lens.x+sweep*t)*Basis(Vector3.RIGHT,-lens.y)
			var walking: bool = "1" in host.state.suits
			scene.rotation_frame = local if walking or tag=="ocean" else scene.craft.basis*local
		view.present(STEP,false)
	slate.state = host.state
	slate.queue_redraw()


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


func habitat(first: Dictionary) -> void:
	await load_visit(first)
	# Coast together to the daylight side before opening the hatch.
	var solar := preload("res://game/model/solar.gd")
	for i in range(170):
		var sun := solar.star(f.s)
		var elevation := wrapf(atan2(sun.y,sun.x)-atan2(f.s.y,f.s.x),-PI,PI)
		if sun.visible>0.95 and elevation>0.49 and elevation<0.58: break
		pilot.host.advance(8)
	route()
	chapter("Dock at the Waystation core")
	slate.module = "Waystation"
	slate.model = "ORU   /   HARD DOCK"
	await take("core",82,1.0,"Building a lunar terminal","Two crew members share one ship.",Vector3(-1.22,0.19,1.54),0.46)
	do_work(2,"transfer_pallet")
	slate.model = "HABITAT   /   298 KG"
	await take("lift",123,1.32,"The arm holds the habitat","The crew will connect it on EVA.",Vector3(2.42,0.41,1.89),0.46)
	check(f.s.ops.fit.stage=="work","boom in position")
	chapter("Two independent thruster packs")
	slate.module = "Orbital habitat"
	crew_out()
	await take("depart",105,1.3,"Separate work sites","Each astronaut flies their own RCS pack.")
	await take("rack",96,1.0,"Find the handholds","The mechanic lines up on the upper bolt.")
	check(host.state.suits["1"].ready and host.state.suits["2"].ready,"both in position")
	do_work(1,"grab")
	await take("gloves",57,1.0,"Grip the 22 kg manifold","G takes the handles or lets go.")
	do_work(1,"approach")
	await take("transit",32,1.0,"A push sets it moving","The unit keeps its speed on release.")
	do_work(1,"grab")
	do_work(1,"brake")
	await take("loose",57,0.74,"A push sets it moving","The unit keeps its speed on release.")
	check(f.s.ops.fit.item=="loose","free drift")
	do_work(2,"recall")
	await take("reel",91,1.42,"A crewmate can recover it","T reels the part back to the rack.")
	skip(5)
	check(f.s.ops.fit.item=="rack","unit back on rack")
	do_work(1,"approach")
	skip(6)
	do_work(1,"grab")
	do_work(1,"approach")
	chapter("Flight and torque")
	var seconds := start_tool()
	await take("first",62,seconds*30/62,"Work in parallel","Carry the manifold as the driver tightens.")
	do_work(2,"release_driver")
	do_work(2,"approach")
	await take("brake",90,1.28,"Brake short of the socket","The upper bolt holds the frame steady.")
	check(f.s.ops.fit.bolts==1 and not f.eva.suits["1"].auto,"held at standoff")
	do_work(1,"pulse_in")
	await take("close",92,2.6*30/92,"One short pulse to close","Latch within 15 cm at low speed.")
	do_work(1,"seat")
	seconds = start_tool()
	await take("torque",82,seconds*30/82,"Now secure the lower bolt","Release the driver in the green band.")
	do_work(2,"release_driver")
	check(f.s.ops.fit.bolts==2,"two fasteners")
	do_work(1,"test_joint")
	await take("probe",83,0.80,"Check the pressure seal","Keep the probe steady until the test passes.")
	board()
	slate.model = "ORBITAL HABITAT"
	await take("expand",123,1.0,"Four berths for cargo","The crew boards before the hull unfolds.",Vector3(-1.14,0.27,1.72),0.35)
	check(f.s.expedition.trip.depot,"habitat deployed")


func power() -> void:
	chapter("Match a keyed connector")
	slate.module = "Power truss"
	slate.model = "LARK XL   /   SECOND RACK"
	do_work(2,"transfer_pallet")
	await take("transfer",94,1.74,"A second pallet on this flight","Lark XL also brought a folding solar array.",Vector3(-2.87,0.28,1.63),0.33)
	align_crew()
	await take("key",60,1.0,"The new socket is tilted","Roll the bus bar 45° to match.")
	do_work(1,"index_unit")
	await take("twist",57,0.95,"The new socket is tilted","Roll the bus bar 45° to match.")
	do_work(1,"pulse_in")
	await take("pulse",65,2.6*30/65,"Coast in on the new axis","The mechanic waits for the latch.")
	do_work(1,"seat")
	skip(start_tool())
	do_work(2,"release_driver")
	do_work(1,"test_joint")
	await take("power",65,1.0,"Check electrical continuity","Both bolts are seated. The bus is live.")
	board()
	slate.model = "POWER TRUSS   /   188 KG"
	await take("wings",129,0.93,"Unfold the solar wings","The next module needs this power.",Vector3(-0.60,0.18,1.46),0.42)
	check(f.s.expedition.trip.truss,"power truss deployed")


func pier(next: Dictionary) -> void:
	chapter("A return visit to the terminal")
	await load_visit(next)
	slate.module = "Ferry pier"
	slate.model = "RETURN VISIT   /   236 KG"
	await take("second",101,1.59,"A later crew returns","The habitat and solar array are still here.",Vector3(0.83,0.40,1.47),-0.42)
	align_crew()
	do_work(1,"index_unit")
	skip(2.1)
	do_work(1,"pulse_in")
	await take("pump",80,2.6*30/80,"Connect the coolant pump","Its 32 kg mass slows the rigger’s pack.")
	do_work(1,"seat")
	var seconds := start_tool()
	await take("hold",61,seconds*30/61,"A different torque setting","This fastener needs just 24 N·m.")
	do_work(2,"release_driver")
	do_work(1,"test_joint")
	await take("coolant",68,0.99,"Verify coolant flow","The pier can now keep samples cold.")
	board()
	slate.model = "FERRY PIER"
	await take("pier",115,1.0,"Extend the ferry pier","Four cold lockers and folding radiators.",Vector3(-0.18,0.18,1.47),-0.40)
	check(f.s.expedition.trip.pier,"pier deployed")
	do_work(2,"transfer_pallet")
	slate.model = "MIXED SUPPLIES   /   108 KG"
	await take("store",106,1.92,"Store supplies in orbit","A ferry will take them down to Oru.",Vector3(2.45,0.4,1.66),0.38)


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
	var next: Dictionary = flights.moments["rail-pier"]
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
