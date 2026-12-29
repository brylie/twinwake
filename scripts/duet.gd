# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Record two independent game views over loopback. The strip at the top
## identifies each seat for the film. Brief circles mark real HUD commands.
## Run with --fixed-fps 30 -s scripts/duet.gd -- OUTPUT [stills].
const Pilot := preload("res://tests/pilot.gd")
const ShipView := preload("res://game/ui/flight_view.gd")
const Effects := preload("res://game/ui/effects.gd")
const Link := Pilot.Link
const R := Pilot.Flight.Rendezvous
const Work := Pilot.Flight.Maintenance
const Touch := preload("res://game/ui/eva_tools.gd")
const STEP := 1.0/30.0
const WIDTH := 1280
const BAR := 76
var pilot := Pilot.new()
var host := Link.new()
var guest := Link.new()
var effects := Effects.new()
var soundtrack := preload("res://scripts/movie_audio.gd").new()
var screen := SubViewport.new()
var views: Array[ShipView] = []
var cards := []
var boxes: Array[Control] = []
var f: Pilot.Flight
var frame := 0
var folder := ""
var stills := false
var failed := false


class Seat extends ShipView:
	func render_size() -> Vector2i:
		return Vector2i(size)


class Caption extends Control:
	var tint := Color("58ead4")
	var role := ""
	var job := ""
	var point := Vector2.ZERO
	var pulse := 0.0
	var cursor := false

	func _process(dt: float) -> void:
		pulse = maxf(0,pulse-dt)
		queue_redraw()

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(0,0,WIDTH,BAR),Color("081324"))
		draw_rect(Rect2(0,0,WIDTH,4),tint)
		draw_circle(Vector2(33,41),7,tint,true,-1,true)
		draw_string(font,Vector2(57,50),role,HORIZONTAL_ALIGNMENT_LEFT,394,26,tint)
		draw_string(font,Vector2(428,50),job,HORIZONTAL_ALIGNMENT_RIGHT,818,26,Color("f3f6fb"))
		draw_rect(Rect2(WIDTH-1,4,2,1440),Color("273b52"))
		if pulse>0.0:
			draw_circle(point,5,Color(tint,pulse*2),true,-1,true)
			draw_arc(point,37-pulse*54,0,TAU,48,Color(tint,pulse*2),4.0,true)
		if cursor:
			var outline := PackedVector2Array([point+Vector2(4,4),point+Vector2(12,27),point+Vector2(17,17),point+Vector2(27,12)])
			draw_colored_polygon(outline,tint)
			outline.append(outline[0])
			draw_polyline(outline,Color("061525"),2.0,true)


func check(ok: bool, why: String) -> void:
	if not ok:
		if not failed:
			printerr("FAIL at frame ",frame," · ",why," · ",host.notice," / ",guest.notice)
		failed = true
		quit(1)


func _initialize() -> void:
	preload("res://tests/offscreen.gd").setup(self)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass an output folder after --")
		quit(1)
		return
	folder = args[0]
	stills = "stills" in args
	begin.call_deferred()


func layout() -> void:
	effects.enabled = not stills
	root.add_child(effects)
	soundtrack.listen(effects)
	screen.size = Vector2i(2*WIDTH,1440)
	screen.disable_3d = true
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(screen)
	for i in range(2):
		var box := Control.new()
		box.position = Vector2(i*WIDTH,BAR)
		box.size = Vector2(WIDTH,1440-BAR)
		box.clip_contents = true
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(box)
		boxes.append(box)
		var bar := Caption.new()
		bar.position.x = WIDTH*i
		bar.size = Vector2(WIDTH,1440)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i==0: bar.tint = Color("ffc362")
		screen.add_child(bar)
		cards.append(bar)
	var preview := TextureRect.new()
	preview.texture = screen.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = Vector2(1280,720)
	preview.position.y = 40
	root.add_child(preview)


func describe(left: String,right: String,a: String="PILOT",b: String="ENGINEER") -> void:
	cards[0].role = "01     "+a
	cards[1].role = "02     "+b
	cards[0].job = left
	cards[1].job = right


func connect_crew() -> void:
	soundtrack.cut()
	check(host.host(0,"127.0.0.1",pilot.folder),"Loopback host")
	host.authority = pilot.host
	f = pilot.f
	guest.join("127.0.0.1",host.server.get_local_port())
	for _i in range(15):
		guest.tick(0.0)
		host.tick(0.0)
		OS.delay_msec(2)
	check(guest.agreed,"Handshake")
	host.notice = ""
	guest.notice = ""
	for i in range(2):
		var seat := Seat.new()
		seat.link = guest if i==1 else host
		seat.effects = effects
		boxes[i].add_child(seat)
		views.append(seat)
	await settle(6)


func close_crew() -> void:
	for bar: Caption in cards:
		bar.cursor = false
		bar.pulse = 0.0
	for seat in views:
		seat.queue_free()
	views.clear()
	await process_frame
	guest.stop()
	host.stop()


func settle(count: int) -> void:
	for _i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw


func route() -> void:
	# Both endpoints share the render thread here. Publish the new
	# frame before polling either endpoint after a slow capture.
	host.sync()
	for _i in range(2):
		guest.tick(0.0)
		host.tick(0.0)
	guest.tick(0.0)
	for _i in range(12):
		if not guest.agreed or absf(guest.state.vessel.time-f.s.time)<0.00001: break
		OS.delay_msec(1)
		guest.tick(0)
	check(guest.agreed and absf(guest.state.vessel.time-f.s.time)<0.00001,"Synchronized state")


func press(seat: int, id: String) -> void:
	var player := views[seat-1]
	if id not in player.regions:
		check(false,"%s absent from seat %d controls %s" % [id,seat,str(player.regions.keys())])
		return
	var bar: Caption = cards[seat-1]
	bar.cursor = false
	bar.point = player.regions[id].get_center()+Vector2.DOWN*BAR
	bar.pulse = 0.46
	player.activate(id)
	route()


func save(name: String) -> void:
	if failed: return
	var photo := screen.get_texture().get_image()
	check(photo.get_size()==screen.size,"Paired recording size")
	if name!="":
		print(frame,"   ",name)
		check(photo.save_png(folder.path_join(name+".png"))==OK,"Save "+name)
	else:
		check(photo.save_jpg(folder.path_join("%05d.jpg" % frame),0.94)==OK,"Save frame")


func roll(count: int, speed: float=1.0) -> void:
	var left := count
	while left>0 and not failed:
		var stride := mini(4,left) if stills else 1
		pilot.host.advance(STEP*speed*stride)
		route()
		if failed: return
		await settle(1)
		if not stills:
			soundtrack.append(host.state)
			save("")
		frame += stride
		left -= stride


func mouse(seat: int, p: Vector2, edge: int=0) -> void:
	var view := views[seat-1]
	var caption: Caption = cards[seat-1]
	caption.point = p+Vector2.DOWN*BAR
	caption.cursor = true
	if edge==0:
		var event := InputEventMouseMotion.new()
		event.position = p
		view.tools.pointer_event(view,event)
		return
	var button := InputEventMouseButton.new()
	button.position = p
	button.pressed = edge==1
	button.button_index = MOUSE_BUTTON_LEFT
	var got_it := view.tools.pointer_event(view,button)
	if edge>0:
		caption.pulse = 0.42
		check(got_it,"Pick up "+str(p)+" from seat "+str(seat))
	route()


func grip(seat: int) -> Vector2:
	var view := views[seat-1]
	return Touch.hit_point(view,view.link.state.suits[str(seat)],view.s.work)


func click_piece(seat: int, action: String) -> void:
	var view := views[seat-1]
	check(Touch.action(view.link.state,seat)==action,"Ready for "+action)
	mouse(seat,grip(seat),1)
	check(view.tools.drag==action,"Engage "+action)
	mouse(seat,grip(seat),-1)
	cards[seat-1].cursor = false


func project(point: Vector3) -> Vector2:
	var view := views[1]
	return Touch.screen(view,Touch.plane(view,view.link.state.suits["2"],view.s.work)*point)


func gauge(w: Dictionary, dest: Vector2) -> Vector2:
	var rect := Touch.gauge(views[0],w.kind=="kite")
	return rect.get_center()+dest*rect.size*Vector2(0.5,-0.5)


func drag(seat: int, p: Vector2) -> void:
	# Losing desktop focus releases a real grip. A background recording can
	# pick it up again at its current position, just as a player would.
	if views[seat-1].tools.drag=="":
		var w: Dictionary = f.s.work
		mouse(seat,gauge(w,Vector2(w.position,w.lift)) if seat==1 else grip(seat),1)
	mouse(seat,p)


func walk(kite: bool) -> void:
	var job := "Position the cargo arm" if kite else "Control the solar wing"
	var tool := "Point the relay antenna" if kite else "Reach the outer hinge"
	describe(job,tool,"OPERATOR","TECHNICIAN")
	press(1,"guide:eva")
	await roll(16)
	press(2,"guide:eva")
	await roll(22)
	press(1,"guide:approach")
	await roll(28)
	press(2,"guide:approach")
	await roll(45)
	if not kite: save("different-paths")
	await roll(90,1.9)
	var w: Dictionary = f.s.work
	check(w.kind==("kite" if kite else "wing") and host.state.suits["1"].ready and guest.state.suits["2"].ready,"Occupied both stations")
	var label := "kite" if kite else "wing"
	describe("Isolate the circuit","Find the loose lead" if kite else "Inspect the bent wing","OPERATOR","TECHNICIAN")
	mouse(1,grip(1))
	mouse(2,grip(2))
	await roll(31)
	save(label+"-fault")
	click_piece(1,"reserve_power")
	await roll(11)
	click_piece(2,"inspect")
	await roll(19)
	describe("Aim for the teal target","Grip the plug with pliers" if kite else "Fit the portable crank","OPERATOR","TECHNICIAN")
	mouse(2,grip(2))
	await roll(14)
	click_piece(2,"fit_tool")
	await roll(19)
	check(w.fitted,"Hand tool in place")
	save(label+"-fitted")
	press(1,"work_lens")
	await roll(14)
	check(views[0].scene.view_mode=="work" and views[1].scene.view_mode!="work","The work camera is local")
	describe(job,"Pass the cable under its clip" if kite else "Wait for the spring to unload","OPERATOR","TECHNICIAN")
	mouse(1,gauge(w,Vector2.ZERO),1)
	if kite: mouse(2,grip(2),1)
	for j in range(98):
		drag(1,gauge(w,Work.goal(w)*smoothstep(0,37,j)))
		if kite and not w.routed:
			var p := Work.LOOSE.lerp(Work.CLIP,smoothstep(0,48,j))
			drag(2,project(Vector3(p.x,p.y,0.378)))
		elif kite and views[1].tools.drag!="":
			mouse(2,grip(2),-1)
			cards[1].cursor = false
		await roll(1)
		if j==32: save(label+"-motors")
		if Work.aligned(w) and (not kite or w.routed) and j>48: break
	mouse(1,gauge(w,Work.goal(w)),-1)
	await roll(16)
	check(Work.aligned(w),"Both mechanisms settled at "+str(Work.error(w)))
	press(1,"work_lens")
	await roll(12)
	mouse(1,grip(1))
	await roll(13)
	click_piece(1,"brace")
	await roll(10)
	describe("Hold the arm steady" if kite else "Follow the spring load","Seat the plug" if kite else "Turn the crank clockwise","OPERATOR","TECHNICIAN")
	mouse(2,grip(2),1)
	if not kite: mouse(1,gauge(w,Vector2(w.position,0)),1)
	for j in range(146):
		if kite:
			var from := Work.CLIP.lerp(Work.JACK,smoothstep(0.0,56.0,j))
			drag(2,project(Vector3(from.x,from.y,0.378)))
		else:
			drag(1,gauge(w,Work.goal(w)))
			drag(2,project(Touch.handle(minf(1.0,minf(w.stroke+0.113,j/81.0)))))
		await roll(1)
		if j==(25 if kite else 46): save(label+"-turn")
		if w.fastened: break
	check(w.fastened and not w.packed,"Manual connection "+str(w))
	if failed: return
	mouse(2,grip(2),-1)
	if not kite: mouse(1,gauge(w,Vector2.ZERO),-1)
	cards[0].cursor = false
	describe("Keep the circuit isolated","Stow the pliers" if kite else "Remove the crank","OPERATOR","TECHNICIAN")
	await roll(26)
	click_piece(2,"remove_tool")
	await roll(36)
	check(w.packed and not w.fitted,"Tool removed")
	save(label+"-clear")
	if kite:
		describe("Monitor received power","Aim the dish for peak signal","OPERATOR","TECHNICIAN")
		mouse(2,grip(2),1)
		for j in range(48):
			drag(2,project(Touch.aim_handle(w.bearing*smoothstep(0,43,j))))
			await roll(1)
		mouse(2,grip(2),-1)
		cards[1].cursor = false
		await roll(30)
		save("kite-aim")
		check(Work.aimed(w),"Peak signal")
	describe("Run a radio test" if kite else "Restore power","Check the repaired "+("antenna" if kite else "hinge"),"OPERATOR","TECHNICIAN")
	mouse(1,grip(1))
	await roll(19)
	click_piece(1,"restore_power")
	await roll(39)
	check(w.tested and f.eva.greeting<0,"Power test without reunion")
	save(label+"-tested")
	describe("Return to the pod","Stay outside and inspect the ship","OPERATOR","TECHNICIAN")
	press(1,"board")
	await roll(84,2.1)
	check(f.eva.suits.keys()==["2"] and f.eva.greeting<0,"No movement commanded on the other suit")
	check(not views[0].scene.walking and views[1].scene.walking,"Independent cameras")
	if kite:
		describe("Review the orbit from the pod","Inspect the repaired antenna","PILOT","TECHNICIAN")
		press(1,"map")
		await roll(74)
		check(views[0].mapping and not views[1].mapping,"Only the pilot opened the map")
		save("separate-views")
	else:
		await fly_free()


func fly_free() -> void:
	var suit: Dictionary = f.eva.suits["2"]
	var start := Pilot.Flight.Spacewalk.position(suit)
	describe("Watch the wing from the pod","Pulse away, then coast","PILOT","TECHNICIAN")
	views[0].scene.zoom = 1.28
	for tick in range(4):
		guest.send({"op":"move","x":0.41,"y":0.22,"z":0.86})
		await roll(4)
	guest.send({"op":"move","x":0.0,"y":0.0,"z":0.0})
	await roll(31)
	save("free-drift")
	press(2,"brake")
	await roll(18)
	check(Pilot.Flight.Spacewalk.position(suit).distance_to(start)>1.24,"Independent flight")
	describe("Check the hull","Fire the suit jets for a full turn","PILOT","TECHNICIAN")
	var initial := Pilot.Flight.Spacewalk.attitude(suit)
	var arc := 0.0
	for tick in range(31):
		guest.send({"op":"spin","x":0.0,"y":1.0,"z":0.30})
		await roll(4)
		arc = maxf(arc,initial.angle_to(Pilot.Flight.Spacewalk.attitude(suit)))
		if tick==16: save("free-turn")
	guest.send({"op":"spin","x":0.0,"y":0.0,"z":0.0})
	await roll(21)
	check(arc>2.91 and initial.angle_to(Pilot.Flight.Spacewalk.attitude(suit))<0.24,"Completed the turn")
	check(Pilot.Flight.Spacewalk.angular(suit).is_zero_approx(),"Pack counterfires to stop")
	save("free-hold")


func wing() -> void:
	pilot.launch("eva")
	pilot.act("power")
	pilot.host.advance(2.6)
	await connect_crew()
	await walk(false)
	await close_crew()


func entry() -> void:
	pilot.launch("orbit")
	await connect_crew()
	describe("Turn retrograde with RCS","Find a return path")
	press(2,"guide:entry_lab")
	await roll(27)
	press(1,"guide:retrograde")
	await roll(15)
	press(2,"trial:5")
	await roll(46)
	save("entry-faster")
	for _j in range(5):
		press(2,"trial:-5")
		await roll(17)
	await roll(17)
	save("entry-slower")
	describe("Check and arm the burn","Send a 20 m/s retrograde plan")
	press(2,"guide:deorbit")
	await roll(52)
	press(1,"guide:arm")
	await roll(47)
	check(f.s.plan.armed and absf(f.s.plan.dv-20.0)<0.01,"Confirmed the selected burn")
	await close_crew()


func intercept(id: String) -> void:
	pilot.launch(id)
	pilot.power()
	pilot.act("rendezvous",{"target":"kite" if id=="service" else "harbor"})
	pilot.go_plan()
	pilot.go_plan()
	pilot.host.advance(5.5)


func supply() -> void:
	intercept("supply")
	await connect_crew()
	describe("Close the gap to Harbor","Line up both port axes")
	var o: Dictionary = f.s.ops
	await roll(21)
	press(2,"port_lens")
	press(1,"guide:close_target")
	await roll(18)
	press(2,"slide_out")
	await roll(45,5.25)
	press(2,"slide_right")
	await roll(22,4)
	save("harbor-drift")
	describe("Set the approach rate","Brake inside the teal ring")
	press(1,"faster")
	await roll(46,5.0)
	await roll(27)
	save("harbor-brake")
	check(R.stopping_point(o).length()<R.TOLERANCE,"Brake in the green ring")
	press(2,"stop_slide")
	await roll(52,2.4)
	await roll(65,5.5)
	save("harbor-hold")
	describe("Creep in from 9 m","Check the alignment")
	check(o.state=="ready" and R.aligned(o),"Inner hold")
	press(1,"guide:final")
	await roll(86,4.0)
	save("harbor-slow")
	press(1,"slower")
	await roll(46,4.1)
	press(1,"slower")
	await roll(33,5.0)
	save("harbor-axis")
	describe("Coast in at 0.10 m/s","Wait for soft capture")
	for i in range(440):
		if o.state=="capture": break
		await roll(1,4.0 if o.gap>0.55 else (2.0 if o.gap>0.34 else 1.0))
	check(o.state=="capture","Contact at "+str(o.gap)+" in "+o.state)
	if failed: return
	await roll(32)
	save("harbor-contact")
	press(2,"guide:dock")
	describe("Hold steady at Harbor","Pull in the capture ring")
	await roll(28)
	save("harbor-lock")
	await roll(44)
	check(o.state=="docked","Clamps locked")
	describe("Watch the delivery","Unload 210 kg of supplies")
	views[0].scene.orbit_drag(Vector2(-36,27))
	press(2,"guide:open_bay")
	await roll(61)
	press(2,"guide:unload")
	await roll(77)
	save("harbor-arm")
	await roll(72)
	save("harbor-handoff")
	await roll(69)
	check(o.delivered,"Delivered")
	await close_crew()


func service() -> void:
	intercept("service")
	pilot.act("close")
	pilot.host.advance(42)
	pilot.act("final")
	pilot.host.advance(24)
	await connect_crew()
	describe("Hold position alongside Kite","Open the bay and reach for the rail")
	views[0].scene.orbit_drag(Vector2(100,33))
	views[0].scene.zoom = 0.78
	await roll(25)
	press(2,"guide:open_bay")
	await roll(63)
	press(2,"guide:grapple")
	await roll(86)
	save("kite-reach")
	await roll(129)
	check(f.s.ops.state=="grappled","Kite berthed")
	await walk(true)
	await close_crew()


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	pilot.certify()
	check(pilot.failures==0,"Prerequisites")
	if failed: return
	layout()
	await wing()
	if failed: return
	await entry()
	if failed: return
	await supply()
	if failed: return
	await service()
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	check(pilot.failures==0,"All scripted flight commands")
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
