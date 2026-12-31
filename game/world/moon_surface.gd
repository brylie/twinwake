# SPDX-License-Identifier: Apache-2.0
extends Node3D
## The driving area and the suspension use the same metre grid. Coarser
## outer rings extend the curved, rocky horizon half a kilometre away.
const Ground := preload("res://game/model/lunar_ground.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const ReliefNoise := preload("res://game/world/weather.gd")
const Soil := preload("res://game/world/regolith.gdshader")
const Ejecta := preload("res://game/world/ejecta.gdshader")
const Patch := preload("res://game/world/lunar_patch.gd")
const WIDTH := Patch.WIDTH
const FACES := 7
var terrain := ShaderMaterial.new()
var basalt := ShaderMaterial.new()
var grains := ShaderMaterial.new()
var spray := MultiMeshInstance3D.new()
var rock_seed := RandomNumberGenerator.new()
var ground: Ground
var patch := Patch.new()
var rubble_cells := {}
var chips: ArrayMesh
var origin := {}


func _init(region: Dictionary={}) -> void:
	ground = Ground.new(region)
	rock_seed.seed = Ground.Atlas.code(region) if not region.is_empty() else 40671
	terrain.shader = Soil
	terrain.set_shader_parameter("mineral",ReliefNoise.volume())
	basalt.shader = Soil
	basalt.set_shader_parameter("mineral",ReliefNoise.volume())
	basalt.set_shader_parameter("rock",true)
	for soil: ShaderMaterial in [terrain,basalt]:
		soil.set_shader_parameter("foot_y",Lark.FEET)
		soil.set_shader_parameter("foot_r",(0.884+0.93)*Lark.Size.DECK/sqrt(2.0))
	grains.shader = Ejecta
	patch.material_override = terrain
	add_child(patch)


func build_rows(n: int) -> void:
	patch.build_rows(ground,n)
	if patch.mesh and not spray.multimesh: populate()


func populate() -> void:
	scatter()
	chips = stone()
	dust()


func stone() -> ArrayMesh:
	# Two irregular rings with hard facets and an off-centre summit.
	var points := PackedVector3Array()
	for tier in range(2):
		for i in range(FACES):
			var a := TAU*i/FACES+rock_seed.randf_range(-0.2,0.2)+0.237*tier
			var radius := rock_seed.randf_range(0.76,1.18)*(1.0-0.31*tier)
			points.append(Vector3(cos(a)*radius,rock_seed.randf_range(-0.42,-0.13)+tier*0.75,sin(a)*radius))
	var top := Vector3(rock_seed.randf_range(-0.25,0.3),0.86,-0.19)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	for i in range(FACES):
		var j := (i+1)%FACES
		for p: Vector3 in [points[i],points[j],points[i+FACES],points[i+FACES],points[j],points[j+FACES],
				points[i+FACES],points[j+FACES],top]:
			mesh.add_vertex(p)
	mesh.generate_normals()
	return mesh.commit()


func scatter() -> void:
	for rock: Vector3 in ground.boulders:
		var boulder := MeshInstance3D.new()
		boulder.mesh = stone()
		boulder.material_override = basalt
		boulder.position = ground.point(Vector2(rock.x,rock.z))
		boulder.scale = Vector3(1.0,0.9,1.0)*rock.y
		add_child(boulder)
	for batch in range(6):
		var rubble := MultiMeshInstance3D.new()
		add_child(rubble)
		var field := MultiMesh.new()
		field.transform_format = MultiMesh.TRANSFORM_3D
		field.use_colors = true
		field.mesh = stone()
		field.instance_count = 440
		for j in range(field.instance_count):
			var r := 2.19+pow(rock_seed.randf(),2.73)*127.0
			var rad := rock_seed.randf()*TAU
			var x := r*sin(rad)
			var z := r*cos(rad)
			var big := pow(rock_seed.randf(),4.3)
			var radius := (0.012+big*(0.074+0.043*r))*rock_seed.randf_range(0.29,1.0)
			radius = minf(radius,0.025+big*0.088)
			var center := ground.point(Vector2(x,z))
			var size_m := Vector3(1,rock_seed.randf_range(0.37,1.48),rock_seed.randf_range(0.41,1.12))*radius
			var twist := Basis(Vector3.UP,j*2.39).scaled_local(size_m)
			field.set_instance_transform(j,Transform3D(twist,center))
			field.set_instance_color(j,Color(rock_seed.randf(),1,1))
		rubble.multimesh = field
		rubble.material_override = basalt


func scatter_cell(cell: Vector2i) -> MultiMeshInstance3D:
	# Return visits and both clients see the same loose fragments. Only
	# ankle-high rubble is decoration. The large boulders are in Ground.
	var batch := MultiMeshInstance3D.new()
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_colors = true
	field.mesh = chips
	field.instance_count = 64
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	for i in field.instance_count:
		var p := (Vector2(cell)+Vector2(rng.randf(),rng.randf()))*Patch.STRIDE
		var radius := 0.016+0.099*pow(rng.randf(),2.6)
		var size_m := Vector3(radius,radius*rng.randf_range(0.39,1.05),radius*rng.randf_range(0.41,1.12))
		var twist := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(size_m)
		field.set_instance_transform(i,Transform3D(twist,ground.point(p)))
		field.set_instance_color(i,Color(rng.randf(),1,1))
	batch.multimesh = field
	batch.material_override = basalt
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return batch


func nearby_rubble(focus: Vector2) -> void:
	var cell := Vector2i((focus/Patch.STRIDE).floor())
	for key: Vector2i in rubble_cells.keys():
		var delta := (cell-key).abs()
		if maxi(delta.x,delta.y)>2:
			rubble_cells[key].queue_free()
			rubble_cells.erase(key)
	# Generate at most one cell per frame, from near to far.
	for ring in 3:
		for z in range(-ring,ring+1):
			for x in range(-ring,ring+1):
				var key := cell+Vector2i(x,z)
				if key in rubble_cells: continue
				if ((Vector2(key)+Vector2.ONE*0.5)*Patch.STRIDE).length()<107: continue
				rubble_cells[key] = scatter_cell(key)
				return


func dust() -> void:
	add_child(spray)
	var field := MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = QuadMesh.new()
	field.instance_count = 2500
	for i in range(field.instance_count):
		field.set_instance_transform(i,Transform3D.IDENTITY)
		field.set_instance_custom_data(i,Color(rock_seed.randf(),rock_seed.randf(),rock_seed.randf(),rock_seed.randf()))
	spray.multimesh = field
	spray.material_override = grains
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.custom_aabb = AABB(Vector3(-10,-1,-10),Vector3(20,3,20))


func update(s: Dictionary, frame: Basis, altitude: float, focus: Vector2=Vector2.ZERO) -> void:
	patch.follow(ground,focus,altitude<321.0)
	if patch.mesh and not spray.multimesh: populate()
	visible = altitude<315.0
	if not visible: return
	if origin.is_empty() or s.lander.phase=="surface" or s.lander.phase=="descent":
		origin = {"x":s.x,"y":s.y,"z":s.z}
	position = frame*Vector3(origin.x-s.x,origin.y-s.y,origin.z-s.z)
	position.y = -altitude-Lark.FEET
	nearby_rubble(focus)
	for soil: ShaderMaterial in [terrain,basalt]:
		soil.set_shader_parameter("height",altitude)
		soil.set_shader_parameter("observer",focus)
	var thrust := smoothstep(0.01,0.18,s.throttle)
	var load := thrust*(1.0-smoothstep(0.38,8.0,altitude))
	spray.visible = load>0.0
	if spray.visible:
		grains.set_shader_parameter("power",load)
		grains.set_shader_parameter("time",fmod(s.time,20000.0))
