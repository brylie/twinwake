# SPDX-License-Identifier: Apache-2.0
extends "res://game/ui/surface.gd"

const Studio := preload("res://game/world/studio.gd")
const Section := preload("res://game/world/crew_fit.gd")
const CampusDesk := preload("res://game/ui/campus_desk.gd")
var desk := CampusDesk.new()
var on_campus := false
var section: Section
const Technology := preload("res://game/model/technology.gd")
const Program := preload("res://game/model/program.gd")
const MissionMap := preload("res://game/ui/program_map.gd")
const FreightDesk := preload("res://game/ui/freight_desk.gd")
const FlightWorkshop := preload("res://game/ui/flight_workshop.gd")
const RoverWorkshop := preload("res://game/ui/rover_workshop.gd")
var trail := RoverWorkshop.new()
var bench := FlightWorkshop.new()
var radial_engines := false
var logistics := FreightDesk.new()
const BAY := Rect2(286, 104, 604, 624)
const WORKSPACE := Rect2(288, 150, 600, 526)
const FIRST_PARTS := ["command","nose","tank","engine","chute"]
const FIT_HINTS := {
	"command":"Crew cabin", "nose":"Above the pod", "tank":"Below the pod",
	"engine":"Below the tank", "chute":"On the pod", "shield":"Entry protection",
	"gravity":"Measure gravity", "light":"Measure sunlight", "mapper":"Map the surface",
	"radio":"Link to Ardin", "solar":"Generate power", "bay":"Stow a payload",
	"arm":"Move cargo", "port":"Join two craft", "cabin":"Bring crew home",
	"lander":"Land on Oru"
}

var scene := Studio.new()
var dragging := false
var panning := false
var drag_distance := 0.0
var confirm := ""
var confirm_at := 0.0
var confirm_revision := -1
var was_empty := false
var choice := ""
var selected := {}
var sockets := {}
var lessons := MissionMap.new()
var browsing := false
var modules := false
var current := ""
var fit_once := false
var cover := false
var had_lark := false


func _ready() -> void:
	super()
	add_child(scene)
	scene.setup(Vector2i(BAY.size))
	current = link.state.assignment
	if current!="":
		prepare_hangar()
	if link.show_program:
		link.show_program = false
		open_program(true)
		if link.state.get("lunar_start",false) and not link.state.outpost.grid:
			lessons.switch_page("freight",link.state.records)
	if link.show_campus:
		link.show_campus = false
		open_campus()
	if link.show_technology:
		link.show_technology = false
		bench.open(self,"tech")


func open_campus(lab: bool=false) -> void:
	bench.close(self)
	logistics.close(self)
	close_section()
	if not link.state.locks.is_empty() and link.seat in link.state.locks.values(): link.send({"op":"release"})
	browsing = false
	on_campus = true
	dragging = false
	panning = false
	scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	desk.open(self,lab)


func leave_campus() -> void:
	if not on_campus: return
	on_campus = false
	desk.close()
	scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	focus_id = ""


func open_program(next: bool = false) -> void:
	bench.close(self)
	logistics.close(self)
	leave_campus()
	close_section()
	browsing = true
	dragging = false
	focus_id = ""
	lessons.open(link.state,next)


func prepare_hangar() -> void:
	bench.close(self)
	logistics.close(self)
	leave_campus()
	close_section()
	choice = ""
	confirm = ""
	radial_engines = false
	current = link.state.assignment
	modules = false
	if current!="":
		for kind: String in Program.FLIGHTS[current].parts:
			if kind in Assembly.MODULES and (Assembly.kit(link.state.design,kind).is_empty() or kind in ["bay","lander"]):
				modules = true
		var rear: bool = "bay" in Program.FLIGHTS[current].parts
		scene.yaw = PI-0.42 if rear else 0.30
		scene.orbit_camera()
	fit_once = true
	cover = false
	focus_id = ""


func _gui_input(event: InputEvent) -> void:
	if trail.scene:
		# A drag owns its release even if it ends over an inset button.
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not trail.scene.dragging and hit(event.position)!="":
			super(event)
		elif trail.scene.handle(event): accept_event()
		else: super(event)
		return
	if logistics.showing or bench.page!="":
		super(event)
		return
	if on_campus and desk.board.showing:
		if desk.board.pointer(self,event): accept_event()
		else: super(event)
		return
	if on_campus and desk.tracking and event is InputEventMouse:
		if CampusDesk.Tracking.FRAME.has_point(event.position) or desk.scope.dragging:
			desk.scope.pointer(event)
			accept_event()
			return
	if section:
		if event is InputEventMouse and Section.DISPLAY.has_point(event.position): section.handle(event)
		super(event)
		return
	if browsing or on_campus:
		super(event)
		return
	if event is InputEventMouseButton:
		if event.pressed and BAY.has_point(event.position):
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				scene.magnify(1.10 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.10)
				return
			dragging = true
			panning = event.shift_pressed or event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
			drag_distance = 0.0
		elif not event.pressed:
			dragging = false
	elif event is InputEventMouseMotion and dragging:
		drag_distance += event.relative.length()
		if drag_distance > 4:
			pressed_id = ""
			if panning:
				scene.pan_bay(event.relative.y)
			else:
				scene.orbit_drag(event.relative)
	super(event)


func _draw() -> void:
	if link.state.is_empty():
		return
	begin()
	if logistics.showing:
		if logistics.accepted(link.state):
			prepare_hangar()
			browsing = false
			modules = true
		else:
			logistics.draw(self)
			return
	if current!=link.state.assignment:
		prepare_hangar()
		browsing = false
	var design: Dictionary = link.state.design
	if trail.scene:
		if trail.current(self):
			trail.draw(self)
			return
		trail.close(self)
	if design.parts.is_empty() and not was_empty:
		# A host clear also resets the guest's pending socket and old pan offset.
		choice = ""
		radial_engines = false
		modules = false
		focus_id = ""
		scene.bay_offset = 0.0
		scene.orbit_camera()
	was_empty = design.parts.is_empty()
	if bench.page!="":
		bench.draw(self)
		return
	if on_campus:
		desk.draw(self)
		return
	if browsing:
		lessons.draw(self)
		return
	if section:
		section.draw_section(self)
		return
	if clock - confirm_at > 4.0 or confirm_revision != design.revision:
		confirm = ""
	if current == "":
		header("", "Free flight", "SANDBOX  ·  ALL PARTS")
	else:
		header("", "Program", "UNLOCKED PARTS")
	button("program",Rect2(248,19,195,41),"Missions    %d / %d    P" % [link.state.records.size(),Program.FLIGHTS.size()],SEA,true,16)
	var shape := Assembly.geometry(design)
	selected = {}
	for p: Dictionary in design.parts + Assembly.fittings(design):
		if link.state.locks.get(str(p.id)) == link.seat:
			selected = p
	palette()
	blueprint(design, shape)
	inspector(design, shape)
	var help := "Select a part to reserve it. Your crewmate can work on a different part." if current=="" else str(Program.FLIGHTS[current].crew)
	if current in Program.SUBORBITAL and not link.state.guided:
		help = "Hand flight   ·   Test a cutoff with R. The pilot controls thrust with W / S and cuts with X."
	if link.state.get("moon_warning","")!="": help = link.state.moon_warning
	footer(help)


func palette() -> void:
	var design: Dictionary = link.state.design
	label(30, 123, "Core parts", 20, PAPER, true)
	if choice != "":
		button("cancel", Rect2(162, 97, 103, 32), "Cancel", FIELD, true, 14)
	else:
		label(157, 122, "Pick a socket", 14, MUTED)
	for i in range(Assembly.KINDS.size()):
		var kind: String = Assembly.KINDS[i]
		var y := 139.0 + i * 44.0
		var rect := Rect2(28, y, 237, 39)
		var ready := current=="" or Technology.allowed(kind,link.state.research)
		var focus := hot(("add:" + kind) if ready else "bench:tech:decoupler", rect, "Select a + on the drawing to insert and snap this part." if ready else "Open Technology to see how to unlock inline staging.")
		var active := choice == kind
		box(rect, FIELD if active or focus else PANEL, 7, GOLD if active else (SKY if focus else EDGE))
		var h := 26.0 if kind == "tank" else (9.0 if kind == "decoupler" else 20.0)
		Art.part(self, kind, Rect2(44, y + 20 - h * 0.5, 21, h))
		label(82, y + 25, Assembly.NAMES[kind], 15, GOLD if active else (PAPER if ready else MUTED), true)
		if ready: label(234, y + 26, "×" if active else "+", 20, GOLD if active else MUTED)
		else: label(206,y+25,"Locked",12,MUTED)
	button("equipment",Rect2(28,364,118,31),"Equipment",FIELD if modules else SKY,true,14)
	button("modules",Rect2(151,364,114,31),"Modules",SKY if modules else FIELD,true,14)
	var list := Assembly.MODULES if modules else Assembly.STANDARD
	for i in range(list.size()):
		var kind: String = list[i]
		var item := Assembly.kit(design, kind)
		var y := 400.0 + i * (31.7 if modules else 37.0)
		var rect := Rect2(28, y, 237, 29 if modules else 34)
		var ready := current=="" or Technology.allowed(kind,link.state.research)
		var solid := kind=="radial" and (Assembly.solid(item) or (not ready and Technology.allowed("pipit",link.state.research)))
		var hint: String = "Fixed power until burnout. Increase the length for a longer burn." if solid else description(kind)[0]
		ready = ready or solid
		var focus := ready and hot("kit:" + kind, rect, hint)
		if not ready:
			var node := "pipit" if kind=="radial" else Technology.node_for(kind)
			if node in Technology.NODES:
				focus = hot("bench:tech:"+node+":"+kind,rect,"View "+Technology.NODES[node].name+" in Technology.")
		var owner := int(link.state.locks.get(str(item.get("id", -1)), 0))
		var needed: bool = current!="" and kind in Program.FLIGHTS[current].parts and item.is_empty()
		var tone := (GOLD if owner == 1 else SEA) if owner else (SKY if focus else (GOLD if needed else EDGE))
		box(rect, FIELD if focus or owner else PANEL, 7, tone)
		if modules: y -= 2.5
		Art.equipment(self, kind, Vector2(54, y + 17))
		label(82, y + 22, "Pipit solids" if solid else Assembly.NAMES[kind], 15, tone if owner or needed else (PAPER if ready else MUTED), true)
		if not ready:
			label(206,y+22,"Locked",12,MUTED)
		elif owner:
			label(211, y + 24, "You" if owner == link.seat else "Crew", 13, tone, true)
		elif item.is_empty():
			label(234, y + 25, "+", 20, MUTED)
		else:
			line(233, y + 19, 238, y + 24, SEA, 2)
			line(238, y + 24, 246, y + 14, SEA, 2)
	line(28, 627, 265, 627)
	var host := link.seat == 1
	button("load_design", Rect2(28, 640, 114, 39), "Confirm?" if confirm == "load_design" else "Load design", FIELD, host and link.state.has_design, 14)
	button("resume", Rect2(150, 640, 115, 39), "Confirm?" if confirm == "resume" else "Resume", FIELD, host and link.state.has_campaign, 14)
	button("record", Rect2(28, 688, 114, 40), "Confirm?" if confirm == "record" else "Oru record", FIELD, host and link.state.has_record, 14)
	button("finish", Rect2(150, 688, 115, 40), "Confirm?" if confirm == "finish" else "Recovery", FIELD, host and link.state.has_finish, 14)


func description(kind: String) -> Array:
	match kind:
		"radial":
			return ["Twin boosters with radial decouplers.", "Edit the pair together."]
		"chute":
			return ["A drogue and three main canopies.", "Packs into the top of the pod."]
		"shield":
			return ["Ablative disk under the pod.", "Carries 36 kg of sacrificial material."]
		"gravity":
			return ["Measures local gravity in m/s².","N records gravity during a coast." if current in Program.SUBORBITAL else "Restore power on a spacewalk."]
		"light":
			return ["Tracks sunlight and eclipses.","N records light during a coast." if current in Program.SUBORBITAL else "Restore power on a spacewalk."]
		"mapper":
			return ["Maps terrain from low Ardin orbit.", "Press G to share sites and aim the beam."]
		"radio":
			return ["Sends commands and receives data.","Fit solar wings for radio power."]
		"solar":
			return ["Folding photovoltaic panels.","Power up in orbit with O."]
		"bay":
			return ["Carries one payload behind the tank.","Select a load and open it in orbit."]
		"arm":
			return ["Grapples Kite or unloads supplies.","Match velocity before reaching out."]
		"port":
			return ["Locks onto Harbor or the lander.","Approach from a lower orbit."]
		"cabin":
			return ["Adds two return seats to the pod.","A full cabin adds %d kg of crew." % Assembly.Size.CREW_PAIR]
		"lander":
			return ["Fits above the orbiter’s nose.","Keeps the cargo bay free."]
	return []


func booster_target(pair: Dictionary, side: int, bounds: Rect2) -> void:
	if choice != "" or not bounds.has_area(): return
	# Allow a little slack on a distant casing. The nearer part wins overlapping hits.
	var margin := clampf((28.0 - bounds.size.x) * 0.5, 4.0, 10.0)
	hot("booster:%d:%d" % [pair.id, side], bounds.grow(margin).intersection(WORKSPACE),
		"Select both side boosters to resize, change engines or remove the pair.")


func booster_label(pair: Dictionary, bounds: Dictionary) -> void:
	var left: Rect2 = bounds[-1] if bounds[-1].position.x < bounds[1].position.x else bounds[1]
	var y := clampf(left.get_center().y, 465.0, 645.0)
	var caption := Rect2(299, y - 17, 143, 34)
	var tag := "booster:%d:" % pair.id
	hot(tag + "label", caption, "Select the matched pair, even when one booster is hidden.")
	var focus := hit(get_local_mouse_position()).begins_with(tag) or focus_id.begins_with(tag)
	var owner := int(link.state.locks.get(str(pair.id), 0))
	var color := (GOLD if owner == 1 else SEA) if owner else (PAPER if focus else SKY)
	if focus or owner:
		for rect: Rect2 in bounds.values():
			var outline := rect.grow(4.0).intersection(WORKSPACE)
			if outline.has_area(): draw_rect(outline, color, false, 2.0)
	if left.position.x > caption.end.x and left.intersects(WORKSPACE):
		line(caption.end.x, y, left.position.x - 4, left.intersection(WORKSPACE).get_center().y, Color(color, 0.7))
	box(caption, FIELD if focus or owner else PANEL, 7, color if focus or owner else EDGE)
	centered(caption, "Side boosters ×2", 14, color)


func blueprint(design: Dictionary, shape: Dictionary) -> void:
	scene.show_design(design, design.parts.size())
	var lark := "lander" in design
	if lark and not had_lark:
		fit_once = true
		cover = false
	had_lark = lark
	if lark: scene.craft.fairing.visible = cover
	if fit_once:
		scene.fit_bay()
		fit_once = false
	draw_texture_rect(scene.get_texture(), BAY, false)
	draw_rect(BAY, EDGE, false)
	box(Rect2(287, 105, 602, 44), Color("081222db"), 2)
	label(303, 134, "R%03d" % design.revision, 14, SKY, true)
	button("fit", Rect2(352,111,65,32),"Fit  F",FIELD,true,14)
	button("section:open",Rect2(768,111,109,32),"Crew fit   U",FIELD,true,14)
	button("logistics",Rect2(644,111,114,32),"Freight    J",FIELD,true,14)
	var host := link.seat == 1
	var clear_hint := "Start from an empty rocket. Keeps saved designs and mission progress." if host else "The host can clear the shared rocket."
	button("empty", Rect2(425,111,106,32), "Clear all?" if confirm=="empty" else "Clear rocket",
		GOLD if confirm=="empty" else FIELD, host and not design.parts.is_empty(), 14, clear_hint)
	button("starter",Rect2(539,111,95,32),"Confirm?" if confirm=="starter" else ("Starter" if current=="" else "New pod"),FIELD,host,14,
		"Restore the sandbox example." if current=="" else "Start this mission again with just a command pod.")
	var scale := BAY.size.y / scene.camera.size
	var extra: float = shape.fore if cover or not lark else Assembly.Size.LARK_FORE
	var top := scene.socket(0).y-extra*scale*cos(scene.elevation)
	var start := clampf(BAY.position.y + top, 150, 676)
	var stop := clampf(BAY.position.y + scene.socket(design.parts.size()).y, 150, 676)
	line(405, start, 405, stop, MUTED)
	line(399, start, 411, start, MUTED)
	line(399, stop, 411, stop, MUTED)
	label(315, 421, "%.1f m" % (shape.carrier+extra), 16, MUTED, true, 78, HORIZONTAL_ALIGNMENT_RIGHT)
	var next_label := 169.0
	var pair := Assembly.kit(design, "radial")
	var bounds := {}
	var front := 1 if sin(scene.yaw) >= 0 else -1
	if not pair.is_empty():
		for side: int in [-1, 1]:
			var rect := scene.booster_bounds(side, shape.offset, pair)
			rect.position += BAY.position
			bounds[side] = rect
		# Register the far booster, core and near booster in depth order.
		booster_target(pair, -front, bounds[-front])
	if lark:
		button("fairing",Rect2(302,161,146,34),"Expose Lark" if cover else "Show fairing",FIELD,true,14)
		label(308,218,"Launch cover" if cover else "Cruise view",13,SKY,true)
		if cover:
			label(308,239,"Ø %.2f m" % Assembly.width_m(design.lander),13,PAPER)
			label(308,260,"%.0f kg" % Assembly.FAIRING_KG,13,PAPER)
			label(308,281,"Off at 6.5 km",13,MUTED)
	for i in range(-1 if lark else 0,design.parts.size()):
		var p: Dictionary = design.lander if i<0 else design.parts[i]
		var w := Assembly.width_m(p) * scale
		var y := BAY.position.y + (top if i<0 else scene.socket(i).y)
		var h := BAY.position.y + scene.socket(i+1).y-y
		var center := clampf(y + h * 0.5, 151, 675)
		var owner := int(link.state.locks.get(str(p.id), 0))
		var color := (GOLD if owner == 1 else SEA) if owner else (SKY if i<0 else MUTED)
		var text_y := clampf(center, next_label, 662.0 - 34.0 * (design.parts.size() - i - 1))
		next_label = text_y + 34.0
		var half := maxf(w * 0.5 + 4.0, 14.0)
		var hitbox := Rect2(588 - half, y, 2 * half, h).intersection(WORKSPACE)
		var caption_x := clampf(600.0 + w / 2.0, 678, 724)
		var leader := 594 + w / 2
		for rect: Rect2 in bounds.values():
			if rect.end.x > 588 and rect.position.y < text_y + 15 and rect.end.y > text_y - 15:
				caption_x = clampf(rect.end.x + 12, caption_x, 724)
				leader = maxf(leader, rect.end.x + 4)
		var caption := Rect2(caption_x, text_y - 15, 880 - caption_x, 31)
		var focus := false
		if choice == "":
			focus = hot("part:%d" % p.id, hitbox)
			focus = hot("label:%d" % p.id, caption) or focus
			if not pair.is_empty() and bounds[front].has_point(get_local_mouse_position()):
				focus = false
		if focus or owner:
			color = color if owner else PAPER
			if hitbox.has_area():
				draw_rect(Rect2(588 - w / 2 - 5, y - 2, w + 10, h + 4).intersection(WORKSPACE), color, false, 2.0)
			box(caption, Color(color, 0.14), 5)
		if leader < caption_x - 3: line(leader, center, caption_x - 3, text_y, Color(color, 0.55))
		var name_text: String = Assembly.NAMES[p.kind]
		if p.kind=="engine": name_text = Assembly.motor(p).name+" engine"
		if p.kind=="tank": name_text = "Tank  %d%%" % p.get("fill",100)
		if p.kind=="nose": name_text = "Nose adapter" if lark else Assembly.nose_shape(p).name+" nose"
		if owner:
			name_text += " · " + ("You" if owner == link.seat else "Crew")
		label(caption_x + 7, text_y + 6, name_text, 15, color, owner != 0 or focus, caption.size.x - 7)
	if not pair.is_empty() and choice == "":
		booster_target(pair, front, bounds[front])
		booster_label(pair, bounds)
	sockets.clear()
	if choice != "":
		var next_y := 168.0
		var suggested := suggested_socket(design, choice)
		for i in range(shape.ports.size()):
			var y := clampf(BAY.position.y + scene.socket(i).y, 151, 675)
			var socket_y := clampf(y, next_y, 666.0 - 34.0 * (shape.ports.size() - 1 - i))
			next_y = socket_y + 34
			var id := "socket:%d" % i
			var accent := SEA if suggested == i else GOLD
			line(470, socket_y, 581, y, accent, 1.5)
			draw_circle(Vector2(588, y), 5, accent, true, -1.0, true)
			sockets[id] = {"op": "insert", "kind": choice, "revision": design.revision, "slot": i}
			button(id, Rect2(434, socket_y - 16, 37, 32), "+", accent, true, 21)
			if i == suggested:
				box(Rect2(430, socket_y - 20, 45, 40), Color.TRANSPARENT, 11, SEA)
		var cue: String = "Choose a + to snap in your " + Assembly.NAMES[choice].to_lower()
		if suggested >= 0: cue = "Try the teal + to fit the " + Assembly.NAMES[choice].to_lower()
		centered(Rect2(301, 683, 574, 34), cue, 16, SEA if suggested >= 0 else GOLD)
	elif design.parts.is_empty():
		centered(Rect2(305, 377, 560, 36), "Build a new rocket", 21, PAPER)
		centered(Rect2(305, 421, 560, 36), "Pick a core part on the left, then click + to place it.", 16, SEA)
	if choice=="":
		box(Rect2(287, 679, 602, 48), Color("081222d0"), 2)
		var i := 0
		for key_name: String in FlightWorkshop.PAGES:
			var caption: String = FlightWorkshop.PAGES[key_name]
			var accent := SKY if i==0 else FIELD
			if key_name=="tech":
				caption = "Technology   %d RP   T" % Technology.balance(link.state.records,link.state.research)
				if link.state.proposal!="":
					caption = "Crew suggestion    T"
					accent = GOLD
			button("bench:"+key_name,Rect2(300+i*194,686,187,35),caption,accent,true,15)
			i += 1


func suggested_socket(design: Dictionary, kind: String) -> int:
	# A hint, never a constraint. Extra stages and experimental arrangements
	# keep all of their sockets.
	if current == "": return -1
	var kinds: Array = design.parts.map(func(p: Dictionary) -> String: return p.kind)
	if kind in kinds: return -1
	match kind:
		"nose": return 0
		"command": return 1 if not kinds.is_empty() and kinds.front() == "nose" else 0
		"tank": return kinds.find("command") + 1 if "command" in kinds else -1
		"engine": return kinds.rfind("tank") + 1 if "tank" in kinds else -1
	return -1


func assembly_guide(steps: Array, fitted: Array) -> void:
	var core := steps==FIRST_PARTS
	label(930,174,"Build your rocket" if core else "Mission equipment",22,GOLD,true)
	var pitch := minf(38.0,215.0/steps.size())
	for i in steps.size():
		var kind: String = steps[i]
		var done := kind in fitted
		var row := Rect2(927,190 + i*pitch,308,pitch-4)
		var active := choice == kind
		var hint: String = description(kind)[0] if kind in Assembly.KITS else "Select a + on the drawing to place this part."
		var focus := not done and hot("build:"+kind, row, hint)
		box(row, FIELD.lightened(0.13) if focus else FIELD, 6, SEA if active else EDGE)
		var y := row.get_center().y+6
		label(939,y,"✓" if done else ("×" if active else "+"),17,SEA if done or active else GOLD,true)
		label(966,y,Assembly.NAMES[kind],15,SEA if done else PAPER,true)
		label(1090,y,FIT_HINTS[kind],13,MUTED,false,133,HORIZONTAL_ALIGNMENT_RIGHT)
	var help := "Choose a part, then a + on the rocket. The teal + suggests where it fits."
	if choice == "": help = "Choose a part here or on the left. Release a part after editing so your partner can use it."
	if not core:
		help = "Select a row to fit that part."
		if not link.state.get("pending_freight",{}).is_empty(): help = "Fit Lark to load the planned cargo."
	paragraph(930,208+steps.size()*pitch,303,help,14,MUTED,19)
	if not core and steps.size()<=3:
		label(930,351,"FLIGHT GOAL",13,SKY,true)
		paragraph(930,375,303,Program.FLIGHTS[current].goal,14,PAPER,19)


func choose_engine() -> void:
	label(930,174,"Choose a first engine",21,GOLD,true)
	var engines := ["swift","kestrel"]
	for engine: String in ["ibis","osprey","heron","petrel"]:
		if Technology.allowed(engine,link.state.research): engines.append(engine)
	if engines.size()>2:
		for i in range(engines.size()):
			var id: String = engines[i]
			var item: Dictionary = Assembly.MOTORS[id]
			var area := Rect2(927,191+i*35,308,32)
			var active := hot("fit_motor:"+id,area,"%.0f kg    ·    %.0f m/s exhaust    ·    %.1f kg/s at full power" % [item.mass,item.exhaust,item.thrust/item.exhaust])
			box(area,FIELD.lightened(0.1) if active else FIELD,7,PAPER if active else EDGE)
			label(944,area.position.y+24,item.name,16,PAPER,true)
			label(1045,area.position.y+24,"%.0f kN   ·   %.0f kg" % [item.thrust/1000,item.mass],14,MUTED)
			label(1204,area.position.y+25,"+",18,SEA,true)
		label(930,425,"Fit parachutes in Equipment.",15,MUTED)
		return
	for i in range(2):
		var model: String = engines[i]
		var motor: Dictionary = Assembly.MOTORS[model]
		var y := 198+i*84
		var tile := Rect2(927,y,308,75)
		var hover := hot("fit_motor:"+model,tile,"Fit "+motor.name+" below the tank. Select it again to change engines.")
		box(tile,FIELD.lightened(0.1) if hover else FIELD,9,PAPER if hover else EDGE)
		for j in range(motor.bells):
			Art.part(self,"engine",Rect2(941+j*18,y+20,32 if i==0 else 17,33))
		label(990,y+29,"%s    ·    %.0f kN" % [motor.name,motor.thrust/1000.0],17,PAPER,true)
		label(1204,y+29,"+",20,SEA,true)
		label(990,y+54,"Longer burn, gentler climb" if i==0 else "More lift, faster fuel use",14,MUTED)
	paragraph(930,385,300,"Fit parachutes in Equipment. Select the tank for fuel or the nose for drag.",15,MUTED,20)


func nose_profiles(design: Dictionary) -> void:
	var i := 0
	for profile: String in Assembly.NOSES:
		var shape: Dictionary = Assembly.NOSES[profile]
		var x := 927+105*i
		var area := Rect2(x,188,98,105)
		var active: bool = selected.get("profile","ogive")==profile
		var hover := hot("profile:"+profile,area,"Cd measures drag. A lower value reduces air resistance at the same speed and diameter.")
		box(area,FIELD if active or hover else PANEL,7,PAPER if hover else (SEA if active else EDGE))
		Art.part(self,"nose",Rect2(x+34,196,30,26),SEA if active else Art.SILVER,profile)
		centered(Rect2(x,225,98,20),shape.name,15,SEA if active else PAPER)
		centered(Rect2(x,247,98,18),"%.0f kg" % shape.mass,14,PAPER,false)
		centered(Rect2(x,268,98,18),"Cd  %.2f" % shape.cd,14,MUTED,false)
		i += 1
	var note := "Less mass helps at liftoff. Less drag helps when you fly fast in thick air."
	if "lander" in design: note = "Lark’s cover takes the airflow on ascent. The nose underneath still adds mass."
	paragraph(930,312,301,note,14,MUTED,18)


func motors() -> void:
	label(930,195,"Motor",13,MUTED,true)
	label(1033,195,"Thrust",13,MUTED,true)
	label(1113,195,"Flow",13,MUTED,true)
	label(1196,195,"Dry",13,MUTED,true)
	var i := 0
	var pair: bool = selected.kind=="radial"
	for model: String in Assembly.MOTORS:
		if not Assembly.fits_motor(selected.kind,model): continue
		var motor: Dictionary = Assembly.MOTORS[model]
		var y := 201+22*i
		i += 1
		var active: bool = selected.get("motor","heron")==model
		var ready := current=="" or Technology.allowed(model,link.state.research)
		var locked := pair and model!="pipit" and current!="" and not Technology.allowed("radial",link.state.research)
		if locked: ready = false
		var rect := Rect2(926,y,309,21)
		var hint := "Per engine    ·    %.0f m/s exhaust speed. Higher values give more delta-v for the same fuel fraction." % motor.exhaust
		if model=="pipit": hint = "Solid motor. Fixed 1.2 m bore. Length alone sets the charge and burn time."
		var node := "radial" if locked else model
		if not ready: hint = "View "+Technology.NODES[node].name+" in Technology."
		var hover := hot("motor:"+model if ready else "bench:tech:"+node+(":"+model if locked else ""),rect,hint)
		var tone := SEA if active else (PAPER if ready else MUTED)
		box(rect,FIELD if hover or active else PANEL,5,PAPER if hover else (SEA if active else EDGE))
		y -= 2
		label(932,y+18,"Pipit solid" if model=="pipit" else motor.name,14,tone,true)
		label(1033,y+18,"14.5 kN" if model=="pipit" else "%.0f kN" % (motor.thrust/1000.0),13,tone)
		if not ready: label(1113,y+18,"Locked   ›",13,MUTED)
		else:
			label(1113,y+18,"%.1f kg/s" % (motor.thrust/motor.exhaust),13,tone)
			label(1190,y+18,"%.0f kg" % motor.mass,13,tone)


func inspector(design: Dictionary, shape: Dictionary) -> void:
	var color := GOLD if link.seat == 1 else SEA
	box(Rect2(910, 104, 342, 342), PANEL, 12, EDGE)
	var steps := []
	var fitted_kinds: Array = []
	if current!="":
		fitted_kinds = (design.parts+Assembly.fittings(design)).map(func(p: Dictionary) -> String: return p.kind)
		# Staging is the crew’s choice. A second tank or engine cannot tick
		# off another item, and removing equipment brings its row back.
		for group: Array in [FIRST_PARTS,Program.FLIGHTS[current].parts]:
			if not group.all(func(kind: String) -> bool: return kind in fitted_kinds):
				steps = group
				break
	var waiting: bool = current=="hop" and "command" in fitted_kinds and "nose" in fitted_kinds and "engine" not in fitted_kinds and design.parts[-1].kind=="tank"
	var building := selected.is_empty() and not steps.is_empty()
	label(930,136,Program.FLIGHTS[current].name.to_upper() if building else ("FLIGHT BRIEF" if selected.is_empty() and current!="" else "INSPECTOR"),14,MUTED,true)
	if selected.is_empty() and not building and design.get("lander",{}).get("payload")=="scout":
		button("trail:open",Rect2(1096,113,139,34),"Inspect Trail",FIELD,true,14,"View the shared rover or reserve Lark to change parts.")
	if selected.is_empty() and waiting:
		choose_engine()
	elif building:
		assembly_guide(steps,fitted_kinds)
	elif selected.is_empty() and current!="":
		var item: Dictionary = Program.FLIGHTS[current]
		label(930,175,item.name,21,GOLD,true)
		paragraph(930,209,302,item.goal,16,PAPER,21)
		label(930,304,"WHAT TO WATCH",13,SKY,true)
		paragraph(930,332,302,item.why,15,MUTED,20)
	elif selected.is_empty():
		label(930, 182, "Select a part", 23, PAPER, true)
		label(930, 218, "Choose a fuel tank in the drawing", 16, MUTED)
		label(930, 243, "to change its size and capacity.", 16, MUTED)
		line(930, 282, 1232, 282)
		label(930, 325, "Host reservation", 16, GOLD, true)
		label(930, 362, "Guest reservation", 16, SEA, true)
		label(930, 405, "Only the holder can edit a part.", 15, MUTED)
	else:
		var drive: bool = selected.kind=="engine" or (selected.kind=="radial" and radial_engines)
		var nameplate: String = Assembly.NAMES[selected.kind]
		if selected.kind=="engine": nameplate = Assembly.motor(selected).name+" engine"
		if selected.kind=="radial": nameplate = Assembly.motor(selected).name+" pair"
		label(930, 165 if drive else 175, "%s  #%d" % [nameplate, selected.id], 20 if drive else 21, color, true)
		if selected.kind in Assembly.OPTIONS and not Assembly.solid(selected):
			var upgrade: String = Assembly.OPTIONS[selected.kind]
			var node: Dictionary = Technology.NODES[upgrade]
			var installed: bool = "option" in selected
			var known: bool = current=="" or (upgrade in link.state.research)
			var hint: String = node.detail if known else "View "+node.name+" in Technology."
			var title: String = node.name+("  ✓" if installed else ("  +" if known else "  ›"))
			box(Rect2(919,111,184,35),PANEL,2)
			button("upgrade" if known else "bench:tech:"+upgrade,Rect2(927,114,173,31),title,SEA if installed else FIELD,true,14,hint)
		if selected.kind=="radial":
			button("motor_tab",Rect2(1111,114,122,31),"Tanks" if drive else "Engines  ×2",FIELD,true,14)
		if selected.kind=="tank":
			button("copy_tank",Rect2(1111,114,122,31),"+  Copy tank",FIELD,design.parts.size()<Assembly.MAX_PARTS,14,"Copy this tank, finish and load below it.")
		if drive:
			motors()
		elif selected.kind=="nose":
			nose_profiles(design)
		elif Assembly.solid(selected):
			stepper(188,"Length","length",Assembly.MIN_LENGTH,Assembly.MAX_LENGTH)
			var stage: Dictionary = Assembly.stages(design)[0]
			label(930,256,"%.0f kg solid   ·   %.1f s burn" % [stage.fuel,stage.fuel/stage.flow],16,SEA,true)
			paragraph(930,285,302,"Fixed 1.2 m bore. Once lit, both motors burn until empty. Drop them with Space and start the core with Z.",14,MUTED,19)
		elif selected.kind in ["tank", "radial"]:
			stepper(188, "Length", "length", Assembly.MIN_LENGTH, Assembly.MAX_LENGTH)
			stepper(232, "Diameter", "diameter", Assembly.MIN_DIAMETER, Assembly.MAX_DIAMETER)
			var fill := int(selected.get("fill",100))
			label(930,303,"Fuel load",16,MUTED)
			button("fuel:"+str(fill-5),Rect2(1052,276,40,40),"−",FIELD,fill>5,21)
			centered(Rect2(1092,276,100,40),"%d%%" % fill,16,SEA)
			button("fuel:"+str(fill+5),Rect2(1192,276,40,40),"+",FIELD,fill<100,21)
			label(930,334,"%.0f / %.0f kg fuel    ·    %.0f kg dry" % [Assembly.fuel_kg(selected),Assembly.capacity_kg(selected),Assembly.dry_kg(selected)],14,PAPER)
		elif selected.kind=="bay":
			label(930,214,"LOAD   /   %.0f kg payload" % Assembly.LOAD_MASS[selected.payload],15,MUTED,true)
			for j in range(Assembly.PAYLOADS.size()):
				var key_name: String = Assembly.PAYLOADS[j]
				var fitted: bool = selected.payload==key_name
				button("cargo:"+key_name,Rect2(930+j%2*157,230+floori(j/2.0)*44,145,37),Assembly.LOAD_NAMES[key_name],SEA if fitted else FIELD,true,14)
		elif selected.kind=="lander" and "manifest" in selected:
			var plan: Dictionary = selected.manifest
			label(929,209,("XL   ·   Twin racks" if Program.Cargo.wide(plan) else "Single rack")+"   ·   %.0f kg fuel" % shape.reserve,14,SKY,true)
			for j in range(plan.slots.size()):
				var item: Dictionary = plan.slots[j]
				var destination: String = Program.Cargo.ROUTE_NAMES[Program.Cargo.ROUTES.find(item.route)]
				label(929,239+27*j,("A    " if j==0 else "B    ")+Program.Cargo.NAMES[item.kind],15,PAPER,true)
				label(1104,239+27*j,destination,14,MUTED,false,127,HORIZONTAL_ALIGNMENT_RIGHT)
			label(929,296,"%.0f kg out    ·    %.0f kg home" % [Program.Cargo.mass(Program.Cargo.loaded(plan)),plan.back*Program.Cargo.CASE_KG],15,MUTED)
			button("logistics:edit",Rect2(927,309,187,36),"Edit freight plan    J",FIELD,true,15)
			button("freight:empty",Rect2(1122,309,110,36),"Unload",FIELD,true,15,"Clear Lark’s racks and keep the lander on your rocket.")
		elif selected.kind=="lander":
			var cargo: String = selected.payload
			var loads := Assembly.FREIGHT.duplicate()
			if current!="" and not Technology.allowed("trail",link.state.research):
				loads.erase("scout")
			var idx := loads.find(cargo)
			label(930,208,"FREIGHT    /    %.0f kg" % Assembly.freight_kg(cargo,selected),14,MUTED,true)
			for j in [-1,1]:
				var key_name: String = loads[posmod(idx+j,loads.size())]
				button("freight:"+key_name,Rect2(930 if j<0 else 1191,217,41,38),"‹" if j<0 else "›",FIELD,true,20,Assembly.MANIFEST[key_name])
			centered(Rect2(975,217,212,38),Assembly.MANIFEST[cargo],16,SEA)
			label(930,283,"%.2f m stage   ·   %d kg fuel   ·   %d kg wet" % [Assembly.length_m(selected),shape.reserve,Assembly.dry_kg(selected)+shape.reserve],14,PAPER,true)
			if cargo in Program.Outpost.SUPPLIES:
				var pack: Dictionary = Program.Outpost.SUPPLIES[cargo]
				label(930,313,"Food %.0f kg    ·    Water %.0f L" % [pack.food,pack.water],15,MUTED)
				label(930,339,"Oxygen %.0f kg    ·    Cells %.0f kWh" % [pack.air,pack.power],15,MUTED)
			elif cargo=="scout":
				var kit: Dictionary = selected.get("rover_kit",Assembly.TrailKit.STOCK)
				button("trail:open",Rect2(930,299,302,43),"Build Trail    ·    %d / 5 parts" % kit.size(),SEA if kit.size()==5 else GOLD,true,16)
			elif cargo=="empty" and current=="scout":
				button("freight:scout",Rect2(930,299,302,43),"Load Trail frame",GOLD,true,16)
			else:
				label(930,313,"Twin engines    ·    19 kN combined",15,MUTED)
				label(930,339,"Separates above the return pod.",15,MUTED)
			if current=="":
				var hint := "Fly Lark in Oru orbit"
				if cargo!="empty": hint = "Free survey   ·   Choose a site" if cargo=="scout" else "Trial delivery   ·   Pick a landing in orbit"
				for required: String in ["solar","radio","port"]:
					if Assembly.kit(design,required).is_empty():
						hint = "To land, fit "+Assembly.NAMES[required].to_lower()
						break
				label(930,364,hint,14,GOLD)
		elif selected.kind in Assembly.KITS:
			var notes := description(selected.kind)
			label(930, 226, notes[0], 16, MUTED)
			label(930, 253, notes[1], 16, MUTED)
			label(930, 308, "%.0f kg   /   Mounted on #%d" % [Assembly.dry_kg(selected), Assembly.anchor(design.parts, selected.kind)], 16, PAPER, true)
		else:
			label(930, 230, "%.2f m long   /   %.2f m wide" % [Assembly.length_m(selected), Assembly.width_m(selected)], 16, MUTED)
			label(930, 267, "%.0f kg dry mass" % Assembly.dry_kg(selected), 16, PAPER, true)
			label(930, 320, "This part has a fixed size.", 15, MUTED)
		if selected.kind in Assembly.PAINTABLE:
			var finish: String = selected.get("finish", "Porcelain")
			label(930, 360, "Finish   ·   " + finish, 14, MUTED)
			for i in range(Assembly.FINISHES.size()):
				var coating: String = Assembly.FINISHES[i]
				var paint: Color = [Color("eef1ed"), Color("a4b1bf"), Color("364556"), Color("b55032")][i]
				var swatch := Rect2(1089 + i * 37, 340, 32, 27)
				var hover := hot("paint:" + coating, swatch, "Apply " + coating + " finish")
				box(swatch, paint, 6, PAPER if hover else EDGE)
				if finish == coating:
					box(swatch.grow(2), Color.TRANSPARENT, 7, GOLD)
		button("release", Rect2(930, 378, 145, 46), "Release")
		button("delete", Rect2(1087, 378, 145, 46), "Remove pair" if selected.kind == "radial" else "Remove", Color("542e39"),true,16,
			"Remove both side boosters. You can also press Delete." if selected.kind=="radial" else "Remove this part or press Delete.")
	label(912, 481, "Flight check", 22, PAPER, true)
	var unit: Dictionary = Assembly.stages(design)[0]
	if unit.thrust>0:
		var tone := SEA if unit.twr>1.0 else RED
		var hover := hot("bench:range:weight",Rect2(1062,450,188,39),"Full thrust divided by launch weight. Above 1 lifts off. Open the range for a stage breakdown.")
		label(1062,480,"Thrust / weight   %.2f" % unit.twr,15,PAPER if hover else tone,true,188,HORIZONTAL_ALIGNMENT_RIGHT)
	label(912, 512, "Wet mass", 16, MUTED)
	label(1080, 512, "%.2f t" % ((shape.dry + shape.fuel) / 1000), 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	label(912, 539, "Fuel   ·   Ship / Lark" if shape.reserve>0 else "Fuel loaded", 16, MUTED)
	var fuel_text := "%.0f / %.0f kg" % [shape.fuel-shape.reserve,shape.reserve] if shape.reserve>0 else "%.0f kg" % shape.fuel
	label(1080, 539, fuel_text, 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	var issue := Assembly.check(design)
	var budget := Assembly.ideal_delta_v(design) if issue == "" else 0.0
	label(912, 566, "Carrier Δv" if shape.reserve>0 else "Ideal Δv", 16, MUTED)
	label(1080, 566, "%.0f m/s" % budget if issue == "" else "—", 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	if issue=="":
		issue = Program.preflight(current,design,link.state.records,link.state.outpost,link.state.research)
	var warning := bench.warning(design,current) if issue=="" else ""
	if waiting and not selected.is_empty(): issue = "Release this part to choose the first engine."
	if issue != "" or warning!="":
		paragraph(912,590,340,issue if issue!="" else warning,14,GOLD,18)
	elif current!="" and not link.state.timing.is_empty() and not link.state.guided:
		label(912,600,"Hand cutoff cue    ·    %.1f s after release" % link.state.timing.seconds,15,SEA,true)
	elif current!="":
		label(912,600,"Ready    /    "+Program.FLIGHTS[current].name,16,SEA,true)
	elif Assembly.kit(design, "chute").is_empty() or Assembly.kit(design, "shield").is_empty():
		label(912, 600, "Return needs a shield and chutes", 16, GOLD, true)
	elif "lander" in design and (Assembly.kit(design,"radio").is_empty() or Assembly.kit(design,"solar").is_empty()):
		label(912, 600, "Lark needs radio and solar wings", 16, GOLD, true)
	elif budget < 1300.0:
		label(912, 600, "Low fuel margin for Oru", 16, GOLD, true)
	else:
		label(912, 600, "Ready   /   %d stages" % Assembly.stages(design).size()+(" + Lark" if shape.reserve>0 else ""), 16, SEA, true)

	var saved: bool = link.state.saved_revision == design.revision
	button("save_design", Rect2(910, 621, 156, 40), "Saved" if saved else "Save design", FIELD, not saved, 15)
	if current!="" and "guidance" not in link.state.research:
		button("bench:tech:guidance",Rect2(1076,621,176,40),"Guidance    ·    1 RP",FIELD,true,15,"Optional ascent assist. You can fly by hand. Open Technology to learn more.")
	else:
		button("guidance", Rect2(1076, 621, 176, 40), "Ascent assist   " + ("ON" if link.state.guided else "OFF"), FIELD, link.state.pilot == link.seat, 15,"Pilot cuts thrust and stages by hand when off. Click to switch.")
	var piloting: bool = link.state.pilot == link.seat
	button("launch", Rect2(910, 673, 342, 55), "Go to launch pad" if piloting else "Waiting for pilot", GOLD, piloting and issue == "", 20)


func stepper(y: int, title: String, field: String, low: float, high: float) -> void:
	if current!="":
		var limit := Technology.limits(link.state.research)
		high = roundf((limit.x if field=="length" else limit.y)*10.0)/10.0
	label(930, y + 27, title, 16, MUTED)
	button("minus:" + field, Rect2(1052, y, 40, 40), "−", FIELD, selected[field] > low, 21)
	centered(Rect2(1092, y, 100, 40), "%.1f m" % selected[field], 16, PAPER)
	button("plus:" + field, Rect2(1192, y, 40, 40), "+", FIELD, selected[field] < high, 21)


func close_section() -> void:
	trail.close(self)
	if section:
		section.queue_free()
		section = null
		scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		focus_id = ""


func press(id: String) -> void:
	var param := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"trail":
			if param=="open":
				dragging = false
				trail.open(self)
			else: trail.press(self,id)
		"bench":
			dragging = false
			bench.press(self,id)
		"fit_motor":
			var d: Dictionary = link.state.design
			link.send({"op":"insert","slot":d.parts.size(),"kind":"engine","revision":d.revision,"motor":param})
			choice = ""
		"motor":
			link.send({"op":"motor","id":selected.id,"motor":param})
		"profile":
			link.send({"op":"profile","id":selected.id,"profile":param})
		"upgrade":
			link.send({"op":"upgrade","id":selected.id,"revision":link.state.design.revision,"enabled":"option" not in selected})
		"copy_tank":
			link.send({"op":"copy_tank","id":selected.id,"revision":link.state.design.revision})
		"motor_tab":
			radial_engines = not radial_engines
		"fuel":
			link.send({"op":"fill","id":selected.id,"fill":int(param)})
		"logistics":
			dragging = false
			panning = false
			logistics.open(self,"" if id in ["logistics","logistics:edit"] else param)
		"ship": logistics.press(self,id)
		"plan": desk.board.press(self,param)
		"site_plan": desk.board.open(self,false)
		"builder_lab":
			if "builder" in link.state.practices:
				link.send({"op":"rover_lab","exercise":"builder","site":maxi(0,link.state.outpost.site)})
		"section":
			if not section:
				section = Section.new()
				add_child(section)
				section.start()
				scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if param=="open":
				param = "cabin" if not Assembly.kit(link.state.design,"cabin").is_empty() else "command"
			section.show_cabin(param,Section.crew_rover(link.state))
		"fit_close":
			close_section()
		"fit_load":
			if section: section.preview_freight()
		"fit_top":
			section.toggle_overhead()
		"campus","campus_home":
			open_campus()
		"research":
			open_campus(true)
		"network","orbit_feed","site_feed":
			desk.watch(self,id!="site_feed")
		"visit": desk.show_visit(self,int(param))
		"assay": desk.inspect_sample(self,int(param))
		"reset_feed":
			desk.scope.reset()
		"crop","pack","run_shift":
			desk.select(self,id)
		"load_supply":
			# The life-support desk selects the cargo. The crew still decides
			# which rocket to use before committing the order.
			logistics.open(self,"sustain")
			logistics.draft.suggestion = ""
			logistics.draft.plan = Assembly.Cargo.plan(desk.load_choice)
			if desk.load_choice in link.state.outpost.freight.rack:
				logistics.draft.plan.slots[0].route = "fetch"
		"eva_lab":
			var kind := lessons.exercise() if browsing else "loft"
			if kind in link.state.practices: link.send({"op":"eva_lab","kind":kind})
		"rover_lab":
			if "practice" in link.state.practices: link.send({"op":"rover_lab"})
		"program","missions_now":
			logistics.close(self)
			if id=="program" and browsing and bench.page!="":
				bench.close(self)
				return
			if id.begins_with("program:"):
				if not browsing: open_program()
				lessons.switch_page(param,link.state.records)
			else: open_program()
		"hangar_view","assembly_now":
			leave_campus()
			browsing = false
		"return_program":
			link.send({"op":"return_program","revision":link.state.design.revision})
			if link.state.assignment!="":
				prepare_hangar()
				browsing = false
		"prepare","keep_rocket","free_flight":
			var intended := lessons.selected if id!="free_flight" else ""
			link.send({"op":"assignment","id":intended,"keep":id=="keep_rocket","revision":link.state.design.revision})
			if link.state.assignment==intended and not 2 in link.state.locks.values():
				prepare_hangar()
				browsing = false
		"brief","need","replay":
			bench.close(self)
			logistics.close(self)
			if not browsing: open_program()
			lessons.choose(param,id.begins_with("brief:"))
		"equipment","modules":
			modules = id=="modules"
		"freight":
			link.send({"op":"load_lander","payload":param,"id":selected.id})
		"cargo":
			link.send({"op":"load_bay","payload":param,"id":selected.id})
		"fit":
			scene.fit_bay()
		"fairing":
			cover = not cover
		"load_design", "resume", "record", "finish", "empty", "starter":
			if confirm != id or confirm_revision != link.state.design.revision or clock - confirm_at > 4.0:
				confirm = id
				confirm_at = clock
				confirm_revision = link.state.design.revision
				if id == "empty":
					link.inform("Press Clear all to remove every part. Your saved designs and progress will stay.")
				else:
					link.inform("Press again to replace the shared rocket. Unsaved changes will be lost.")
			else:
				confirm = ""
				choice = ""
				link.send({"op": id, "revision": confirm_revision})
		"save_design":
			link.send({"op": id})
		"guidance":
			link.send({"op": "assist", "enabled": not link.state.guided})
		"launch":
			link.send({"op": "launch", "revision": link.state.design.revision, "guided": link.state.guided})
		"leave":
			link.stop()
		"pass", "release":
			link.send({"op": id})
		"delete":
			link.send({"op": "delete", "id": selected.id})
		"paint":
			link.send({"op": "finish_part", "id": selected.id, "finish": param})
		"part", "label", "booster":
			radial_engines = false
			link.send({"op": "reserve", "id": int(param)})
		"minus", "plus":
			var cmd := {"op": "resize", "id": selected.id, "length": selected.length, "diameter": selected.diameter}
			cmd[param] = roundf(cmd[param] * 10 + (1 if id.begins_with("plus") else -1)) / 10.0
			link.send(cmd)
		"kit":
			radial_engines = false
			choice = ""
			var item := Assembly.kit(link.state.design, param)
			if item.is_empty():
				var cmd := {"op": "attach", "kind": param, "revision": link.state.design.revision}
				if param=="radial" and current!="" and not Technology.allowed("radial",link.state.research): cmd.motor = "pipit"
				link.send(cmd)
			else:
				link.send({"op": "reserve", "id": item.id})
		"build":
			if param in Assembly.KITS:
				modules = param in Assembly.MODULES
				press("kit:"+param)
			else:
				press("add:"+param)
		"add":
			choice = param if choice != param else ""
		"cancel":
			choice = ""
		"socket":
			if id in sockets:
				link.send(sockets[id])
				choice = ""


func key(code: Key, echo: bool) -> void:
	if trail.scene:
		if not echo: trail.key(self,code)
		return
	if bench.page!="":
		if bench.page=="tech" and code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_ENTER]:
			if not echo or code!=KEY_ENTER: bench.tree.key(self,code)
			return
		if echo and code not in [KEY_LEFT,KEY_RIGHT]: return
		match code:
			KEY_ESCAPE: press("bench:close")
			KEY_T: press("bench:tech")
			KEY_R: press("bench:range")
			KEY_Y: press("bench:shelf")
			KEY_P: press("program")
			KEY_LEFT,KEY_RIGHT:
				if bench.page=="range": press("bench:time:"+("-0.5" if code==KEY_LEFT else "0.5"))
		return
	if logistics.showing:
		if echo: return
		match code:
			KEY_J,KEY_ESCAPE: logistics.close(self)
			KEY_P: press(logistics.map_button(self))
			KEY_K: open_campus()
		return
	if on_campus and desk.board.showing:
		if not echo or code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: desk.board.key(self,code)
		return
	if echo:
		return
	if section:
		if code in [KEY_ESCAPE,KEY_U]: close_section()
		elif code==KEY_T: press("fit_top")
		return
	if code==KEY_E and (on_campus or browsing) and link.seat==1:
		press("eva_lab")
		return
	if code==KEY_K:
		open_campus()
		return
	if code==KEY_J:
		press("logistics:stock" if on_campus and desk.research else "logistics")
		return
	if on_campus:
		match code:
			KEY_P: open_program()
			KEY_T: press("bench:tech")
			KEY_V: press("hangar_view")
			KEY_C:
				if desk.tracking: desk.scope.reset()
			KEY_R: press("rover_lab")
			KEY_B:
				if desk.tracking or desk.research: press("site_plan")
				elif link.seat==1: press("builder_lab")
			KEY_ESCAPE:
				if desk.research or desk.tracking: open_campus()
				else: leave_campus()
		return
	if code==KEY_T:
		press("bench:tech")
		return
	if browsing:
		if code in [KEY_P,KEY_ESCAPE]:
			browsing = false
		elif code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			lessons.neighbour({KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}[code])
		return
	if code==KEY_P:
		open_program()
		return
	if code==KEY_U:
		press("section:open")
		return
	if code==KEY_R or code==KEY_Y:
		press("bench:range" if code==KEY_R else "bench:shelf")
		return
	if code == KEY_F:
		scene.fit_bay()
	elif code == KEY_LEFT or code == KEY_RIGHT:
		scene.orbit_drag(Vector2(24 if code == KEY_LEFT else -24, 0))
	elif code == KEY_ESCAPE:
		if choice != "":
			choice = ""
		else:
			press("release")
	elif code in [KEY_DELETE, KEY_BACKSPACE] and not selected.is_empty():
		press("delete")
