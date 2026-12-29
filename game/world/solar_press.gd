# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Two independent dies on the delivered kit. The same side index runs
## the mould, retracting shield, light, output sled and the actual bricks.
const Work := preload("res://game/model/fieldwork.gd")
const Soil := Work.Soil
const Ground := Work.Ground
const Hose := preload("res://game/world/umbilical.gd")
var dishes: Array[Node3D] = []
var shrouds: Array[Node3D] = []
var glints: Array[MeshInstance3D] = []
var glow: Array[OmniLight3D] = []
var heaters: Array[StandardMaterial3D] = []
var clamps: Array[Node3D] = []
var tray: Node3D
var meter: Label3D
var intake: Node3D
var hose: Hose
var last_mass := -1


func build() -> void:
	position = Vector3(Ground.STORES.x,0,Ground.STORES.y)
	var bed := pivot(self,Vector3.UP*0.486)
	plate(bed,Vector3.ZERO,Vector3(1.622,0.09,0.86),CARBON,0.028)
	tray = pivot(self)
	plate(tray,Vector3(0,0.501,0.633),Vector3(1.568,0.06,0.405),ALLOY,0.02)
	for d: float in [-1,1]:
		var rib := Vector3.RIGHT*d*0.776
		strut(self,rib+Vector3(0,0.066,0.343),rib+Vector3(0,0.815,0.343),0.033,STEEL)
		strut(self,rib+Vector3(0,0.066,-0.36),rib+Vector3(0,0.815,-0.36),0.033,STEEL)
		strut(tray,rib+Vector3(0,0.109,0.346),rib+Vector3(0,0.509,0.761),0.029,STEEL)
		strut(tray,rib+Vector3(0,0.422,0.343),rib+Vector3(0,0.509,0.761),0.029,BRASS)
		strut(bed,Vector3(d*0.709,0.042,-0.305),Vector3(d*0.709,1.24,-0.305),0.041,ALLOY)
		strut(bed,Vector3(d*0.736,0.042,0.316),Vector3(d*0.736,1.17,-0.305),0.028,STEEL)
		for side: float in [-1,1]:
			strut(tray,Vector3(d*0.435+side*0.29,0.542,0.409),Vector3(d*0.435+side*0.29,0.542,0.87),0.017,BRASS)
		die(d)
	strut(bed,Vector3(-0.74,1.25,-0.305),Vector3(0.74,1.25,-0.305),0.037,BRASS)
	plate(self,Vector3(0,1.399,0.072),Vector3(1.57,0.173,0.441),CARBON,0.028)
	meter = stencil(self,Vector3(0,1.405,0.299),"",0.065,MINT)
	intake = pivot(self,Vector3(-0.807,0.833,-0.21))
	strut(intake,Vector3.RIGHT*0.094,Vector3.LEFT*0.055,0.106,ALLOY)
	strut(intake,Vector3.RIGHT*0.018,Vector3.LEFT*0.037,0.115,HONEY)
	hose = Hose.new()
	add_child(hose)
	hose.shade = Color("515661")
	hose.marker = Color("d89036")
	hose.visible = false
	instance_fittings(self,[tray,hose]+dishes+shrouds+clamps+glints)


func die(d: float) -> void:
	var bank := pivot(self,Vector3(0.435*d,0.531,0))
	# Leave a real throat for the sled. The radiant door tips up before
	# the six blocks leave the die. No material passes through a wall.
	plate(bank,Vector3(0,0.393,-0.316),Vector3(0.655,0.786,0.092),STEEL,0.027)
	var upper := pivot(bank,Vector3(0,0.732,0.039))
	clamps.append(upper)
	plate(upper,Vector3.ZERO,Vector3(0.604,0.121,0.589),ALLOY,0.03)
	for k: float in [-1,1]:
		plate(bank,Vector3(0.318*k,0.33,0),Vector3(0.044,0.66,0.601),STEEL,0.017)
		strut(bank,Vector3(0.32*k,0.01,0.33),Vector3(0.32*k,0.806,0.33),0.022,ALLOY)
		strut(upper,Vector3(0.32*k,-0.043,0.33),Vector3(0.32*k,0.066,0.33),0.033,BRASS)
	var screen := pivot(bank,Vector3(0,0.585,0.383))
	shrouds.append(screen)
	plate(screen,Vector3(0,-0.289,-0.074),Vector3(0.583,0.568,0.041),SHADOW,0.019)
	strut(screen,Vector3.LEFT*0.301,Vector3.RIGHT*0.301,0.024,ALLOY)
	var heater := StandardMaterial3D.new()
	heater.albedo_color = Color("3c2821")
	heater.emission_enabled = true
	heater.emission = Color("ff722c")
	heaters.append(heater)
	for j in 6:
		var coal := plate(screen,Vector3(0,-0.498+j*0.083,-0.039),Vector3(0.453,0.069,0.04),OXIDE,0.008)
		coal.material_override = heater
	for j in 7: block(screen,Vector3(0,-0.041-j*0.083,0),Vector3(0.547,0.023,0.019),STEEL)
	var rim := HONEY if d<0 else MINT
	stencil(upper,Vector3(0,0.005,0.296),"DIE    A" if d<0 else "DIE    B",0.046,DARK)
	for j in 3: block(screen,Vector3(0.259,-0.478+0.148*j,-0.042),Vector3(0.023,0.057,0.028),rim,true)
	var lamp := OmniLight3D.new()
	bank.add_child(lamp)
	glow.append(lamp)
	lamp.position = Vector3(0,0.226,0.532)
	lamp.light_color = Color("ff782e")
	lamp.omni_range = 1.79
	# Separate curved mirror petals and a three-strut focal receiver.
	var dish := pivot(self,Vector3(d*0.472,1.755,-0.304))
	dishes.append(dish)
	var mirror := StandardMaterial3D.new()
	mirror.albedo_color = Color("ffdca0")
	mirror.metallic = 0.82
	mirror.roughness = 0.23
	turn(dish,[0.024,-0.01,0.22,0.016,0.42,0.121,0.426,0.099,0.22,-0.02,0.024,-0.076],CARBON,0,36)
	for n in 12:
		var arm := pivot(dish,Vector3.ZERO,n*TAU/12)
		var petal := turn(arm,[0.037,0.012,0.13,0.019,0.233,0.047,0.33,0.09,0.422,0.14,
			0.421,0.122,0.33,0.065,0.234,0.022,0.036,-0.01],SILVER,0,4,TAU/12-0.017)
		petal.material_override = mirror
		if n%4==0: strut(arm,Vector3(0,0.133,0.415),Vector3.UP*0.364,0.011,ALLOY)
	ring(dish,0.36,0.064,0.068,CARBON)
	glints.append(ring(dish,0.394,0.009,0.046,BRASS))
	ring(dish,-0.013,0.144,0.054,STEEL)
	instance_fittings(dish,[glints[-1]])


func update(e: Dictionary, time: float) -> void:
	var b: Dictionary = e.build
	tray.visible = b.stage in ["plan","pave","anchor"]
	var mass := floori(e.regolith.kg)
	if mass!=last_mass:
		meter.text = "SOLAR PRESS     /     %03d kg" % mass
		last_mass = mass
	for i in 2:
		var heat := 0.0
		var ram := 0.0
		var open := 0.0
		if b.stage=="pave" and i in b.fired:
			var since: float = time-b.fired_at[i]
			if b.fired_at[i]<0: since = 2.0
			heat = 1.0-smoothstep(0.0,1.6,since)
			open = smoothstep(0.0,0.42,since)
		for suit: Dictionary in e.walkers.values():
			if suit.tool!="sinter" or suit.index!=i: continue
			heat = Work.reading("sinter",i,suit.age)/1050.0
			ram = smoothstep(0,0.5,suit.age)
		var lit := smoothstep(0.21,1.1,heat)
		dishes[i].rotation.x = 0.73-0.33*lit
		clamps[i].position.y = 0.732-0.08*ram
		shrouds[i].rotation.x = -1.52*open
		heaters[i].emission_energy_multiplier = 0.0 if lit==0 else 3.8*lit
		glow[i].light_energy = lit*1.41
		glints[i].material_override = material(WHITE if lit>0.4 else BRASS,lit>0.4)


func transfer(spout: Node3D, r: Dictionary) -> void:
	# Return auger on a reel. Both ends are bolted to their ports. The
	# feed line follows the graded floor between these two short bends.
	hose.visible = r.unload>0
	if not hose.visible: return
	var a := to_local(spout.global_position)
	var b := intake.position
	var side := (global_basis.inverse()*spout.global_basis).x
	var first := a+side*0.54
	var last := b+Vector3.LEFT*0.56
	first.y = 0.057
	last.y = 0.057
	var path := PackedVector3Array()
	for i in 11:
		var t := i/10.0
		path.append(a.bezier_interpolate(a+side*0.52,first-side*0.18,first,t))
	for i in range(1,21):
		var t := i/20.0
		path.append(first.lerp(last,t)+Vector3.BACK*0.25*sin(PI*t))
	for i in range(1,11):
		var t := i/10.0
		path.append(last.bezier_interpolate(last+Vector3.RIGHT*0.21,b+Vector3.LEFT*0.425,b,t))
	var fraction: float = 1.0-r.unload/Soil.TIP
	var payout := smoothstep(0,0.19,fraction)-smoothstep(0.82,1.0,fraction)
	path.reverse()
	path.resize(clampi(ceili(payout*40)+1,1,41))
	hose.sweep(path,0.051)
