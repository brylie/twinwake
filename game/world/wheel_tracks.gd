# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Cosmetic imprints in the terrain's frame. March by contact distance,
## independent of render frequency and the interval between host snapshots.
const Rover := preload("res://game/model/rover.gd")
const Ground := Rover.Ground
const Size := Rover.Size
const TREAD := preload("res://game/world/tread.gdshader")
const EJECTA := preload("res://game/world/wheel_dust.gdshader")
const SCRAPE := preload("res://game/world/furrow.gdshader")
const PITCH := TAU*Size.TYRE/36.0
const SPAN := PITCH*3.0
const MARKS := 4096
const GRAINS := 1400
var ink := ShaderMaterial.new()
var soil := ShaderMaterial.new()
var marks: MultiMesh
var cuts: MultiMesh
var furrows := 0
var prior_load := 0.0
var blade := Vector2.ZERO
var loose := 0.0
var grains: MultiMesh
var dust: MultiMeshInstance3D
var trail := PackedVector2Array()
var carry := [0.0,0.0]
var rng := RandomNumberGenerator.new()
var printed := 0
var lifted := 0
var last_dust := -INF
var last_odometer := -1.0
var last_time := -1.0
var epoch := 0.0


func batch(mesh: Mesh, count: int, mat: ShaderMaterial, custom: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	add_child(node)
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = custom
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = count
	node.multimesh.visible_instance_count = 0
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-104,-24,-104),Vector3(208,48,208))
	return node


func _init() -> void:
	rng.seed = 48103
	ink.shader = TREAD
	var patch := PlaneMesh.new()
	patch.size = Vector2(Size.TYRE_WIDTH,SPAN+0.001)
	marks = batch(patch,MARKS,ink,false).multimesh
	var cut := PlaneMesh.new()
	cut.size = Vector2(1.11,0.21)
	var grooves := ShaderMaterial.new()
	grooves.shader = SCRAPE
	cuts = batch(cut,384,grooves,false).multimesh
	soil.shader = EJECTA
	soil.set_shader_parameter("gravity",Ground.G)
	dust = batch(QuadMesh.new(),GRAINS,soil,true)
	grains = dust.multimesh


func stamp(ground: Ground, point: Vector2, axis: Vector2, wheel: int, r: Dictionary, now: float) -> void:
	var right := Vector2(-axis.y,axis.x)
	var a := right*0.098
	var b := axis*0.081
	var across := (ground.point(point+a)-ground.point(point-a)).normalized()
	var back := (ground.point(point-b)-ground.point(point+b)).normalized()
	var tangent := Basis(across,back.cross(across),back).orthonormalized()
	var center := ground.point(point,0.007)
	marks.set_instance_transform(printed%MARKS,Transform3D(tangent,center))
	printed += 1
	var speed := absf(r.speed)
	if speed<0.7: return
	var sign_side := -1.0 if wheel==0 else 1.0
	var energy := clampf(0.13*speed+0.09*absf(r.force),0.0,1.0)
	var count := roundi(4+energy*14)
	for i in range(count):
		var spot := center+across*rng.randf_range(-0.109,0.109)+Vector3.UP*0.032
		var up := rng.randf_range(0.16,1.65)*energy
		var spread := rng.randf_range(-0.61,1.06)*energy
		var v := back*signf(r.speed)*rng.randf_range(0.13,1.4)*energy
		v += across*sign_side*spread+Vector3.UP*up
		var index := lifted%GRAINS
		grains.set_instance_transform(index,Transform3D(Basis.IDENTITY,spot))
		grains.set_instance_custom_data(index,Color(v.x,v.y,v.z,now))
		lifted += 1
	last_dust = now


func dig(ground: Ground, r: Dictionary, now: float) -> void:
	var amount: float = r.hopper-prior_load
	prior_load = r.hopper
	if r.depth<=0 or not r.grounded:
		loose = 0.0
		blade = Vector2.INF
		return
	var shaft := Rover.Soil.drums(ground,r).origin
	var head := Vector2(shaft.x,shaft.z)
	var delta := head-blade
	blade = head
	var distance := delta.length()
	# Several frames can show one host snapshot. A repeated observation
	# leaves the distance since the last cut intact.
	if amount==0.0 and distance<0.00001: return
	if amount<=0 or distance>1.5:
		loose = 0.0
		return
	var nose := Ground.forward(r.yaw)
	var right := Vector2(-nose.y,nose.x)
	var across := (ground.point(head+right*0.49)-ground.point(head-right*0.49)).normalized()
	var back := (ground.point(head-nose*0.08)-ground.point(head+nose*0.08)).normalized()
	var tangent := Basis(across,back.cross(across),back).orthonormalized()
	loose += distance
	while loose>0.18:
		loose -= 0.18
		var centre := ground.point(head-delta.normalized()*loose,0.009)
		cuts.set_instance_transform(furrows%cuts.instance_count,Transform3D(tangent,centre))
		furrows += 1
		for i in 28:
			var side := 1.0 if i%2 else -1.0
			var p := centre+across*side*rng.randf_range(0.13,0.54)
			var v := back*rng.randf_range(-1.28,1.02)+across*side*rng.randf_range(0.14,0.71)
			v.y += rng.randf_range(0.36,1.15)
			grains.set_instance_transform(lifted%GRAINS,Transform3D(Basis.IDENTITY,p))
			grains.set_instance_custom_data(lifted%GRAINS,Color(v.x,v.y,v.z,now))
			lifted += 1
		last_dust = now


func update(ground: Ground, r: Dictionary, time: float) -> void:
	if last_time<0 or time<last_time or r.odometer<last_odometer:
		epoch = time
		printed = 0
		furrows = 0
		prior_load = r.hopper
		lifted = 0
		last_dust = -INF
		trail.clear()
	var elapsed := time-epoch
	# A discontinuity can be a recovery tow or a late snapshot. Never
	# leave a straight track across a teleport or a jump.
	if not r.grounded or time-last_time>0.42: trail.clear()
	if trail.is_empty():
		blade = Vector2.INF
		loose = 0.0
	if r.grounded:
		var fresh := trail.is_empty()
		if fresh: trail.resize(2)
		for i in range(2):
			var p := Rover.axle(r,Rover.WHEELS[2+i])
			var before := trail[i]
			var delta := p-before
			var distance := delta.length()
			trail[i] = p
			if fresh or distance>maxf(0.28,1.9*(r.odometer-last_odometer)):
				carry[i] = 0.0
				continue
			if distance<0.00001: continue
			var along: float = SPAN-carry[i]
			var direction := delta/distance
			while along<=distance:
				var age := (1.0-along/distance)*(time-last_time)
				stamp(ground,before+direction*along,direction*signf(r.speed if r.speed!=0 else 1.0),i,r,elapsed-age)
				along += SPAN
			carry[i] = SPAN+distance-along
	dig(ground,r,elapsed)
	cuts.visible_instance_count = mini(furrows,cuts.instance_count)
	last_odometer = r.odometer
	last_time = time
	marks.visible_instance_count = mini(printed,MARKS)
	grains.visible_instance_count = mini(lifted,GRAINS)
	dust.visible = elapsed-last_dust<1.36
	if dust.visible: soil.set_shader_parameter("clock",elapsed)
