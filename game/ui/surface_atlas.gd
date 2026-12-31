# SPDX-License-Identifier: Apache-2.0
extends ColorRect
## The local projection and cursor never affect the other seat's camera.
## Flight path, beam direction and candidate sites are shared.
const Survey := preload("res://game/model/survey.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Surface := preload("res://game/ui/surface.gd")
const Weather := preload("res://game/world/weather.gd")
const Raster := preload("res://game/ui/survey_data.gdshader")
const Display := preload("res://game/ui/survey_map.gdshader")
const RES := Vector2i(4096, 2048)
const REGIONS := ["Deep basin", "Open ocean", "Coastal shelf", "Coral reef", "Sandy shore",
	"Grassland", "Forest", "Desert", "Wetland", "Tundra", "Highlands", "Snowfield", "Sea ice"]
const COLORS := [Color("123365"), Color("1268a0"), Color("2ac3be"), Color("c2ffb3"),
	Color("f2d89e"), Color("83b06a"), Color("296e53"), Color("df9a52"), Color("459c82"),
	Color("b4a970"), Color("b47951"), Color("f5f6ef"), Color("c4e7f2")]
const LETTERS := "ABCDEF"
const GRID := [45.0, 30.0, 15.0, 10.0, 5.0, 2.0]
const INK := Color("08172a")
const SKY := Surface.SKY
const GOLD := Surface.GOLD
const SEA := Surface.SEA
const PAPER := Surface.PAPER
const MUTED := Surface.MUTED
const FIELD := Surface.FIELD
static var data: Image
static var raster_texture: ImageTexture

var display := ShaderMaterial.new()
var charted: ImageTexture
var mask := PackedByteArray()
var last_packed := ""
var center := Vector2.ZERO
var scale_px := 1.0
var zoom := 3.75
var follow := true
var step := 15.0
var pending := false
var target := -1
var pending_pin_until := 0.0
var press_point := Vector2.ZERO
var panning := false
var subpoint := Vector2.ZERO
var active := false
var wide_radar := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	display.shader = Display
	material = display
	var palette := PackedVector3Array()
	for c: Color in COLORS:
		palette.append(Vector3(c.r, c.g, c.b))
	display.set_shader_parameter("palette", palette)


func prepare() -> void:
	if not data and not pending:
		pending = true
		# Draw the terrain once per game, then retain the raw elevation and
		# biome channels for both the cursor and the relief shader.
		var buffer := SubViewport.new()
		buffer.disable_3d = true
		buffer.size = RES
		buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
		var shader := ShaderMaterial.new()
		shader.shader = Raster
		shader.set_shader_parameter("vapor", Weather.volume())
		var sheet := ColorRect.new()
		sheet.material = shader
		sheet.size = RES
		buffer.add_child(sheet)
		add_child(buffer)
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		data = buffer.get_texture().get_image()
		buffer.queue_free()
		if data:
			raster_texture = ImageTexture.create_from_image(data)
		pending = false
	if raster_texture:
		display.set_shader_parameter("relief_map", raster_texture)
		display.set_shader_parameter("ready", true)


func project(point: Vector2) -> Vector2:
	return get_rect().get_center() + Vector2(angle_difference(center.x, point.x), center.y - point.y) * scale_px


func unproject(point: Vector2) -> Vector2:
	var delta := (point - get_rect().get_center()) / scale_px
	return Vector2(wrapf(center.x + delta.x,-PI,PI), center.y - delta.y)


func constrain() -> void:
	center.x = wrapf(center.x,-PI,PI)
	var limit := maxf(0.0, 0.5 * (PI - size.y / scale_px))
	center.y = clampf(center.y,-limit,limit)


func magnify(factor: float, point: Vector2) -> void:
	var focus := point if get_rect().has_point(point) else get_rect().get_center()
	var fixed := unproject(focus)
	zoom = clampf(zoom * factor, 1.0, 14.0)
	scale_px = size.x * zoom / TAU
	if not follow:
		var moved := unproject(focus)
		center += fixed - moved
	constrain()


func drag(delta: Vector2) -> void:
	follow = false
	center -= Vector2(delta.x, -delta.y) / scale_px
	constrain()


func update_mask(packed: String) -> void:
	if last_packed == packed:
		return
	last_packed = packed
	mask = Marshalls.base64_to_raw(packed)
	var cells := PackedByteArray()
	cells.resize(Survey.COLS * Survey.ROWS)
	for i in range(mask.size()):
		var eight := mask[i]
		if eight == 0:
			continue
		for j in range(8):
			if eight & (1 << j):
				cells[i * 8 + j] = 255
	var layer := Image.create_from_data(Survey.COLS, Survey.ROWS, false, Image.FORMAT_R8, cells)
	if charted:
		charted.update(layer)
	else:
		charted = ImageTexture.create_from_image(layer)
		display.set_shader_parameter("charted", charted)


func update_chart(view: Surface, state: Dictionary) -> void:
	var s: Dictionary = state.vessel
	size = view.size - Vector2(32, 196)
	# Fit both poles into World view on wide windows. Zooming in uses
	# the remaining width, with no second copy of the ground track.
	var world_width := minf(size.x, size.y * 2.0)
	size.x = minf(size.x, world_width * zoom)
	position = Vector2((view.size.x - size.x) * 0.5, 86)
	scale_px = world_width * zoom / TAU
	active = state.radar and Survey.available(s)
	wide_radar = Survey.Assembly.kit(state.design,"mapper").get("option")=="swath"
	subpoint = Survey.position(s) if s.body == Orbit.HOME else Vector2.ZERO
	if follow:
		center = subpoint
		if active:
			var spot := Survey.footprint(s,wide_radar)
			center.x += angle_difference(center.x, spot.x) * 0.46
			center.y = lerpf(center.y, spot.y, 0.46)
	constrain()
	if target >= 0:
		if state.survey.pins.any(func(pin: Dictionary) -> bool: return pin.id == target):
			pending_pin_until = 0.0
		elif view.clock >= pending_pin_until:
			target = -1
	update_mask(state.survey.mask)
	step = GRID[0]
	for spacing: float in GRID:
		if deg_to_rad(spacing) * scale_px >= 96.0:
			step = spacing
	display.set_shader_parameter("pixel_span", size / Vector2(TAU, PI) / scale_px)
	display.set_shader_parameter("origin", Vector2(0.5 + center.x / TAU, 0.5 - center.y / PI))
	display.set_shader_parameter("interval", deg_to_rad(step))
	display.set_shader_parameter("footprint", Survey.footprint(s,wide_radar) if active else Vector3.ZERO)
	display.set_shader_parameter("sweep", fmod(view.clock * 0.52,1.0))


func site_at(state: Dictionary, pos: Vector2) -> int:
	for pin: Dictionary in state.survey.pins:
		if pos.distance_to(project(Survey.location(pin.id))) <= 16.0:
			return pin.id
	return -1


func select_point(view: Surface, pos: Vector2) -> void:
	var selected := site_at(view.link.state, pos)
	if selected >= 0:
		target = selected
		follow = false
		return
	var point := unproject(pos)
	if absf(point.y) > PI / 2.0 or not Survey.known(mask,Survey.cell(point)):
		view.link.inform("Uncharted region. Fly the radar over it before marking a site.")
		return
	if view.link.state.survey.pins.size() == Survey.MAX_PINS:
		view.link.inform("All six sites are in use. Select a site and remove it first.")
		return
	target = Survey.pin_id(point)
	pending_pin_until = view.clock + 2.0
	view.link.send({"op":"pin", "id":target})
	follow = false


func press(view: Surface, id: String) -> void:
	var action := id.get_slice(":",1)
	var value := id.get_slice(":",2).to_int()
	match action:
		"course":
			view.link.send({"op":"course", "value":value})
		"beam":
			view.link.send({"op":"beam", "value":value})
		"world":
			follow = false
			zoom = 1.0
			center = Vector2.ZERO
			target = -1
		"follow":
			follow = true
			zoom = 3.75
			target = -1
		"remove":
			if target >= 0:
				view.link.send({"op":"unpin", "id":target})
				target = -1
		"site":
			target = value
			center = Survey.location(target)
			zoom = maxf(zoom, 5.0)
			follow = false
		"in", "out":
			magnify(1.35 if action == "in" else 1.0 / 1.35, get_rect().get_center())


static func degrees(value: float, lat: bool, precise: bool = false) -> String:
	var nameplate := ("N" if value >= 0 else "S") if lat else ("E" if value >= 0 else "W")
	return (("%.2f°" if precise else "%.0f°") % absf(rad_to_deg(value))) + nameplate


static func reading(point: Vector2) -> Dictionary:
	if not data:
		return {}
	var x := posmod(floori((point.x / TAU + 0.5) * RES.x),RES.x)
	var y := clampi(floori((0.5 - point.y / PI) * RES.y),0,RES.y - 1)
	var field := data.get_pixel(x,y)
	var region := clampi(roundi(field.r8 / 16.0),0,REGIONS.size()-1)
	var h := field.g ** 2 * 2400.0
	return {"id":region, "name":REGIONS[region], "water":region <= 3 or region == 12, "height":h}


func draw_overlay(v: Surface, state: Dictionary) -> void:
	var s: Dictionary = state.vessel
	var radar: Dictionary = state.survey
	var w := v.size.x
	var rect := get_rect()
	v.box(rect.grow(1),Color.TRANSPARENT,2,Surface.EDGE)
	v.label(22,35,"Ardin",24,PAPER,true)
	v.label(103,35,"Surface radar",18,SKY,true)
	v.label(23,61,"%.2f%% charted" % (100.0 * radar.coverage),15,SEA,true)
	v.draw_rect(Rect2(164,51,127,5),FIELD)
	v.draw_rect(Rect2(164,51,127*radar.coverage,5),SEA)
	draw_controls(v,state)
	v.button("atlas:world",Rect2(w-523,24,94,40),"World",FIELD,true,14)
	v.button("atlas:follow",Rect2(w-421,24,109,40),"Follow   F",SEA if follow else FIELD,s.body == Orbit.HOME,14)
	v.button("atlas:out",Rect2(w-304,24,42,40),"−",FIELD,zoom > 1,20)
	v.button("atlas:in",Rect2(w-255,24,42,40),"+",FIELD,zoom < 14,20)
	v.button("atlas",Rect2(w-190,24,174,40),"Back to flight   G",FIELD,true,15)
	draw_track(v,s)
	draw_reticle(v,radar)
	draw_legend(v,radar,state.survey_error)


func draw_controls(v: Surface, state: Dictionary) -> void:
	var s: Dictionary = state.vessel
	if s.mode == "pad" and s.guided:
		var paired: bool = state.assignment!="" and state.crew.size()==2
		var pilot: bool = v.link.seat!=state.pilot if paired else v.link.seat==state.pilot
		var titles := ["East", "30° N", "60° N", "Polar", "60° S", "30° S"]
		v.label(319,26,"Launch path   ·   East saves fuel for Oru" if pilot else ("Engineer sets the launch path" if paired else "Pilot sets the launch path"),14,SKY,true)
		for i in range(Vehicle.COURSES.size()):
			var angle: int = Vehicle.COURSES[i]
			var hint := "Fly along the equator." if angle == 0 else "Cross new terrain. Reaching Oru will require a plane change."
			v.button("atlas:course:%d" % angle,Rect2(319+i*68,36,63,34),titles[i],SEA if s.course == angle else FIELD,pilot,13,hint)
		return
	var status := "Beam direction"
	if not state.radar:
		status = "Fit surface radar to the upper tank"
	elif not active:
		status = "Standby   ·   Stable Ardin orbit at 8–45 km"
	elif state.survey_error != "":
		status = state.survey_error
	else:
		status = "Scanning   ·   %.1f km swath" % (Survey.footprint(s,wide_radar).z * 200)
	v.label(335,26,status,14,SEA if active else MUTED,true)
	var labels := ["Left","Down","Right"] if Orbit.metrics(s).inclination > 0.04 else ["North","Down","South"]
	var controls: bool = state.assignment=="" or state.crew.size()==1 or v.link.seat!=state.pilot
	for i in range(3):
		v.button("atlas:beam:%d" % (1-i),Rect2(335+i*102,36,95,34),labels[i],
			SEA if s.beam == 1-i else FIELD,active and controls,14,"Steer the shared radar." if controls else "Engineer steers the radar.")


func draw_track(v: Surface, s: Dictionary) -> void:
	var r := get_rect()
	var inside := r.grow(-22)
	for i in range(-floori(180.0/step), ceili(180.0/step)):
		var lon := deg_to_rad(i * step)
		var x := project(Vector2(lon,0)).x
		if x > r.position.x + 65 and x < r.end.x - 39:
			var tag := Rect2(x - 26,r.position.y + 5,52,21)
			v.box(tag,Color(INK,0.73),5)
			v.centered(tag,degrees(lon,false),12,PAPER)
	for i in range(-floori(90.0/step),floori(90.0/step)+1):
		var lat := deg_to_rad(i * step)
		var y := project(Vector2(0,lat)).y
		if y > r.position.y + 40 and y < r.end.y - 22:
			var tag := Rect2(r.position.x + 6,y-10,46,20)
			v.box(tag,Color(INK,0.73),5)
			v.centered(tag,degrees(lat,true),12,PAPER)
	if s.body != Orbit.HOME:
		return
	var ship := project(subpoint)
	var pad: bool = s.mode == "pad" and s.guided
	if active or pad:
		# A conic in the non-rotating body frame lies in the plane of
		# position and velocity. Project its ground track at equal angles.
		var here := Vector3(s.x,s.y,s.z).normalized()
		var tangent := Vector3(s.vx,s.vy,s.vz).slide(here).normalized()
		if pad:
			tangent = Vector3(0,cos(deg_to_rad(s.course)),sin(deg_to_rad(s.course)))
		var segments := clampi(ceili(scale_px * TAU / 16.0),96,2304)
		var prev := ship
		for i in range(1,segments+1):
			var angle := TAU * i / segments
			var n := here * cos(angle) + tangent * sin(angle)
			var point := project(Vector2(atan2(n.y,n.x),asin(clampf(n.z,-1,1))))
			if i % 2 == 0 and inside.has_point(prev) and inside.has_point(point) and point.distance_to(prev) < 70.0:
				v.draw_line(prev,point,Color(INK,0.62),4.0,true)
				v.draw_line(prev,point,GOLD if pad else Color("ffdf9ccb"),2.0,true)
			prev = point
	if active:
		var beam := Survey.footprint(s,wide_radar)
		var mark := project(Vector2(beam.x,beam.y))
		if inside.has_point(mark) and inside.has_point(ship) and ship.distance_to(mark) < size.x/2:
			v.draw_line(ship,mark,SEA,1.6,true)
			v.draw_circle(mark,3.5,SEA,true,-1,true)
	if inside.has_point(ship):
		v.draw_circle(ship,10,INK,true,-1,true)
		v.draw_circle(ship,9,GOLD,false,2,true)
		v.draw_circle(ship,4,PAPER,true,-1,true)
		if ship.y < r.end.y - 46 and ship.x < r.end.x-40:
			v.box(Rect2(ship.x-27,ship.y+12,54,22),INK,5)
			v.centered(Rect2(ship.x-27,ship.y+12,54,22),"Pad" if pad else "Ship",13,GOLD)


func draw_reticle(v: Surface, radar: Dictionary) -> void:
	var inside := get_rect().grow(-15)
	for i in range(radar.pins.size()):
		var pin: Dictionary = radar.pins[i]
		var point := project(Survey.location(pin.id))
		if not inside.has_point(point):
			continue
		var tone := SEA if pin.seat == 2 else GOLD
		v.draw_circle(point,13.5,INK,true,-1,true)
		v.draw_circle(point,12,tone,false,2.0,true)
		v.centered(Rect2(point-Vector2(12,12),Vector2(24,24)),LETTERS[i],14,tone)
		if pin.id == target:
			v.draw_circle(point,15,PAPER,false,1.0,true)
	var mouse := v.get_local_mouse_position()
	if inside.has_point(mouse) and not panning and site_at(v.link.state,mouse) == -1:
		for heading: Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			v.draw_line(mouse+heading*4,mouse+heading*12, PAPER, 1.45, true)
	if radar.coverage <= 0.0 or not data:
		var text := "Preparing relief…" if not data else "No passes yet   ·   Radar starts automatically in a low Ardin orbit."
		var box := Rect2(get_rect().get_center()-Vector2(262,132),Vector2(524,44))
		v.box(box,INK,9,Surface.EDGE)
		v.centered(box,text,15,PAPER)


func draw_legend(v: Surface, radar: Dictionary, error: String) -> void:
	var top := get_rect().end.y
	var pos := v.get_local_mouse_position()
	var point := unproject(pos) if get_rect().has_point(pos) else center
	var site := site_at(v.link.state,pos)
	if site < 0 and (not get_rect().has_point(pos) or panning):
		site = target
	if site >= 0:
		point = Survey.location(site)
	var sample := {}
	if absf(point.y) <= PI/2.0 and Survey.known(mask,Survey.cell(point)):
		sample = reading(point)
	var desc := "Uncharted"
	var tone := MUTED
	if not sample.is_empty():
		desc = sample.name + ("   ·   ~%.0f m deep" if sample.water else "   ·   ~%.0f m elevation") % sample.height
		tone = COLORS[sample.id]
	v.draw_circle(Vector2(30,top+30),6,tone,true,-1,true)
	v.label(46,top+36,desc,17,PAPER,true)
	var coordinates := degrees(point.y,true,true) + "     " + degrees(point.x,false,true)
	if absf(point.y) > PI/2.0:
		coordinates = "Outside chart"
	v.label(23,top+61,coordinates,14,SKY,true)
	v.label(23,top+87,"Drag to pan   ·   Scroll to zoom   ·   Click mapped terrain to mark a site.",13,MUTED)
	var x := 504.0
	v.label(x,top+31,"Shared sites   ·   %d / %d" % [radar.pins.size(),Survey.MAX_PINS],15,PAPER,true)
	if target >= 0:
		v.button("atlas:remove",Rect2(x+207,top+10,100,29),"Remove",FIELD,true,13,"Remove this site for both crew.")
	for i in range(Survey.MAX_PINS):
		var pin: Dictionary = radar.pins[i] if i < radar.pins.size() else {}
		var rect := Rect2(x + 52*i,top+46,46,37)
		if pin.is_empty():
			v.box(rect,INK,7,Surface.EDGE)
			v.centered(rect,"·",17,MUTED)
		else:
			var tone_pin := SEA if pin.seat == 2 else GOLD
			v.button("atlas:site:%d" % pin.id,rect,LETTERS[i],tone_pin if target == pin.id else FIELD,true,15,
				("Guest" if pin.seat == 2 else "Host") + " marked this site.")
			v.draw_circle(rect.position + Vector2(7,7),2.5,INK if target == pin.id else tone_pin)
	if error != "":
		v.label(505,top+102,error,12,Surface.RED)
