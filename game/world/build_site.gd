# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## A set of shoes and ring beams stays beneath the finished building.
## The two live fixtures share the exact sockets used by the hand tools.
const Work := preload("res://game/model/fieldwork.gd")
const Sequence := preload("res://game/world/assembly_sequence.gd")
const Plan := Work.Plan
const Freight := preload("res://game/world/freight.gd")
const GUIDE := Color("58f3d9")
const AMBER := Color("ffa852")
var stakes: Node3D
var footings: Node3D
var laying := Sequence.new()
var truss: Node3D
var rack: Freight
var caps: Array[Node3D] = []
const BEADS := 18
var beads: Array[Node3D] = []
var target: Array[Node3D] = []
var fixtures: Array[Node3D] = []
var pins: Array[MeshInstance3D] = []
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
	# Lay opposite pairs of insulated deck sectors. Each rests on a
	# braced, frost-isolated shoe with the final anchor levelled last.
	for i in range(12):
		var angle := TAU*i/12
		var joint := pivot(footings,Vector3.ZERO,angle)
		var start := 0.095*(i%6)
		laying.mount(joint,Sequence.FRAME,start,start+0.29,joint.basis.z*0.16+Vector3.UP*0.21)
		var pad := pivot(joint,Vector3(0,0,r-0.09))
		cylinder(pad,0.053,0.105,0.161,0.23,STEEL,false,12)
		cylinder(pad,0.176,0.165,0.087,0.115,ALLOY,false,12)
		cylinder(pad,0.252,0.091,0.102,0.102,HONEY,false,12)
		for y: float in [0.198,0.366]:
			strut(joint,Vector3(0,y,r-0.09),Vector3((r-0.09)*0.5,y,(r-0.09)*0.866),0.052,STEEL)
		strut(joint,Vector3(0,0.188,r-0.09),Vector3((r-0.09)*0.5,0.366,(r-0.09)*0.866),0.031,ALLOY)
		strut(joint,Vector3(0,0.136,r-0.09),Vector3(0,0.315,0.27),0.046,STEEL)
		var deck := turn(joint,[0,0.371,r-0.39,0.371,r-0.15,0.322,r-0.15,0.266,0,0.226],BRASS,0,3,TAU/12)
		insulate(deck)
	# The real building ribs now rise from this ring after the anchors
	# seat. Only the two removable welding jigs come off at commissioning.
	for i in range(2):
		var angle := (-5 if i==0 else 5)*Plan.TURN
		var p := Vector3(sin(angle)*r,0,cos(angle)*r)
		var socket := pivot(footings,p,angle)
		laying.mount(socket,Sequence.FRAME,0.67+0.06*i,0.94+0.06*i,Vector3.UP*0.247)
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
		# Individual beads remain on the rail after both tools are away.
		for j in BEADS:
			var bead := plate(vent,Vector3(0,0.533+j*0.035,0.083),Vector3(0.057,0.043,0.022),BRASS,0.009)
			bead.rotation.z = 0.09 if j%2 else -0.09
			beads.append(bead)
		var light := pivot(self,p,angle)
		target.append(light)
		lamps.append(ring(light,0,0.055,0.068,AMBER,true))
		plate(light,Vector3(0,-0.034,0),Vector3(0.158,0.036,0.145),STEEL)
	# Small travelling sockets on the rim accept the fitting tool.
	for i in 2:
		var shoe := pivot(self)
		fixtures.append(shoe)
		strut(shoe,Vector3(0,0.337,-0.102),Vector3(0,0.935,-0.074),0.048,ALLOY)
		plate(shoe,Vector3(0,0.922,-0.062),Vector3(0.295,0.229,0.098),STEEL,0.028)
		strut(shoe,Vector3(0,0.94,-0.018),Vector3(0,0.94,0.005),0.086,CARBON,12)
		pins.append(block(shoe,Vector3(0,0.846,-0.005),Vector3(0.142,0.021,0.015),HONEY,true))
	instance_fittings(stakes)
	instance_fittings(footings,caps+laying.parts)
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
	rack.transform = transform.affine_inverse()*Transform3D(Basis.IDENTITY,Vector3(Plan.Ground.STORES.x,0.354,Plan.Ground.STORES.y))
	var pad := 0.0 if stakes.visible else 1.0
	if stakes.visible:
		for suit: Dictionary in e.walkers.values():
			if suit.tool=="level": pad = suit.age/Work.SECONDS.level
	footings.visible = pad>0
	if footings.visible: laying.present(pad)
	truss.visible = step in ["frame","ready"]
	for i in range(2):
		target[i].visible = building and (step!="frame" or e.build.courses[i]==Work.STOPS)
		fixtures[i].visible = step=="frame" and e.build.courses[i]<Work.STOPS
		if fixtures[i].visible:
			var angle := Plan.fitting(e.layout,kind,i,e.build.courses[i])
			fixtures[i].rotation.y = angle
			fixtures[i].position = fixtures[i].basis.z*Plan.RING[kind]
			pins[i].material_override = material(GUIDE if Work.carried(e,i)!="" else AMBER,true)
		if not building:
			caps[i].position.y = 0
			continue
		var anchored: bool = i in e.build.anchors
		var welded: bool = i in e.build.seams
		var torque := 1.0 if anchored else 0.0
		var fill := 1.0 if welded else 0.0
		var live := false
		if not welded and kind=="habitat" and not retrofit and e.build.courses[i]==Work.STOPS:
			fill = e.build.feed[i]
		for w: Dictionary in e.walkers.values():
			if w.index!=i: continue
			if w.tool=="driver": torque = minf(1.0,w.age/Work.LOW)
			if w.tool in Work.SEALED:
				fill = clampf(w.age/Work.SECONDS[w.tool],0.0,1.0)
				live = w.tool=="welder"
		caps[i].position.y = (1.0-torque)*0.1
		caps[i].rotation.y = torque*TAU*1.25
		for j in BEADS:
			var bead := beads[i*BEADS+j] as MeshInstance3D
			var trail := fill*BEADS-j
			bead.visible = trail>0
			if bead.visible:
				bead.material_override = material(HONEY,true) if live and trail<2.1 else material(BRASS)
		var seam: bool = step in ["frame","ready"]
		target[i].position.y = 1.275 if seam else (0.193 if stakes.visible else 0.599)
		target[i].position.z = cos(target[i].rotation.y)*Plan.RING[kind]-(0.0 if seam else 0.18)
		lamps[i].material_override = material(GUIDE if (welded if seam else anchored) else AMBER,true)
