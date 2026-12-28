# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Ardin's coastal flight centre. Y=0 is the vehicle apron.
const Lawn := preload("res://game/world/campus_ground.gdshader")
const Trail := preload("res://game/world/trail.gd")
const Rover := Trail.Rover
const VALLEY := Color("587f66")
const WALL := Color("cacfcb")
const TRIM := Color("e6e5d7")
const ROAD := Color("414e55")
const SEAL := Color("263844")
const WINDOW := Color("29556c")
const STRIPE := Color("c35229")
const PAINT := Color("349182")
const BAY := Vector3(-42,0,-20)
const OPS := Vector3(1,0,-20)
const BIO := Vector3(40,0,-21)
const TEST := Vector3(37,0,20)
const DISH := Vector3(-39,0,22)
const WATER := Vector3(0,-1.84,-86)
var van: Node3D
var dishes: Array[Node3D] = []
var car: Trail


func build() -> void:
	coast()
	vab(pivot(self,BAY))
	centre(pivot(self,OPS))
	research(pivot(self,BIO))
	yard(pivot(self,TEST))
	telemetry(pivot(self,DISH))
	van = tug()
	instance_fittings(self,[van,car]+dishes)


func coast() -> void:
	var land := cylinder(self,-1.858,3.54,1.0,1.12,VALLEY,false,88)
	land.scale = Vector3(80,1,55)
	var ground := ShaderMaterial.new()
	ground.shader = Lawn
	ground.set_shader_parameter("grain",FinishNoise.volume())
	land.material_override = ground
	var edge := ring(self,-1.201,1.35,1.0,SEAL)
	edge.scale = Vector3(83.4,1,57.66)
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	for j in range(260):
		var a := j*TAU/260.0
		var point := Vector3(cos(a)*82,-1.266,sin(a)*57)
		var rock := block(self,point,Vector3(3.54,1.25,2.4),STEEL if j%3 else ROAD)
		rock.rotation = Vector3(rng.randf_range(-0.54,0.54),a*23.5,rng.randf_range(-0.22,0.22))
	# Aprons and the elevated crawler way to the offshore launch site.
	for p: Vector3 in [OPS,BAY,BIO,TEST,DISH]:
		var north := p.z<0
		var w := 35.0 if p==BAY else 29.0
		var fill := Color("949fa0") if north else Color("939995")
		block(self,p-Vector3.UP*0.082,Vector3(w,0.194,27),fill)
		if north:
			block(self,p+Vector3(0,-0.014,15.8),Vector3(6,0.093,5),ROAD)
		else:
			block(self,p+Vector3(0,-0.014,-15.58),Vector3(6,0.091,5),ROAD)
	block(self,Vector3(0,-0.06,0),Vector3(132,0.153,8.35),ROAD)
	block(self,Vector3(-19,0.006,-30),Vector3(7.43,0.092,62),ROAD)
	for i in range(38):
		block(self,Vector3((i-18.5)*3.35,0.035,0),Vector3(1.749,0.022,0.136),TRIM)
		if i<18: block(self,Vector3(-19,0.065,-5.7-i*3.23),Vector3(0.13,0.016,1.56),TRIM)
	for d: float in [-1,1]:
		block(self,Vector3(0,0.029,3.836*d),Vector3(132,0.032,0.158),HONEY)
		for j in range(13):
			var x := (j-6)*10.33+1.5
			if absf(x+19)<4 or absf(x)<4 or absf(absf(x)-39)<5: continue
			var post := pivot(self,Vector3(x,0,d*4.48))
			ring(post,1.671,3.37,0.061,STEEL)
			block(post,Vector3(0,3.269,-0.39*d),Vector3(0.163,0.121,0.99),STEEL)
			block(post,Vector3(0,3.181,-0.63*d),Vector3(0.139,0.055,0.41),WHITE,true)
	var viaduct := pivot(self,Vector3(-19,0,-58),-0.60)
	block(viaduct,Vector3(0,-0.24,-14.5),Vector3(7,0.524,34.4),ROAD)
	for d: float in [-1,1]: block(viaduct,Vector3(d*3.29,0.32,-14.5),Vector3(0.25,0.71,34.4),TRIM)
	for j in range(5): block(viaduct,Vector3(0,-1.12,-6.8*j),Vector3(4,2.3,1.5),STEEL)
	for j in range(193):
		var x := rng.randf_range(-77,77)
		var z := rng.randf_range(-46,46)
		if Vector2(x/78,z/54).length()>0.96 or absf(z)<5.4 or absf(x+19)<5.7: continue
		if z<0 and z>-35 and absf(x)<60: continue
		if z>3.1 and z<37 and absf(x)>19 and absf(x)<56: continue
		if absf(x)<10 and z>0: continue
		var h := rng.randf_range(1.85,5.51)
		var tree := pivot(self,Vector3(x,-0.1,z))
		ring(tree,h*0.24,h*0.61,0.095,Color("766042"))
		for tier in range(3):
			var color: Color = [Color("245247"),Color("32694d"),Color("557e51")][tier]
			var canopy := cylinder(tree,(0.432+0.18*tier)*h,0.485*h,h*0.016,h*(0.283-0.053*tier),color,false,7)
			canopy.rotation.y = x*4.17+tier*0.486
	for j in range(3):
		var leaf := pivot(self,Vector3(-10.2+j*10.2,0.17,26),0.17)
		for k in range(4):
			var sheet := pivot(leaf,Vector3(0,1.19,(k-1.5)*4.46))
			sheet.rotation.x = -1.02
			array_leaf(sheet,Vector3.ZERO,8.86,3.53,0.112)
			for d: float in [-1,1]: strut(leaf,Vector3(d*3,0,(k-1.5)*4.46),Vector3(d*3,1.19,(k-1.5)*4.46),0.088,ALLOY)


func entrance(n: Node3D, at: Vector3, w: float) -> void:
	var porch := pivot(n,at)
	block(porch,Vector3(0,1.236,0),Vector3(w,2.457,0.236),WINDOW)
	for j in range(5): block(porch,Vector3(w*(j*0.25-0.5),1.236,0.126),Vector3(0.122,2.44,0.094),SEAL)
	block(porch,Vector3(0,2.725,0.597),Vector3(w+1.32,0.246,2.06),TRIM)
	for d: float in [-1,1]: strut(porch,Vector3((w*0.5+0.34)*d,0,1.34),Vector3((w*0.5+0.34)*d,2.67,1.34),0.087,ALLOY)


func vab(n: Node3D) -> void:
	# 30 m clear doors admit the entire starter stack upright.
	var hall := pivot(n,Vector3(0,0,-0.606))
	block(hall,Vector3(0,17,0),Vector3(23,34,21),WALL)
	for level in [1.32,5.57,29.3,32.96]:
		block(hall,Vector3(0,level,0),Vector3(23.37,0.621,21.43),SEAL)
	block(hall,Vector3(0,34.21,0),Vector3(24.34,0.45,21.69),TRIM)
	for side: float in [-1,1]:
		block(hall,Vector3(side*10.47,16.9,10.63),Vector3(1.126,33.73,0.46),STRIPE)
		block(hall,Vector3(side*11.638,19,0),Vector3(0.5,23.041,2.384),STRIPE)
		for j in range(15):
			block(hall,Vector3(side*11.514,16.49,-10.0+j*1.417),Vector3(0.148,32.89,0.192),TRIM)
		for j in range(7):
			block(hall,Vector3(side*11.692,8.71+2.771*j,-4.274),Vector3(0.12,1.21,7.44),WINDOW)
			block(hall,Vector3(side*11.744,8.14+2.771*j,-4.274),Vector3(0.35,0.17,7.75),SEAL)
	block(hall,Vector3(0,15.19,10.69),Vector3(16.715,30.38,0.517),STEEL)
	for j in range(10):
		var x := (j-4.5)*1.59
		block(hall,Vector3(x,15.01,11.06),Vector3(1.524,29.67,0.252),TRIM if j%2 else WALL)
		block(hall,Vector3(x,15.26,11.21),Vector3(1.53,1.05,0.146),STRIPE)
		for y in [4.1,26.142]:
			block(hall,Vector3(x,y,11.23),Vector3(1.153,0.637,0.19),WINDOW)
	block(hall,Vector3(0,21.5,11.244),Vector3(14.03,6.905,0.176),SEAL)
	stencil(hall,Vector3(0,21.557,11.354),"G S P",2.842,TRIM)
	block(n,Vector3(0,0.058,9.91),Vector3(16.252,0.061,7.23),ROAD)
	for j in range(5): block(n,Vector3((j-2)*3.3,0.096,11.19),Vector3(0.14,0.05,4.118),HONEY)
	for j in range(3):
		var utility := pivot(n,Vector3(-7.3+j*5.831,34.5,-4.29))
		block(utility,Vector3(0,0.629,0),Vector3(4.05,1.239,6.74),STEEL)
		for d: float in [-1,1]:
			var fan := pivot(utility,Vector3(0,1.326,d*1.579))
			ring(fan,0,0.119,1.355,TRIM)
			ring(fan,0.061,0.11,1.108,SEAL)
			for i in range(5):
				radial(fan,i*TAU/5.0,0.136,0.586,Vector3(0.325,0.08,0.831),STEEL)
	for d: float in [-1,1]:
		var silo := pivot(n,Vector3(14.467,0,5.551*d))
		ring(silo,5.92,11.731,2.21,TRIM)
		cylinder(silo,12.158,0.864,1.11,2.222,ALLOY)
		for y: float in [1.14,8.457,11.334]: ring(silo,y,0.43,2.248,STRIPE)


func centre(n: Node3D) -> void:
	# Two operations floors, the panoramic control room and a tracking deck.
	for j in range(2):
		var top := pivot(n,Vector3(0,j*4.211,0))
		block(top,Vector3(0,2.1,0),Vector3(24.28,4.2,15.6),WALL)
		block(top,Vector3(0,2.896,0),Vector3(24.47,1.56,15.77),WINDOW)
		for k in range(14):
			for d: float in [-1,1]:
				block(top,Vector3((k-6.5)*1.756,2.872,7.901*d),Vector3(0.13,1.731,0.158),TRIM)
		block(top,Vector3(0,4.076,0),Vector3(25.236,0.472,16.387),SEAL)
	entrance(n,Vector3(1,0,7.965),6.55)
	for d: float in [-1,1]:
		var stair := pivot(n,Vector3(d*9.137,0,5.575))
		block(stair,Vector3(0,4.88,0),Vector3(3.616,9.43,5.474),TRIM)
		block(stair,Vector3(0,4.806,2.737),Vector3(0.924,9.555,0.117),PAINT)
		block(stair,Vector3(0,9.598,0),Vector3(3.881,0.249,5.798),STEEL)
	var tower := pivot(n,Vector3(0,8.448,-1.255))
	cylinder(tower,3.588,7.192,4.51,5.462,WALL,false,12)
	cylinder(tower,6.259,1.122,5.396,4.334,SEAL,false,12)
	cylinder(tower,7.127,0.742,7.216,5.31,TRIM,false,12)
	cylinder(tower,9.238,3.672,8.515,7.214,WINDOW,false,12)
	cylinder(tower,11.241,0.839,9.231,8.94,TRIM,false,12)
	cylinder(tower,11.763,0.316,8.81,9.046,STRIPE,false,12)
	cylinder(tower,12.068,0.542,6.84,8.728,ALLOY,false,12)
	for i in range(24):
		var beam := pivot(tower,Vector3.ZERO,TAU*i/24)
		strut(beam,Vector3(0,7.446,7.22),Vector3(0,10.965,8.586),0.129,TRIM)
	for i in range(4):
		var antenna := pivot(tower,Vector3(4.601*sin(i*1.57),12.28,4.6*cos(i*1.57)))
		var high := 2.71+i*0.819
		ring(antenna,high*0.5,high,0.102,TRIM)
		light_capsule(antenna,Vector3.UP*high,0.145,HONEY)
	var dome := SphereMesh.new()
	dome.radius = 3.369
	dome.height = 3.369
	dome.is_hemisphere = true
	place(tower,dome,Vector3.UP*12.3,TRIM)
	stencil(n,Vector3(0,5.239,7.932),"F L I G H T",0.791,SEAL)


func research(n: Node3D) -> void:
	var lab := pivot(n,Vector3(-6,0,-0.23))
	block(lab,Vector3(0,4.67,0),Vector3(14.03,9.33,20.23),TRIM)
	for j in range(3):
		block(lab,Vector3(0,2.991+j*2.589,0),Vector3(14.22,1.02,20.41),WINDOW)
		block(lab,Vector3(0,3.741+j*2.589,0),Vector3(14.58,0.271,20.68),SEAL)
	for i in range(6):
		block(lab,Vector3(-6.51+2.617*i,5.549,10.28),Vector3(0.296,7.44,0.326),TRIM)
		block(lab,Vector3(-6.51+2.617*i,5.549,-10.28),Vector3(0.296,7.44,0.326),TRIM)
	block(lab,Vector3(0,9.66,0),Vector3(14.72,0.802,21.13),PAINT)
	for i in range(2):
		var sheet := pivot(lab,Vector3(-3.39+i*6.79,11.26,0))
		sheet.rotation.x = -1.44
		array_leaf(sheet,Vector3.ZERO,6,16.19,0.173)
	entrance(lab,Vector3(0,0,10.23),6)
	for i in range(2):
		var base := pivot(n,Vector3(7,0,-5.911+11.89*i))
		ring(base,1.106,2.21,5.715,WALL)
		ring(base,1.924,0.41,5.779,PAINT)
		var skin := SphereMesh.new()
		skin.radius = 5.611
		skin.height = 5.611
		skin.radial_segments = 24
		skin.rings = 12
		skin.is_hemisphere = true
		var cloche := place(base,skin,Vector3.UP*2.208,Color("3b898f"))
		cloche.material_override = material(Color("438b8e"))
		for j in range(12):
			var rib := pivot(base,Vector3(0,2.208,0),j*TAU/12)
			for k in range(4):
				var a := k*PI/8.0
				var b := (k+1)*PI/8.0
				strut(rib,Vector3(0,5.678*sin(a),5.678*cos(a)),Vector3(0,5.678*sin(b),5.678*cos(b)),0.081,TRIM)
		for j in range(3):
			var a := (j+1)*PI/8.0
			ring(base,2.208+5.681*sin(a),0.126,5.697*cos(a),TRIM)


func yard(n: Node3D) -> void:
	block(n,Vector3(0,0.04,0),Vector3(26.76,0.06,22.94),Color("b19e85"))
	block(n,Vector3(-9.752,3.13,-0.185),Vector3(7.739,6.07,21.557),WALL)
	block(n,Vector3(-9.752,6.329,-0.185),Vector3(8.367,0.42,22.137),STRIPE)
	for i in range(3):
		var garage := pivot(n,Vector3(-5.859,0,-7.282+7.13*i),PI/2.0)
		block(garage,Vector3(0,2.147,0),Vector3(5.234,4.25,0.096),STEEL)
		for j in range(5): block(garage,Vector3(0,0.822+j*0.774,0.056),Vector3(5.117,0.115,0.081),ALLOY)
		block(garage,Vector3(0,4.567,0.746),Vector3(5.903,0.194,1.774),SEAL)
	for j in range(4):
		var dune := cylinder(n,0.311,0.42+j*0.383,0.961,3.21,Color("8b7b67"),false,10)
		dune.position = Vector3(3.78+j%2*4.12,0.27,-4.58+floori(j/2.0)*8.319)
		for i in range(7):
			var rock := block(n,Vector3(3.51+5.264*cos(i+j),0.194,6.121*sin(i*j+1)),Vector3(1.09,0.333,0.495),ROAD)
			rock.rotation = Vector3(0.23,i*2.399,0.39)
	for j in range(14):
		var z := -10.1+1.543*j
		for d: float in [-1,1]: block(n,Vector3(4.12+d*8.351,0.103,z),Vector3(0.471,0.071,1.516),TRIM if j%2 else STRIPE)
	for i in range(8):
		var x := 4.12+(i-3.5)*1.982
		for d: float in [-1,1]: block(n,Vector3(x,0.103,d*10.48),Vector3(1.963,0.071,0.47),TRIM if i%2 else STRIPE)
	car = Trail.new()
	n.add_child(car)
	car.build("empty",false)
	car.update(Rover.Ground.new(),Rover.initial("empty"),false,false)
	car.position = Vector3(-2.688,0.077,7.71)
	car.rotation.y = -PI/2


func telemetry(n: Node3D) -> void:
	# Two steerable dishes listen to the station and Waystation.
	for j in range(2):
		var station := pivot(n,Vector3(-6.88+j*14.15,0,-4+j*7.01))
		var radius := 6.336 if j==0 else 4.326
		ring(station,0.536,1.04,radius,STEEL)
		ring(station,1.273,0.552,radius*0.903,TRIM)
		cylinder(station,3.969,5.269,1.762,radius*0.71,WALL,false,12)
		ring(station,6.591,0.742,2.171,SEAL)
		ring(station,7.026,0.273,2.186,HONEY)
		for d: float in [-1,1]:
			strut(station,Vector3(1.449*d,6.96,0),Vector3(d*1.96,9.217,0.441),0.343,STEEL)
		var axis := pivot(station,Vector3.UP*9.182)
		dishes.append(axis)
		receive_dish(axis,Vector3.ZERO,radius*2.066,0.789)
		strut(axis,Vector3(-2.14,0,0),Vector3(2.14,0,0),0.361,ALLOY)


func tug() -> Node3D:
	var bus := pivot(self)
	block(bus,Vector3(0,0.784,0),Vector3(4.9,0.824,2.041),TRIM)
	block(bus,Vector3(0.969,1.632,0),Vector3(2.419,0.887,1.984),WINDOW)
	block(bus,Vector3(0.969,2.145,0),Vector3(2.577,0.138,2.082),TRIM)
	block(bus,Vector3(0,0.941,0),Vector3(4.99,0.277,2.141),STRIPE)
	for x in [-1.57,1.57]:
		for z in [-1,1]: strut(bus,Vector3(x,0.437,z*0.914),Vector3(x,0.437,z*1.173),0.394,CARBON)
	light_capsule(bus,Vector3(0.487,2.321,0),0.161,HONEY)
	return bus


func animate(time: float) -> void:
	var t := fmod(time*0.086,TAU)
	van.position = Vector3(57.15*sin(t),0.061,1.849*cos(t))
	van.rotation.y = atan2(1.849*sin(t),57.15*cos(t))
	for j in range(dishes.size()):
		dishes[j].rotation.y = -0.661+0.259*sin(time*0.071+j*2.35)
