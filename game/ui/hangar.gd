# SPDX-License-Identifier: Apache-2.0
extends "res://game/ui/surface.gd"

const Studio := preload("res://game/world/studio.gd")
const Section := preload("res://game/world/crew_fit.gd")
const CampusDesk := preload("res://game/ui/campus_desk.gd")
var desk := CampusDesk.new()
var on_campus := false
var section: Section
const Program := preload("res://game/model/program.gd")
const MissionMap := preload("res://game/ui/program_map.gd")
const FreightDesk := preload("res://game/ui/freight_desk.gd")
var logistics := FreightDesk.new()
const BAY := Rect2(286, 104, 604, 624)

var scene := Studio.new()
var dragging := false
var panning := false
var drag_distance := 0.0
var confirm := ""
var confirm_at := 0.0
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
	if link.show_program:
		link.show_program = false
		open_program(true)
		if current=="" and link.state.get("lunar_start",false) and not link.state.outpost.grid:
			lessons.switch_page("freight",link.state.records)
	if current!="":
		prepare_hangar()
	if link.show_campus:
		link.show_campus = false
		open_campus()


func open_campus(lab: bool=false) -> void:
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
	logistics.close(self)
	leave_campus()
	close_section()
	browsing = true
	dragging = false
	focus_id = ""
	lessons.open(link.state,next)


func prepare_hangar() -> void:
	logistics.close(self)
	leave_campus()
	close_section()
	choice = ""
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
	if logistics.showing:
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
	if on_campus:
		desk.draw(self)
		return
	if browsing:
		lessons.draw(self)
		return
	if section:
		section.draw_section(self)
		return
	if clock - confirm_at > 4.0:
		confirm = ""
	header("")
	button("program",Rect2(248,19,195,41),"Missions    %d / %d    P" % [link.state.records.size(),Program.FLIGHTS.size()],SEA,true,16)
	var design: Dictionary = link.state.design
	var shape := Assembly.geometry(design)
	selected = {}
	for p: Dictionary in design.parts + Assembly.fittings(design):
		if link.state.locks.get(str(p.id)) == link.seat:
			selected = p
	palette()
	blueprint(design, shape)
	inspector(design, shape)
	footer("Select a part to reserve it. Your crewmate can work on a different part." if current=="" else Program.FLIGHTS[current].crew)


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
		var focus := hot("add:" + kind, rect, "Select a + on the drawing to insert and snap this part.")
		var active := choice == kind
		box(rect, FIELD if active or focus else PANEL, 7, GOLD if active else (SKY if focus else EDGE))
		var h := 26.0 if kind == "tank" else (9.0 if kind == "decoupler" else 20.0)
		Art.part(self, kind, Rect2(44, y + 20 - h * 0.5, 21, h))
		label(82, y + 25, Assembly.NAMES[kind], 15, GOLD if active else PAPER, true)
		label(234, y + 26, "×" if active else "+", 20, GOLD if active else MUTED)
	button("equipment",Rect2(28,364,118,31),"Equipment",FIELD if modules else SKY,true,14)
	button("modules",Rect2(151,364,114,31),"Modules",SKY if modules else FIELD,true,14)
	var list := Assembly.MODULES if modules else Assembly.STANDARD
	for i in range(list.size()):
		var kind: String = list[i]
		var item := Assembly.kit(design, kind)
		var y := 400.0 + i * (31.7 if modules else 37.0)
		var rect := Rect2(28, y, 237, 29 if modules else 34)
		var ready := current=="" or Program.allowed(kind,link.state.records)
		var focus := ready and hot("kit:" + kind, rect, description(kind)[0])
		var owner := int(link.state.locks.get(str(item.get("id", -1)), 0))
		var needed: bool = current!="" and kind in Program.FLIGHTS[current].parts and item.is_empty()
		var tone := (GOLD if owner == 1 else SEA) if owner else (SKY if focus else (GOLD if needed else EDGE))
		box(rect, FIELD if focus or owner else PANEL, 7, tone)
		if modules: y -= 2.5
		Art.equipment(self, kind, Vector2(54, y + 17))
		label(82, y + 22, Assembly.NAMES[kind], 15, tone if owner or needed else (PAPER if ready else MUTED), true)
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
			return ["Measures local gravity in m/s².", "Restore power on a spacewalk."]
		"light":
			return ["Tracks sunlight and eclipses.", "Restore power on a spacewalk."]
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
	button("fit", Rect2(361,111,65,32),"Fit  F",FIELD,true,14)
	button("section:open",Rect2(768,111,109,32),"Crew fit   U",FIELD,true,14)
	button("logistics",Rect2(644,111,114,32),"Freight    J",FIELD,true,14)
	if link.seat == 1:
		button("empty",Rect2(435,111,95,32),"Confirm?" if confirm=="empty" else "Empty bay",FIELD,true,14)
		button("starter",Rect2(539,111,95,32),"Confirm?" if confirm=="starter" else ("Starter" if current=="" else "Reset kit"),FIELD,true,14)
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
		var visible := Rect2(288, 150, 600, 526)
		var hitbox := Rect2(490, y, 174, h).intersection(visible)
		var caption := Rect2(678, text_y - 15, 194, 31)
		var focus := false
		if choice == "":
			focus = hot("part:%d" % p.id, hitbox)
			focus = hot("label:%d" % p.id, caption) or focus
		if focus or owner:
			color = color if owner else PAPER
			if hitbox.has_area():
				draw_rect(Rect2(588 - w / 2 - 5, y - 2, w + 10, h + 4).intersection(visible), color, false, 2.0)
			box(caption, Color(color, 0.14), 5)
		line(594 + w / 2, center, 675, text_y, Color(color, 0.55))
		var name_text: String = Assembly.NAMES[p.kind]
		if p.kind=="nose" and lark: name_text = "Nose adapter"
		if owner:
			name_text += " · " + ("You" if owner == link.seat else "Crew")
		label(688, text_y + 6, name_text, 15, color, owner != 0 or focus)
	sockets.clear()
	if choice != "":
		var next_y := 168.0
		for i in range(shape.ports.size()):
			var y := clampf(BAY.position.y + scene.socket(i).y, 151, 675)
			var socket_y := clampf(y, next_y, 666.0 - 34.0 * (shape.ports.size() - 1 - i))
			next_y = socket_y + 34
			var id := "socket:%d" % i
			line(470, socket_y, 581, y, GOLD, 1.5)
			draw_circle(Vector2(588, y), 5, GOLD, true, -1.0, true)
			sockets[id] = {"op": "insert", "kind": choice, "revision": design.revision, "slot": i}
			button(id, Rect2(437, socket_y - 15, 34, 30), "+", GOLD, true, 21)
		centered(Rect2(301, 683, 574, 34), "Choose a + to snap in your " + Assembly.NAMES[choice].to_lower(), 16, GOLD)
	elif design.parts.is_empty():
		centered(Rect2(305, 443, 560, 36), "Choose a part to begin.", 18, SEA)
	else:
		box(Rect2(287, 681, 602, 46), Color("081222d0"), 2)
		var caption := "Free flight    /    Drag to orbit    /    Shift-drag to pan    /    Scroll to zoom"
		if current!="":
			caption = Program.FLIGHTS[current].name+"          ·          P   Briefing"
		centered(Rect2(301,685,574,34),caption,14,MUTED if current=="" else GOLD,current!="")


func inspector(design: Dictionary, shape: Dictionary) -> void:
	var color := GOLD if link.seat == 1 else SEA
	box(Rect2(910, 104, 342, 342), PANEL, 12, EDGE)
	label(930,136,"FLIGHT BRIEF" if selected.is_empty() and current!="" else "INSPECTOR",14,MUTED,true)
	if selected.is_empty() and current!="":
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
		label(930, 179, "%s  #%d" % [Assembly.NAMES[selected.kind], selected.id], 22, color, true)
		if selected.kind in ["tank", "radial"]:
			stepper(197, "Length", "length", Assembly.MIN_LENGTH, Assembly.MAX_LENGTH)
			stepper(249, "Diameter", "diameter", Assembly.MIN_DIAMETER, Assembly.MAX_DIAMETER)
			label(930, 329, "%.0f kg fuel   /   %.0f kg dry" % [Assembly.fuel_kg(selected), Assembly.dry_kg(selected)], 16, PAPER)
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
			button("logistics:edit",Rect2(927,309,305,36),"Edit freight plan    J",FIELD,true,15)
		elif selected.kind=="lander":
			var cargo: String = selected.payload
			var idx := Assembly.FREIGHT.find(cargo)
			label(930,208,"FREIGHT    /    %.0f kg" % Assembly.CARGO_KG[cargo],14,MUTED,true)
			for j in [-1,1]:
				var key_name: String = Assembly.FREIGHT[posmod(idx+j,Assembly.FREIGHT.size())]
				button("freight:"+key_name,Rect2(930 if j<0 else 1191,217,41,38),"‹" if j<0 else "›",FIELD,true,20,Assembly.MANIFEST[key_name])
			centered(Rect2(975,217,212,38),Assembly.MANIFEST[cargo],16,SEA)
			label(930,283,"%.2f m stage   ·   %d kg fuel   ·   %d kg wet" % [Assembly.length_m(selected),shape.reserve,Assembly.dry_kg(selected)+shape.reserve],14,PAPER,true)
			if cargo in Program.Outpost.SUPPLIES:
				var pack: Dictionary = Program.Outpost.SUPPLIES[cargo]
				label(930,313,"Food %.0f kg    ·    Water %.0f L" % [pack.food,pack.water],15,MUTED)
				label(930,339,"Oxygen %.0f kg    ·    Cells %.0f kWh" % [pack.air,pack.power],15,MUTED)
			elif cargo=="scout":
				label(930,313,"Trail    %.2f × %.2f m deployed" % [Assembly.Size.ROVER_LENGTH,Assembly.Size.ROVER_WIDTH],15,MUTED)
				label(930,339,"2 seats    ·    %.2f m wheels" % (2*Assembly.Size.TYRE),15,MUTED)
			else:
				label(930,313,"Twin engines    ·    19 kN combined",15,MUTED)
				label(930,339,"Separates above the return pod.",15,MUTED)
			if current=="":
				var hint := "Fly Lark in Oru orbit"
				if cargo!="empty": hint = "Free survey   ·   Choose a site" if cargo=="scout" else "Trial delivery   ·   Copper Ridge"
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
				var nameplate: String = Assembly.FINISHES[i]
				var paint: Color = [Color("eef1ed"), Color("a4b1bf"), Color("364556"), Color("b55032")][i]
				var swatch := Rect2(1089 + i * 37, 340, 32, 27)
				var hover := hot("paint:" + nameplate, swatch, "Apply " + nameplate + " finish")
				box(swatch, paint, 6, PAPER if hover else EDGE)
				if finish == nameplate:
					box(swatch.grow(2), Color.TRANSPARENT, 7, GOLD)
		button("release", Rect2(930, 378, 145, 46), "Release")
		button("delete", Rect2(1087, 378, 145, 46), "Remove", Color("542e39"))
	label(912, 481, "Flight check", 22, PAPER, true)
	label(912, 512, "Wet mass", 16, MUTED)
	label(1080, 512, "%.2f t" % ((shape.dry + shape.fuel) / 1000), 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	label(912, 539, "Fuel   ·   Ship / Lark" if shape.reserve>0 else "Fuel capacity", 16, MUTED)
	var fuel_text := "%.0f / %.0f kg" % [shape.fuel-shape.reserve,shape.reserve] if shape.reserve>0 else "%.0f kg" % shape.fuel
	label(1080, 539, fuel_text, 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	var issue := Assembly.check(design)
	var budget := Assembly.ideal_delta_v(design) if issue == "" else 0.0
	label(912, 566, "Carrier Δv" if shape.reserve>0 else "Ideal Δv", 16, MUTED)
	label(1080, 566, "%.0f m/s" % budget if issue == "" else "—", 16, PAPER, true, 169, HORIZONTAL_ALIGNMENT_RIGHT)
	if issue=="":
		issue = Program.preflight(current,design,link.state.records,link.state.outpost)
	if issue != "":
		paragraph(912,590,340,issue,14,GOLD,18)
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
	button("guidance", Rect2(1076, 621, 176, 40), "Ascent assist   " + ("ON" if link.state.guided else "OFF"), FIELD, link.state.pilot == link.seat and current not in Program.SUBORBITAL+["orbit"], 15)
	var piloting: bool = link.state.pilot == link.seat
	button("launch", Rect2(910, 673, 342, 55), "Go to launch pad" if piloting else "Waiting for pilot", GOLD, piloting and issue == "", 20)


func stepper(y: int, title: String, field: String, low: float, high: float) -> void:
	if current!="":
		var limit := Program.limits(link.state.records)
		high = limit.x if field=="length" else limit.y
	label(930, y + 27, title, 16, MUTED)
	button("minus:" + field, Rect2(1052, y, 40, 40), "−", FIELD, selected[field] > low, 21)
	centered(Rect2(1092, y, 100, 40), "%.1f m" % selected[field], 16, PAPER)
	button("plus:" + field, Rect2(1192, y, 40, 40), "+", FIELD, selected[field] < high, 21)


func close_section() -> void:
	if section:
		section.queue_free()
		section = null
		scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		focus_id = ""


func press(id: String) -> void:
	var param := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"logistics":
			dragging = false
			panning = false
			logistics.open(self,"" if id in ["logistics","logistics:edit"] else param)
		"ship": logistics.press(self,id)
		"plan": desk.board.press(self,param)
		"site_plan": desk.board.open(self,false)
		"builder_lab": link.send({"op":"rover_lab","exercise":"builder","site":maxi(0,link.state.outpost.site)})
		"section":
			if not section:
				section = Section.new()
				add_child(section)
				section.start()
				scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
			if param=="open":
				param = "cabin" if not Assembly.kit(link.state.design,"cabin").is_empty() else "command"
			section.show_cabin(param)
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
		"reset_feed":
			desk.scope.reset()
		"crop","pack","run_shift":
			desk.select(self,id)
		"load_supply":
			link.send({"op":"assignment","id":"sustain","payload":desk.load_choice})
			if link.state.assignment=="sustain" and not 2 in link.state.locks.values():
				prepare_hangar()
		"eva_lab":
			var kind: String = {"truss":"truss","pier":"pier"}.get(lessons.selected,"loft") if browsing else "loft"
			link.send({"op":"eva_lab","kind":kind})
		"rover_lab":
			link.send({"op":"rover_lab"})
		"program","missions_now":
			logistics.close(self)
			if id.begins_with("program:"):
				if not browsing: open_program()
				lessons.switch_page(param,link.state.records)
			else: open_program()
		"hangar_view","assembly_now":
			leave_campus()
			browsing = false
		"prepare","free_flight":
			var intended := lessons.selected if id=="prepare" else ""
			link.send({"op":"assignment","id":intended})
			if link.state.assignment==intended and not 2 in link.state.locks.values():
				prepare_hangar()
				browsing = false
		"brief","need":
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
			if confirm != id:
				confirm = id
				confirm_at = clock
				link.inform("Press again to replace the shared rocket. Unsaved changes will be lost.")
			else:
				confirm = ""
				choice = ""
				link.send({"op": id})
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
		"part", "label":
			link.send({"op": "reserve", "id": int(param)})
		"minus", "plus":
			var cmd := {"op": "resize", "id": selected.id, "length": selected.length, "diameter": selected.diameter}
			cmd[param] = roundf(cmd[param] * 10 + (1 if id.begins_with("plus") else -1)) / 10.0
			link.send(cmd)
		"kit":
			choice = ""
			var item := Assembly.kit(link.state.design, param)
			if item.is_empty():
				link.send({"op": "attach", "kind": param, "revision": link.state.design.revision})
			else:
				link.send({"op": "reserve", "id": item.id})
		"add":
			choice = param if choice != param else ""
		"cancel":
			choice = ""
		"socket":
			if id in sockets:
				link.send(sockets[id])
				choice = ""


func key(code: Key, echo: bool) -> void:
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
	if code == KEY_F:
		scene.fit_bay()
	elif code == KEY_LEFT or code == KEY_RIGHT:
		scene.orbit_drag(Vector2(24 if code == KEY_LEFT else -24, 0))
	elif code == KEY_ESCAPE:
		if choice != "":
			choice = ""
		else:
			press("release")
	elif code == KEY_DELETE and not selected.is_empty():
		press("delete")
