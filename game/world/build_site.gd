# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## A set of shoes and ring beams stays beneath the finished building.
## The two live fixtures share the exact sockets used by the hand tools.
const Work := preload("res://game/model/fieldwork.gd")
const Plan := Work.Plan
const Freight := preload("res://game/world/freight.gd")
const GUIDE := Color("58f3d9")
const AMBER := Color("ffa852")
var stakes: Node3D
var footings: Node3D
var truss: Node3D
var rack: Freight
var caps: Array[Node3D] = []
var beads: Array[Node3D] = []
var target: Array[Node3D] = []
var lamps: Array[MeshInstance3D] = []
var kind := ""


func make(id: String) -> void:
	kind = id
	stakes = pivot(self)
	footings = pivot(self)
	truss = pivot(self)
	var r: float = Plan.RING[kind]
	# Laser chalk, isolated radial ticks and four survey pins.
	for i in range(64):
		var a := i*TAU/64
		var b := (i+0.74)*TAU/64
		var start := Vector3(sin(a)*r,0.038,cos(a)*r)
		var end := Vector3(sin(b)*r,0.038,cos(b)*r)
		var stripe := strut(stakes,start,end,0.018,GUIDE,6)
		stripe.material_override = material(GUIDE,true)
		if i%4==0:
			radial(stakes,a,0.044,r-0.19,Vector3(0.026,0.012,0.239),GUIDE,true)
		if i%16==0:
			var pin := pivot(stakes,start,a)
			ring(pin,0.226,0.46,0.015,STEEL)
			ring(pin,0.451,0.071,0.035,GUIDE,true)
	rack = Freight.new()
	add_child(rack)
	rack.build(kind)
	rack.position.y = 0.354
	# Frost-isolated pads with diagonally braced sections. The rack is
	# consumed when the structure is raised, leaving two seams to close.
	for i in range(12):
		var angle := TAU*i/12
		var joint := pivot(footings,Vector3.ZERO,angle)
		var pad := pivot(joint,Vector3(0,0,r-0.09))
		cylinder(pad,0.053,0.105,0.161,0.23,STEEL,false,12)
		cylinder(pad,0.176,0.165,0.087,0.115,ALLOY,false,12)
		cylinder(pad,0.252,0.091,0.102,0.102,HONEY,false,12)
		for y: float in [0.198,0.366]:
			strut(joint,Vector3(0,y,r-0.09),Vector3((r-0.09)*0.5,y,(r-0.09)*0.866),0.052,STEEL)
		strut(joint,Vector3(0,0.188,r-0.09),Vector3((r-0.09)*0.5,0.366,(r-0.09)*0.866),0.031,ALLOY)
		strut(joint,Vector3(0,0.136,r-0.09),Vector3(0,0.315,0.27),0.046,STEEL)
	var deck := turn(footings,[0,0.371,r-0.39,0.371,r-0.15,0.322,r-0.15,0.266,0,0.226],BRASS,0,24)
	insulate(deck)
	var cap: float = {"habitat":3.55,"garden":3.3,"grid":2.5}[kind]
	for i in range(12):
		var bay := pivot(truss,Vector3.ZERO,i*TAU/12)
		var low := Vector3(0,0.366,r-0.13)
		var rib := Vector3(0,cap*0.68,r*(0.66 if kind!="habitat" else 0.858))
		var top := Vector3(0,cap,0.58)
		strut(bay,low,rib,0.054,ALLOY)
		strut(bay,rib,top,0.046,CERAMIC)
		strut(bay,rib,Vector3(rib.z*0.5,rib.y,rib.z*0.866),0.038,STEEL)
		strut(bay,top,Vector3(0.29,cap,0.502),0.034,HONEY)
		if i%3==0:
			strut(bay,rib,Vector3(0.59,0.36,0.92),0.024,BRASS)
		if i%2==0:
			var drum := pivot(bay,Vector3(0,0.51,r*0.59))
			plate(drum,Vector3.ZERO,Vector3(0.522,0.26,0.398),CERAMIC,0.062)
			for d: float in [-1,1]:
				block(drum,Vector3(d*0.166,0.02,0),Vector3(0.051,0.27,0.402),OXIDE)
	for i in range(2):
		var angle := (-5 if i==0 else 5)*Plan.TURN
		var p := Vector3(sin(angle)*r,0,cos(angle)*r)
		var socket := pivot(footings,p,angle)
		plate(socket,Vector3(0,0.291,0),Vector3(0.441,0.354,0.266),STEEL,0.045)
		block(socket,Vector3(0,0.32,0.135),Vector3(0.378,0.157,0.01),HONEY)
		stencil(socket,Vector3(0,0.312,0.151),"A   /   1" if i==0 else "B   /   2",0.062,DARK)
		var bolt := pivot(socket)
		caps.append(bolt)
		cylinder(bolt,0.48,0.091,0.104,0.104,ALLOY,false,6)
		cylinder(bolt,0.489,0.097,0.033,0.033,STEEL,false,6)
		var vent := pivot(truss,p,angle)
		block(vent,Vector3(0,0.776,-0.052),Vector3(0.232,0.891,0.147),STEEL)
		for d: float in [-1,1]:
			block(vent,Vector3(d*0.074,0.839,0.041),Vector3(0.082,0.63,0.087),ALLOY)
			strut(vent,Vector3(d*0.10,1.10,-0.04),Vector3(d*0.55,1.46,-0.42),0.043,INCONEL)
		var bead := pivot(vent,Vector3(0,0.521,0.083))
		beads.append(bead)
		block(bead,Vector3(0,0.313,0),Vector3(0.057,0.627,0.016),BRASS)
		var light := pivot(self,p,angle)
		target.append(light)
		lamps.append(ring(light,0,0.055,0.068,AMBER,true))
		plate(light,Vector3(0,-0.034,0),Vector3(0.158,0.036,0.145),STEEL)
	instance_fittings(stakes)
	instance_fittings(footings,caps)
	instance_fittings(truss,beads)


func update(e: Dictionary) -> void:
	var spec: Array = e.layout[kind]
	position = Vector3(spec[0],0,spec[1])
	rotation.y = spec[2]
	var installed: bool = kind in e.modules
	var retrofit: bool = kind=="habitat" and e.project=="annex"
	var building: bool = e.get("phase")=="build" and (e.project==kind or retrofit)
	visible = building or installed
	if not visible: return
	var step: String = e.build.stage if building else "built"
	stakes.visible = step=="plan"
	rack.visible = not retrofit and step in ["plan","anchor"]
	rack.transform = transform.affine_inverse()*Transform3D(Basis.IDENTITY,Vector3(Plan.Ground.STORES.x,0.354,Plan.Ground.STORES.y)) if stakes.visible else Transform3D(Basis.IDENTITY,Vector3.UP*0.731)
	footings.visible = not stakes.visible
	truss.visible = not retrofit and step in ["frame","ready"]
	for i in range(2):
		target[i].visible = building
		if not building:
			caps[i].position.y = 0
			continue
		var anchored: bool = i in e.build.anchors
		var welded: bool = i in e.build.seams
		var torque := 1.0 if anchored else 0.0
		var fill := 1.0 if welded else 0.0
		for w: Dictionary in e.walkers.values():
			if w.index!=i: continue
			if w.tool=="driver": torque = minf(1.0,w.age/Work.LOW)
			if w.tool=="welder": fill = clampf(w.age/Work.SECONDS.welder,0.0,1.0)
		caps[i].position.y = (1.0-torque)*0.1
		caps[i].rotation.y = torque*TAU*1.25
		beads[i].scale.y = maxf(0.001,fill)
		var seam: bool = step in ["frame","ready"]
		target[i].position.y = 1.275 if seam else (0.193 if stakes.visible else 0.599)
		target[i].position.z = cos(target[i].rotation.y)*Plan.RING[kind]-(0.0 if seam else 0.18)
		lamps[i].material_override = material(GUIDE if (welded if seam else anchored) else AMBER,true)
