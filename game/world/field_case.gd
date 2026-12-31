# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Three removable magazines ride in a rigid carrier. The same geometry
## is used on the pallet, at the boots and between the two gloves.
const GRIP := Vector3(0,0.043,0.494)
const WIDTH := 0.19
const Work := preload("res://game/model/fieldwork.gd")
const Ground := Work.Ground
const Aggregate := preload("res://game/world/lunar_aggregate.gdshader")
const PITCH := 0.057
const SLAB := Vector3(0.405,0.055,0.259)
const LABEL := {"habitat":"HULL","garden":"GLASS","grid":"POWER","annex":"OPTICS"}
var loads: Array[Node3D] = []
var tabs: Array[MeshInstance3D] = []
var signboard: Label3D
var last := ""
var hull: Node3D
var crate: Node3D
var bricks: Array[MeshInstance3D] = []


func build() -> void:
	strut(self,Vector3.LEFT*0.252,Vector3.RIGHT*0.252,0.032,CARBON)
	hull = pivot(self)
	plate(hull,Vector3(0,-0.262,0.115),Vector3(0.546,0.391,0.254),STEEL,0.042)
	plate(hull,Vector3(0,-0.265,0.237),Vector3(0.464,0.307,0.035),CARBON,0.021)
	crate = pivot(self)
	plate(crate,Vector3(0,-0.444,0.118),Vector3(0.511,0.031,0.308),STEEL,0.009)
	for j in Work.Soil.BLOCKS:
		bricks.append(foot_block(self,crate,Vector3(0,-0.397+j*PITCH,0.117),j))
	for d in [-1,1]:
		var pin := Vector3(d*0.245,0,0)
		strut(self,pin,pin+Vector3(0,-0.109,0.099),0.019,ALLOY)
		plate(self,Vector3(d*0.253,-0.256,0.136),Vector3(0.05,0.384,0.241),ALLOY)
		tabs.append(block(self,Vector3(d*0.261,-0.234,0.16),Vector3(0.044,0.153,0.206),HONEY))
	for i in 3:
		var magazine := pivot(hull,Vector3(0,-0.16-i*0.104,0.257))
		loads.append(magazine)
		plate(magazine,Vector3.ZERO,Vector3(0.452,0.088,0.062),CERAMIC,0.017)
		for j in 3:
			block(magazine,Vector3(0.143+j*0.022,0,0.032),Vector3(0.011,0.052,0.009),STEEL)
		block(magazine,Vector3(-0.162,0,0.032),Vector3(0.059,0.024,0.008),MINT,true)
	signboard = stencil(hull,Vector3(0,-0.412,0.261),"",0.033,WHITE)
	instance_fittings(self,[hull,crate]+loads+tabs+bricks)
	crate.visible = false


static func foot_block(shop, parent: Node3D, at: Vector3, n: int) -> MeshInstance3D:
	var brick: MeshInstance3D = shop.plate(parent,at,SLAB,INCONEL,0.014)
	var stone := ShaderMaterial.new()
	stone.shader = Aggregate
	stone.set_shader_parameter("fired",true)
	stone.set_shader_parameter("seed",n*0.311)
	brick.material_override = stone
	return brick


func show_blocks(i: int, portion: float) -> void:
	hull.visible = false
	crate.visible = true
	last = ""
	for tab in tabs: tab.material_override = material(HONEY if i==0 else MINT)
	var fed := Work.block_feed(portion)*Work.Soil.BLOCKS
	var moved := ceili(fed-0.000001)
	# As the lowest block leaves, gravity seats the next block in its
	# place. Keep the remaining stack full size even during a handoff.
	var settling := smoothstep(0.51,0.76,moved-fed)*PITCH
	for j in Work.Soil.BLOCKS:
		bricks[j].visible = j<Work.Soil.BLOCKS-moved
		bricks[j].position.y = -0.397+j*PITCH+settling


static func at_supply(ground: Ground, e: Dictionary, i: int, time: float=INF) -> Transform3D:
	var at := Work.point(e,"take",i)
	var height := 0.742 if e.build.dropped[i].is_empty() else 0.46
	if e.build.stage=="pave" and e.build.dropped[i].is_empty():
		height = 0.991
		if e.build.fired_at[i]>=0:
			var travel := smoothstep(0.39,0.92,time-e.build.fired_at[i])
			at.y -= 0.735*(1.0-travel)
	return Transform3D(Basis.IDENTITY,ground.point(at,height))


static func at_feed(ground: Ground, e: Dictionary, i: int) -> Transform3D:
	var p := Work.point(e,"mount",i)
	var a := Work.Plan.fitting(e.layout,e.project,i,mini(Work.STOPS-1,e.build.courses[i]))
	var axis := Work.Plan.axis(e.layout,e.project,a)
	var position := ground.point(p+axis.orthogonal()*0.426,0.925)
	return Transform3D(Basis(Vector3.UP,atan2(axis.x,axis.y)),position)


func show_pack(id: String, i: int, used: int, feed: float=0.0) -> void:
	hull.visible = true
	crate.visible = false
	var key: String = LABEL[id]+("   A" if i==0 else "   B")
	if last!=key:
		last = key
		signboard.text = key
		for tab in tabs: tab.material_override = material(HONEY if i==0 else MINT)
	for n in loads.size():
		var travel := smoothstep(0.23,0.72,feed) if n==used else 0.0
		loads[n].visible = n>=used and travel<1.0
		loads[n].position = Vector3(-0.426*travel,-0.16-n*0.104+(0.175+n*0.104)*travel,0.257-0.259*travel)
