# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Inspect the real indexed surfaces and shape keys independent of camera or lighting.
const Glove := preload("res://game/world/glove_mesh.gd")
const Pressure := preload("res://game/world/pressure_suit.gd")
const Suit := preload("res://game/world/suit.gd")
var failures := 0
var count := 0


func check(ok: bool, why: String) -> void:
	count += 1
	if not ok:
		printerr("FAIL: ",why)
		failures += 1


func check_shell(base: Array) -> void:
	var vertices: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var tris: PackedInt32Array = base[Mesh.ARRAY_INDEX]
	var sides := {}
	for i in range(0,tris.size(),3):
		for j in range(3):
			var a := tris[i+j]
			var b := tris[i+(j+1)%3]
			var key := Vector2i(mini(a,b),maxi(a,b))
			sides[key] = sides.get(key,Vector2i.ZERO) + Vector2i(1,signi(a-b))
	var watertight := true
	for side: Vector2i in sides.values():
		watertight = watertight and side == Vector2i(2,0)
	check(watertight, "no open edges or reversed seams")
	check(vertices.size()-sides.size()+tris.size()/3 == 2, "one closed shell per garment")


func check_cloth() -> void:
	var cloth := Pressure.new().cloth_surface()
	check_shell(cloth)
	var bones: PackedInt32Array = cloth[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = cloth[Mesh.ARRAY_WEIGHTS]
	var normals: PackedVector3Array = cloth[Mesh.ARRAY_NORMAL]
	var valid := weights.size() == bones.size() and weights.size() == normals.size()*4
	var active := {}
	var blends := 0
	for i in range(normals.size()):
		var total := 0.0
		var positive := 0
		for j in range(4*i,4*i+4):
			total += weights[j]
			valid = valid and weights[j] >= 0.0 and bones[j] >= 0 and bones[j] < Pressure.BONES
			if weights[j] > 0.01:
				positive += 1
				active[bones[j]] = true
		if positive > 1:
			blends += 1
		valid = valid and is_equal_approx(total,1.0) and normals[i].is_normalized()
	check(valid,"All cloth normals and skin weights are normalized")
	check(active.size() == Pressure.BONES,"All limb and fold bones are bound")
	check(blends>2000,"Shoulders, hips, elbows and knees share gradual deformation")
	print(normals.size()," suit vertices, ",blends," flexing between bones")


func check_poses(left: ArrayMesh, right: ArrayMesh) -> void:
	var a := left.surface_get_arrays(0)
	var b := right.surface_get_arrays(0)
	check_shell(a)
	check_shell(b)
	var shape_l: Array = [a]+left.surface_get_blend_shape_arrays(0)
	var shape_r: Array = [b]+right.surface_get_blend_shape_arrays(0)
	check(shape_l.size() == 4 and shape_r.size() == 4, "bind, relaxed, working and fist poses")
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var center := []
	for pose in range(4):
		var points: PackedVector3Array = shape_l[pose][Mesh.ARRAY_VERTEX]
		var mirror: PackedVector3Array = shape_r[pose][Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = shape_l[pose][Mesh.ARRAY_NORMAL]
		var valid := points.size() == colors.size()
		var tips := PackedVector3Array()
		var totals := PackedInt32Array()
		totals.resize(5)
		tips.resize(5)
		var forward := 0.0
		for i in range(points.size()):
			var p := points[i]
			valid = valid and p.is_finite() and normals[i].length() > 0.97
			valid = valid and (p*Vector3(-1,1,1)).is_equal_approx(mirror[i])
			forward = minf(forward,p.y)
			if colors[i].g >= 0.976:
				var digit := 4 if colors[i].b > 0.7 else clampi(floori(uv[i].x / 0.041)+2,0,3)
				tips[digit] += p
				totals[digit] += 1
		check(valid, "valid normals and mirrored posed positions")
		for i in range(5):
			check(totals[i]>0, "continuous tip for digit %d" % i)
			tips[i] /= maxi(1,totals[i])
		if pose == Glove.OPEN:
			check(tips[4].x > tips[3].x and tips[4].y > tips[3].y, "thumb outside index finger in bind space")
			check(tips[2].y < tips[1].y and tips[2].y < tips[3].y and tips[0].y > tips[1].y,"finger proportions")
		if pose == Glove.REST:
			for i in range(4):
				check(tips[i].z>0.033, "fingertips curl toward palm")
			check(tips[4].x<0.09 and tips[4].z>0.024,"thumb opposed")
		if pose == Glove.FIST:
			print("Leading knuckle ",forward)
			check(absf(forward-Suit.KNUCKLE.y)<0.003,"contact plane matches closed knuckles")
			check(tips[4].z>0.075 and tips[4].x<0.03,"thumb across curled fingers")
			for i in range(4):
				check(tips[i].z>0.045 and tips[i].y> -0.105,"fist fully closed")
		if pose == Glove.GRIP:
			for i in range(4):
				check(tips[i].z>Glove.HANDLE.z and tips[i].y<Glove.HANDLE.y,"Four fingers around the handle")
			check(tips[4].z>0.095 and tips[4].y>Glove.HANDLE.y,"Thumb on opposite side of the handle")
			var inside := INF
			for p: Vector3 in points:
				if absf(p.x)>0.073: continue
				var r := Vector2(p.y-Glove.HANDLE.y,p.z-Glove.HANDLE.z).length()
				inside = minf(inside,r)
			print("Handle clearance ",inside)
			check(inside>0.023 and inside<0.031,"Continuous shaft channel with compressed padding")
		print("Glove pose ",pose," fingertips ",tips)
		center.append(tips)
	check(center[0] != center[1] and center[1] != center[2], "independent skin buffers")


func _initialize() -> void:
	var source := Glove.new()
	check_poses(source.mesh_for(1),source.mesh_for(-1))
	check_cloth()
	print(count," pressure suit and glove checks: ",failures," failures")
	quit(1 if failures else 0)
