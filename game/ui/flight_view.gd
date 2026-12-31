# SPDX-License-Identifier: Apache-2.0
extends "res://game/ui/surface.gd"
## The 3D viewport owns the entire window. All flight UI is local to this seat.
const Flight := preload("res://game/model/flight.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Solar := preload("res://game/model/solar.gd")
const Chart := preload("res://game/ui/orbital_chart.gd")
const Atlas := preload("res://game/ui/surface_atlas.gd")
const LandingChart := preload("res://game/ui/landing_chart.gd")
const Space := preload("res://game/world/space.gd")
const Spacewalk := preload("res://game/model/spacewalk.gd")
const Guidance := preload("res://game/ui/guidance.gd")
const Program := Flight.Program
const Coach := Guidance.Coach
const Worksite := Guidance.Worksite
const Yard := Flight.Yard
const YardHUD := Guidance.YardHUD
const FieldHUD := preload("res://game/ui/field_hud.gd")
var field := FieldHUD.new()
const MissionPanel := preload("res://game/ui/mission_panel.gd")
const BurnTrial := preload("res://game/ui/burn_trial.gd")
const GLASS := Color("061225d6")
const INK := Color("08172af9")
const TILE := Color("10253edb")
const RIM := Color("a6c9e943")
const SHORTCUTS := {KEY_L: "log", KEY_P:"tasks", KEY_O:"ops", KEY_M: "map", KEY_I: "instruments", KEY_N: "science", KEY_G: "atlas",
	KEY_V: "eva", KEY_F6: "lightning", KEY_F7: "shake", KEY_J: "sun", KEY_B: "surface", KEY_C: "center",
	KEY_T: "system", KEY_1: "warp:1", KEY_2: "warp:10", KEY_3: "warp:50", KEY_4: "warp:200"}
const FLIGHT_KEYS := {KEY_W: "more", KEY_S: "less", KEY_Z: "full", KEY_X: "cut", KEY_SPACE: "stage",
	KEY_A: "pitch-", KEY_D: "pitch+", KEY_Q: "heading-", KEY_E: "heading+"}

static var flashes_enabled := true
static var shake_enabled := true
var scene := Space.new()
var chart := Chart.new()
var atlas := Atlas.new()
var landing_chart := LandingChart.new()
var lessons := MissionPanel.new()
var tools := Worksite.Tools.new()
var yard := YardHUD.new()
var mapping := false
var plan_map := false
var drawer := ""
var clean := false
var log_offset := 0
var dragging := 0
var pilot := false
var confirm := ""
var confirm_at := 0.0
var s := {}
var a := {}
var progress := 0
var outside := false
var any_outside := false
var jets := preload("res://game/ui/eva_controls.gd").new()
var suit_seat := 0
var captured_pointer := false
var glance := Vector2.ZERO
var ui_rects: Array[Rect2] = []
var last_mode := ""
var wanted_watch := ""
var watch_requested := 0.0
var previous := {}
var latest := {}
var received := 0.0


func _ready() -> void:
	super()
	add_child(scene)
	scene.start(render_size())
	scene.local_seat = str(link.seat)
	scene.weather = flashes_enabled
	scene.shake = shake_enabled
	chart.show_behind_parent = true
	chart.visible = false
	add_child(chart)
	chart.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas.visible = false
	add_child(atlas)


func render_size() -> Vector2i:
	# Limit pixel cost on Retina and ultrawide monitors without changing FOV
	# or letterboxing. Text is still rasterized at native window resolution.
	var pixels := Vector2(get_window().size)
	var factor := minf(1.0, sqrt(1920.0 * 1080.0 / maxf(1, pixels.x * pixels.y)))
	return Vector2i((pixels * factor).round()).max(Vector2i(2, 2))


func _process(delta: float) -> void:
	# A minimized window can still report focus on macOS. Leave the
	# pointer free and stop sampling controls until it is visible again.
	var window := get_window()
	present(delta,window.mode!=Window.MODE_MINIMIZED and window.has_focus())


func present(delta: float, focused: bool) -> void:
	super._process(delta)
	if is_instance_valid(tools.selection): tools.selection.visible = false
	if not link.state.has("vessel"):
		release_pointer()
		suit_seat = 0
		jets.reset()
		return
	s = link.state.vessel
	if wanted_watch != "":
		if link.state.watch.get("kind") == wanted_watch:
			show_map(false)
			scene.track_watch(wanted_watch)
			wanted_watch = ""
		elif clock - watch_requested > 3.0:
			wanted_watch = ""
	a = Orbit.metrics(s)
	chart.trace.observe(link.state)
	progress = Objectives.completed(link.state.events)
	outside = str(link.seat) in link.state.suits
	any_outside = not link.state.suits.is_empty()
	var wearer := link.seat if outside else 0
	if wearer!=suit_seat:
		release_pointer()
		jets.reset()
		suit_seat = wearer
		if outside and focused: mouse_flight()
	if jets.mouse_flight and (not focused or not can_aim() or scene.view_mode!="horizon"):
		release_pointer()
	if drawer=="landing" and (not LandingChart.available(s) or any_outside): toggle_drawer("")
	if drawer=="yard_help" and not Yard.docked(s.ops): toggle_drawer("")
	pilot = link.state.pilot == link.seat and not s.impacted and not any_outside and s.recovery.phase != "splash"
	if clock - confirm_at > 4:
		confirm = ""
	if mapping and (outside or (plan_map and (s.mode == "burn" or (last_mode == "burn" and s.mode != last_mode)))):
		show_map(false)
	if FieldHUD.visible(s):
		if mapping or atlas.visible: show_map(false)
		if drawer not in ["","menu","tasks"]: toggle_drawer("")
		field.read_controls(self,focused)
	if atlas.visible and s.mode != last_mode and s.mode in ["spool", "burn"]:
		show_map(false)
	last_mode = s.mode
	if atlas.visible:
		atlas.update_chart(self,link.state)
		return
	if mapping:
		var can_try: bool = s.training.id!="orbit" or not any_outside
		chart.set_ship(s,can_try and link.state.rate==1 and s.stage+1==link.state.stages.size() and s.time>=s.cool_until and Flight.Planner.can_try(s))
	else:
		var pixels := render_size()
		if scene.size != pixels:
			scene.size = pixels
		var amount := int(Input.is_key_pressed(KEY_BRACKETRIGHT)) - int(Input.is_key_pressed(KEY_BRACKETLEFT))
		if amount != 0 and focused and drawer=="" and not jets.mouse_flight:
			scene.roll(amount * delta * 1.6)
		jets.sample(self,focused)
		scene.mouse_flight = jets.mouse_flight
		scene.visor_aim = jets.bearing if jets.aiming else null
		if not jets.glancing:
			glance *= exp(-delta*17.0)
			if glance.length()<0.001: glance = Vector2.ZERO
		scene.glance = glance
		scene.update_world(render_snapshot(), clock)
	if not Yard.docked(s.ops): tools.advance(self,delta,focused)


func render_snapshot() -> Dictionary:
	# Snapshot presentation trails the host by at most one network interval.
	# Never interpolate across discontinuities or feed display values back
	# into commands, trajectories, readings or the shared event clock.
	if not is_same(s, latest):
		previous = latest
		latest = s
		received = clock
	if previous.is_empty() or s.impacted or previous.body != s.body or previous.mode != s.mode or previous.stage != s.stage or previous.recovery.phase != s.recovery.phase:
		return link.state
	var elapsed: float = s.time - previous.time
	var t := clampf((clock-received) * 20.0, 0.0, 1.0)
	if elapsed <= 0.0 or elapsed > 12.0 or t == 1.0:
		return link.state
	var draw_state := link.state.duplicate()
	var shown := s.duplicate()
	if elapsed > 0.12 and link.state.rate > 1 and (s.mode == "manual" or s.ascent == "coast") and s.throttle == 0.0 and previous.throttle == 0.0 and (s.body != Orbit.HOME or a.alt > Orbit.AIR):
		shown.merge(Orbit.after(previous, elapsed*t), true)
	elif elapsed <= 0.12:
		for k: String in ["x","y","z","vx","vy","vz","time"]:
			shown[k] = lerpf(previous[k],s[k],t)
	else:
		return link.state
	shown.pitch = lerp_angle(previous.pitch,s.pitch,t)
	shown.heading = lerp_angle(previous.heading,s.heading,t)
	# Subtract the ship and the spent stage at the same instant, including
	# when a remote seat is drawing between two 20 Hz snapshots.
	if "detached" in link.state:
		draw_state.detached = link.state.detached.duplicate(true)
		for p: Dictionary in draw_state.detached.values():
			p.at = shown.time
			if p.impact<0:
				for k: String in ["x","y","z"]:
					p[k] -= p["v"+k]*(s.time-shown.time)
	var beam: Dictionary = s.ops.get("fit",{}).get("beam",{})
	var prior: Dictionary = previous.ops.get("fit",{}).get("beam",{})
	if not beam.is_empty() and prior.get("phase")==beam.phase and beam.phase in ["flight","reel","lock"]:
		# Interpolate just the rigid member. Derive both pairs of hands
		# from that single transform even when looking through the guest.
		shown.ops = s.ops.duplicate()
		shown.ops.fit = s.ops.fit.duplicate()
		shown.ops.fit.beam = beam.duplicate(true)
		var body: Dictionary = shown.ops.fit.beam.body
		var point := Spacewalk.position(prior.body).lerp(Spacewalk.position(body),t)
		var turn := Spacewalk.attitude(prior.body).slerp(Spacewalk.attitude(body),t)
		Yard.Beam.Motion.write(body,point,turn,Spacewalk.velocity(body),Spacewalk.angular(body))
		draw_state.suits = link.state.suits.duplicate(true)
		for suit: Dictionary in draw_state.suits.values():
			if suit.coupled: Yard.Beam.pose(suit,body)
	if Flight.Expedition.active(previous) and Flight.Expedition.active(s):
		shown.expedition = s.expedition.duplicate()
		shown.expedition.walkers = s.expedition.walkers.duplicate(true)
		for who: String in shown.expedition.walkers:
			if who not in previous.expedition.walkers: continue
			var w: Dictionary = shown.expedition.walkers[who]
			var before: Dictionary = previous.expedition.walkers[who]
			if Flight.Expedition.Walk.position(w).distance_to(Flight.Expedition.Walk.position(before))>1.5: continue
			for k: String in ["x","z","h","metres","vx","vz"]: w[k] = lerpf(before[k],w[k],t)
			w.yaw = lerp_angle(before.yaw,w.yaw,t)
			if w.grounded==before.grounded:
				w.vertical = lerpf(before.vertical,w.vertical,t)
				w.stance = lerpf(before.stance,w.stance,t)
			if w.tool==before.tool and w.age>=before.age: w.age = lerpf(before.age,w.age,t)
		var r: Dictionary = s.expedition.rover.duplicate()
		var old: Dictionary = previous.expedition.rover
		if FieldHUD.Rover.position(r).distance_to(FieldHUD.Rover.position(old))<3:
			for k: String in ["x","z","h","pitch","roll","spring","steer","depth"]:
				r[k] = lerpf(old[k],r[k],t)
			if old.unload>0 and r.unload>0: r.unload = lerpf(old.unload,r.unload,t)
			if old.hopper<r.hopper: r.hopper = lerpf(old.hopper,r.hopper,t)
			for k: String in ["yaw","spin","angle"]: r[k] = lerp_angle(old[k],r[k],t)
			shown.expedition.rover = r
	draw_state.vessel = shown
	return draw_state


func over_ui(pos: Vector2) -> bool:
	for rect: Rect2 in ui_rects:
		if rect.has_point(pos):
			return true
	return hit(pos) != ""


func magnify(factor: float, pointer: Vector2=get_local_mouse_position()) -> void:
	if atlas.visible:
		atlas.magnify(factor,pointer)
	elif mapping:
		chart.magnify(factor,pointer)
	else:
		scene.magnify(factor)


func can_aim() -> bool:
	if not outside or drawer!="" or mapping or atlas.visible or yard.driving or tools.drag!="": return false
	return Space.free_pack(s,link.state.get("suits",{}).get(str(link.seat),{}))


func mouse_flight() -> void:
	if not can_aim() or jets.mouse_flight: return
	# A player may exit while orbiting the ship or looking at the sun.
	if scene.view_mode!="horizon": scene.center_suit()
	dragging = 0
	pressed_id = ""
	focus_id = ""
	jets.clear_aim()
	jets.mouse_flight = true
	if get_window().has_focus() and get_window().mode!=Window.MODE_MINIMIZED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		captured_pointer = true


func release_pointer() -> void:
	if captured_pointer:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		captured_pointer = false
	if not jets.mouse_flight: return
	jets.mouse_flight = false
	jets.glancing = false
	jets.clear_aim()
	glance = Vector2.ZERO


func _exit_tree() -> void:
	release_pointer()


func _input(event: InputEvent) -> void:
	if outside and event is InputEventKey: jets.key(event)
	if not jets.mouse_flight: return
	if event is InputEventKey and event.keycode==KEY_TAB and event.pressed:
		release_pointer()
	elif event is InputEventMouseMotion:
		if jets.glancing:
			# Orbit about suit up. A rolled astronaut has a different up
			# from the planet, so changing cameras must not flip the view.
			glance -= event.relative*0.0065
			glance.x = wrapf(glance.x,-PI,PI)
			glance.y = clampf(glance.y,-1.55,1.55)
		else:
			jets.steer(event.relative)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			jets.glancing = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
			scene.magnify(pow(1.12,direction*maxf(0.2,event.factor)))
	else:
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if drawer=="landing":
		if landing_chart.pointer(self,event): accept_event()
		else: super(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and outside and Yard.docked(s.ops):
		var id := hit(event.position)
		if not event.pressed and yard.driving:
			yard.finish(self)
			pressed_id = ""
			accept_event()
			return
		if event.pressed and (id=="guide:drive" or (id=="yard:target" and YardHUD.advise(link.state,link.seat).action=="drive")):
			pressed_id = id
			yard.start(self)
			accept_event()
			return
	if field.board.showing:
		if field.board.pointer(self,event): accept_event()
		else: super(event)
		return
	if outside and not Yard.docked(s.ops) and not clean and drawer=="" and not atlas.visible and dragging==0 and pressed_id=="":
		if tools.pointer_event(self,event):
			accept_event()
			return
	if atlas.visible and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and atlas.get_rect().has_point(event.position):
			atlas.press_point = event.position
			dragging = MOUSE_BUTTON_LEFT
			atlas.panning = false
			return
		if not event.pressed and dragging != 0:
			if not atlas.panning and atlas.get_rect().has_point(event.position):
				atlas.select_point(self,event.position)
			atlas.panning = false
			dragging = 0
			return
	if event is InputEventMouseButton:
		if not event.pressed and event.button_index == dragging:
			dragging = 0
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			if drawer == "log" and over_ui(event.position):
				scroll_log(direction)
			elif not over_ui(event.position):
				magnify(pow(1.12, direction * maxf(event.factor, 0.2)),event.position)
			return
		if event.pressed and not over_ui(event.position):
			if drawer != "":
				toggle_drawer(drawer)
				return
			dragging = event.button_index
	elif event is InputEventPanGesture:
		if mapping:
			chart.drag(-event.delta*14.0,event.shift_pressed)
		else:
			magnify(exp(-event.delta.y * 0.08),event.position)
		return
	elif event is InputEventMagnifyGesture:
		magnify(event.factor,event.position)
		return
	elif event is InputEventMouseMotion and dragging:
		if atlas.visible:
			if atlas.panning or atlas.press_point.distance_to(event.position) > 4:
				atlas.panning = true
				atlas.drag(event.relative)
		elif mapping:
			chart.drag(event.relative,dragging==MOUSE_BUTTON_RIGHT or event.shift_pressed)
		elif outside and dragging==MOUSE_BUTTON_LEFT and scene.view_mode not in ["joint","work"] and not link.state.get("suits",{}).get(str(link.seat),{}).get("coupled",false):
			# Tools get first refusal above. Dragging open space turns
			# the wearer. Right-drag only orbits this player's camera.
			if scene.view_mode!="horizon": scene.center_suit()
			jets.steer(event.relative)
		elif event.alt_pressed and not outside and not scene.driving:
			scene.free_drag(event.relative)
		else:
			scene.orbit_drag(event.relative)
	super(event)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode in [KEY_F,KEY_ENTER] and not event.pressed and yard.driving:
		yard.finish(self)
		get_viewport().set_input_as_handled()
		return
	super(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if jets: release_pointer()
		pressed_id = ""
		dragging = 0
		atlas.panning = false
		if jets and link: jets.sample(self,false)
		if tools and link: tools.stop(self)
		if yard and link: yard.finish(self)


func _draw() -> void:
	if s.is_empty() or not link.state.has("vessel"):
		return
	begin(false)
	ui_rects.clear()
	if atlas.visible:
		atlas.draw_overlay(self,link.state)
		shared_time()
		message()
		return
	if not mapping:
		draw_texture_rect(scene.get_texture(), Rect2(Vector2.ZERO, size), false)
	if clean:
		return
	if drawer=="landing":
		landing_chart.draw(self)
		message()
		return
	if FieldHUD.visible(s):
		field.draw(self)
		if drawer=="menu": menu()
		if drawer=="tasks": lessons.task_list(self,link.state)
		message()
		return
	status()
	nav()
	if outside:
		pack()
		if Yard.docked(s.ops): YardHUD.overlay(self)
		else: Worksite.overlay(self,link.state,link.seat)
	else:
		var docking := Flight.Rendezvous.controls(s)
		if drawer=="" and not mapping and Yard.docked(s.ops):
			station_status()
		elif drawer=="" and not mapping and Coach.Docking.visible(docking):
			Coach.Docking.draw_panel(self,docking)
		else:
			shared_time()
	guidance()
	if mapping:
		map_key()
		if drawer=="" and not chart.system and chart.trial_allowed:
			BurnTrial.draw_panel(self)
	match drawer:
		"yard_help": YardHUD.guide(self)
		"tasks": lessons.task_list(self,link.state)
		"ops": lessons.controls(self,link.state,pilot)
		"menu": menu()
		"instruments": instruments()
		"science": science()
		"log": flight_log()
	message()


func plate(rect: Rect2, color: Color = GLASS) -> void:
	ui_rects.append(rect)
	box(rect, color, 10, RIM)


static func stamp(t: float) -> String:
	return "%02d:%02d:%02d" % [floori(t / 3600), floori(t / 60) % 60, floori(t) % 60]


func metric(x: float, y: float, width: float, title: String, value: String, color: Color = PAPER) -> void:
	label(x, y, title, 14, MUTED)
	label(x, y, value, 14, color, true, width, HORIZONTAL_ALIGNMENT_RIGHT)


func status() -> void:
	var r := Rect2(16, 16, 325, 66)
	plate(r)
	hot("instruments", r, "I   ·   Open telemetry and controls")
	label(30, 40, s.body, 16, SKY, true)
	label(102, 40, "T+ " + stamp(s.time), 14, PAPER, true)
	var current: Dictionary = link.state.stages[s.stage]
	var value: String = "%d%% fuel" % roundi(100.0 * s.fuel[s.stage] / current.fuel)
	if Recovery.capsule(s):
		value = "%.1f kg shield" % s.recovery.ablator if s.recovery.shield else "Chute pod"
	elif not s.lander.is_empty():
		value = "%.0f kg fuel" % s.lander.fuel
	label(214, 40, value, 13, SEA, true, 113, HORIZONTAL_ALIGNMENT_RIGHT)
	var altitude := "%.0f m" % maxf(0, a.alt) if a.alt < 1000 else "%.2f km" % (a.alt / 1000.0)
	label(30, 66, altitude, 17, PAPER, true)
	label(155, 66, "%.1f m/s" % a.speed, 16, PAPER, true)
	label(278, 65, "Info  I", 13, MUTED, true, 49, HORIZONTAL_ALIGNMENT_RIGHT)
	if not Recovery.capsule(s):
		var thrust := "Thrust  %d%%" % roundi(s.throttle * 100.0)
		if Flight.Attitude.turning(s) and s.mode != "ascent":
			thrust = "RCS  %.0f°" % rad_to_deg(Flight.Attitude.error(s))
		if s.throttle > 0.0 or Flight.Attitude.turning(s):
			plate(Rect2(16, 89, 217, 30))
			label(29,109,Assembly.motor(current).name if s.lander.is_empty() else "Lander",13,MUTED,true)
			label(109, 109, thrust, 13, GOLD, true, 111, HORIZONTAL_ALIGNMENT_RIGHT)
	if "assembly_lab" in s.expedition:
		button("yard_help",Rect2(350,16,146,34),"EVA guide    P",SEA if drawer=="yard_help" else TILE,true,14,"How to build together. L opens the event log.")
	elif link.state.assignment!="":
		var count: int = Program.steps(s).size()
		var done := count-Program.remaining(s,link.state.events).size()
		button("tasks",Rect2(350,16,146,34),"Tasks   %d / %d    P" % [done,count],SEA if drawer=="tasks" else TILE,true,14,"Checklist, explanations and a prediction. L opens the event log.")
	else:
		button("log", Rect2(350, 16, 132, 34), "Log   %d / %d    L" % [progress, Objectives.STEPS.size()], SEA if drawer == "log" else TILE, true, 14, "Milestones and timestamped flight events")
	if link.state.crew.size() > 1:
		var role := "You pilot" if link.seat==link.state.pilot else ("Engineer" if Program.split_roles(s,link.state.crew.size()) else "Crewmate pilots")
		var tip_text := "Use the menu to pass controls and exchange flight roles."
		if outside and Yard.docked(s.ops):
			var place: String = link.state.suits[str(link.seat)].station
			if place in ["beam","beam_bolt","install"]:
				role = "Left crew" if link.seat==1 else "Right crew"
				tip_text = "Each suit works its own end. R shows both ends."
			else:
				role = {"rig":"Rigger","bolt":"Mechanic","inspect":"Free EVA"}[place]
				tip_text = "Switch jobs with B when your hands are free."
		elif outside:
			role = "Operator" if s.work.operator==link.seat else "Technician"
			if s.panel=="fixed": role = "Free EVA"
			tip_text = "Spacewalk jobs stay with the same suit until the repair is done."
		button("crew", Rect2(350, 56, 146, 27), role, TILE, true, 13, tip_text)


func nav() -> void:
	var x := size.x - 16
	if Yard.docked(s.ops) and not "assembly_lab" in s.expedition and ("fit" in s.ops or outside):
		button("yard_help",Rect2(x-274,57,120,33),"EVA guide   H",SEA if drawer=="yard_help" else TILE,true,14)
	button("menu", Rect2(x - 100, 16, 100, 34), "Menu  Esc", SEA if drawer == "menu" else TILE, true, 14, "Camera, display, sound, crew, saves and hangar")
	if outside and Yard.docked(s.ops):
		button("yard_lens",Rect2(x-209,16,101,34),"Suit    R" if scene.view_mode=="joint" else "Joint    R",SEA if scene.view_mode=="joint" else TILE,"fit" in s.ops,14,"Look directly at the service frame without moving your suit.")
	elif outside and scene.can_watch_work(link.state):
		var remote := scene.view_mode=="work"
		var job: String = {"wing":"Wing","kite":"Arm","panel":"Latch"}[s.work.kind]
		button("work_lens",Rect2(x-209,16,101,34),"Suit   R" if remote else job+" cam  R",SEA if remote else TILE,true,14,
			"Return to your suit." if remote else "See the load move. You can steer from the gauge in either view.")
	else:
		button("map", Rect2(x - 209, 16, 101, 34), "Ship  M" if mapping else "Map  M", SEA if mapping else TILE, not outside, 14, "Board to open the orbital map." if outside else "M orbital map   ·   T star system")
	button("science", Rect2(x - 323, 16, 106, 34), "Science  N", SEA if drawer == "science" else TILE, true, 14, "Instruments and stored observations")
	if not Recovery.capsule(s) and not s.impacted:
		var available: bool = link.state.eva_reason == ""
		var accent := SEA if s.panel in ["loose","inspected"] and available else TILE
		var hint: String = link.state.eva_reason if not available else "Fly outside with your thruster pack. Both crew can join."
		button("board" if outside else "eva", Rect2(x - 428, 16, 97, 34), "Board  V" if outside else "EVA  V", accent, outside or available, 14, hint)
		if not any_outside and s.mode=="manual":
			button("ops",Rect2(x-428,57,127,33),"Operations  O",SEA if drawer=="ops" else TILE,true,14,"Cargo, radio, station visits, landing and deorbit")
			if LandingChart.available(s):
				button("landing",Rect2(x-293,57,126,33),"Landing   G",SEA if not s.get("oru",{}).get("target",{}).is_empty() else TILE,true,14,"Choose where to land or review a previous touchdown.")
	if outside:
		var coupled: bool = link.state.suits[str(link.seat)].get("coupled",false)
		if not coupled:
			button("face_ship",Rect2(x-428,57,127,33),"Face ship   Y",TILE,true,14,"Turn toward the capsule with RCS. Your velocity is unchanged.")
	elif not mapping and scene.view_mode in ["sun", "surface", "storm"]:
		button("center", Rect2(x - 179, 58, 179, 30), "Return to ship   C", TILE, true, 13)
	elif not mapping and s.mode == "pad":
		plate(Rect2(x - 307, 58, 307, 31))
		label(x - 293, 79, "Drag to orbit   ·   Scroll to zoom   ·   F2 hides UI", 13, PAPER)


func owns_systems() -> bool:
	if Program.split_roles(s,link.state.crew.size()):
		return link.seat!=link.state.pilot
	return pilot


func allowed_action(op: String) -> bool:
	if op in Flight.Expedition.ENGINEER:
		return FieldHUD.systems(self) and not outside
	if op in Program.SYSTEMS and Program.split_roles(s,link.state.crew.size()):
		return owns_systems() and not outside
	return pilot or op in Coach.SHARED or op in Program.SLIDE or outside


func guidance() -> void:
	var guide := Guidance.suggest(link.state, link.seat)
	var op: String = guide.action
	if op=="entry_lab" and mapping and chart.previewing():
		op = ""
		guide.detail = "Prograde adds speed. Retrograde slows the ship and lowers the far side."
	var active := allowed_action(op)
	var has_action := not op.is_empty()
	var detail: String = guide.detail
	if link.state.assignment!="" and not lessons.hints and op!="debrief" and not Yard.docked(s.ops):
		detail = "P   ·   Open the checklist for a hint"
	var width := maxf(330.0, maxf(heavy.get_string_size(guide.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)) + 33.0
	var choice := 151.0 if op=="rejoin" and pilot else 0.0
	width = minf(width, size.x - 562.0 - choice)
	var y := size.y - 88
	if s.training.id in Program.SUBORBITAL+["orbit"] and s.mode=="manual" and s.throttle>0 and not s.impacted and not s.training.insert and not Assembly.solid(link.state.stages[s.stage]):
		cutoff_gauge(y-48)
	plate(Rect2(16, y, width + choice + (156.0 if has_action else 0.0), 72))
	label(32, y + 29, guide.title, 17, RED if s.impacted else GOLD, true, width - 27)
	label(32, y + 53, detail, 14, PAPER, false, width - 27)
	if has_action:
		var engineer: bool = op in Flight.Expedition.ENGINEER or (op in Program.SYSTEMS and Program.split_roles(s,link.state.crew.size()))
		var who := "Engineer" if engineer else "Pilot"
		var hint := who+" operates this control." if not active else ""
		if active:
			if choice>0:
				button("guide:fly_join",Rect2(width+17,y+14,141,44),"Fly approach",SEA,true,15,"Pilot sets speed. Engineer aligns the collars and locks the clamps. O restores assist.")
			button("guide:" + op, Rect2(width + choice + 17, y + 14, 141, 44), guide.caption, FIELD if op in ["cut", "cancel","rejoin"] else GOLD, true, 15, hint)
		else:
			label(width+18,y+28,who,13,SKY,true,136,HORIZONTAL_ALIGNMENT_CENTER)
			label(width+18,y+50,guide.caption,14,PAPER,true,136,HORIZONTAL_ALIGNMENT_CENTER)
	if not s.plan.is_empty() and not s.plan.armed and op != "cancel":
		button("guide:cancel", Rect2(16, y - 41, 126, 34), "Cancel plan", TILE, pilot, 14)


func cutoff_gauge(y: float) -> void:
	var peak: float = link.state.coast_peak
	var target: float = Flight.TestRange.TARGETS[s.training.id]
	var low := Program.BULLSEYE-Program.TOLERANCE if s.training.id=="hop" else target*0.88
	var high := Program.BULLSEYE+Program.TOLERANCE if s.training.id=="hop" else target*1.12
	var scale := 245.0/(target*1.55)
	plate(Rect2(16,y,387,42))
	label(31,y+26,"Climb %.1f s" % maxf(0.0,s.time-s.release_at),14,PAPER,true,98)
	var x := 136.0
	box(Rect2(x,y+17,245,8),RIM,4)
	box(Rect2(x+low*scale,y+13,(high-low)*scale,16),Color(SEA,0.65),3)
	var at := clampf(peak*scale,0.0,245.0)
	line(x,y+21,x+at,y+21,GOLD,3.0)
	draw_circle(Vector2(x+at,y+21),5,SEA if peak>=low and peak<=high else GOLD,true,-1,true)


func shared_time() -> void:
	var state := link.state
	var proposed := int(state.votes.values()[0]) if not state.votes.is_empty() else 0
	var x := size.x - 318
	var y := size.y - 88
	plate(Rect2(x, y, 302, 72))
	var reason: String = state.restriction
	if proposed > 0:
		reason = "Waiting for crew at %d×" % proposed if str(link.seat) in state.votes else "Press %d× to agree" % proposed
	elif state.rate > 1:
		reason = "Coasting   ·   Either player can stop"
	elif reason.is_empty():
		reason = "Shared time   ·   Both crew vote" if state.crew.size() == 2 else "Time acceleration"
	elif s.throttle > 0.0 and s.mode in ["ascent", "burn"]:
		reason = "Thrust active   ·   Normal time"
	elif Recovery.capsule(s) and a.alt <= Orbit.AIR and not s.impacted and s.recovery.phase != "splash":
		reason = "Descent   ·   Normal time"
	label(x + 13, y + 22, reason, 13, GOLD if proposed else PAPER, true, 280)
	for i in range(4):
		var rate: int = Flight.RATES[i]
		var accent := SEA if state.rate == rate else (GOLD if proposed == rate else FIELD)
		var enabled: bool = rate == 1 or (state.restriction == "" and state.rate == 1)
		var hint: String = "Key %d   ·   %d× time" % [i + 1, rate] if enabled else state.restriction
		button("warp:%d" % rate, Rect2(x + 10 + i * 72, y + 30, 66, 32), "%d×" % rate, accent, enabled, 14, hint)


func station_status() -> void:
	var x := size.x-338
	var y := size.y-88
	var t: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
	plate(Rect2(x,y,322,72))
	var lab: bool = "assembly_lab" in s.expedition
	label(x+13,y+25,"EVA LAB   /   WAYSTATION" if lab else "WAYSTATION   ·   Docked",14,SEA,true)
	if "fit" in s.ops:
		var f: Dictionary = s.ops.fit
		var detail := "%s    ·    %d / 2 bolts" % [Yard.PART[f.kind],f.bolts]
		if "beam" in f: detail = "Crossbeam   ·   "+YardHUD.Team.stage(f.beam)
		if "install" in f: detail = "%d / %d sections" % [f.install.ends[0].step+f.install.ends[1].step,2*Yard.Install.count(f)]
		label(x+13,y+51,detail+"   ·   %d outside" % link.state.suits.size(),14,PAPER)
	else:
		var line_text := "Core online   ·   Cargo arm ready"
		if t.get("depot",false):
			var service := "Solar wings online" if t.truss else "Habitat online"
			line_text = "%d / 4 berths    ·    " % t.rack.size()+service
			if t.pier: line_text = "Berths %d/4    ·    Cold %d/%d" % [t.rack.size(),t.cold,Yard.Cargo.COLD]
		label(x+13,y+51,line_text,14,PAPER)
	if lab and link.seat==1:
		button("lab_menu",Rect2(x+211,y+9,101,26),"Lab options",FIELD,true,13)
	elif not lab and t.get("pier",false):
		var close: bool = scene.view_mode=="lockers"
		button("locker_lens",Rect2(x+211,y+9,101,26),"Ship   R" if close else "Lockers   R",SEA if close else FIELD,true,13,"Inspect the cold lockers. Amber shows a moving case. Mint confirms storage.")
		if close:
			button("locker_bank",Rect2(x+211,y+39,101,26),"Other pair",FIELD,true,13)


func pack() -> void:
	var suit: Dictionary = link.state.suits[str(link.seat)]
	var x := size.x - 338
	var y := size.y - 88
	plate(Rect2(x, y, 322, 72))
	var frame := "Beam" if suit.get("coupled",false) else "Suit"
	if Input.is_key_pressed(KEY_ALT): frame = "Fine"
	if jets.mouse_flight:
		var looking := jets.glancing or glance.length()>0.01
		var caption := "Free look   ·   Release to follow" if looking else "Mouse flight   ·   Tab for cursor"
		var info := Rect2(x,y-37,228,30)
		box(info,GLASS,8)
		centered(info,caption,13,SKY if looking else PAPER,false)
		if not looking:
			# The ring closes as the jets bring the visor onto the bearing.
			var centre := size*0.5
			var angle := Spacewalk.attitude(suit).angle_to(jets.bearing) if jets.aiming else 0.0
			var tint := GOLD if angle>0.04 else SEA
			draw_circle(centre,3.8,INK,true,-1,true)
			draw_circle(centre,1.9,PAPER,true,-1,true)
			draw_arc(centre,10,-PI/2,1.5*PI-2.0*angle,44,INK,3.5,true)
			draw_arc(centre,10,-PI/2,1.5*PI-2.0*angle,44,tint,1.5,true)
	elif can_aim() or scene.view_mode in ["free","sun"]:
		button("center",Rect2(x+8,y-41,186,34),"Mouse flight   C" if can_aim() else "Follow suit   C",TILE,true,14,"Fly over the shoulder. Tab releases the pointer for controls.")
	button("pack_controls",Rect2(x+8,y+5,186,31),frame+" RCS   ·   Controls  I",SEA if drawer=="instruments" else TILE,true,13,"W/S forward and back, A/D strafe, Space up, Shift down. Mouse to aim, Q/E roll.")
	var distance := "   ·   %.2f m to mark" % suit.range if s.panel!="fixed" or suit.meeting else "   ·   Free EVA"
	if Yard.docked(s.ops): distance = "   ·   Free EVA" if suit.station=="inspect" else "   ·   %.2f m to mark" % suit.range
	label(x + 13, y + 56, "%.2f m/s" % Spacewalk.velocity(suit).length()+distance, 13, PAPER)
	button("brake", Rect2(x + 204, y + 12, 106, 48), "Brake   X", FIELD, true, 14, "X cancels guidance and fires the braking jets.")


func map_key() -> void:
	var x := size.x * 0.5 - 136
	plate(Rect2(x,16,322,chart_height()))
	button("system",Rect2(x+4,20,78,27),"Orbit  T" if chart.system else "System  T",FIELD,true,13)
	if not chart.system and Chart.Profile.available(s):
		button("profile",Rect2(x+86,20,82,27),"Orbit  H" if chart.profile else "Profile  H",FIELD,true,13,"Height over time, including a coast forecast.")
	elif chart.system:
		label(x+94,39,"Bodies enlarged",13,MUTED)
	else:
		label(x+92,39,"Coast path",13,SEA,true)
	if not chart.system and not chart.profile and s.plan.get("kind")!="return":
		button("follow",Rect2(x+172,20,83,27),"Follow  F",SEA if chart.following else FIELD,true,13,"Keep the ship in view while turning and zooming.")
	button("center",Rect2(x+259,20,58,27),"Fit  C",FIELD,true,13,"Reset the map camera without changing the flight.")
	if chart.profile: return
	label(x+12,69,"Pan  drag   ·   Turn  Shift-drag   ·   Zoom  pinch / ±",13,MUTED)
	if not chart.system and (not s.plan.is_empty() or chart.previewing()):
		label(x+12,91,"Burn prediction" if not s.plan.is_empty() else "Trial path",13,GOLD,true)


func chart_height() -> float:
	if chart.profile: return 35
	if chart.system: return 62
	return 84 if not s.plan.is_empty() or chart.previewing() else 62


func message() -> void:
	var recent := link.notice != "" and Time.get_ticks_msec() - link.notice_at < 4200
	var text := link.notice if recent else tip
	if text == "":
		return
	var width := minf(size.x - 50, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 30)
	var r := Rect2((size.x - width) / 2, size.y - 139, width, 35)
	box(r, INK, 9, RIM)
	centered(r, text, 14, GOLD if recent else PAPER, false)


func panel(x: float, y: float, w: float, h: float, title: String) -> void:
	plate(Rect2(x, y, w, h), INK)
	label(x + 16, y + 32, title, 19, PAPER, true)
	button("close", Rect2(x + w - 80, y + 10, 68, 30), "Close", FIELD, true, 13)
	line(x + 16, y + 51, x + w - 16, y + 51)


func menu() -> void:
	var x := size.x - 404
	var y := 100.0
	panel(x, y, 388, 540, "Flight menu")
	x += 16
	var state := link.state
	label(x, y + 77, "View", 14, SKY, true)
	var camera_help := "Drag to orbit   ·   Alt for free rotation   ·   C resets"
	if outside: camera_help = "C mouse flight   ·   Tab cursor   ·   Right-drag look"
	if scene.driving: camera_help = "Either button orbits   ·   C resets   ·   Scroll zooms"
	label(x + 52, y + 77, camera_help, 13, MUTED)
	button("center", Rect2(x, y + 91, 112, 36), "Reset  C", FIELD, true, 14)
	if FieldHUD.visible(s):
		button("field:aerial",Rect2(x+121,y+91,112,36),"Above   T",FIELD,true,14)
	else:
		button("sun", Rect2(x + 121, y + 91, 112, 36), "Sun  J", FIELD, true, 14)
	if FieldHUD.visible(s):
		button("field:layout",Rect2(x+242,y+91,114,36),"Plan   B",FIELD,maxi(s.expedition.site,s.expedition.chosen)>=0 and s.expedition.phase not in ["done","commission"],14)
	else:
		button("surface", Rect2(x + 242, y + 91, 114, 36), "Surface  B", FIELD, can_view_surface(), 14, "Look down from above 180 m with the crew aboard.")
	button("hide", Rect2(x, y + 135, 174, 36), "Hide interface  F2", FIELD, true, 14, "Press F2 or Esc to restore the overlay.")
	button("fullscreen", Rect2(x + 182, y + 135, 174, 36), "Fullscreen  F11", FIELD, true, 14)
	button("lightning", Rect2(x,y+179,120,36), "Flash %s  F6" % ("on" if scene.weather else "off"), FIELD, true, 13, "Lightning is local and always off during time acceleration.")
	button("shake", Rect2(x+126,y+179,112,36), "Shake %s  F7" % ("on" if scene.shake else "off"), FIELD, true, 13, "Camera vibration at launch, entry and splashdown. Local to your seat.")
	button("audio", Rect2(x+244,y+179,112,36), "Sound %s  F8" % ("on" if effects.enabled else "off"), FIELD, true, 13)
	label(x, y + 245, "Crew", 14, SKY, true)
	label(x + 52, y + 245, link.address + "   ·   LAN %d   ·   %d / 2 aboard" % [Link.PROTOCOL, state.crew.size()], 13, MUTED)
	for i in range(2):
		var who := i + 1
		var text := ("Host" if who == 1 else "Guest") + ("  ·  You" if who == link.seat else "")
		text += "  ·  Pilot" if state.pilot == who else ""
		if who not in state.crew:
			text = "Seat open"
		label(x + 182 * i, y + 276, text, 14, GOLD if i == 0 else SEA, true)
	button("pass", Rect2(x, y + 293, 356, 37), "Pass the pilot seat", FIELD, state.pilot == link.seat and state.crew.size() == 2, 14)
	line(x, y + 350, x + 356, y + 350)
	if "assembly_lab" in s.expedition:
		label(x,y+376,"EVA lab    /    Start a new exercise",14,SKY,true)
		var exercises := Yard.Cargo.HARDWARE+["beam"]
		var column := 0
		for i in exercises.size():
			var k: String = exercises[i]
			if k not in state.practices: continue
			button("restart_eva:"+k,Rect2(x+90*column,y+389,86,38),["Habitat","Truss","Pier","Beam lift"][i],FIELD,link.seat==1,14,Yard.PART.get(k,"Practise the two-ended lift"))
			column += 1
		button("hangar",Rect2(x,y+443,175,38),"Back to hangar",FIELD,link.seat==1,14)
		button("leave",Rect2(x+182,y+443,174,38),"Leave session",FIELD,true,14)
		label(x,y+510,"No cargo, awards or checkpoints change.",14,MUTED)
		return
	if FieldHUD.visible(s):
		var is_lab := Flight.Expedition.practice(s)
		var building: bool = s.expedition.job=="builder"
		var status: String = state.get("building_error","")
		if status=="": status = "Build lab   ·   Progress saved separately"
		label(x,y+376,status if building else ("Rover lab" if is_lab else "Surface operations"),14,SKY,true)
		var offshore: bool = state.crew.size()==1 and "2" in s.expedition.walkers
		var tow_ok: bool = pilot and Flight.Expedition.active(s) and s.expedition.phase!="commission" and Flight.Expedition.stopped(s.expedition.rover)
		if offshore:
			button("field:recover_seat",Rect2(x,y+389,174,38),"Recall offline suit",FIELD,tow_ok,14,"Return your disconnected crewmate to Trail.")
		else:
			button("field:tow",Rect2(x,y+389,174,38),"Tow to Lark",FIELD,tow_ok and s.expedition.walkers.is_empty() and s.expedition.job!="builder",14,"Stop and board both suits before towing Trail to the pad.")
		if is_lab:
			var resetting := confirm=="reset_lab" and building
			button("field:restart_lab",Rect2(x+182,y+389,174,38),"Clear lab build?" if resetting else "Start over",RED if resetting else FIELD,link.seat==1,14)
			button("field:exit",Rect2(x,y+441,174,40),"Campus",SEA,link.seat==1,14)
		else:
			if s.training.id!="":
				button("tasks",Rect2(x+182,y+389,174,38),"Checklist   P",FIELD,true,14)
			else:
				label(x+194,y+413,"Free flight",14,MUTED)
			button("hangar",Rect2(x,y+441,174,40),"End flight?" if confirm=="hangar" else "Back to hangar",RED if confirm=="hangar" else FIELD,link.seat==1,14)
		button("leave",Rect2(x+182,y+441,174,40),"End session?" if confirm=="leave" else "Leave session",RED if confirm=="leave" else FIELD,true,14)
		if is_lab:
			var column := 0
			for j in Flight.Expedition.EXERCISES.size():
				var id: String = Flight.Expedition.EXERCISES[j]
				if id not in state.practices: continue
				var text: String = ["Survey","Power","Habitat","Crops","Build"][j]
				button("field:lab_"+id,Rect2(x+column*72,y+491,68,36),text,SEA if s.expedition.job==id else FIELD,link.seat==1,13,"Repeat this exercise at your landing site.")
				column += 1
		else: label(x,y+516,"A tow keeps your samples and cargo.",13,MUTED)
		return
	var safe: bool = s.mode == "manual" and state.rate == 1 and state.restriction == "" and state.votes.is_empty()
	label(x, y + 378, "Checkpoints", 14, SKY, true)
	var last: String = "Saved at " + stamp(state.saved_time) if state.saved_time >= 0 else "On the host"
	label(x + 100, y + 378, last, 13, MUTED, false, 256, HORIZONTAL_ALIGNMENT_RIGHT)
	button("save", Rect2(x, y + 395, 356, 38), "Save flight", FIELD, safe, 15, "Coast at 1× with both players inside and no pending vote or hazard to save.")
	var host := link.seat == 1
	if host:
		button("hangar", Rect2(x, y + 444, 174, 40), "End flight?" if confirm == "hangar" else "Back to hangar", RED if confirm == "hangar" else FIELD, true, 14)
	button("leave", Rect2(x + (182 if host else 0), y + 444, 174 if host else 356, 40), "End session?" if confirm == "leave" else "Leave session", RED if confirm == "leave" else FIELD, true, 14)
	label(x, y + 516, "Flight continues while this menu is open.", 13, MUTED)


func instruments() -> void:
	var x := 32.0
	var y := 126.0
	if outside:
		suit_controls(x, y)
		return
	if not s.lander.is_empty():
		lessons.controls(self,link.state,pilot)
		return
	var capsule := Recovery.capsule(s)
	panel(16, y, 324, 430 if capsule else 522, "Instruments")
	var fields := [
		["Climb", "%+.1f m/s" % a.vr], ["Circular speed", "%.1f m/s" % a.circular],
		["Apoapsis", "%.2f km" % (a.ap / 1000.0) if a.bound else "Escape"],
		["Periapsis", "%.2f km" % (a.pe / 1000.0)], ["Inclination", "%.1f°" % rad_to_deg(a.inclination)],
		["Vessel mass", "%.0f kg" % Vehicle.mass(s, link.state.stages)]]
	for i in range(fields.size()):
		metric(x, y + 77 + 23 * i, 292, fields[i][0], fields[i][1])
	line(x, y + 208, x + 292, y + 208)
	if capsule:
		metric(x, y + 236, 292, "Ablator left", "%.2f kg" % s.recovery.ablator, GOLD)
		metric(x, y + 263, 292, "Heating / peak", "%.3f   /   %.3f" % [s.recovery.heat, s.recovery.peak])
		metric(x, y + 290, 292, "Parachutes", "Packed" if s.recovery.phase == "capsule" else s.recovery.phase.capitalize())
		button("auto_chutes", Rect2(x, y + 310, 292, 39), "Auto deploy   ·   " + ("On" if s.recovery.auto else "Off"), FIELD, owns_systems() and s.recovery.chutes and s.recovery.mains < 0, 15)
		button("deploy", Rect2(x, y + 360, 292, 39), "Deploy mains" if s.recovery.drogue >= 0 else "Deploy drogue", FIELD, owns_systems() and Recovery.can_deploy(s), 15)
		return
	var active: bool = pilot and s.mode not in ["pad", "spool"]
	var stage: Dictionary = link.state.stages[s.stage]
	var solid := Assembly.solid(stage)
	metric(x, y + 234, 292, "%s   ·   %d / %d" % [Assembly.motor(stage).name, s.stage + 1, link.state.stages.size()], "%.0f kg   ·   Δv %.0f m/s" % [s.fuel[s.stage], Vehicle.delta_v(s, link.state.stages)], SEA)
	metric(x, y + 261, 292, "Solid motor" if solid else "Throttle  W / S", "%.0f%%" % (s.throttle * 100), GOLD)
	for i in range(4):
		button(["cut", "less", "more", "full"][i], Rect2(x + i * 75, y + 274, 67, 33), ["Cut X", "−", "+", "Full Z"][i], FIELD, (active and not solid) or (i == 0 and pilot and s.mode == "spool"), 14)
	axis_row("Pitch   A / D", "pitch", y + 316, active)
	axis_row("Heading   Q / E", "heading", y + 357, active)
	button("prograde", Rect2(x, y + 399, 142, 34), "Prograde", SEA if s.rcs.mode == "prograde" else FIELD, active, 14)
	button("retrograde", Rect2(x + 150, y + 399, 142, 34), "Retrograde", SEA if s.rcs.mode == "retrograde" else FIELD, active, 14)
	var hint := "Manual input overrides guidance."
	if s.mode == "manual":
		hint = "RCS   ·   " + s.rcs.mode.capitalize() + ("   ·   Turning" if Flight.Attitude.turning(s) else "   ·   Stable")
	if lark_next():
		var reason := Flight.lark_issue(link.state)
		button("detach",Rect2(x,y+442,292,35),"Separate Lark   ·   Space",FIELD,active and reason=="",14)
		if reason!="": hint = reason
	else:
		button("stage", Rect2(x, y + 442, 292, 35), "Separate stage   ·   Space", FIELD, active and (not solid or s.fuel[s.stage]<=0.0) and s.stage + 1 < link.state.stages.size(), 14)
	label(x, y + 504, hint, 13, MUTED)


func lark_next() -> bool:
	return s.stage+1==link.state.stages.size() and "lander" in s.ops.kits and not s.ops.lander_gone


func axis_row(title: String, axis: String, y: float, enabled: bool) -> void:
	label(32, y + 22, title, 14, MUTED)
	button(axis + "-", Rect2(153, y, 37, 33), "−", FIELD, enabled, 18)
	centered(Rect2(190, y, 97, 33), "%+.1f°" % rad_to_deg(s[axis]), 15, PAPER)
	button(axis + "+", Rect2(287, y, 37, 33), "+", FIELD, enabled, 18)


func suit_controls(x: float, y: float) -> void:
	panel(16, y, 324, 529, "Thruster pack")
	var suit: Dictionary = link.state.suits[str(link.seat)]
	metric(x, y + 79, 292, "Astronauts outside", str(link.state.suits.size()))
	var station := Yard.docked(s.ops)
	metric(x, y + 106, 292, "Work target" if station else Worksite.task(suit,s.work), "%.2f m" % suit.range, SEA if suit.ready else GOLD)
	var names := [["in", "Forward   W"], ["out", "Back   S"], ["left", "Left   A"], ["right", "Right   D"], ["up", "Up   Space"], ["down", "Down   Shift"],
		["pitch_up","Pitch up   ↑"],["pitch_down","Pitch down   ↓"],["yaw_left","Yaw left   ←"],["yaw_right","Yaw right   →"],
		["bank_left","Roll left   Q"],["bank_right","Roll right   E"]]
	for i in range(names.size()):
		button("suit:" + names[i][0], Rect2(x + (i % 2) * 150, y + 120 + floori(i / 2.0) * 43, 142, 36), names[i][1], FIELD, true, 14)
	button("approach", Rect2(x, y + 385, 292, 35), "Fly to work   F", FIELD, suit.mode!="panel" and (suit.station!="inspect" if station else s.panel!="fixed"), 14)
	button("return", Rect2(x, y + 425, 292, 35), "Fly back to hatch   V", FIELD, suit.mode != "board", 14)
	label(x, y + 479, "Release to coast. X brakes. Alt / Option trims.", 13, MUTED)
	label(x, y + 500, "Beam grips use station axes. J/K pulse." if suit.get("coupled",false) else "C mouse flight   ·   Tab cursor   ·   Hold right to look", 13, MUTED)
	label(x, y + 519, "F interacts. G grips. R shows the joint." if station else "F interacts. Ctrl + WASD moves tools.", 13, MUTED)


func can_view_surface() -> bool:
	return not outside and a.get("alt", 0.0) > 180.0


func science() -> void:
	var x := size.x - 356
	var y := 100.0
	panel(x, y, 340, 579, "Science")
	x += 16
	var sensors: Array = link.state.instruments
	var school: bool = s.training.id in Program.SUBORBITAL
	var issue := Flight.sample_issue(s,sensors,link.state.rate)
	if school and not owns_systems(): issue = "The engineer logs the coast reading."
	var note := "Finish the EVA power test to read sensors."
	if sensors.is_empty():
		note = "Fit a sensor to the upper tank in the hangar."
	elif school:
		note = issue if issue!="" else "Compare live and recorded readings."
		if "coast_survey" in Program.marks(link.state.events,s): note = "High science logged. Return for +1 RP."
	elif s.panel == "fixed":
		note = "First readings are saved in each stable orbit."
	elif s.panel == "intact":
		note = "Sensors ready for orbital commissioning."
	label(x, y + 77, note, 13, SKY)
	for i in range(2):
		var body := Orbit.HOME if i == 0 or school else Orbit.MOON
		var sample: Dictionary = s.science.get(body, {})
		if school and i==0:
			sample = {} if Recovery.capsule(s) or s.impacted or sensors.is_empty() else Flight.reading_at(s,sensors)
		var top := y + 115 + i * 118
		label(x, top, ("Live" if i==0 else "Recorded") if school else body, 16, SEA if not sample.is_empty() else MUTED, true)
		label(x + 86, top, "T+ " + stamp(sample.time) if not sample.is_empty() else "Awaiting survey", 13, MUTED, false, 222, HORIZONTAL_ALIGNMENT_RIGHT)
		metric(x, top + 25, 308, "Altitude", "%.2f km" % (sample.altitude / 1000.0) if "altitude" in sample else "—")
		metric(x, top + 48, 308, "Gravimeter", "%.4f m/s²" % sample.gravity if "gravity" in sample else ("—" if "gravity" in sensors else "Not fitted"))
		metric(x, top + 71, 308, "Solar irradiance", "%.1f W/m²" % sample.flux if "flux" in sample else ("—" if "light" in sensors else "Not fitted"))
	var caption: String = "Record coast reading" if school else "Update " + s.body + " readings"
	button("sample",Rect2(x,y+335,308,37),caption,SEA if school else FIELD,issue=="",14,issue)
	button("surface", Rect2(x, y + 382, 139, 37), "Surface   B", FIELD, can_view_surface(), 14, "Look down from above 180 m with the crew aboard.")
	button("atlas", Rect2(x + 146, y + 382, 162, 37), "Radar map   G", SEA, true, 14, "Shared terrain, radar coverage and candidate landing sites.")
	if school:
		label(x,y+455,"COAST EXPERIMENT",13,SKY,true)
		var experiment := "Measure gravity here and compare it with 4 m/s² on the pad. Gravity weakens with distance from Ardin’s centre."
		if "gravity" not in sensors: experiment = "Fit a gravimeter to compare gravity at altitude with gravity on the launch pad."
		if s.training.id=="arc" and "gravity" in sensors: experiment = "Sample gravity above 6.5 km and bring the capsule home. How much weaker is the pull than the 4 m/s² on the pad?"
		paragraph(x,y+485,307,experiment,15,MUTED,20)
		return
	var coast: bool = link.state.rate == 1 and s.plan.is_empty() and link.state.watch.is_empty() and link.state.restriction == "" and s.body == Orbit.HOME and Orbit.stable(s) and s.mode == "manual"
	label(x, y + 450, "Stop at the next pass", 14, SKY, true)
	label(x, y + 470, "Both crew still vote to accelerate time.", 13, MUTED)
	var hint := "Set a shared stop from a stable Ardin orbit at 1× with no burn planned."
	button("watch:sunrise", Rect2(x, y + 483, 98, 36), "Sunrise", FIELD, coast, 14, hint)
	button("watch:reefs", Rect2(x + 105, y + 483, 98, 36), "Reefs", FIELD, coast, 14, hint)
	button("watch:aurora", Rect2(x + 210, y + 483, 98, 36), "Aurora", FIELD, coast, 14, hint)
	button("watch:storm", Rect2(x, y + 528, 150, 36), "Storm", FIELD, coast, 14, hint)
	button("watch:lightning", Rect2(x + 158, y + 528, 150, 36), "Lightning" if scene.weather else "Night storm", FIELD, coast, 14, "F6 toggles lightning for your screen." if coast else hint)


func scroll_log(amount: int) -> void:
	log_offset = clampi(log_offset + amount, 0, maxi(0, link.state.events.size() - 8))


func flight_log() -> void:
	var events: Array = link.state.events
	var x := (size.x - 774) / 2.0
	var y := (size.y - 422) / 2.0
	panel(x, y, 774, 422, "Mission log")
	x += 18
	label(x, y + 81, "MILESTONES", 13, SKY, true)
	label(x + 211, y + 81, "TIME", 13, SKY, true)
	label(x + 325, y + 81, "EVENT", 13, SKY, true)
	label(x + 666, y + 81, "REVISION", 13, SKY, true)
	for i in range(Objectives.STEPS.size()):
		var top := y + 115 + 37 * i
		var color := SEA if i < progress else (GOLD if i == progress else MUTED)
		draw_circle(Vector2(x + 7, top - 5), 5, color, i < progress, -1 if i < progress else 1.5, true)
		label(x + 21, top, Objectives.STEPS[i].title, 14, color, true)
	if events.is_empty():
		label(x + 211, y + 115, "The clock starts at ignition.", 14, MUTED)
	for i in range(mini(8, events.size() - log_offset)):
		var event: Dictionary = events[events.size() - 1 - log_offset - i]
		var top := y + 115 + 32 * i
		var goal: bool = event.id in ["launch", "home_orbit", "encounter", "lunar_orbit", "return", "splashdown"]
		var when := stamp(event.time) + ".%02d" % floori(fmod(event.time, 1.0) * 100.0)
		label(x + 211, top, when, 14, MUTED)
		label(x + 325, top, event.title, 14, SEA if goal else PAPER, goal, 329)
		label(x + 677, top, "R%03d" % event.revision, 14, MUTED)
	line(x, y + 355, x + 738, y + 355)
	label(x, y + 394, "%d events   ·   Newest first" % events.size(), 14, MUTED)
	button("earlier", Rect2(x + 511, y + 369, 110, 36), "Earlier", FIELD, events.size() > log_offset + 8, 14)
	button("later", Rect2(x + 630, y + 369, 108, 36), "Later", FIELD, log_offset > 0, 14)


func toggle_drawer(name: String) -> void:
	drawer = "" if name == drawer else name
	if drawer!="": release_pointer()
	confirm = ""
	log_offset = 0
	focus_id = ""


func show_map(on: bool, system: bool = false) -> void:
	if on and outside:
		link.inform("Board before opening the map.")
		return
	atlas.visible = false
	mapping = on
	plan_map = false
	chart.visible = on
	chart.system = system
	if on:
		chart.set_ship(s)
		chart.reset()
		if not system and s.training.id in Program.SUBORBITAL: chart.toggle_profile()
	scene.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS


func press(id: String) -> void:
	id = id.trim_prefix("guide:")
	if id.begins_with("landing:"):
		if drawer=="landing": landing_chart.press(self,id.get_slice(":",1))
		return
	if id=="landing":
		if not any_outside and LandingChart.available(s):
			clean = false
			dragging = 0
			toggle_drawer("landing")
			landing_chart.open(self)
		return
	if id=="pack_controls": id = "instruments"
	if id=="lab_menu": id = "menu"
	if id=="locker_lens":
		if scene.view_mode=="lockers": scene.center_camera()
		else: scene.locker_camera(s)
		return
	if id=="locker_bank":
		scene.locker_pair = 1-scene.locker_pair
		scene.last_span = -1
		return
	if id.begins_with("restart_eva:"):
		link.send({"op":"restart_lab","kind":id.get_slice(":",1)})
		return
	if id=="yard_lens":
		if scene.view_mode=="joint": scene.center_camera()
		elif "fit" in s.ops:
			scene.center_camera()
			scene.view_mode = "joint"
		return
	if id=="yard:target" and outside:
		id = YardHUD.advise(link.state,link.seat).action
		if id=="": return
	if id in Yard.OPS and outside and Yard.docked(s.ops):
		if id=="drive": yard.start(self)
		else: link.send({"op":id})
		return
	if id.begins_with("plan:"):
		field.board.press(self,id.trim_prefix("plan:"))
		return
	if id.begins_with("field:"):
		field.press(self,id.trim_prefix("field:"))
		return
	if id=="close" and FieldHUD.visible(s) and drawer=="":
		field.chart = false
		return
	if id in ["deploy_rover","sync_base"]:
		toggle_drawer("")
		if mapping or atlas.visible: show_map(false)
		link.send({"op":id})
		return
	if id=="work_lens":
		if not tools.engaged: tools.stop(self)
		scene.watch_work(link.state)
		return
	if id=="port_lens":
		var port := Flight.Rendezvous.controls(s)
		if scene.view_mode=="port": scene.center_camera()
		elif port.target in Flight.Rendezvous.COLLARS and port.state in Coach.Docking.LOCAL:
			scene.center_camera()
			scene.view_mode = "port"
		return
	if id.begins_with("trial:"):
		BurnTrial.press(self,id.get_slice(":",1))
		return
	if id in Flight.Maintenance.OPS or id=="meet" or id in Program.SLIDE:
		link.send({"op":id})
		return
	if id in Flight.Payload.ACTIONS or id in ["gear","sample_rock"]:
		link.send({"op":id})
		if id in ["transfer_pallet","transfer_cases","commission"]: toggle_drawer("")
		if mapping: show_map(false)
		return
	if id.begins_with("explain:"):
		var step := id.get_slice(":",1)
		lessons.focus = "" if lessons.focus==step else step
		return
	if id.begins_with("answer:"):
		lessons.answer = int(id.get_slice(":",1))
		return
	if id.begins_with("atlas:"):
		atlas.press(self,id)
		return
	match id:
		"yard_help":
			toggle_drawer(id)
		"tasks","debrief":
			lessons.quiz = false
			lessons.focus = ""
			toggle_drawer("tasks" if link.state.assignment!="" else "log")
		"ops":
			if outside and Yard.docked(s.ops): toggle_drawer("yard_help")
			else: toggle_drawer("ops")
		"follow_step":
			lessons.focus = ""
		"hints":
			lessons.hints = not lessons.hints
		"predict":
			lessons.quiz = not lessons.quiz
		"refit","flight_program","review_tech":
			if link.seat==1 and (s.recovery.phase=="splash" or s.impacted):
				link.show_program = id!="refit" and Program.passed(s,link.state.events)
				link.show_technology = id=="review_tech" and link.show_program
				link.send({"op":"hangar","refit":id=="refit"})
		"atlas":
			var open := not atlas.visible
			toggle_drawer("")
			show_map(false)
			clean = false
			dragging = 0
			atlas.panning = false
			atlas.visible = open
			if open:
				jets.sample(self,false)
				scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
				if s.mode == "pad":
					atlas.press(self,"atlas:world")
				atlas.prepare()
				atlas.update_chart(self,link.state)
		"earlier", "later":
			scroll_log(8 if id == "earlier" else -8)
		"menu", "instruments", "log", "science", "crew", "close":
			toggle_drawer("menu" if id == "crew" else ("" if id == "close" else id))
		"hide":
			clean = not clean
			toggle_drawer("")
		"fullscreen":
			toggle_fullscreen(get_window())
		"lightning":
			scene.weather = not scene.weather
			flashes_enabled = scene.weather
			link.inform("Lightning enabled at normal time." if scene.weather else "Lightning off.")
		"shake":
			scene.shake = not scene.shake
			shake_enabled = scene.shake
			link.inform("Camera vibration enabled." if scene.shake else "Camera vibration off.")
		"center", "sun", "surface":
			if id == "surface" and not can_view_surface():
				link.inform("Use the surface camera from the pod above 180 m.")
				return
			toggle_drawer("")
			if id == "center" and mapping:
				chart.reset_camera()
				return
			show_map(false)
			if id == "sun":
				scene.sun_camera()
			elif id == "surface" and link.state.watch.get("kind") in ["storm", "aurora", "reefs", "lightning"]:
				scene.track_watch(link.state.watch.kind)
			elif id == "surface":
				scene.surface_camera()
			elif outside:
				scene.center_suit()
				mouse_flight()
			else:
				scene.center_camera()
		"watch:storm", "watch:sunrise", "watch:reefs", "watch:aurora", "watch:lightning":
			var kind := id.get_slice(":",1)
			link.send({"op":"observe", "kind":kind})
			if link.seat == 2 or not link.state.watch.is_empty():
				toggle_drawer("")
				wanted_watch = kind
				watch_requested = clock
		"end_watch":
			link.send({"op":"observe", "kind":"cancel"})
			scene.center_camera()
		"entry_lab":
			toggle_drawer("")
			show_map(true)
		"profile": chart.toggle_profile()
		"follow": chart.follow_ship()
		"map", "system":
			toggle_drawer("")
			var was_system := chart.system
			show_map(not mapping if id == "map" else true, id == "system" and not chart.system)
			if was_system and chart.profile: chart.toggle_profile()
		"eva", "board", "return", "approach", "brake", "face_ship":
			if id in ["eva", "return"]:
				id = "board" if outside else "eva"
			if mapping:
				show_map(false)
			if id in ["eva", "board"]:
				toggle_drawer("")
			if id in ["brake","board","approach","face_ship"]: jets.clear_aim()
			if id in ["approach","board"]: release_pointer()
			if id=="face_ship":
				if not outside or link.state.suits[str(link.seat)].get("coupled",false): return
				tools.stop(self)
				scene.center_suit()
			link.send({"op": id})
		"leave", "hangar":
			if link.seat == 1 and confirm != id and not "assembly_lab" in s.expedition:
				confirm = id
				confirm_at = clock
				link.inform("Press again to end this shared flight. Unsaved progress will be lost.")
				return
			if id == "leave":
				link.stop()
			else:
				link.send({"op": "hangar"})
		"pass", "save", "sample":
			link.send({"op": id})
		_:
			if id.begins_with("warp:"):
				link.send({"op": "warp", "rate": int(id.get_slice(":", 1))})
			elif (pilot or (id in Program.SYSTEMS and owns_systems())) and not id.begins_with("suit:"):
				fly(id)


func fly(id: String) -> void:
	# Send the explicit operation, so a delayed lower-stage command from
	# either seat can never release the independently piloted lunar stage.
	if id=="stage" and lark_next(): id = "detach"
	match id:
		"plan","deorbit","meet_harbor","meet_waystation","meet_kite":
			if id.begins_with("meet_"):
				link.send({"op":"rendezvous","target":id.trim_prefix("meet_")})
			else:
				link.send({"op": id})
			if link.seat == 2 or not link.state.vessel.plan.is_empty():
				toggle_drawer("")
				show_map(true)
				plan_map = true
		"close_target":
			link.send({"op":"close"})
		"arm", "cancel", "ignite", "release_pod", "detach", "plot_join","rejoin","fly_join","ascend":
			link.send({"op": id})
			if id in ["ignite","detach","rejoin","fly_join","ascend"]: toggle_drawer("")
			if mapping:
				show_map(false)
		"auto_chutes":
			link.send({"op": id, "enabled": not s.recovery.auto})
		"full", "more", "less":
			var throttle := 1.0 if id == "full" else clampf(s.throttle + (0.1 if id == "more" else -0.1), 0.0, 1.0)
			link.send({"op": "throttle", "value": throttle})
		"pitch+", "pitch-", "heading+", "heading-":
			var axis := "pitch" if id.begins_with("pitch") else "heading"
			var cmd := {"op": "aim", "pitch": s.rcs.pitch, "heading": s.rcs.heading}
			cmd[axis] = wrapf(cmd[axis] + deg_to_rad(5 if id.ends_with("+") else -5), -PI, PI)
			link.send(cmd)
		_:
			link.send({"op": id})


func key(code: Key, echo: bool) -> void:
	if s.is_empty():
		return
	if drawer=="landing":
		landing_chart.key(self,code,echo)
		return
	if not echo and code==KEY_G and not any_outside and not atlas.visible and LandingChart.available(s):
		press("landing")
		return
	if field.board.showing:
		if not echo or code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: field.board.key(self,code)
		return
	if atlas.visible:
		if echo:
			return
		if code in [KEY_ESCAPE,KEY_G,KEY_N,KEY_M]:
			press("atlas")
			if code in [KEY_N,KEY_M]:
				press(SHORTCUTS[code])
		elif code == KEY_F:
			press("atlas:follow")
		elif code in [KEY_1,KEY_2,KEY_3,KEY_4]:
			press(SHORTCUTS[code])
		elif code in [KEY_PLUS,KEY_EQUAL,KEY_MINUS]:
			press("atlas:out" if code == KEY_MINUS else "atlas:in")
		return
	if code == KEY_F2 or (clean and code == KEY_ESCAPE):
		if not echo:
			press("hide")
		return
	if code == KEY_ESCAPE:
		if not echo:
			if drawer != "":
				toggle_drawer("")
			elif FieldHUD.visible(s) and (field.boots.show_map or field.boots.help):
				field.boots.show_map = false
				field.boots.help = false
			elif FieldHUD.visible(s) and field.chart:
				field.chart = false
			elif mapping:
				show_map(false)
			else:
				toggle_drawer("menu")
		return
	if FieldHUD.visible(s):
		if not echo: field.key(self,code)
		return
	if mapping and drawer=="":
		if code in [KEY_H,KEY_F]:
			if not echo: press("profile" if code==KEY_H else "follow")
			return
		if code in [KEY_PLUS,KEY_EQUAL,KEY_MINUS]:
			chart.magnify(0.8 if code==KEY_MINUS else 1.25,chart.center())
			return
		var pans := {KEY_LEFT:Vector2.RIGHT,KEY_RIGHT:Vector2.LEFT,KEY_DOWN:Vector2.UP,KEY_UP:Vector2.DOWN}
		if code in pans:
			chart.drag(pans[code]*37.0)
			return
	if Yard.docked(s.ops) and (code==KEY_H or (code==KEY_P and "assembly_lab" in s.expedition)):
		if not echo:
			clean = false
			press("yard_help")
		return
	if yard.key(self,code,echo): return
	if outside and code in [KEY_X,KEY_Y]:
		if not echo:
			if code==KEY_X:
				tools.stop(self)
				press("brake")
			elif drawer in ["","instruments"]: press("face_ship")
		return
	if outside and code==KEY_F and not echo and drawer=="":
		var op: String = Worksite.advise(link.state,link.seat).action
		if op!="" and op not in ["board","meet","brake"]:
			activate(op)
		return
	if outside and code==KEY_R and not echo and drawer=="":
		if scene.can_watch_work(link.state): activate("work_lens")
		return
	if code==KEY_R and not echo and "locker_lens" in regions:
		activate("locker_lens")
		return
	if not outside and drawer=="" and not mapping and Flight.Rendezvous.controls(s).state in Coach.Docking.LOCAL:
		if code==KEY_R:
			if not echo and not Flight.Attitude.turning(s): press("port_lens")
			return
		if code in Coach.Docking.KEYS:
			var command: String = Coach.Docking.KEYS[code]
			if not echo and command in regions: activate(command)
			return
	if code in SHORTCUTS and not echo:
		if clean and code in [KEY_N, KEY_I, KEY_L, KEY_P, KEY_O]:
			clean = false
		press(SHORTCUTS[code])
	elif not outside and drawer != "menu" and code in FLIGHT_KEYS:
		if not echo or code in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_Q, KEY_E]:
			press(FLIGHT_KEYS[code])
