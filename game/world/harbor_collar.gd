# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Harbor's local -Y faces the approaching rocket. Each pawl swings over
## a lug on the nose ring, then the whole sliding face retracts on guides.
const R := preload("res://game/model/rendezvous.gd")
var face: Node3D
var pawls: Array[Node3D] = []
var lamps: Array[MeshInstance3D] = []


func build() -> void:
	face = pivot(self)
	# Stagger the two sets of bolt heads and guides.
	var inner := pivot(face,Vector3(0,0.022,0),PI/6.0)
	port(inner,Vector3.ZERO,true)
	ring(face,0.095,0.016,0.231,CARBON)
	ring(face,0.082,0.018,0.188,SHADOW)
	ring(face,0.070,0.013,0.144,INCONEL)
	ring(face,0.057,0.015,0.136,CARBON)
	for i in range(4):
		var marker := pivot(face,Vector3.ZERO,i*PI/2.0)
		block(marker,Vector3(0,0.046,0.069),Vector3(0.009,0.01,0.071),CERAMIC)
	ring(face,0.039,0.021,0.012,HONEY,true)
	for j in range(6):
		var post := pivot(self,Vector3.ZERO,j*TAU/6.0)
		strut(post,Vector3(0,0.091,0.425),Vector3(0,0.317,0.425),0.047,STEEL,18)
		var deck := pivot(face,Vector3.ZERO,j*TAU/6.0)
		strut(deck,Vector3(0,0.058,0.425),Vector3(0,0.255,0.425),0.029,SILVER,18)
		plate(deck,Vector3(0,0.082,0.381),Vector3(0.137,0.092,0.155),INCONEL,0.021)
		strut(deck,Vector3(-0.082,0.045,0.433),Vector3(0.082,0.045,0.433),0.031,STEEL,16)
		var hook := pivot(deck,Vector3(0,0.045,0.433))
		pawls.append(hook)
		plate(hook,Vector3(0,-0.072,0),Vector3(0.071,0.185,0.043),OXIDE,0.018)
		plate(hook,Vector3(0,-0.151,-0.025),Vector3(0.071,0.036,0.085),BRASS,0.009)
		strut(hook,Vector3(-0.047,0.0,0.0),Vector3(0.047,0,0),0.037,INCONEL,16)
		lamps.append(block(hook,Vector3(0,-0.067,0.023),Vector3(0.044,0.085,0.007),HONEY,true))
	instance_fittings(self,[face]+pawls+lamps)


func update(s: Dictionary) -> void:
	var o: Dictionary = s.ops
	var same: bool = o.target in R.PORTS
	face.position.y = -R.capture_extension(o,s.time) if same else -R.TRAVEL
	var amount := R.lock_fraction(s) if same else 0.0
	for i in range(6):
		var lock := smoothstep(0.65+0.034*i,0.82+0.034*i,amount)
		var catch := smoothstep(0.0,0.32,amount)*0.84+lock*0.16
		pawls[i].rotation.x = -0.84*(1.0-catch)
		lamps[i].material_override = material(MINT if lock>0.95 else HONEY,true)
