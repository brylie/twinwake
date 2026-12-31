# SPDX-License-Identifier: Apache-2.0
extends MeshInstance3D
## A continuous 1 m mesh under the local player, with progressively wider
## triangles toward the skyline. All coordinates stay relative to Lark.
## The old mesh remains intact until every row of its successor is ready.
const Ground := preload("res://game/model/lunar_ground.gd")
const FINE := 64
const STRIDE := 32
const STEPS := FINE+4*16
const WIDTH := STEPS*2+1
const COUNT := WIDTH*WIDTH
var centre := Vector2i.ZERO
var pending := Vector2i.ZERO
var rows := 0
var heights := PackedVector3Array()
var shades := PackedColorArray()
var offsets := PackedInt32Array()
var indices := PackedInt32Array()
var building := PackedVector3Array()
var colours := PackedColorArray()
var normals := PackedVector3Array()
var old_x := PackedInt32Array()
var old_z := PackedInt32Array()
var lookup := {}


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in WIDTH:
		var n := i-STEPS
		var distance := mini(absi(n),FINE)
		for level in 4:
			distance += clampi(absi(n)-FINE-16*level,0,16)*(2<<level)
		offsets.append(signi(n)*distance)
		lookup[offsets[i]] = i
	# Match Ground.elevation's diagonal at every cell, in both hemispheres.
	indices.resize(6*(WIDTH-1)*(WIDTH-1))
	var offset := 0
	for z in WIDTH-1:
		for x in WIDTH-1:
			var i := z*WIDTH+x
			indices[offset] = i
			indices[offset+1] = i+1
			indices[offset+2] = i+WIDTH
			indices[offset+3] = i+WIDTH
			indices[offset+4] = i+1
			indices[offset+5] = i+WIDTH+1
			offset += 6
	building.resize(COUNT)
	colours.resize(COUNT)
	normals.resize(COUNT)
	old_x.resize(WIDTH)
	old_z.resize(WIDTH)
	old_x.fill(-1)
	old_z.fill(-1)


func begin(at: Vector2i) -> void:
	rows = 0
	pending = at
	if heights.is_empty(): return
	# All levels are aligned to the same 32 m lattice. Reuse shared
	# samples, including those moving between different levels of detail.
	for i in WIDTH:
		old_x[i] = lookup.get(offsets[i]+pending.x-centre.x,-1)
		old_z[i] = lookup.get(offsets[i]+pending.y-centre.y,-1)


func build_rows(ground: Ground, count: int) -> void:
	if rows==WIDTH: return
	var end := mini(WIDTH,rows+count)
	for z in range(rows,end):
		var v := pending.y+offsets[z]
		for x in WIDTH:
			var i := z*WIDTH+x
			if old_z[z]>=0 and old_x[x]>=0:
				var previous := old_z[z]*WIDTH+old_x[x]
				building[i] = heights[previous]
				colours[i] = shades[previous]
			else:
				var u := pending.x+offsets[x]
				var sample := ground.sample_at(u,v)
				building[i] = Vector3(u,sample.x,v)
				colours[i] = Color(sample.y,sample.y,sample.y)
		if z>0: normal_row(z-1)
	rows = end
	if rows<WIDTH: return
	normal_row(WIDTH-1)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = building
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var tile := ArrayMesh.new()
	tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh = tile
	centre = pending
	heights = building
	shades = colours
	building = PackedVector3Array()
	colours = PackedColorArray()
	building.resize(COUNT)
	colours.resize(COUNT)


func normal_row(z: int) -> void:
	var ahead := WIDTH if z<WIDTH-1 else 0
	var behind := WIDTH if z>0 else 0
	for x in WIDTH:
		var i := z*WIDTH+x
		var across := building[i+int(x<WIDTH-1)]-building[i-int(x>0)]
		var along := building[i+ahead]-building[i-behind]
		normals[i] = along.cross(across).normalized()


func follow(ground: Ground, focus: Vector2, close: bool) -> void:
	var delta := (focus-Vector2(centre)).abs()
	var distance := maxf(delta.x,delta.y)
	var jump := distance>FINE-8
	if jump or (rows==WIDTH and distance>=STRIDE):
		var target := Vector2i(focus.snapped(Vector2.ONE*STRIDE))
		if target!=pending: begin(target)
	# Descent prewarms the field. A tow or joining a distant partner
	# must show matching contact geometry on the first frame.
	var urgent := close and (mesh==null or jump)
	build_rows(ground,WIDTH if urgent else 6)
