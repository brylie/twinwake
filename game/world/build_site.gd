# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## A set of shoes and ring beams stays beneath the finished building.
## The two live fixtures share the exact sockets used by the hand tools.
const Work := preload("res://game/model/fieldwork.gd")
const Sequence := preload("res://game/world/assembly_sequence.gd")
const Plan := Work.Plan
const Case := preload("res://game/world/field_case.gd")
const ORDER := [0,2,4,5,3,1,0,1,3,5,4,2]
const GUIDE := Color("58f3d9")
const AMBER := Color("ffa852")
var stakes: Node3D
var footings: Node3D
var laying := Sequence.new()
var slabs: Array[Node3D] = []
var imported: Array[Node3D] = []
var flooring: Array[Node3D] = []
var deck_open := -2.0
var last_feed := Vector2(-1,-1)
var local_base := false
var guides: Node3D
var truss: Node3D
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
	guides = pivot(self)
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
	# Feed the far end of each run first. Two short chutes at the
	# cartridge mouths lower the stones onto the curved rails.
	for side: float in [-1,1]:
		var feeder := pivot(guides,Vector3.ZERO,side*5*Plan.TURN)
		for x: float in [-0.189,0.189]:
			strut(feeder,Vector3(x,0.052,r-0.18),Vector3(x,0.436,r-0.211),0.019,STEEL)
			strut(feeder,Vector3(x,0.436,r-0.211),Vector3(x,0.436,r+0.026),0.017,BRASS)
			strut(feeder,Vector3(x,0.052,r+0.048),Vector3(x,0.436,r+0.026),0.013,STEEL)
			for j in 4:
				var pos := Vector3(x,0.084+j*0.095,r-0.18)
				strut(feeder,pos,pos+Vector3.BACK*0.135,0.021,ALLOY)
	for j in 96:
		for track: float in [r-0.246,r+0.07]:
			var a := Vector3.BACK.rotated(Vector3.UP,j*TAU/96)*track
			var b := Vector3.BACK.rotated(Vector3.UP,(j+1)*TAU/96)*track
			strut(guides,a+Vector3.UP*0.042,b+Vector3.UP*0.042,0.015,ALLOY,6)
	for i in range(12):
		var angle := TAU*i/12
		var phase := Sequence.RIGHT if i<6 else Sequence.LEFT
		var start: float = ORDER[i]/6.0
		var brick := pivot(footings,Vector3.ZERO,angle)
		slabs.append(brick)
		Case.foot_block(self,brick,Vector3(0,0.028,r-0.09),i)
		var joint := pivot(footings,Vector3.ZERO,angle)
		laying.mount(joint,phase,start+0.142,start+0.166,Vector3.UP*0.17)
		var pad := pivot(joint,Vector3(0,0,r-0.09))
		imported.append(cylinder(pad,0.029,0.058,0.156,0.214,STEEL,false,12))
		cylinder(pad,0.08,0.049,0.112,0.125,STEEL,false,12)
		cylinder(pad,0.176,0.165,0.087,0.115,ALLOY,false,12)
		cylinder(pad,0.252,0.091,0.102,0.102,HONEY,false,12)
		for y: float in [0.198,0.366]:
			strut(joint,Vector3(0,y,r-0.09),Vector3((r-0.09)*0.5,y,(r-0.09)*0.866),0.052,STEEL)
		strut(joint,Vector3(0,0.188,r-0.09),Vector3((r-0.09)*0.5,0.366,(r-0.09)*0.866),0.031,ALLOY)
		strut(joint,Vector3(0,0.136,r-0.09),Vector3(0,0.315,0.27),0.046,STEEL)
		# Two nested packs of six rigid floor sectors swing around the
		# centre spindle only when both torque drivers release the frame.
		var sector := pivot(footings,Vector3.ZERO,angle)
		flooring.append(sector)
		var sector_angle := TAU/12-0.002
		turn(sector,[0.037,0.371,r-0.246,0.371,r-0.18,0.359,r-0.18,0.335,0.037,0.335],STEEL,0,5,sector_angle)
		var lip := turn(sector,[r-0.316,0.375,r-0.202,0.375,r-0.15,0.337,r-0.15,0.332],BRASS,0,5,sector_angle)
		insulate(lip)
		strut(sector,Vector3(0,0.356,0.04),Vector3(0,0.356,r-0.184),0.019,ALLOY,8)
		for k in 6:
			radial(sector,(k+0.5)*sector_angle/6,0.377,r-0.265,Vector3(0.026,0.008,0.024),INCONEL)
	# The real building ribs now rise from this ring after the anchors
	# seat. Only the two removable welding jigs come off at commissioning.
	for i in range(2):
		var angle := (-5 if i==0 else 5)*Plan.TURN
		var p := Vector3(sin(angle)*r,0,cos(angle)*r)
		var socket := pivot(footings,p,angle)
		laying.mount(socket,Sequence.LEFT+i,0.86,1.0,Vector3.UP*0.247)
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
	instance_fittings(guides)
	instance_fittings(footings,caps+laying.parts+imported+slabs+flooring)
	instance_fittings(truss,beads)


func blocks(sections: Vector4, local: bool) -> void:
	var feed := Vector2(sections[Sequence.LEFT],sections[Sequence.RIGHT])
	if feed==last_feed and local_base==local: return
	local_base = local
	last_feed = feed
	laying.show_at(sections)
	for j in 12:
		imported[j].visible = not local
		var portion := feed.y if j<6 else feed.x
		var age: float = clampf(portion*Work.Soil.BLOCKS-ORDER[j],0.0,1.0)
		var slab := slabs[j]
		slab.visible = local and age>0.000001
		if not slab.visible: continue
		var gate := (5.0 if j<6 else -5.0)*Plan.TURN
		var slide := smoothstep(0.0,0.18,age)
		var drop := smoothstep(0.18,0.42,age)
		var bend := smoothstep(0.39,0.84,age)
		var seat := smoothstep(0.78,0.88,age)
		# Start at the bottom of the real hand-carried stack, slide
		# clear of its tray, descend and follow the shorter arc.
		slab.rotation.y = lerp_angle(gate,TAU*j/12,bend)
		slab.position = slab.basis.z*(0.207-0.328*slide+0.121*drop)
		slab.position.y = 0.449-0.372*drop-0.077*seat


func floor_sectors(progress: float) -> void:
	if progress==deck_open: return
	deck_open = progress
	for i in 12:
		var sector := flooring[i]
		sector.visible = progress>=0
		if not sector.visible: continue
		var bank := 5 if i<6 else 6
		var remaining := 1.0-smoothstep(0.0,0.76,progress)
		sector.rotation.y = (i+(bank-i)*remaining)*TAU/12
		sector.position.y = absi(bank-i)*0.051*(1.0-smoothstep(0.76,1.0,progress))


func update(e: Dictionary, time: float) -> void:
	var spec: Array = e.layout[kind]
	position = Vector3(spec[0],0,spec[1])
	rotation.y = spec[2]
	var installed: bool = kind in e.modules
	var retrofit: bool = kind=="habitat" and e.project=="annex"
	var building: bool = e.get("phase")=="build" and (e.project==kind or retrofit)
	visible = building or installed
	if not visible: return
	var step: String = e.build.stage if building else "built"
	stakes.visible = step in ["plan","pave"]
	guides.visible = step=="pave"
	footings.visible = step!="plan"
	if footings.visible:
		var sections := Vector4.ONE
		if step=="pave":
			for i in 2:
				sections[Sequence.LEFT+i] = 1.0 if i in e.build.laid else Work.block_feed(e.build.feed[i])
		var local: bool = step=="pave" or kind in e.get("regolith",{}).get("pads",[])
		blocks(sections,local)
		var deployment := 1.0
		if step=="pave": deployment = -1.0
		elif step=="anchor" and not retrofit: deployment = 0.0
		elif step=="frame" and not retrofit:
			deployment = clampf((time-e.build.get("raised_at",time-2.0))/1.27,0.0,1.0)
		floor_sectors(deployment)
	truss.visible = step in ["frame","ready"]
	for i in range(2):
		target[i].visible = building and (step!="frame" or e.build.courses[i]==Work.STOPS)
		if step=="pave": target[i].visible = i not in e.build.laid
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
