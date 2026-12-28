# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Pressure garments are lofted over elliptical cross-sections. Circumferential
## folds physically change the silhouette and shade the valleys in the cloth.
const SIDES := 40
const SUBDIVISIONS := 4


static func loft(profile: Array, wrinkle: float, phase: float) -> ArrayMesh:
	# Rows contain height, half-width, half-depth and a forward offset.
	var rings := (profile.size() / 4 - 1) * SUBDIVISIONS + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var shades := PackedColorArray()
	var indices := PackedInt32Array()
	var pitch := SIDES+1
	for j in range(rings):
		var section := mini(j/SUBDIVISIONS,profile.size()/4-2)*4
		var t := 1.0 if j == rings-1 else (j%SUBDIVISIONS)/float(SUBDIVISIONS)
		var k := smoothstep(0.0,1.0,t)
		var y := lerpf(profile[section],profile[section+4],t)
		var rx := lerpf(profile[section+1],profile[section+5],lerpf(t,k,0.42))
		var rz := lerpf(profile[section+2],profile[section+6],lerpf(t,k,0.42))
		var dz := lerpf(profile[section+3],profile[section+7],k)
		var v := float(j)/(rings-1)
		var seams := 1.0-smoothstep(0.0,0.12,minf(v,1.0-v))
		for i in range(SIDES+1):
			var a := TAU*i/SIDES
			var pinch := sin(y*97.0 + phase + 1.73*cos(2.0*a + v*3.1)) + 0.53*sin(151*y-4.0*a+phase)
			var cloth := 1.0 + wrinkle*(0.017*sin(7*a+4*v) + 0.027*pinch + 0.01*cos(13*a-17*v))
			vertices.append(Vector3(rx*sin(a)*cloth, y+0.0028*wrinkle*sin(3*a+phase+y*18),rz*cos(a)*cloth+dz))
			uvs.append(Vector2(float(i)/SIDES,v))
			var shade := clampf(0.91+0.142*wrinkle*pinch-0.18*seams,0.37,1.0)
			shades.append(Color(shade,shade,shade))
	for j in range(rings):
		for i in range(SIDES+1):
			var index := j*pitch+i
			var across := (vertices[j*pitch+(i+1)%SIDES]-vertices[j*pitch+posmod(i-1,SIDES)]).normalized()
			var down := vertices[mini(j+1,rings-1)*pitch+i]-vertices[maxi(0,j-1)*pitch+i]
			normals.append(down.cross(across).normalized())
			tangents.append_array(PackedFloat32Array([across.x,across.y,across.z,-1.0]))
			if i < SIDES and j < rings-1:
				indices.append_array(PackedInt32Array([index,index+1,index+pitch,index+pitch,index+1,index+pitch+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = shades
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return shape
