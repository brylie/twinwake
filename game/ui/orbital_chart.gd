# SPDX-License-Identifier: Apache-2.0
extends Control
## A local orthographic camera for the ship, its orbit and the star system.
## No chart samples or camera changes feed the authority.
const Orbit := preload("res://game/model/orbit.gd")
const Profile := preload("res://game/ui/flight_profile.gd")
const Solar := preload("res://game/model/solar.gd")
const Rendezvous := preload("res://game/model/rendezvous.gd")
const Lander := preload("res://game/model/lander.gd")
const Payload := preload("res://game/model/payload.gd")
const Planner := preload("res://game/model/planner.gd")
const Globe := preload("res://game/ui/chart_globe.gdshader")
const Weather := preload("res://game/world/weather.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
const GLOW := 1.055
const Art := preload("res://game/ui/art.gd")
const SEA := Color("58ead4")
const GOLD := Color("ffbf54")
const MUTED := Color("93acc6")
var vessel := {}
var zoom := 1.0
var frame := Basis.IDENTITY
var pan := Vector2.ZERO
var following := false
var profile := false
var trace := Profile.new()
var scale_px := 1.0
var wide := false
var system := false
var focus := Vector2.ZERO
var last_draw := -1
var chart_font: Font = ThemeDB.fallback_font
var captions: Array[Rect2] = []
var local_trial := false
var local_change := 0
var trial_allowed := false
var globe: SubViewport
var paint := ShaderMaterial.new()
var globe_frame := Basis.IDENTITY
var globe_window := Rect2()
var globe_time := -INF
var globe_body := ""


func previewing() -> bool:
	return not system and trial_allowed and (local_trial or vessel.training.id=="orbit")


func change() -> int:
	return int(vessel.training.trial) if vessel.training.id=="orbit" else local_change


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_ship(state: Dictionary, eligible: bool=false) -> void:
	var changed: bool = vessel.is_empty() or vessel.body != state.body or vessel.plan.is_empty() != state.plan.is_empty()
	changed = changed or (not vessel.is_empty() and vessel.training.trial!=state.training.trial) or trial_allowed!=eligible
	trial_allowed = eligible
	vessel = state
	if profile and not Profile.available(state):
		profile = false
		reset_camera()
	if changed and vessel.plan.get("kind") == "align":
		frame = Basis(Vector3.RIGHT,0.46 if vessel.course<0 else -0.46)
	if changed or Time.get_ticks_msec() - last_draw >= 70:
		queue_redraw()


func center() -> Vector2:
	if profile: return trace.graph.get_center()
	return Vector2(size.x*0.5,(size.y-23)*0.5)


func drag(d: Vector2, rotate: bool=false) -> void:
	if rotate and not profile:
		frame = (frame*Basis(Vector3.UP,-d.x*0.007)*Basis(Vector3.RIGHT,-d.y*0.007)).orthonormalized()
	else:
		pan += d
	queue_redraw()


func magnify(factor: float, pointer: Vector2) -> void:
	# The point under the pointer stays under it at every wheel detent.
	var old := zoom
	zoom = clampf(zoom*factor,1.0 if profile else 0.25,8.0 if profile else 64.0)
	pan += (pointer-center()-pan)*(1.0-zoom/old)
	queue_redraw()


func reset_camera() -> void:
	pan = Vector2.ZERO
	following = false
	zoom = 1.0
	frame = Basis.IDENTITY
	if not system and not vessel.is_empty() and vessel.plan.get("kind")=="align":
		frame = Basis(Vector3.RIGHT,0.46 if vessel.course<0 else -0.46)
	# View a polar orbit face-on, too. The system and transfer charts
	# share the equatorial frame of Ardin and Oru.
	if not system and not profile and not vessel.is_empty() and vessel.plan.is_empty() and Orbit.stable(vessel):
		var r := Vector3(vessel.x,vessel.y,vessel.z)
		var v := Vector3(vessel.vx,vessel.vy,vessel.vz)
		var pole := r.cross(v).normalized()
		if absf(pole.z)<0.95:
			var right := Vector3.BACK.cross(pole).normalized()
			frame = Basis(right,pole.cross(right),pole)
	queue_redraw()


func reset() -> void:
	local_trial = false
	local_change = 0
	profile = false
	reset_camera()


func toggle_profile() -> void:
	if system or not Profile.available(vessel): return
	profile = not profile
	reset_camera()


func follow_ship() -> void:
	if profile or system or vessel.plan.get("kind")=="return": return
	if following:
		reset_camera()
		return
	following = true
	pan = Vector2.ZERO
	if Profile.available(vessel):
		# On a short hop, even the top of the arc is only a few pixels
		# above the globe. Put the local horizon below the ship.
		var up := Vector3(vessel.x,vessel.y,vessel.z).normalized()
		var velocity := Vector3(vessel.vx,vessel.vy,vessel.vz)
		var right := velocity.slide(up)
		if right.length()<0.5: right = Orbit.horizon(vessel).x
		right = right.normalized()
		frame = Basis(right,up,right.cross(up)).orthonormalized()
		var a := Orbit.metrics(vessel)
		if a.bound and a.ap<40000.0:
			zoom = clampf(Orbit.R*0.86/maxf(2000,a.ap),1.0,45.0)
	queue_redraw()


func project(x: float, y: float, z: float = 0.0) -> Vector2:
	var point := frame.transposed()*Vector3(x,y,z)
	return focus + Vector2(point.x,-point.y)*scale_px


func draw_globe(body: String, radius: float) -> void:
	# Only refresh the shaded basemap when the chart is turned or the
	# weather moves. Paths and annotations remain full-resolution curves.
	var r := Vector2.ONE*(radius*GLOW)
	var surface_rect := Rect2(focus-r,r*2.0)
	var visible_rect := surface_rect
	if r.x>size.y*0.5:
		# Resolve just the visible surface at close zoom, including the
		# thin limb under a short flight, instead of magnifying texels.
		visible_rect = visible_rect.intersection(Rect2(Vector2.ZERO,size))
		if not visible_rect.has_area(): return
	var window := Rect2((visible_rect.position-surface_rect.position)/surface_rect.size,visible_rect.size/surface_rect.size)
	if not globe:
		globe = SubViewport.new()
		globe.size = Vector2i(640,640)
		globe.disable_3d = true
		globe.transparent_bg = true
		add_child(globe)
		var surface := ColorRect.new()
		globe.add_child(surface)
		surface.size = Vector2(globe.size)
		paint.shader = Globe
		paint.set_shader_parameter("vapor",Weather.volume())
		paint.set_shader_parameter("span",GLOW)
		surface.material = paint
	if body!=globe_body or frame!=globe_frame or window!=globe_window or absf(globe_time-vessel.time)>12.0:
		globe_frame = frame
		globe_window = window
		paint.set_shader_parameter("map_window",Vector4(window.position.x,window.position.y,window.size.x,window.size.y))
		globe_time = vessel.time
		globe_body = body
		var sun := Solar.star(vessel)
		paint.set_shader_parameter("lunar",body==Orbit.MOON)
		paint.set_shader_parameter("to_space",frame)
		paint.set_shader_parameter("sunlight",Vector3(sun.x,sun.y,sun.z))
		paint.set_shader_parameter("lows",Skywatch.centers(vessel.time))
		paint.set_shader_parameter("epoch",fmod(vessel.time,500000.0))
		globe.render_target_update_mode = SubViewport.UPDATE_ONCE
	draw_texture_rect(globe.get_texture(),visible_rect,false)


func tag(point: Vector2, text: String, color: Color) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	var w := chart_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var x := point.x + 11 if point.x + w + 23 < size.x else point.x - w - 11.0
	var y := clampf(point.y - 6, 79.0, size.y - 108)
	var rect := Rect2(x - 4, y - 15, w + 8, 21)
	var step := 23 if y<size.y*0.5 else -23
	for _attempt in range(8):
		var clear := true
		for placed: Rect2 in captions:
			if rect.intersects(placed):
				y += step
				rect.position.y = y-15
				clear = false
				break
		if clear: break
	captions.append(rect)
	if absf(y-point.y)>23.0:
		draw_line(point,Vector2(x if point.x<x else x+w,y-4),Color(color,0.42),1.0,true)
	draw_rect(rect, Color("061225d0"))
	draw_string(chart_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _draw() -> void:
	last_draw = Time.get_ticks_msec()
	captions.clear()
	if vessel.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("071121"))
	Art.stars(self, Rect2(Vector2.ZERO, size), 310)
	if profile:
		trace.draw(self)
		return
	focus = center()+pan
	var span := minf(size.y - 186.0, size.x - 144.0) * 0.5
	if system:
		solar_chart(span)
		return
	if vessel.plan.get("kind") == "return":
		return_chart(span)
		return
	var a := Orbit.metrics(vessel)
	var ghost := {}
	if previewing() and change()!=0:
		ghost = Planner.trial(vessel,change())
	wide = vessel.body == Orbit.HOME and (vessel.plan.get("kind") == "transfer" or not a.bound or a.ap > 160000.0)
	var extent := Orbit.DISTANCE * 1.11 if wide else Orbit.R * 1.43
	if vessel.body == Orbit.MOON:
		extent = Orbit.SOI * 1.1 if not Orbit.stable(vessel) else maxf(Orbit.LUNAR_R * 1.6, (Orbit.LUNAR_R + a.ap) * 1.3)
		if not vessel.lander.is_empty():
			extent = maxf(extent,Orbit.distance(vessel.lander.parked)*1.21)
	elif not wide:
		extent = maxf(extent, (Orbit.R + a.ap) * 1.16)
		if not ghost.is_empty():
			extent = maxf(extent,minf(215000,(Orbit.R+Orbit.metrics(ghost).ap)*1.12))
	scale_px = zoom * span / extent
	if following:
		focus -= project(vessel.x,vessel.y,vessel.z)-focus
	draw_line(Vector2(0, focus.y), Vector2(size.x, focus.y), Color("213652"))
	draw_line(Vector2(focus.x, 0), Vector2(focus.x, size.y), Color("213652"))
	if wide:
		track(Orbit.DISTANCE)
	if vessel.body == Orbit.HOME:
		draw_arc(focus, (Orbit.R + Orbit.AIR) * scale_px, 0, TAU, 128, Color("66ceff59"), 2, true)
		draw_globe(Orbit.HOME, Orbit.R * scale_px)
	else:
		draw_arc(focus, Orbit.SOI * scale_px, 0, TAU, 128, Color("938eb875"), 1.3, true)
		draw_globe(Orbit.MOON, Orbit.LUNAR_R * scale_px)
	if not wide:
		nearby()
	var path_end := trajectory(vessel, SEA)
	if not vessel.plan.is_empty():
		var ignition := Orbit.after(vessel, maxf(0, vessel.plan.start - vessel.time))
		var start := project(ignition.x, ignition.y, ignition.z)
		draw_arc(start, 6, 0, TAU, 28, GOLD, 2.0, true)
		tag(start, "Ignition", GOLD)
		var endpoint := trajectory(vessel.plan.departure, GOLD)
		if vessel.plan.kind == "transfer" and "arrival" in vessel.plan:
			var intercept := Orbit.moon_at(vessel.plan.arrival)
			var moon_pos := project(intercept.x, intercept.y)
			draw_arc(moon_pos, Orbit.SOI * scale_px, 0, TAU, 60, Color(GOLD, 0.55), 1.5, true)
			draw_circle(endpoint, 4, GOLD, true, -1, true)
			tag(endpoint, "Intercept", GOLD)
	elif not ghost.is_empty():
		var start := project(ghost.x,ghost.y,ghost.z)
		draw_arc(start,6,0,TAU,32,GOLD,2.0,true)
		var endpoint := trajectory(ghost,GOLD)
		var trial_metrics := Orbit.metrics(ghost)
		if trial_metrics.pe <= Orbit.AIR and not wide:
			draw_circle(endpoint,4,GOLD,true,-1,true)
			tag(endpoint,"Meets air   ·   6.5 km",GOLD)
		elif trial_metrics.bound and not wide:
			var other := Orbit.after(ghost,0.5*trial_metrics.period)
			var opposite := project(other.x,other.y,other.z)
			draw_circle(opposite,4,GOLD,true,-1,true)
			tag(opposite,"Trial   %.2f km" % (Orbit.metrics(other).alt/1000.0),GOLD)
	elif wide and path_end.distance_to(focus) > Orbit.R * scale_px:
		draw_circle(path_end, 3, SEA, true, -1, true)
	if wide:
		var moon := Orbit.moon_at(vessel.time)
		var m := project(moon.x, moon.y)
		Art.moon(self, m, maxf(5, Orbit.LUNAR_R * scale_px))
		tag(m, Orbit.MOON, Color("d4c9f8"))
	var ship := project(vessel.x, vessel.y, vessel.z)
	if not wide and vessel.plan.is_empty() and Orbit.stable(vessel) and a.e > 0.00001:
		mark_apsides(a, ship)
	draw_circle(ship, 7, Color("0d1932"), true, -1, true)
	draw_circle(ship, 5, Color.WHITE, true, -1, true)
	tag(ship, "Ship" if vessel.lander.is_empty() else "Lark", Color.WHITE)


func contact(body: Dictionary, name_text: String, path: bool=true) -> void:
	var color := Color("bdacff")
	if path:
		trajectory(body,Color(color,0.53))
	var p := project(body.x,body.y,body.z)
	draw_arc(p,9,0,TAU,32,color,2.0,true)
	for d: float in [-1,1]:
		draw_line(p+Vector2(7*d,0),p+Vector2(14*d,0),color,3.0,true)
	tag(p,name_text,color)


func nearby() -> void:
	var o: Dictionary = vessel.ops
	if not vessel.lander.is_empty():
		contact(Lander.orbiter(vessel,vessel.time),"Return ship")
		if vessel.lander.phase in ["window","transfer"]:
			var meet := Lander.orbiter(vessel,vessel.lander.arrival)
			var p := project(meet.x,meet.y,meet.z)
			draw_arc(p,6,0,TAU,24,GOLD,2.0,true)
			tag(p,"Reunion",GOLD)
	elif vessel.body==Orbit.MOON:
		if not o.get("spent",{}).is_empty():
			contact(Orbit.after(o.spent,vessel.time-o.spent.time),"Lark   ·   Uncrewed")
		if not vessel.expedition.get("platform",{}).is_empty():
			contact(Rendezvous.at(vessel,"waystation",vessel.time),"Waystation")
		elif o.cargo=="platform" and not o.deployed.is_empty():
			contact(Payload.satellite(vessel),"Waystation")
	elif vessel.body==Orbit.HOME:
		if o.target not in ["","waystation"] or ("port" in o.kits and Orbit.stable(vessel)):
			var id: String = o.target if o.target not in ["","waystation"] else "harbor"
			contact(Rendezvous.target(id,vessel.time),Rendezvous.TARGETS[id][2])
		if not o.deployed.is_empty() and o.deployed.body==vessel.body:
			contact(Payload.satellite(vessel),"Kite" if o.cargo=="relay" else "Tern")


func track(radius: float) -> void:
	var points := PackedVector2Array()
	for i in range(193):
		var angle := TAU * i / 192.0
		points.append(project(radius * cos(angle), radius * sin(angle)))
	draw_polyline(points, Color("495879"), 1.4, true)


func solar_chart(span: float) -> void:
	scale_px = zoom * span / (Solar.DISTANCE * 1.12)
	track(Solar.DISTANCE)
	var home := Solar.ardin_at(vessel.time)
	var point := project(home.x, home.y)
	draw_dashed_line(focus, point, Color("ffcb7049"), 1.5, 6.0, true, true)
	for i in range(14, 0, -1):
		draw_circle(focus, 21 + i * 3, Color(GOLD, 0.026), true, -1, true)
	draw_circle(focus, 23, GOLD, true, -1, true)
	draw_circle(focus, 20, Color("fff7cf"), true, -1, true)
	tag(focus + Vector2(20,0), "Aster", GOLD)
	Art.planet(self, point, 15.0)
	var moon := Orbit.moon_at(vessel.time)
	var offset := (project(moon.x,moon.y)-focus).normalized()*29.0
	draw_arc(point, 29, 0, TAU, 48, Color("938eb875"), 1.2, true)
	Art.moon(self, point + offset, 5)
	tag(point + Vector2(20, -17), "Ardin + Oru", SEA)


func return_chart(span: float) -> void:
	var p: Dictionary = vessel.plan
	scale_px = zoom * span / (Orbit.DISTANCE + Orbit.SOI)
	track(Orbit.DISTANCE)
	draw_arc(focus, (Orbit.R + Orbit.AIR) * scale_px, 0, TAU, 128, Color("66ceff99"), 2, true)
	draw_globe(Orbit.HOME, Orbit.R * scale_px)
	var now := Orbit.moon_at(vessel.time)
	var moon_pos := project(now.x, now.y)
	Art.moon(self, moon_pos, maxf(5, Orbit.LUNAR_R * scale_px))
	tag(moon_pos, "Oru", Color("d4c9f8"))
	# Translate the entire lunar escape into Ardin's frame at each epoch,
	# so it joins the homeward conic precisely at the sphere of influence.
	for before: bool in [true, false]:
		var start: Dictionary = vessel if before else p.departure
		var end: float = p.start if before else p.exit.time
		var points := PackedVector2Array()
		for i in range(129):
			var q := Orbit.after(start, maxf(0, end - start.time) * i / 128.0)
			var m := Orbit.moon_at(q.time)
			points.append(project(m.x + q.x, m.y + q.y, q.z))
		draw_polyline(points, SEA if before else GOLD, 2.0, true)
		var dot := points[0]
		draw_circle(dot, 4, Color.WHITE if before else GOLD, true, -1, true)
		if not before:
			tag(dot, "Escape burn", GOLD)
	var entry := trajectory(p.exit, GOLD)
	draw_circle(entry, 4, GOLD, true, -1, true)
	tag(entry, "Ardin entry   ·   6.5 km", GOLD)


func trajectory(start: Dictionary, color: Color) -> Vector2:
	var a := Orbit.metrics(start)
	var duration := minf(a.period, 4800.0) if a.bound else 2400.0
	var samples := PackedVector2Array()
	for i in range(193):
		var p := Orbit.after(start, duration * i / 192.0)
		var r := Orbit.distance(p)
		samples.append(project(p.x, p.y, p.z))
		if r <= Orbit.radius(start.body):
			break
		if start.body == Orbit.MOON and r > Orbit.SOI + 0.1:
			break
		if start.body == Orbit.HOME:
			if Orbit.boundary(p, "enter")[0] <= 0.0:
				break
			if a.alt > Orbit.AIR and r < Orbit.R + Orbit.AIR:
				break
	if samples.size() >= 2:
		draw_polyline(samples, color, 2.0, true)
	return samples[samples.size() - 1]


func mark_apsides(a: Dictionary, ship: Vector2) -> void:
	# The eccentricity vector points at periapsis. Project its endpoints
	# before converting to display coordinates.
	var m := Orbit.mu(vessel.body)
	var k: float = a.speed * a.speed - m / a.r
	var dot := Orbit.dot_rv(vessel)
	var x: float = (k * vessel.x - dot * vessel.vx) / (m * a.e)
	var y: float = (k * vessel.y - dot * vessel.vy) / (m * a.e)
	var z: float = (k * vessel.z - dot * vessel.vz) / (m * a.e)
	for side: int in [1, -1]:
		var altitude: float = a.pe if side > 0 else a.ap
		var distance := side * (Orbit.radius(vessel.body) + altitude)
		var point := project(x * distance, y * distance, z * distance)
		if point.distance_to(ship) < 52:
			continue
		draw_circle(point, 4.5, SEA, true, -1, true)
		tag(point, "Pe" if side > 0 else "Ap", SEA)
