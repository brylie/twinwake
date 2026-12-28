# SPDX-License-Identifier: Apache-2.0
extends Node3D
## A curved, non-uniform mesh gives centimetre detail at the footpads and
## a rocky horizon half a kilometre away. Scatter uses its own fixed seed.
const Orbit := preload("res://game/model/orbit.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const ReliefNoise := preload("res://game/world/weather.gd")
const Soil := preload("res://game/world/regolith.gdshader")
const Ejecta := preload("res://game/world/ejecta.gdshader")
const STEPS := 87
const WIDTH := STEPS*2+1
const FACES := 7
var terrain := ShaderMaterial.new()
var basalt := ShaderMaterial.new()
var grains := ShaderMaterial.new()
var spray := MultiMeshInstance3D.new()
var rock_seed := RandomNumberGenerator.new()
var relief := FastNoiseLite.new()
var craters := PackedVector4Array()
var rows := 0
var heights := PackedVector3Array()
var shades := PackedColorArray()
var origin := {}


func _init() -> void:
	rock_seed.seed = 40671
	relief.seed = 867
	relief.frequency = 1.0
	relief.fractal_octaves = 4
	terrain.shader = Soil
	terrain.set_shader_parameter("mineral",ReliefNoise.volume())
	basalt.shader = Soil
	basalt.set_shader_parameter("mineral",ReliefNoise.volume())
	basalt.set_shader_parameter("rock",true)
	grains.shader = Ejecta
	heights.resize(WIDTH*WIDTH)
	shades.resize(WIDTH*WIDTH)
	for i in range(32):
		var a := i*2.39
		var distance := pow(1.158,i)*5.6
		var size_m := distance*rock_seed.randf_range(0.13,0.42)
		craters.append(Vector4(sin(a)*distance,cos(a)*distance,size_m,rock_seed.randf_range(0.22,0.47)))


func sample_at(x: float, z: float) -> Vector2:
	var r := sqrt(x*x+z*z)
	var mountain := relief.get_noise_2d(x*0.0067,z*0.0067)
	var broad := relief.get_noise_2d(x*0.024,z*0.024)
	var ridges := smoothstep(13.0,247.0,r)
	var surface := relief.get_noise_2d(x*0.19,z*0.19)*0.358+relief.get_noise_2d(x*1.35,z*1.35)*0.091
	var material := 0.756+broad*0.19
	surface += ridges*(maxf(0,mountain+0.31)*30.0+broad*7.0)
	surface += smoothstep(1.0,27.0,r)*broad*1.88
	for c: Vector4 in craters:
		var dx := (x-c.x)/c.z
		var dz := (z-c.y)/c.z
		var squared := dx*dx+dz*dz
		if squared>2.65: continue
		var p := sqrt(squared)+0.085*broad
		var rim := 1.0-smoothstep(0.0,0.37,absf(p-1.0))
		var inside := 1.0-smoothstep(0.33,1.0,p)
		surface += (0.32*rim-0.64*inside)*c.z*c.w
		material += rim*0.136-inside*0.14
	surface = (surface-r*r/(2.0*Orbit.LUNAR_R))*smoothstep(2.07,5.25,r)
	return Vector2(surface,clampf(material,0.42,1.0))


func coord(i: int) -> float:
	return 1.36*sinh(float(i-STEPS)*6.81/STEPS)


func build_rows(n: int) -> void:
	var end := mini(WIDTH,rows+n)
	for z in range(rows,end):
		var v := coord(z)
		for x in range(WIDTH):
			var u := coord(x)
			var sample := sample_at(u,v)
			heights[z*WIDTH+x] = Vector3(u,sample.x,v)
			shades[z*WIDTH+x] = Color(sample.y,sample.y,sample.y)
	rows = end
	if rows==WIDTH:
		finish_land()
		scatter()
		dust()


func finish_land() -> void:
	var normals := PackedVector3Array()
	normals.resize(heights.size())
	var faces := PackedInt32Array()
	for z in range(WIDTH):
		for x in range(WIDTH):
			var i := z*WIDTH+x
			var across := heights[i+int(x<WIDTH-1)]-heights[i-int(x>0)]
			var along := heights[i+WIDTH*int(z<WIDTH-1)]-heights[i-WIDTH*int(z>0)]
			normals[i] = along.cross(across).normalized()
			if x<WIDTH-1 and z<WIDTH-1:
				faces.append_array([i,i+1,i+WIDTH,i+WIDTH,i+1,i+WIDTH+1])
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = heights
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_COLOR] = shades
	surface[Mesh.ARRAY_INDEX] = faces
	var tile := ArrayMesh.new()
	tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface)
	var ground := MeshInstance3D.new()
	ground.mesh = tile
	ground.material_override = terrain
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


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
			var center := Vector3(x,sample_at(x,z).x,z)
			var size_m := Vector3(1,rock_seed.randf_range(0.37,1.48),rock_seed.randf_range(0.41,1.12))*radius
			var twist := Basis(Vector3.UP,j*2.39).scaled_local(size_m)
			field.set_instance_transform(j,Transform3D(twist,center))
			field.set_instance_color(j,Color(rock_seed.randf(),1,1))
		rubble.multimesh = field
		rubble.material_override = basalt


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


func update(s: Dictionary, frame: Basis, altitude: float) -> void:
	if rows<WIDTH:
		build_rows(WIDTH if altitude<321.0 else 4)
	visible = altitude<315.0
	if not visible: return
	if origin.is_empty() or s.lander.phase=="surface" or s.lander.phase=="descent":
		origin = {"x":s.x,"y":s.y,"z":s.z}
	position = frame*Vector3(origin.x-s.x,origin.y-s.y,origin.z-s.z)
	position.y = -altitude-Lark.FEET
	terrain.set_shader_parameter("height",altitude)
	basalt.set_shader_parameter("height",altitude)
	var thrust := smoothstep(0.01,0.18,s.throttle)
	var load := thrust*(1.0-smoothstep(0.38,8.0,altitude))
	spray.visible = load>0.0
	if spray.visible:
		grains.set_shader_parameter("power",load)
		grains.set_shader_parameter("time",fmod(s.time,20000.0))
