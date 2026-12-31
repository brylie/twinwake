# SPDX-License-Identifier: Apache-2.0
extends SubViewport
## Isolated local 3D world, composited beneath the instrument overlays.
const Rig := preload("res://game/world/rig.gd")
const Assembly := preload("res://game/model/assembly.gd")

var camera := Camera3D.new()
var craft := Rig.new()
var room := Rig.new()
var yaw := 0.30
var elevation := 0.075
var zoom := 1.0
var bay_offset := 0.0
const BAY_SPAN := 16.5
var design_key := -1
var part_count := -1
var hangar := true
var key_light := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()


func setup(dimensions: Vector2i, in_bay: bool = true) -> void:
	size = dimensions
	hangar = in_bay
	world_3d = World3D.new()
	transparent_bg = not in_bay
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("0d1c30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("bdcfe9")
	environment.ambient_light_energy = 0.55
	world_3d.environment = environment
	add_child(room)
	add_child(craft)
	add_child(camera)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if hangar else Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 34.0
	camera.far = 2500.0
	add_child(key_light)
	key_light.rotation_degrees = Vector3(-36.0, -39.0, 0)
	key_light.light_color = Color("fff0d6")
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 164.0 if hangar else 52.0
	key_light.shadow_bias = 0.021
	key_light.shadow_normal_bias = 0.66
	fill.rotation_degrees = Vector3(-15, 135, 0)
	fill.light_color = Color("95cafa")
	fill.light_energy = 1.6
	add_child(fill)


func measurement_floor(height: float, turntable: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/world/assembly_floor.gdshader")
	mat.set_shader_parameter("backdrop",world_3d.environment.background_color)
	mat.set_shader_parameter("turntable",turntable)
	var surface := PlaneMesh.new()
	surface.size = Vector2(90,90)
	var base := MeshInstance3D.new()
	base.mesh = surface
	base.material_override = mat
	base.position.y = height
	add_child(base)
	return mat


func show_design(design: Dictionary, count: int, with_pair: bool = true) -> void:
	var key := hash([design.parts, design.get("kits", []), design.get("lander",{}), with_pair])
	if key == design_key and part_count == count:
		return
	design_key = key
	part_count = count
	craft.build(design, count, with_pair)
	if hangar:
		build_bay()
	orbit_camera()


func orbit_camera() -> void:
	# A metre keeps its screen size across edits. Only the player changes zoom.
	var scale := (BAY_SPAN if hangar else maxf(8.5, (craft.height+craft.fore) * 1.30)) / zoom
	camera.size = scale
	var distance := 120.0 if hangar else scale * 1.75
	var direction := Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	var center := Vector3.UP * (bay_offset+craft.fore*0.5)
	camera.position = center + direction * distance
	camera.look_at(center, Vector3.UP)
	update_bay_clip()


func orbit_drag(movement: Vector2) -> void:
	yaw -= movement.x * 0.009
	var limit := 0.38 if hangar else 1.35
	elevation = clampf(elevation + movement.y * 0.007, -limit, limit)
	orbit_camera()


func magnify(factor: float) -> void:
	zoom = clampf(zoom * factor, 0.2 if hangar else 0.4, 3.5 if hangar else 3.0)
	orbit_camera()


func fit_bay() -> void:
	zoom = clampf(BAY_SPAN / maxf(8.5, (craft.height+craft.fore) * 1.36), 0.2, 3.5)
	bay_offset = 0.0
	orbit_camera()


func pan_bay(dy: float) -> void:
	var half := (craft.height+craft.fore)*0.5
	bay_offset = clampf(bay_offset + dy * camera.size / size.y, -half, half)
	orbit_camera()


func socket(i: int) -> Vector2:
	return camera.unproject_position(Vector3(0, craft.ports[i], 0))


func booster_bounds(side: int, offset: float, pair: Dictionary) -> Rect2:
	# Orthographic projection keeps the casings vertical even with the bay tilted.
	var base := craft.booster_base(side, offset)
	var tip: Vector3 = base + Vector3.UP * (Rig.BOOSTER_ENGINE_M + pair.length + Rig.BOOSTER_NOSE_M)
	var a := camera.unproject_position(craft.to_global(tip))
	var b := camera.unproject_position(craft.to_global(base))
	var width: float = pair.diameter * size.y / camera.size
	return Rect2(a.x - width * 0.5, a.y, width, b.y - a.y)


func build_bay() -> void:
	for node: Node in room.get_children():
		node.free()
	# Radial ribs and lit service galleries surround the turntable.
	var unit := maxf(BAY_SPAN, (craft.height+craft.fore) * 1.30)
	var floor_y := -maxf(craft.height / 2.0, 3.0) - 0.40
	var wall := Color("102135")
	var beam := Color("23374b")
	var rail := Color("39506a")
	room.ring(room, floor_y - 0.2, 0.4, unit * 0.90, wall)
	room.ring(room, floor_y + 0.09, 0.18, unit * 0.22, beam)
	room.ring(room, floor_y + 0.21, 0.05, unit * 0.19, Color("257080"), true)
	room.ring(room, floor_y + 0.28, 0.11, unit * 0.19, wall)
	room.ring(room, floor_y + 0.35, 0.12, unit * 0.12, beam)
	for i in range(16):
		var a := i * TAU / 16
		var r := unit * 0.76
		room.radial(room, a, unit * 0.15, r, Vector3(unit * 0.31, unit * 1.8, 0.30), wall)
		room.radial(room, a, unit * 0.15, r - 0.18, Vector3(unit * 0.035, unit * 1.74, 0.28), beam)
		room.radial(room, a, unit * 0.15, r - 0.34, Vector3(0.055, unit * 1.74, 0.05), rail)
		for y: float in [-0.29, 0.04, 0.37, 0.70]:
			room.radial(room, a, unit * y, r - 0.22, Vector3(unit * 0.3, 0.11, 0.14), beam)
			room.radial(room, a + 0.11, unit * (y - 0.02), r - 0.32, Vector3(unit * 0.072, 0.036, 0.08), Color("427b93"), true)
		room.radial(room, a, floor_y + 0.012, unit * 0.207, Vector3(unit * 0.035, 0.033, 0.06), Rig.HONEY)
	Rig.instance_fittings(room)


func update_bay_clip() -> void:
	if hangar:
		camera.near = 120.0 - maxf(BAY_SPAN, (craft.height+craft.fore) * 1.30) * 0.49
