# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Replaceable heads on a two-handed, insulated crossbar. +Z points from
## the centre of the grip to the actual fixture or outcrop.
const Work := preload("res://game/model/fieldwork.gd")
var housing: Node3D
var feed: Node3D
var chuck: Node3D
var shoe: Node3D
var jaws: Array[Node3D] = []
var valve: Node3D
var plunger: Node3D
var sight: Node3D
var dot: Node3D
var beam: MeshInstance3D
var tip: Node3D
var arc: OmniLight3D
var tracer: Node3D
var particles: Array[Node3D] = []
var working := ""


func build() -> void:
	housing = pivot(self)
	strut(housing,Vector3(-0.291,0,0),Vector3(0.291,0,0),0.032,CARBON)
	for d: float in [-1,1]:
		for i in range(3):
			strut(housing,Vector3(d*(0.253+i*0.012),0,0),Vector3(d*(0.26+i*0.012),0,0),0.044,ALLOY)
		strut(housing,Vector3(0.267*d,0,0),Vector3(0.267*d,0,0.139),0.019,ALLOY)
		strut(housing,Vector3(0.267*d,0,0.139),Vector3(0.085*d,0,0.16),0.019,ALLOY)
	plate(housing,Vector3(0,0,0.095),Vector3(0.202,0.16,0.273),HONEY,0.04)
	plate(housing,Vector3(0,0.081,0.022),Vector3(0.149,0.046,0.123),CARBON)
	block(housing,Vector3(0,0.107,0.021),Vector3(0.116,0.008,0.079),MINT,true)
	for i in range(5):
		block(housing,Vector3(0,0.081,0.10+i*0.019),Vector3(0.119,0.007,0.008),STEEL)
	feed = pivot(self,Vector3(0,0,0.207))
	chuck = pivot(feed)
	# The bit turns inside a stationary collar.
	var head := pivot(chuck)
	head.rotation.x = PI/2
	cylinder(head,0.059,0.129,0.047,0.081,STEEL,false,16)
	cylinder(head,0.117,0.033,0.052,0.053,BRASS,false,12)
	beam = block(self,Vector3.ZERO,Vector3(0.046,0.046,1),ALLOY)
	tip = pivot(self)
	# A split driver shoe seats against the orange seismometer collar.
	shoe = pivot(tip)
	strut(shoe,Vector3(-0.079,0,-0.05),Vector3(0.079,0,-0.05),0.021,CARBON)
	for side: float in [-1,1]:
		var jaw := pivot(shoe,Vector3(side*0.069,0,-0.031))
		jaws.append(jaw)
		plate(jaw,Vector3.ZERO,Vector3(0.032,0.06,0.071),STEEL,0.008)
		block(jaw,Vector3(0,0.026,0.017),Vector3(0.035,0.011,0.052),HONEY)
		plate(jaw,Vector3(-side*0.023,0,0.008),Vector3(0.02,0.04,0.036),CARBON,0.006)
	valve = pivot(tip)
	strut(valve,Vector3.FORWARD*0.14,Vector3.ZERO,0.036,STEEL,16)
	strut(valve,Vector3.FORWARD*0.033,Vector3.ZERO,0.064,CARBON,20)
	strut(valve,Vector3.FORWARD*0.044,Vector3.FORWARD*0.031,0.065,HONEY,20)
	plunger = pivot(valve)
	strut(plunger,Vector3.FORWARD*0.025,Vector3.ZERO,0.052,MINT,20)
	sight = pivot(tip)
	var ring_mount := pivot(sight,Vector3.FORWARD*0.023)
	ring_mount.rotation.x = PI/2
	belt(ring_mount,0,0.007,0.044,MINT,0,0.005)
	dot = pivot(sight)
	block(dot,Vector3(0,0,-0.03),Vector3(0.012,0.019,0.013),HONEY,true)
	tracer = pivot(tip)
	cylinder(tracer,0,0.073,0.037,0.057,INCONEL,false,8).rotation.x = PI/2
	arc = OmniLight3D.new()
	arc.light_color = Color("98dbff")
	arc.omni_range = 1.66
	arc.position.z = -0.105
	tip.add_child(arc)
	for i in range(16):
		var spark := block(tip,Vector3.ZERO,Vector3(0.011,0.028,0.009),Color("ffcc7b") if i%2 else WHITE,true)
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		particles.append(spark)
	instance_fittings(housing)


func operate(id: String, length_m: float, t: float, bank: int) -> void:
	var laser := id in ["level","align"]
	var weld := id=="welder"
	var corer := id=="core"
	working = id
	feed.visible = not laser
	chuck.rotation.z = t*(11.0 if weld else 37.0)
	var start := 0.203 if laser else 0.31
	var extent := maxf(0.022,length_m-start)
	beam.position.z = start+0.5*extent
	beam.scale = Vector3(0.24 if laser else (1.29 if corer else 0.68),0.24 if laser else (1.29 if corer else 0.68),extent)
	beam.rotation.z = chuck.rotation.z
	beam.material_override = material(MINT,true) if laser else (material(BRASS) if corer else material(ALLOY))
	tip.position.z = length_m
	shoe.visible = id in ["sensor","crimp","take","mount","lift","lay","sinter"]
	for i in 2:
		var gap := Work.reading(id,bank,t)*0.0005+0.033 if id=="crimp" else 0.069
		jaws[i].position.x = gap*(i*2-1)
	valve.visible = id=="pressure"
	if valve.visible: plunger.position.z = -0.115+0.054*Work.reading(id,bank,t)/65.0
	sight.visible = id=="align"
	if sight.visible: dot.position.x = Work.reading(id,bank,t)*0.015
	tracer.visible = not laser and not shoe.visible and not valve.visible
	arc.visible = weld or laser
	arc.light_color = Color("82d5ff") if weld else MINT
	arc.light_energy = (0.32 if laser else 1.2)+0.23*sin(43*t)
	for i in range(particles.size()):
		var spark := particles[i]
		spark.visible = weld or corer
		if not spark.visible: continue
		# Ballistic fragments in low gravity. No flame in vacuum.
		var age := fmod(t+0.0719*i,0.37)
		var phase := i*2.39
		var v := Vector3(cos(phase)*0.63,0.62+sin(phase)*0.8,-0.46-0.31*cos(phase))
		spark.position = v*age+global_basis.inverse()*Vector3.DOWN*1.53*age*age
		spark.scale = Vector3.ONE*(1.0-age/0.37)
		spark.rotation.z = -cos(phase)*1.24
		spark.material_override = material(Color("ffc97e") if i%2 else WHITE,true) if weld else material(Color("767477"))
