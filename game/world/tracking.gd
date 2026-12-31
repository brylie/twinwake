# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/space.gd"
## Local visualisation of the last committed installation. Never advances
## an active flight or draws from the simulation's supply stores.
const Ground := Operations.Expedition.Ground
const Asset := Operations.Asset
const Terrain := Operations.Terrain
const Base := Operations.Camp
const FRAME := Rect2(31,114,835,595)
var platform := Asset.new()
var station: Operations.Waystation
var soil: Terrain
var base: Base
var observation := {}
var orbital := true
var stage := {}
var initial_time := 0.0
var dragging := false
var focus_point := Vector3.ZERO
var site_index := -1


func open(o: Dictionary, in_orbit: bool, clock: float) -> void:
	initial_time = clock
	orbital = in_orbit or (o.site<0 and not "region" in o)
	if not platform.is_inside_tree():
		start(Vector2i(FRAME.size*1.5))
		add_child(platform)
		platform.build("platform")
		platform.extend(1.0)
		weather = false
	camera.fov = 39.0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	platform.visible = orbital and not o.freight.depot
	if station: station.visible = false
	if soil: soil.visible = not orbital
	if orbital:
		var r := Orbit.LUNAR_R+15000.0
		# Before launch, show the proposed hardware at a nominal altitude.
		stage = Operations.Expedition.Outpost.at_launch(o) if not o.platform.is_empty() else {"x":0.0,"y":r,"z":0.0,
			"vx":-sqrt(Orbit.LUNAR_MU/r),"vy":0.0,"vz":0.0,"body":Orbit.MOON,"time":1800.0}
		focus_point = Vector3.ZERO
		if o.freight.depot:
			if not station:
				station = Operations.Waystation.new()
				add_child(station)
				station.construct()
			station.visible = true
			station.display(o.freight)
			station.rotation = Vector3(0.28,0.35 if o.freight.pier else PI-0.09,0.12)
			focus_point = station.basis.y*2.7
	else:
		if soil and not Ground.Atlas.same_field(soil.ground.context.get("region",{}),o.get("region",{})):
			soil.free()
			soil = null
			base = null
		if not soil:
			soil = Terrain.new(o.get("region",{}))
			add_child(soil)
			soil.build_rows(Terrain.WIDTH)
		if site_index!=o.site or not base:
			if base: base.free()
			site_index = int(o.site)
			base = Base.new()
			soil.add_child(base)
			base.build(soil.ground,soil.basalt,soil.stone())
		var modules := []
		for key: String in ["grid","habitat","crew","garden"]:
			if o[key]: modules.append(key)
		if o.freight.parts.size()==2: modules.append("annex")
		var known := site_index>=0
		var point := Ground.site_at(site_index,o) if known else Vector2.ZERO
		stage = {"site":site_index,"chosen":-1,"modules":modules,"placed":-1.0,"job":"view",
			"cores":o.cores,"sensors":o.sensors,"layout":o.layout,"project":"","stock":o.freight,
			"regolith":o.regolith}
		if "region" in o: stage.region = o.region
		if known: focus_point = soil.ground.point(point+Vector2(0,-3.9 if o.grid else -4.5),1.25)
		else:
			var i: int = o.get("inspection",-1)
			focus_point = soil.ground.point(Ground.outcrop(i,o) if i>=0 else Ground.PAD_ROCK,0.64)
	reset()


func reset() -> void:
	rotation_frame = Basis(Vector3.UP,0.27 if orbital else -0.224)*Basis(Vector3.RIGHT,-0.982 if orbital else -0.287)
	zoom = 1.0
	dragging = false


func monitor(clock: float, o: Dictionary) -> void:
	var elapsed := maxf(0,clock-initial_time)
	var origin := {}
	if orbital:
		origin = Orbit.after(stage,elapsed)
		observation = Orbit.metrics(origin)
		platform.rotation.y = -0.182+elapsed*0.017
		platform.rotation.x = -0.84
	else:
		origin = {"body":Orbit.MOON,"x":Orbit.LUNAR_R,"y":0.0,"z":0.0,"time":1680.0+elapsed}
		if "region" in stage:
			var up := Ground.Atlas.Course.direction(stage.region.point)
			for k in ["x","y","z"]: origin[k] = up[k]*Orbit.LUNAR_R
		stage.crop = o.crop
		base.update(stage,origin.time)
	var a := atan2(origin.y,origin.x)
	var b := atan2(origin.z,Orbit.norm(origin.x,origin.y))
	local_up = Basis(Vector3(-sin(a),cos(a),0),Vector3(cos(b)*cos(a),cos(b)*sin(a),sin(b)),
		Vector3(sin(b)*cos(a),sin(b)*sin(a),-cos(b)))
	var star := Solar.star(origin)
	sun = (local_up.transposed()*Vector3(star.x,star.y,star.z)).normalized()
	sunlit = star.visible
	key_light.basis = Basis.looking_at(-sun,Vector3.FORWARD if absf(sun.y)>0.95 else Vector3.UP)
	key_light.light_energy = 1.29*sunlit
	fill.light_energy = 0.581
	camera.basis = rotation_frame
	var span := (16.9 if o.freight.depot else 6.29) if orbital else (21.05 if "grid" in stage.modules else 4.77)
	camera.position = focus_point+rotation_frame.z*span/zoom
	if not orbital:
		var low := soil.ground.elevation(Vector2(camera.position.x,camera.position.z))+0.21
		if camera.position.y<low:
			camera.position.y = low
			camera.basis = Basis.looking_at(focus_point-camera.position,rotation_frame.y)
	update_sky(origin,true)


func pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			magnify(1.125 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.125)
	elif event is InputEventMouseMotion and dragging:
		orbit_drag(event.relative)
	elif event is InputEventMagnifyGesture:
		magnify(event.factor)
	elif event is InputEventPanGesture:
		magnify(exp(-event.delta.y*0.083))
