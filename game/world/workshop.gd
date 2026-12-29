# SPDX-License-Identifier: Apache-2.0
extends Node3D
## A render-only procedural stack. Each part's origin is its upper socket.
## Local +Y points to the nose. All dimensions in this model are metres.
const Assembly := preload("res://game/model/assembly.gd")
const Size := Assembly.Size
const WHITE := Color("e1e2db")
const SILVER := Color("adb5bd")
const STEEL := Color("566374")
const DARK := Color("182230")
const ORANGE := Color("c44825")
const HONEY := Color("e39430")
const GLASS := Color("20bada")
const MINT := Color("64f9df")

const Finish := preload("res://game/world/finish.gdshader")
const PortGlass := preload("res://game/world/port_glass.gdshader")
const FinishNoise := preload("res://game/world/weather.gd")
const CERAMIC := Color("deded6")
const ALLOY := Color("a6acb2")
const CARBON := Color("333b46")
const OXIDE := Color("b65934")
const BRASS := Color("c49b58")
const INCONEL := Color("817c74")
const SHADOW := Color("0d1117")
const COATINGS := {"Porcelain": CERAMIC, "Titanium": ALLOY, "Graphite": CARBON, "Oxide": OXIDE}
var coating := CERAMIC
var materials := {}
var surfaces := {}
var port_glass := ShaderMaterial.new()


func material(tint: Color, glow: bool = false) -> StandardMaterial3D:
	var key := tint.to_html() + str(glow)
	if key in materials:
		return materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.28 if tint in [STEEL,SILVER] else (0.62 if tint == WHITE else 0.47)
	m.metallic = 0.73 if tint in [STEEL, SILVER] else (0.37 if tint == DARK else 0.10)
	if glow:
		m.emission_enabled = true
		m.emission = tint
		m.emission_energy_multiplier = 1.25
	materials[key] = m
	return m


func place(parent: Node3D, mesh: Mesh, point: Vector3, color: Color, glow: bool = false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material(color, glow)
	item.position = point
	parent.add_child(item)
	return item


func block(parent: Node3D, point: Vector3, dimensions: Vector3, color: Color,
		glow: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	return place(parent, mesh, point, color, glow)


func cylinder(parent: Node3D, y: float, h: float, top: float, bottom: float,
		color: Color, glow: bool = false, sides: int = 48) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.height = h
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.radial_segments = sides
	mesh.rings = 1
	return place(parent, mesh, Vector3(0, y, 0), color, glow)


func ring(parent: Node3D, y: float, h: float, r: float, color: Color, glow: bool = false) -> MeshInstance3D:
	return cylinder(parent, y, h, r, r, color, glow)


func radial(parent: Node3D, angle: float, y: float, r: float, dimensions: Vector3,
		color: Color, glow: bool = false) -> MeshInstance3D:
	var piece := block(parent, Vector3(sin(angle) * r, y, cos(angle) * r), dimensions, color, glow)
	piece.rotation.y = angle
	return piece




# Each rigid group of pipes and plates can share unit tubes and boxes.
# Group in local metres before the rocket moves. Joints form separate
# groups to keep the armatures, radar, and repair latch articulated.
static func instance_fittings(anchor: Node3D, joints: Array = []) -> void:
	# A complete subassembly has already partitioned its moving parts.
	# A parent must never rebatch leftover fittings across those pivots.
	if anchor.has_meta(&"fittings_batched"): return
	anchor.set_meta(&"fittings_batched",true)
	var groups := {}
	collect_fittings(anchor, Transform3D.IDENTITY, joints, groups)
	for key: Array in groups:
		var entries: Array = groups[key]
		if entries.size() < 3:
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		if key[1] == 0:
			batch.mesh = BoxMesh.new()
		else:
			var tube := CylinderMesh.new()
			tube.radial_segments = key[1]
			tube.rings = 1
			tube.top_radius = 1.0
			tube.bottom_radius = 1.0
			tube.height = 1.0
			batch.mesh = tube
		batch.instance_count = entries.size()
		for i in range(entries.size()):
			batch.set_instance_transform(i, entries[i][0])
			entries[i][1].free()
		var group := MultiMeshInstance3D.new()
		group.multimesh = batch
		group.material_override = key[0]
		anchor.add_child(group)


static func collect_fittings(parent: Node3D, frame: Transform3D, joints: Array, groups: Dictionary) -> void:
	for child: Node in parent.get_children():
		if not child is Node3D or not child.visible:
			continue
		if child.has_meta(&"fittings_batched"): continue
		if child in joints:
			instance_fittings(child, joints)
			continue
		var at: Transform3D = frame * child.transform
		if not child is MeshInstance3D:
			if child.get_child_count() > 0:
				collect_fittings(child, at, joints, groups)
			continue
		if not child.material_override is StandardMaterial3D or child.get_child_count() > 0:
			continue
		var shape: Mesh = child.mesh
		var sides := 0
		if shape is BoxMesh:
			at.basis = at.basis.scaled_local(shape.size)
		elif shape is CylinderMesh and shape.top_radius == shape.bottom_radius:
			sides = shape.radial_segments
			at.basis = at.basis.scaled_local(Vector3(shape.top_radius,shape.height,shape.top_radius))
		else:
			continue
		var key := [child.material_override, sides]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([at,child])


func finish(tint: Color, pattern: int = 0, extent: Vector2 = Vector2.ONE) -> ShaderMaterial:
	var key := [tint, pattern, extent]
	if key in surfaces:
		return surfaces[key]
	var shader := ShaderMaterial.new()
	shader.shader = Finish
	var metal := 0.14
	var rough := 0.55
	if tint in [ALLOY, SILVER, INCONEL, BRASS, STEEL]:
		metal = 0.84
		rough = 0.31 if tint in [ALLOY, INCONEL] else 0.25
	elif tint in [CARBON, DARK, SHADOW]:
		metal = 0.38
		rough = 0.49
	elif tint == OXIDE:
		metal = 0.25
		rough = 0.63
	shader.set_shader_parameter("pigment", tint)
	shader.set_shader_parameter("metal", metal)
	shader.set_shader_parameter("rough", rough)
	shader.set_shader_parameter("extent", extent)
	shader.set_shader_parameter("pattern", pattern)
	shader.set_shader_parameter("grain_map", FinishNoise.volume())
	surfaces[key] = shader
	return shader


func pivot(parent: Node3D, at: Vector3 = Vector3.ZERO, yaw_angle: float = 0.0) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	node.rotation.y = yaw_angle
	return node


func strut(parent: Node3D, a: Vector3, b: Vector3, radius: float, tint: Color, sides: int = 12) -> MeshInstance3D:
	var tube := cylinder(parent,0.0,a.distance_to(b),radius,radius,tint,false,sides)
	tube.position = 0.5*(a+b)
	tube.basis = Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	return tube


# A profile runs from top to bottom along the outside, then back up the
# inside for rolled edges and hollow bells. U wraps once, V measures arc
# length. Analytic normals are continuous across the meridian seam.
static func revolution(profile: PackedVector2Array, sides: int = 64, arc: float = TAU) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var run := PackedFloat32Array([0])
	for j in range(1,profile.size()):
		run.append(run[j-1] + profile[j].distance_to(profile[j-1]))
	var pitch := sides + 1
	for j in range(profile.size()):
		var p := profile[j]
		var edge := (p-profile[maxi(0,j-1)]).normalized()+(profile[mini(profile.size()-1,j+1)]-p).normalized()
		var outward := Vector2(-edge.y,edge.x).normalized()
		if p.x == 0:
			outward = Vector2(0,signf(outward.y))
		for i in range(sides+1):
			var angle := arc*i/sides
			var ray := Vector3(sin(angle),0,cos(angle))
			vertices.append(ray*p.x + Vector3.UP*p.y)
			normals.append(ray*outward.x + Vector3.UP*outward.y)
			tangents.append_array(PackedFloat32Array([ray.z,0,-ray.x,-1]))
			uvs.append(Vector2(float(i)/sides,run[j]/run[-1]))
			if i == sides or j == 0:
				continue
			var k := (j-1)*pitch+i
			indices.append_array(PackedInt32Array([k,k+1,k+pitch,k+pitch,k+1,k+pitch+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return shape


func turn(parent: Node3D, section: Array, tint: Color, pattern: int = 0, sides: int = 64, arc: float = TAU) -> MeshInstance3D:
	var profile := PackedVector2Array()
	var widest := 0.0
	var run := 0.0
	for i in range(0,section.size(),2):
		var p := Vector2(section[i],section[i+1])
		widest = maxf(widest,p.x)
		if i:
			run += profile[-1].distance_to(p)
		profile.append(p)
	var body := place(parent,revolution(profile,sides,arc),Vector3.ZERO,tint)
	body.material_override = finish(tint,pattern,Vector2(arc*widest,run))
	return body


func belt(parent: Node3D, y: float, h: float, r: float, tint: Color, pattern: int = 0, lip: float = 0.024) -> MeshInstance3D:
	var hi := y+h*0.5
	var lo := y-h*0.5
	var k := minf(0.005,minf(h*0.15,lip*0.4))
	return turn(parent,[r-lip,hi, r-k,hi, r,hi-k, r,lo+k, r-k,lo, r-lip,lo],tint,pattern)


# Rounded, optionally tapered hatch trim and equipment housings. Their
# flat face points along local +Z, while the edge has a small bevel.
func plate(parent: Node3D, at: Vector3, dims: Vector3, tint: Color, corner: float = 0.018, taper: float = 1.0) -> MeshInstance3D:
	var half := dims*0.5
	var radius := minf(corner,minf(half.x,half.y)*0.98)
	var bevel := minf(radius*0.50,minf(half.z*0.70,0.012))
	var edge := PackedVector2Array()
	for i in range(4):
		var a := PI*i*0.5
		var axis := Vector2.from_angle(a+PI*0.25).sign()
		var c := axis*(Vector2(half.x,half.y)-Vector2.ONE*radius)
		for j in range(5):
			var p := c+Vector2.from_angle(a+PI*j/8.0)*radius
			p.x *= lerpf(1.0,taper,p.y/dims.y+0.5)
			edge.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(edge.size()):
		var a := edge[i]
		var b := edge[(i+1)%edge.size()]
		var aa := a*(Vector2.ONE-Vector2(bevel/half.x,bevel/half.y))
		var bb := b*(Vector2.ONE-Vector2(bevel/half.x,bevel/half.y))
		var back := Vector3(a.x,a.y,-half.z)
		var prev := Vector3(b.x,b.y,-half.z)
		var s1 := Vector3(a.x,a.y,half.z-bevel)
		var s2 := Vector3(b.x,b.y,half.z-bevel)
		var top := Vector3(aa.x,aa.y,half.z)
		var next := Vector3(bb.x,bb.y,half.z)
		# The corners of the rim are smooth, the flat plate faces are
		# independent of the bevel. Otherwise the fan leaves diagonal seams.
		st.set_smooth_group(-1)
		for v: Vector3 in [Vector3.BACK*half.z,next,top,Vector3.FORWARD*half.z,back,prev]:
			st.add_vertex(v)
		st.set_smooth_group(1)
		for v: Vector3 in [top,next,s1,s1,next,s2,s1,s2,back,back,s2,prev]:
			st.add_vertex(v)
	st.generate_normals()
	return place(parent,st.commit(),at,tint)


func fasteners(parent: Node3D, count: int, y: float, radius: float, diameter: float, tint: Color, outward: bool = false) -> MultiMeshInstance3D:
	var head := CylinderMesh.new()
	head.radial_segments = 6
	head.rings = 0
	head.top_radius = diameter*0.47
	head.bottom_radius = diameter*0.54
	head.height = diameter*0.47
	head.material = material(tint)
	var points := MultiMesh.new()
	points.transform_format = MultiMesh.TRANSFORM_3D
	points.mesh = head
	points.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = points
	parent.add_child(node)
	for i in range(count):
		var frame := Basis(Vector3.UP,TAU*(i+0.5)/count)
		var pos := frame*Vector3(0,y,radius)
		if outward:
			frame *= Basis(Vector3.RIGHT,PI*0.5)
		points.set_instance_transform(i,Transform3D(frame,pos))
	return node


func stencil(parent: Node3D, at: Vector3, words: String, height_m: float, tint: Color, angle: float = 0.0) -> Label3D:
	var ink := Label3D.new()
	ink.text = words
	ink.pixel_size = height_m/45.0
	ink.font_size = 64
	ink.outline_size = 0
	ink.shaded = true
	ink.double_sided = false
	ink.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	ink.modulate = tint
	ink.position = at
	ink.rotation.z = angle
	parent.add_child(ink)
	return ink
