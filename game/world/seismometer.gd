# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## The installer grips the orange collar. Hinged legs swing out before
## touchdown. The telescoping head rises only after the feet are planted.
const Work := preload("res://game/model/fieldwork.gd")
const Walk := Work.Walk
const COLLAR := 0.326
const BODY := 0.179
var legs: Array[Node3D] = []
var shoes: Array[Node3D] = []
var stand: Node3D
var dish: Node3D
var mast: MeshInstance3D
var light: MeshInstance3D


func build(number: int) -> void:
	stand = pivot(self)
	for i in range(3):
		var direction := pivot(stand,Vector3.ZERO,i*TAU/3)
		var leg := pivot(direction,Vector3(0,0.376,0.173))
		var end := Vector3(0,-0.348,0.171)
		strut(leg,Vector3(-0.049,0,0),Vector3(0.049,0,0),0.032,STEEL)
		strut(leg,Vector3.ZERO,end,0.024,ALLOY)
		strut(leg,end*0.52,end*0.69,0.027,OXIDE)
		var shoe := pivot(leg,end)
		cylinder(shoe,-0.009,0.037,0.078,0.092,STEEL,false,10)
		ring(shoe,0.012,0.012,0.076,HONEY)
		legs.append(leg)
		shoes.append(shoe)
	cylinder(stand,0.252,0.308,0.172,0.182,CERAMIC,false,20)
	ring(stand,COLLAR,0.083,BODY,OXIDE)
	for y in [0.151,0.264,0.391]: ring(stand,y,0.014,0.185,STEEL)
	ring(stand,0.418,0.059,0.142,CARBON)
	ring(stand,0.449,0.029,0.064,ALLOY)
	stencil(stand,Vector3(0,0.216,0.187),"S 0%d" % number,0.044,DARK)
	dish = pivot(stand)
	mast = ring(stand,0.63,1.0,0.017,ALLOY)
	cylinder(dish,0,0.066,0.197,0.104,CERAMIC,false,20)
	ring(dish,-0.041,0.026,0.112,STEEL)
	light = ring(dish,0.046,0.029,0.038,MINT,true)
	instance_fittings(stand,legs+[dish,mast])
	visible = false


static func lift(age: float) -> float:
	return 0.285*(1.0-smoothstep(0.24,0.89,age))


static func socket(ground: Walk.Ground, w: Dictionary) -> Vector3:
	var at := Walk.sensor(w.index,ground.context)
	var side := (Walk.position(w)-at).normalized()*BODY
	return ground.point(at,COLLAR+lift(w.age))+Vector3(side.x,0,side.y)


func present(e: Dictionary, index: int) -> void:
	var live: bool = index in e.sensors
	var age: float = Work.SECONDS.sensor if live else 0.0
	if not live:
		for w: Dictionary in e.get("walkers",{}).values():
			if w.tool=="sensor" and w.index==index: age = w.age
	visible = age>0.13
	if not visible: return
	stand.position.y = lift(age)
	var hinge := 0.405*(1.0-smoothstep(0.15,0.76,age))
	for i in range(legs.size()):
		legs[i].rotation.x = hinge
		shoes[i].rotation.x = -hinge
	var length := 0.044+0.322*smoothstep(0.89,1.47,age)
	mast.position.y = 0.45+length*0.5
	mast.scale.y = length
	dish.position.y = 0.483+length
	light.material_override = material(MINT,true) if live else material(HONEY,true)
