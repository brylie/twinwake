# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/workshop.gd"
## Shared materials and scale details for the spacecraft and station.
const Cells := preload("res://game/world/photovoltaic.gdshader")
const Foil := preload("res://game/world/foil.gdshader")
var foil_mat: ShaderMaterial
var blankets := {}


func insulate(body: MeshInstance3D) -> void:
	if not foil_mat:
		foil_mat = ShaderMaterial.new()
		foil_mat.shader = Foil
		foil_mat.set_shader_parameter("grain",FinishNoise.volume())
	body.material_override = foil_mat


func array_leaf(n: Node3D, at: Vector3, w: float, h: float, depth: float=0.034) -> void:
	var deck := pivot(n,at)
	var sheet := block(deck,Vector3.ZERO,Vector3(w,h,depth),GLASS)
	var key := Vector2(w,h)
	if key not in blankets:
		var mat := ShaderMaterial.new()
		mat.shader = Cells
		mat.set_shader_parameter("span",key)
		var resolution := clampf(maxf(w,h)/11.0,0.04,0.21)
		mat.set_shader_parameter("cells",Vector2(maxf(3,roundf(w/resolution)),maxf(4,roundf(h/resolution))))
		blankets[key] = mat
	sheet.material_override = blankets[key]
	var trim := clampf(w*0.018,0.009,0.036)
	for d: float in [-1,1]:
		block(deck,Vector3(w*d*0.5,0,0),Vector3(trim,h+trim,depth*1.24),SILVER)
		block(deck,Vector3(0,h*d*0.5,0),Vector3(w,trim,depth*1.26),BRASS)
		strut(deck,Vector3(-w*0.49,d*h*0.28,-depth*0.62),Vector3(w*0.49,d*h*0.28,-depth*0.62),trim*0.42,STEEL,8)


func receive_dish(n: Node3D, at: Vector3, width: float, tilt: float=1.1) -> Node3D:
	var mast := pivot(n,at)
	mast.rotation.x = tilt
	mast.scale = Vector3.ONE*width
	turn(mast,[0,0.021, 0.2,0.04, 0.38,0.093, 0.49,0.146, 0.508,0.151,
		0.509,0.127, 0.39,0.065, 0.212,-0.005, 0.061,-0.039, 0,-0.041],CERAMIC,4,36)
	belt(mast,0.136,0.021,0.517,INCONEL)
	for j in range(3):
		var a := j*TAU/3.0
		strut(mast,Vector3(0.473*sin(a),0.143,0.473*cos(a)),Vector3.UP*0.44,0.011,ALLOY)
	ring(mast,0.434,0.101,0.048,BRASS)
	ring(mast,0.488,0.017,0.04,DARK)
	return mast


func port(n: Node3D, at: Vector3, inverted: bool=false) -> void:
	var mount := pivot(n,at)
	if inverted: mount.rotation.x = PI
	turn(mount,[0.25,0.02, 0.298,0.02, 0.315,0.016, 0.32,-0.022, 0.317,-0.065,
		0.355,-0.083, 0.381,-0.17, 0.34,-0.176, 0.24,-0.092, 0.25,0.02],ALLOY,0,48)
	ring(mount,-0.093,0.018,0.273,SHADOW)
	belt(mount,-0.045,0.021,0.326,CARBON)
	fasteners(mount,24,0.021,0.293,0.012,INCONEL)
	for i in range(6):
		var p := pivot(mount,Vector3.ZERO,i*TAU/6)
		plate(p,Vector3(0,-0.021,0.339),Vector3(0.095,0.139,0.042),STEEL,0.012)
		block(p,Vector3(0,0.023,0.365),Vector3(0.066,0.02,0.012),HONEY if i%2 else MINT,i%2==0)


func light_capsule(n: Node3D, at: Vector3, r: float, tint: Color) -> void:
	var bulb := SphereMesh.new()
	bulb.radius = r
	bulb.height = 2*r
	bulb.radial_segments = 16
	bulb.rings = 8
	place(n,bulb,at,tint,true)


func hinge(n: Node3D, p: Vector3, r: float) -> void:
	strut(n,p+Vector3.FORWARD*(r*0.68),p+Vector3.BACK*(r*0.68),r,STEEL,24)
	strut(n,p+Vector3.FORWARD*(r*0.77),p+Vector3.BACK*(r*0.77),r*0.77,CERAMIC,20)
	strut(n,p+Vector3.FORWARD*(r*0.82),p+Vector3.BACK*(r*0.82),r*0.32,BRASS,8)


func grapple_bar(n: Node3D, at: Vector3, reach: float) -> void:
	# Leave the centre of the pin clear for the two pads on the wrist.
	for side: int in [-1,1]:
		var a := at+Vector3.BACK*0.084*side
		strut(n,a, a+Vector3.RIGHT*reach,0.018,STEEL,16)
		strut(n,a,a-Vector3.BACK*side*0.018,0.028,INCONEL,16)
	strut(n,at+Vector3.FORWARD*0.084,at+Vector3.BACK*0.084,0.022,HONEY,16)


static func concertina(leaves: Array[Node3D], first: int, start: Vector3, side: float,
		span: float, gap: float, fraction: float) -> void:
	# Three leaves, with the two hinge pins on opposite faces. Pin
	# offsets separate adjacent backs by twice the stand-off even when
	# fully folded. The two leaves always meet at one physical axis.
	var point := start
	var angle := side*(PI/2.0-0.017)*(1.0-fraction)
	for i in 3:
		var leaf := leaves[first+i]
		var turn_out := angle if i%2==0 else -angle
		var frame := Basis(Vector3.UP,turn_out)
		var pin := Vector3.BACK*(gap if i%2==0 else -gap)
		leaf.transform = Transform3D(frame,point)
		point = leaf.transform*(Vector3.RIGHT*side*span+pin)-Basis(Vector3.UP,-turn_out)*pin
