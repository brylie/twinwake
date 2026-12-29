# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/subdivision.gd"
## A closed, continuous pressure glove. The five digits grow out of the
## same surface as the palm, including the web between adjacent fingers.
## Local -Y goes from wrist to fingertips. +Z is the gripping surface.
## The canonical left hand has its thumb on +X, the right is reflected
## in the mesh with reversed triangle order. Both wrist transforms stay
## right-handed for interpolation and inverse kinematics.
const OPEN := 0
const REST := 1
const GRIP := 2
const FIST := 3
# Centreline of a 56 mm rubber grip, running across the curled fingers.
const HANDLE := Vector3(0,-0.091,0.061)
const LENGTHS := [0.072,0.085,0.094,0.086] # little finger through index
const RINGS := [0.11,0.23,0.34,0.45,0.54,0.66,0.77,0.85,0.92,0.977,1.0]
static var meshes := {}


func vertex(at: Vector3, front: float, progress: float = 0.0, thumb: float = 0.0) -> int:
	points.append(at)
	tags.append(Vector3(front, progress, thumb))
	return points.size()-1


func bridge(a: Vector4i, b: Vector4i) -> void:
	for k in range(4):
		var next := (k+1)%4
		faces.append(Vector4i(a[k],a[next],b[next],b[k]))


func cage(pose: int) -> void:
	# Two cupped rows span the palm at each station. Leave one side
	# quad open for the thumb and the distal four for the finger roots.
	var previous := PackedInt32Array()
	var opening := Vector4i()
	var rows := [[0.024,0.066,0.061],[0.005,0.067,0.057],[-0.016,0.057,0.047],
		[-0.066,0.062,0.040],[-0.084,0.064,0.034],[-0.099,0.063,0.022]]
	for i in range(rows.size()):
		var ring := PackedInt32Array()
		for k in range(10):
			var x := ((k if k < 5 else 9-k)-2)*0.5
			var cupping := (0.53 if i < 3 else 0.36 if i < 5 else 0.12)*x*x
			var z: float = rows[i][2]*(1.0-cupping)*(1.0 if k < 5 else -1.0)
			var y: float = rows[i][0]+smoothstep(3.0,5.0,i)*maxf(0.0,-x)*0.009
			ring.append(vertex(Vector3(rows[i][1]*x,y,z),1.0 if k < 5 else 0.0))
		if i == 0:
			for k in range(4):
				faces.append(Vector4i(ring[k],ring[9-k],ring[8-k],ring[k+1]))
		else:
			for k in range(10):
				var after := (k+1)%10
				var wall := Vector4i(previous[k],previous[after],ring[after],ring[k])
				if i == 3 and k == 4:
					opening = wall
				else:
					faces.append(wall)
		previous = ring
	for k in range(4):
		finger(Vector4i(previous[k],previous[k+1],previous[8-k],previous[9-k]),k,pose)
	thumb(opening,pose)


static func flex(t: float, digit: int, pose: int) -> float:
	if pose == FIST:
		return 0.21+3.06*t
	if pose == OPEN:
		return 0.033*t
	var curl := 1.0-0.096*digit
	# Curvature is distributed over each joint, not over the rigid shafts.
	return curl*(0.34+0.69*smoothstep(0.22,0.65,t)+0.40*smoothstep(0.61,0.98,t))


func finger(root: Vector4i, digit: int, pose: int) -> void:
	var p := midpoint(root)
	var base := p
	var last := root
	var before := 0.0
	var spread := (digit-1.5)*(0.081 if pose == OPEN else 0.0 if pose == FIST else 0.024)
	var frame := Basis(Vector3.BACK,spread)
	for t: float in RINGS:
		var turn := flex((t+before)*0.5,digit,pose)
		var length_m: float = LENGTHS[digit]
		if pose == FIST:
			length_m = maxf(0.08,length_m)
		p += frame*Vector3(0,-cos(turn),sin(turn))*length_m*(t-before)
		before = t
		var angle := flex(t,digit,pose)
		if pose==GRIP:
			# These fingers follow an arc around a shared shaft. A short
			# transition rolls the padding away from the knuckle seam.
			var start := asin(clampf((HANDLE.y-base.y)/0.046,-1,1))
			angle = start+length_m*t/0.046
			p.y = HANDLE.y-0.046*sin(angle)
			p.z = HANDLE.z-0.046*cos(angle)-(HANDLE.z-0.046*cos(start)-base.z)*(1.0-smoothstep(0,0.34,t))
			angle += 0.46*(1.0-smoothstep(0.08,0.42,t))
		# Rounded, reinforced fingertips with a broad pad at the end.
		var taper := (1.0-0.105*t)*sqrt(1.0-clampf((t-0.86)/0.158,0,1)**2)
		var x := frame.x*(0.0156 if digit == 0 else 0.0168)*taper
		var z := frame*Vector3(0,sin(angle),cos(angle))*0.0193*taper
		var ring := Vector4i(vertex(p-x+z,1,t),vertex(p+x+z,1,t),vertex(p+x-z,0,t),vertex(p-x-z,0,t))
		bridge(last,ring)
		last = ring
	faces.append(last)


static func thumb_axis(t: float, pose: int) -> Vector3:
	var opposition := smoothstep(0.09,0.88,t)
	match pose:
		OPEN: return Vector3(0.73-0.28*opposition,-0.77,0.085).normalized()
		REST: return Vector3(0.64-1.09*opposition,-0.77,0.65-0.31*opposition).normalized()
		_: return Vector3(0.55-1.22*opposition,-0.64,0.84-0.62*opposition).normalized()


func thumb(root: Vector4i, pose: int) -> void:
	var p := midpoint(root)
	var start := p
	var last := root
	var before := 0.0
	for t: float in RINGS:
		p += thumb_axis((t+before)*0.5,pose)*0.096*(t-before)
		before = t
		var axis := thumb_axis(t,pose)
		var thickness := (0.026-0.007*smoothstep(0,0.71,t))*sqrt(1.0-clampf((t-0.835)/0.19,0,1)**2)
		# Oppose the thumb across the curled index and middle fingers.
		if pose == FIST:
			var a := Vector3(0.086,-0.052,0.057)
			var b := Vector3(0.053,-0.067,0.103)
			var end := Vector3(0.012,-0.088,0.085)
			p = start.bezier_interpolate(a,b,end,t)
			axis = start.bezier_derivative(a,b,end,t).normalized()
		if pose == GRIP:
			var a := Vector3(0.079,-0.012,0.053)
			var b := Vector3(0.066,-0.036,0.116)
			var end := Vector3(0.028,-0.071,0.105)
			p = start.bezier_interpolate(a,b,end,t)
			axis = start.bezier_derivative(a,b,end,t).normalized()
		var front := axis.cross(Vector3.UP).normalized()*thickness
		var edge := front.cross(axis)
		var ring := Vector4i(vertex(p+front+edge,1,t,1),vertex(p-front+edge,0,t,1),
			vertex(p-front-edge,0,t,1),vertex(p+front-edge,1,t,1))
		bridge(last,ring)
		last = ring
	faces.append(last)


func build_surface(pose: int) -> Array:
	# Each pose owns its vertex buffer. Reusing the packed array would
	# overwrite the open hand and both blend targets with the last grip.
	points = PackedVector3Array()
	tags.clear()
	faces.clear()
	cage(pose)
	subdivide()
	subdivide()
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var indices := PackedInt32Array()
	for f: Vector4i in faces:
		var normal := (points[f.w]-points[f.y]).cross(points[f.z]-points[f.x]).normalized()
		for k in range(4):
			normals[f[k]] += normal
		if pose == OPEN:
			indices.append_array(PackedInt32Array([f.x,f.y,f.z, f.x,f.z,f.w]))
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	if pose == OPEN:
		var colors := PackedColorArray()
		var uv := PackedVector2Array()
		for i in range(points.size()):
			colors.append(Color(tags[i].x,tags[i].y,tags[i].z))
			uv.append(Vector2(points[i].x,-points[i].y))
		surface[Mesh.ARRAY_COLOR] = colors
		surface[Mesh.ARRAY_TEX_UV] = uv
		surface[Mesh.ARRAY_INDEX] = indices
	return surface


func mesh_for(side: float) -> ArrayMesh:
	if not meshes.is_empty():
		return meshes[side]
	var surface := build_surface(OPEN)
	var shapes: Array[Array] = [build_surface(REST),build_surface(GRIP),build_surface(FIST)]
	for sign_x: float in [1.0,-1.0]:
		if sign_x < 0:
			for array: Array in [surface]+shapes:
				for channel: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:
					var vectors: PackedVector3Array = array[channel].duplicate()
					for i in range(vectors.size()):
						vectors[i].x *= -1.0
					array[channel] = vectors
			var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
			indices.reverse()
			surface[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_blend_shape("Relax")
		mesh.add_blend_shape("Grip")
		mesh.add_blend_shape("Fist")
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface,shapes)
		meshes[sign_x] = mesh
	return meshes[side]
