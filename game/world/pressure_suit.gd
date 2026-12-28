# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/subdivision.gd"
## Closed pressure garment. The sleeve rims share the shoulder vertices,
## and the two trouser legs share the saddle below the hip. The whole shell
## is subdivided before binding, so the silhouette bends through every pose.
const CLOTH := preload("res://game/world/pressure_fabric.gdshader")
const ARM := 0.331
const Size := preload("res://game/model/dimensions.gd")
const LEG := Size.THIGH
const BONES := 17
const TORSO := [
	# Height, half-width, depth, offset along Z.
	[0.426,0.146,0.137,0], [0.382,0.203,0.168,0], [0.294,0.242,0.191,0.004],
	[0.193,0.231,0.193,0.004], [0.137,0.219,0.185,0.003], [0.090,0.215,0.181,0],
	[0.058,0.209,0.170,0], [0.032,0.200,0.168,0], [-0.008,0.195,0.161,0],
	[-0.043,0.198,0.163,0], [-0.088,0.207,0.176,0], [-0.132,0.217,0.176,0],
	[-0.177,0.227,0.184,-0.004], [-0.225,0.232,0.175,-0.009],
]
# Distances are measured along the bind axis in metres, starting at the
# shoulder or hip. Rings bunch toward a flexion zone to carry small folds.
const SLEEVE := [
	[0.037,0.124,0.126], [0.102,0.113,0.116], [0.144,0.105,0.111],
	[0.188,0.105,0.109], [0.225,0.104,0.108], [0.263,0.100,0.104],
	[0.288,0.097,0.102], [0.308,0.094,0.100], [0.330,0.093,0.098],
	[0.353,0.094,0.097], [0.378,0.095,0.099], [0.401,0.096,0.100],
	[0.436,0.094,0.097], [0.477,0.090,0.091], [0.510,0.085,0.087],
	[0.547,0.078,0.080], [0.578,0.073,0.074], [0.610,0.068,0.069],
]
const TROUSER := [
	[0.125,0.130,0.150], [0.168,0.132,0.149], [0.22,0.126,0.139],
	[0.263,0.122,0.131], [0.31,0.115,0.125], [0.340,0.110,0.122],
	[0.364,0.107,0.118], [0.384,0.107,0.118], [0.403,0.107,0.119],
	[0.426,0.109,0.118], [0.452,0.111,0.118], [0.486,0.113,0.120],
	[0.531,0.116,0.124], [0.577,0.115,0.124], [0.619,0.108,0.121],
	[0.666,0.104,0.114], [0.694,0.100,0.110], [0.727,0.099,0.110],
	[0.759,0.094,0.105],
]
static var cached: ArrayMesh


static func bind_frame(arm: bool, d: float) -> Transform3D:
	var spread := 0.68 if arm else 0.11
	var origin := Vector3(Size.SHOULDER*d,0.294,0) if arm else Vector3(0.109*d,Size.HIP,-0.012)
	return Transform3D(Basis(Vector3.BACK,d*spread),origin)


static func first_bone(arm: bool, d: float) -> int:
	return (1 if arm else 9) + (4 if d > 0 else 0)


func vertex(p: Vector3, tag: Vector3 = Vector3.ZERO) -> int:
	var id := points.size()
	points.append(p)
	tags.append(tag)
	return id


func close_loop(loop: Array, flip: bool = false) -> void:
	var p := Vector3.ZERO
	var t := Vector3.ZERO
	for id: int in loop:
		p += points[id]
		t += tags[id]
	var size := loop.size()
	var center := vertex(p/size, t/size)
	for i in range(0,size,2):
		var a: int = loop[i]
		var b: int = loop[(i+1)%size]
		var c: int = loop[(i+2)%size]
		faces.append(Vector4i(center,c,b,a) if flip else Vector4i(center,a,b,c))


func branch(previous: Array, arm: bool, d: float) -> void:
	var frame := bind_frame(arm,d)
	var profile := SLEEVE if arm else TROUSER
	for row: Array in profile:
		var loop := []
		for k in range(8):
			var angle := (k+(1 if arm else -1))*TAU/8
			var t: float = row[0]
			if arm and t < 0.09:
				t -= 0.058*sin(angle)
			var p := Vector3(d*row[1]*sin(angle),-t,d*row[2]*cos(angle))
			if not arm:
				p.z += 0.008*smoothstep(0.15,0.35,t)-0.025*smoothstep(0.405,0.546,t)+0.017*smoothstep(0.61,0.758,t)
			loop.append(vertex(frame*p,Vector3(t,d,0) if arm else Vector3(t,0,d)))
		for k in range(8):
			var j := (k+1)%8
			faces.append(Vector4i(previous[k],previous[j],loop[j],loop[k]))
		previous = loop
	close_loop(previous)


func cage() -> void:
	var rows := []
	for i in range(TORSO.size()):
		var ring := []
		var row: Array = TORSO[i]
		for k in range(12):
			if i == 2 and k in [5,11]:
				ring.append(-1)
				continue
			var angle := (k-2)*TAU/12
			ring.append(vertex(Vector3(row[1]*sin(angle),row[0],row[2]*cos(angle)+row[3])))
		if i == 0:
			close_loop(ring,true)
		else:
			var before: Array = rows[i-1]
			for k in range(12):
				if i in [2,3] and k in [4,5,10,11]:
					continue
				var j := (k+1)%12
				faces.append(Vector4i(before[k],before[j],ring[j],ring[k]))
		rows.append(ring)
	var saddle := vertex(Vector3(0,-0.275,-0.018))
	for d: float in [1,-1]:
		var k := 5 if d > 0.0 else 11
		var b := (k+1)%12
		var f := k-1
		branch([rows[1][f],rows[1][k],rows[1][b],rows[2][b],
			rows[3][b],rows[3][k],rows[3][f],rows[2][f]],true,d)
		var lower := []
		for j in range(7):
			lower.append(rows[-1][(k+j-3)%12])
		lower.append(saddle)
		branch(lower,false,d)


func cloth_surface() -> Array:
	cage()
	subdivide()
	subdivide()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var color := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var axes := {}
	for arm: bool in [true,false]:
		for d: float in [-1,1]:
			axes[first_bone(arm,d)] = bind_frame(arm,d).affine_inverse()
	for i in range(points.size()):
		var p := points[i]
		var tag := tags[i]
		var amount := absf(tag.y)+absf(tag.z)
		var arm := absf(tag.y)>absf(tag.z)
		var d := signf(tag.y+tag.z)
		var base := first_bone(arm,d)
		var joint := ARM if arm else LEG
		var t := tag.x/maxf(0.001,amount)
		var local: Vector3 = axes[base]*p if amount>0.0 else p
		var angle := atan2(local.z,local.x)
		var ripple := sin(t*107+sin(angle*3.0+0.9*d)*1.8+angle*2.0)
		var bend := 1.0-smoothstep(0.01,0.125,absf(t-joint))
		var crease := sin((t-joint)*183.0+1.25*sin(angle*2.0+0.21)+0.71*cos(angle*3.0))
		var fold := (ripple*0.0021+crease*0.0029*bend+0.0013*sin(angle*5.0+t*39))*amount
		# Reinforcement is quilted into the cloth. The outside of a joint
		# stays smooth while the inside gathers into the fold.
		var exposed := smoothstep(0.035,0.086,local.z*(-1.0 if arm else 1.0))*bend*amount
		fold = lerpf(fold,0.0035,exposed)
		var waist := 1.0-smoothstep(0.04,0.087,absf(p.y))
		var mid := 0.002*sin(117.0*p.y+sin(19.0*p.x))*waist
		var radial := Vector3(local.x,0,local.z).normalized()
		if amount > 0.0:
			var inv: Transform3D = axes[base]
			points[i] += inv.basis.transposed()*radial*fold
		points[i] += Vector3(p.x,0,p.z).normalized()*mid*(1.0-amount)
		uv.append(Vector2(t,local.x))
		uv2.append(Vector2(local.z,p.y))
		color.append(Color(clampf(0.84+fold*25+mid*26,0.52,1.0),absf(tag.y),absf(tag.z)))
		var left := 0.0
		var right := 0.0
		if t < joint-0.125:
			var root := amount*(0.39+0.61*smoothstep(0.0,0.113 if arm else 0.174,t))
			left = 1.0-smoothstep(0.0,0.53,root)
			right = smoothstep(0.47,1.0,root)
			bones.append_array(PackedInt32Array([0,base,base+1,0]))
		else:
			left = 1.0-smoothstep(joint-0.123,joint,t)
			right = smoothstep(joint,joint+0.123,t)
			bones.append_array(PackedInt32Array([base+1,base+2,base+3,0]))
		weights.append_array(PackedFloat32Array([left,1.0-left-right,right,0.0]))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var indices := PackedInt32Array()
	for f: Vector4i in faces:
		var normal := (points[f.w]-points[f.y]).cross(points[f.z]-points[f.x]).normalized()
		for k in range(4):
			normals[f[k]] += normal
		indices.append_array(PackedInt32Array([f.x,f.y,f.z, f.x,f.z,f.w]))
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_COLOR] = color
	surface[Mesh.ARRAY_TEX_UV] = uv
	surface[Mesh.ARRAY_TEX_UV2] = uv2
	surface[Mesh.ARRAY_BONES] = bones
	surface[Mesh.ARRAY_WEIGHTS] = weights
	surface[Mesh.ARRAY_INDEX] = indices
	return surface


static func fit(rig: Skeleton3D, stripe: Color, fibers: Texture3D) -> MeshInstance3D:
	if not cached:
		cached = ArrayMesh.new()
		cached.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,new().cloth_surface())
	var skin := Skin.new()
	for i in range(BONES):
		rig.add_bone("Pressure_%02d" % i)
		skin.add_bind(i,Transform3D.IDENTITY)
	var shell := MeshInstance3D.new()
	rig.add_child(shell)
	shell.mesh = cached
	shell.skin = skin
	shell.skeleton = NodePath("..")
	var textile := ShaderMaterial.new()
	textile.shader = CLOTH
	textile.set_shader_parameter("stripe",stripe)
	textile.set_shader_parameter("fibers",fibers)
	shell.material_override = textile
	return shell


# Each transform maps a point in the A-pose directly to suit space. The
# auxiliary half-angle bones maintain the volume around a bent elbow or knee.
static func drive(rig: Skeleton3D, arm: bool, d: float, top: Node3D, hinge: Node3D) -> void:
	var first := first_bone(arm,d)
	var bind := bind_frame(arm,d)
	var end := bind.translated_local(Vector3.DOWN*(ARM if arm else LEG))
	var upper := top.transform
	var lower := upper*hinge.transform
	var cap := Basis.IDENTITY.slerp(upper.basis*bind.basis.transposed(),0.5)
	var joint := upper.basis.slerp(lower.basis,0.5)*bind.basis.transposed()
	rig.set_bone_pose(first,Transform3D(cap,upper.origin-cap*bind.origin))
	rig.set_bone_pose(first+1,upper*bind.affine_inverse())
	rig.set_bone_pose(first+2,Transform3D(joint,lower.origin-joint*end.origin))
	rig.set_bone_pose(first+3,lower*end.affine_inverse())
