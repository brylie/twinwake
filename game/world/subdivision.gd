# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Catmull-Clark subdivision for the closed pressure-suit and glove cages.
## Tags carry material and skinning coordinates through subdivision.
var points := PackedVector3Array()
var tags := PackedVector3Array()
var faces: Array[Vector4i] = []


# Each undirected edge has exactly two incident faces.
func subdivide() -> void:
	var n := points.size()
	var valence := PackedInt32Array()
	var average := PackedVector3Array()
	valence.resize(n)
	average.resize(n)
	var edges := {}
	var refined: Array[Vector4i] = []
	for face: Vector4i in faces:
		var middle := midpoint(face)
		var center := points.size()
		points.append(middle)
		tags.append((tags[face.x]+tags[face.y]+tags[face.z]+tags[face.w])*0.25)
		var edge := Vector4i()
		for j in range(4):
			var a := face[j]
			var b := face[(j+1)%4]
			var key := Vector2i(mini(a,b),maxi(a,b))
			average[a] += middle+points[a]+points[b]
			valence[a] += 1
			if not edges.has(key):
				edges[key] = points.size()
				points.append((points[a]+points[b]+middle)*0.25)
				tags.append((tags[a]+tags[b])*0.5)
			else:
				points[edges[key]] += middle*0.25
			edge[j] = edges[key]
		for j in range(4):
			refined.append(Vector4i(face[j],edge[j],center,edge[(j+3)%4]))
	for i in range(n):
		var degree := valence[i]
		points[i] = (average[i]/degree + points[i]*(degree-3))/degree
	faces = refined


func midpoint(loop: Vector4i) -> Vector3:
	return (points[loop.x]+points[loop.y]+points[loop.z]+points[loop.w])*0.25
