# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Physical layout for the landing field and the research desk model.
## The clear inner circle is for handoff. The drill and habitat sit beyond
## the working radius and leave a path open to the south.
const Case := preload("res://game/world/field_case.gd")
const Press := preload("res://game/world/solar_press.gd")
const Sequence := preload("res://game/world/assembly_sequence.gd")
const Ground := preload("res://game/model/lunar_ground.gd")
const Commission := preload("res://game/model/commission.gd")
const Rover := preload("res://game/model/rover.gd")
const Freight := preload("res://game/world/freight.gd")
const Seismometer := preload("res://game/world/seismometer.gd")
const Build := preload("res://game/world/build_site.gd")
const Plan := Build.Plan
const Walk := Build.Work.Walk
const WARM := Color("ffc779")
const SEA := Color("35a6a4")
const SEAMS := Color("99a7a4")
const GREEN := Color("70a95c")
const SEED := Color("a6bc5b")
var living := Sequence.new()
var botany := Sequence.new()
var science := Sequence.new()
var grid := Sequence.new()
var seedlings: Array[Node3D] = []
var outer: Array[Node3D] = []
var magazine: Node3D
var bundles: Array[Case] = []
var press: Press
var turf: Ground
var camp: Node3D
var beacon: Node3D
var energy: Node3D
var panels: Array[Node3D] = []
var habitat: Node3D
var greenhouse: Node3D
var occupants: Node3D
var stores: Freight
var glass: StandardMaterial3D
var last_site := -1
var crops: Node3D
var bit: Node3D
var fan: Node3D
var lamps: OmniLight3D
var construction := {}
var sensors: Array[Seismometer] = []
var flags: Array[Node3D] = []
var cargo_pad: Node3D
var bin_meter: Label3D
var bin_bars: Array[Node3D] = []
var bin_reading := -1
var lab: Node3D
var mast: Node3D
var science_beacon: Node3D
var tank: Node3D
var indicators := []
var inventory_key := ""


func build(ground: Ground, basalt: ShaderMaterial, sample: ArrayMesh) -> void:
	turf = ground
	# The survey instrument points at a real outcrop. No equipment is
	# installed here until the expedition marks the site.
	for index in range(4):
		var stone := pivot(self,ground.point(Walk.rock(index,ground.context)))
		var rng := RandomNumberGenerator.new()
		rng.seed = index+7143
		var mineral: Color = [Color("ad8561"),Color("adc3d0"),Color("a4563c"),Color("806557")][index]
		for j in range(13):
			var a := j*2.39
			var radius := 0.134*sqrt(j)
			var body := MeshInstance3D.new()
			body.mesh = sample
			stone.add_child(body)
			body.position = Vector3(sin(a)*radius,0.012,cos(a)*radius)
			body.rotation.y = rng.randf()*TAU
			var span := Ground.OUTCROP_RADIUS*exp(-j*0.233)
			var height := (Ground.OUTCROP_HEIGHT-0.012)*exp(-j*0.17)
			body.scale = Vector3(span,height/0.86,span*0.83)
			body.material_override = basalt if j%3!=1 else finish(mineral)
		for j in range(8):
			var flake := pivot(stone,Vector3(0.45*sin(j*2.39),0.05,0.39*cos(j*2.39)),j*1.7)
			flake.rotation.z = rng.randf_range(-0.49,0.49)
			cylinder(flake,0.031,rng.randf_range(0.08,0.16),0.029,0.09,mineral,false,5)
		var flag := pivot(stone,Vector3(0.44,0.14,0.25))
		flag.rotation.x = -1.17
		plate(flag,Vector3.ZERO,Vector3(0.229,0.137,0.022),HONEY,0.013)
		stencil(flag,Vector3(0,0,0.014),"C 0%d" % (index+1),0.049,DARK)
		flag.visible = false
		flags.append(flag)
		var instrument := Seismometer.new()
		add_child(instrument)
		instrument.position = ground.point(Walk.sensor(index,ground.context))
		instrument.build(index+1)
		sensors.append(instrument)
	camp = pivot(self)


func marker(parent: Node3D) -> Node3D:
	var base := pivot(parent,Vector3(Ground.BEACON.x,0,Ground.BEACON.y))
	for i in range(3):
		var leg := pivot(base,Vector3.ZERO,TAU*i/3.0)
		strut(leg,Vector3(0,0.029,0.324),Vector3(0,0.45,0),0.021,ALLOY)
		block(leg,Vector3(0,0.019,0.324),Vector3(0.084,0.041,0.123),STEEL)
	ring(base,1.021,1.857,0.039,ALLOY)
	for i in range(5): belt(base,0.534+i*0.182,0.091,0.04,OXIDE)
	plate(base,Vector3(0,1.229,0.049),Vector3(0.333,0.219,0.127),CERAMIC,0.024)
	stencil(base,Vector3(0,1.229,0.115),"ORU  /  1",0.041,CARBON)
	ring(base,1.871,0.192,0.083,STEEL)
	ring(base,2.012,0.16,0.067,MINT,true)
	receive_dish(base,Vector3(0,1.579,0.048),0.32,0.835)
	instance_fittings(base)
	return base


func foundation(parent: Node3D, r: float, n: int) -> void:
	for i in range(n):
		var mount := pivot(parent,Vector3.ZERO,TAU*i/n)
		var shoe := pivot(mount,Vector3(0,0.06,r))
		turn(shoe,[0,0.194,0.091,0.137,0.269,0.032,0.269,-0.063,0,-0.067],STEEL,0,12)
		strut(mount,Vector3(0,0.117,r),Vector3(0,0.616,r-0.18),0.084,ALLOY)
		strut(mount,Vector3(0,0.141,r),Vector3(0,0.479,r-0.88),0.052,HONEY)
		strut(mount,Vector3(0,0.121,r),Vector3(0.405,0.511,r-0.334),0.029,INCONEL)


func utilities(parent: Node3D) -> Node3D:
	var plant := pivot(parent,Vector3(Ground.SUN_BANK.x,0,Ground.SUN_BANK.y))
	foundation(plant,1.203,5)
	var skid := turn(plant,[0,0.56,0.946,0.558,1.089,0.445,1.045,0.332,0,0.339],BRASS,0,10)
	insulate(skid)
	var tower := pivot(plant,Vector3(0,0,-0.427))
	grid.mount(tower,Sequence.FRAME,0.0,0.82,Vector3.ZERO,Vector3.RIGHT,-1.34,Vector3.UP*0.48)
	ring(tower,1.547,2.41,0.115,ALLOY)
	plate(tower,Vector3(0,2.436,0),Vector3(0.476,0.334,0.484),DARK,0.093)
	strut(tower,Vector3(-0.334,2.684,0),Vector3(0.334,2.684,0),0.076,STEEL)
	for d: float in [-1,1]:
		var root := pivot(tower,Vector3(0.282*d,2.684,0))
		panels.append(root)
		var leaf := pivot(root)
		outer.append(leaf)
		for joint: Node3D in [root,leaf]:
			array_leaf(joint,Vector3(d*0.491,0,0),0.925,1.652,0.049)
			strut(joint,Vector3(d*0.025,0,-0.057),Vector3(d*0.958,0,-0.057),0.042,ALLOY)
		for side in [-1,1]:
			var pin := Vector3(d*0.984,side*0.584,0.071)
			strut(root,pin-Vector3.UP*0.114,pin+Vector3.UP*0.114,0.038,STEEL)
			strut(root,pin-Vector3(d*0.076,0.078,0.071),pin-Vector3.UP*0.078,0.024,BRASS)
			strut(leaf,Vector3(d*0.061,pin.y,0),Vector3(0,pin.y,0.071),0.026,ALLOY)
		var cylinder_head := pivot(plant,Vector3(d*0.785,0,0.26))
		grid.mount(cylinder_head,Sequence.LEFT if d<0 else Sequence.RIGHT,0.337,0.66,Vector3.UP*0.47)
		turn(cylinder_head,[0,1.729,0.133,1.70,0.239,1.608,0.286,1.51,0.288,0.599,0.191,0.529,0,0.509],CERAMIC)
		for y: float in [0.754,1.389]:
			belt(cylinder_head,y,0.059,0.3,STEEL)
		belt(cylinder_head,1.21,0.129,0.29,SEA)
		stencil(cylinder_head,Vector3(0,1.039,0.293),"H₂O",0.082,CARBON)
		var harness := pivot(plant,Vector3(d*0.451,0,0.10))
		grid.mount(harness,Sequence.LEFT if d<0 else Sequence.RIGHT,0.024,0.324,Vector3.BACK*0.36)
		strut(harness,Vector3(0,0.559,0.826),Vector3(0,0.571,0.479),0.068,CARBON)
		strut(harness,Vector3(0,0.571,0.479),Vector3(-d*0.293,0.935,-0.287),0.053,BRASS)
		plate(harness,Vector3(-d*0.233,0.912,-0.146),Vector3(0.247,0.312,0.227),STEEL,0.045)
		var pump := pivot(plant,Vector3(d*0.611,1.935,0.11))
		grid.mount(pump,Sequence.LEFT if d<0 else Sequence.RIGHT,0.679,1.0,Vector3.UP*0.629)
		strut(pump,Vector3(-d*0.457,0,-0.48),Vector3.ZERO,0.055,ALLOY)
		strut(pump,Vector3.ZERO,Vector3(d*0.174,-0.279,0.15),0.051,BRASS)
		plate(pump,Vector3.ZERO,Vector3(0.268,0.215,0.184),HONEY,0.036)
		strut(plant,Vector3(d*0.407,0.082,1.123),Vector3(d*0.185,1.956,1.123),0.044,ALLOY)
		for j in range(5):
			strut(plant,Vector3(d*0.37,0.33+j*0.309,1.123),Vector3(-d*0.27,0.588+j*0.303,1.123),0.018,STEEL)
	bit = pivot(plant,Vector3(0,0,1.123))
	ring(bit,0.822,1.718,0.067,INCONEL)
	for j in range(28):
		radial(bit,j*0.697,0.025+j*0.051,0.09,Vector3(0.11,0.041,0.075),STEEL).rotate_z(0.335)
	plate(plant,Vector3(0,1.714,1.115),Vector3(0.562,0.474,0.434),HONEY,0.062)
	stencil(plant,Vector3(0,1.731,1.335),"ICE  1",0.074,SHADOW)
	light_capsule(plant,Vector3(0.203,1.91,1.338),0.037,MINT)
	instance_fittings(plant,panels+outer+grid.parts+[bit])
	return plant


func quarters(parent: Node3D) -> Node3D:
	var base := pivot(parent,Vector3(Ground.HAB.x,0,Ground.HAB.y),Ground.HAB_ANGLE)
	var r := Size.HAB_RADIUS
	foundation(base,r-0.103,8)
	var skirt := turn(base,[0,0.598,2.039,0.595,2.088,0.524,1.927,0.274,0,0.272],BRASS,0,32)
	insulate(skirt)
	# The actual pressure frame is raised at anchor release. Two banks
	# of pre-curved panels close from opposite sides as the crew work.
	var top := 0.579+Size.HAB_CLEAR
	belt(base,0.749,0.129,r+0.014,STEEL)
	var rim := pivot(base)
	belt(rim,2.865,0.081,r+0.009,ALLOY)
	belt(rim,2.748,0.116,r+0.009,OXIDE)
	living.mount(rim,Sequence.FRAME,0.52,0.91,Vector3.DOWN*1.94)
	for i in range(16):
		var a := i*TAU/16.0
		var rib := pivot(base,Vector3.ZERO,a)
		if i!=0:
			strut(rib,Vector3(0,0.723,r-0.014),Vector3(0,2.895,r-0.014),0.048,SEAMS)
			strut(rib,Vector3(-0.066,0.749,r),Vector3(0.066,0.749,r),0.071,INCONEL)
			living.mount(rib,Sequence.FRAME,0.04*(i%4),0.48+0.04*(i%4),Vector3.ZERO,Vector3.RIGHT,-0.87,Vector3(0,0.745,r))
		var roof := pivot(base,Vector3.ZERO,a)
		strut(roof,Vector3(0,2.893,r-0.014),Vector3(0,3.376,1.861),0.038,SEAMS)
		strut(roof,Vector3(0,3.376,1.861),Vector3(0,3.707,0.898),0.032,SEAMS)
		living.mount(roof,Sequence.FRAME,0.60+0.031*(i%3),1.0,Vector3.ZERO,Vector3.RIGHT,-1.23,Vector3(0,2.893,r))
		var shell := pivot(base,Vector3.ZERO,a)
		turn(shell,[0.81,top+0.58,0.879,top+0.57,1.368,top+0.47,1.804,top+0.291,2.035,top+0.096,r,top-0.22,
			r,0.863,2.076,0.609,1.86,0.497,1.82,0.498,2.029,0.695,r-0.057,0.871,r-0.057,top-0.22,
			1.986,top+0.046,1.784,top+0.238,1.333,top+0.408,0.81,top+0.52],CERAMIC,1,6,TAU/16)
		living.track(shell,i,16,0.077)
	for i in range(16):
		if i in [0,15,4,11]: continue
		var bay := pivot(base,Vector3.ZERO,(i+0.5)*TAU/16)
		var phase := Sequence.RIGHT if i<8 else Sequence.LEFT
		var n := i if i<8 else 15-i
		var base_time := float(mini(2,n/3))/3.0
		living.mount(bay,phase,base_time+0.228+(n%3)*0.022,base_time+0.332,bay.basis.z*0.27)
		plate(bay,Vector3(0,2.124,r),Vector3(0.693,0.623,0.164),STEEL,0.129)
		plate(bay,Vector3(0,2.124,r+0.088),Vector3(0.577,0.51,0.051),ALLOY,0.096)
		plate(bay,Vector3(0,2.124,r+0.126),Vector3(0.492,0.427,0.049),Color("153041"),0.084)
		var pane := plate(bay,Vector3(0,2.124,r+0.152),Vector3(0.444,0.374,0.022),WARM,0.062)
		pane.material_override = material(WARM,true)
		strut(bay,Vector3(0,1.924,r+0.165),Vector3(0,2.327,r+0.165),0.019,STEEL)
		for j in range(3):
			block(bay,Vector3(0,1.822-j*0.044,r+0.048),Vector3(0.429,0.016,0.078),CARBON)
	var door := pivot(base,Vector3(0,0,r))
	living.mount(door,Sequence.FINISH,0.02,0.43,Vector3.BACK*0.388)
	plate(door,Vector3(0,1.635,0.046),Vector3(1.405,2.391,0.619),STEEL,0.276)
	plate(door,Vector3(0,1.635,0.362),Vector3(1.207,2.245,0.102),ALLOY,0.201)
	plate(door,Vector3(0,1.635,0.417),Vector3(Size.HATCH_WIDTH,Size.HATCH_HEIGHT,0.08),CERAMIC,0.182)
	plate(door,Vector3(0,2.058,0.459),Vector3(0.676,0.387,0.034),CARBON,0.087)
	plate(door,Vector3(0,2.058,0.489),Vector3(0.547,0.29,0.041),Color("274960"),0.068)
	stencil(door,Vector3(0,1.447,0.465),"HAB    /    01",0.099,CARBON)
	block(door,Vector3(0,2.802,0.361),Vector3(0.467,0.055,0.055),MINT,true)
	for j in range(4):
		var pos := Vector3(0,0.128+j*0.142,1.226-j*0.229)
		block(door,pos,Vector3(1.192,0.076,0.269),STEEL)
		block(door,pos+Vector3(0,0,0.131),Vector3(1.196,0.041,0.015),HONEY)
	for d: float in [-1,1]:
		strut(door,Vector3(d*0.559,0.093,1.246),Vector3(d*0.559,0.989,1.246),0.031,ALLOY)
		strut(door,Vector3(d*0.559,0.989,1.246),Vector3(d*0.559,1.567,0.284),0.031,HONEY)
		var bottle := pivot(base,Vector3(1.746*d,0,1.501))
		living.mount(bottle,Sequence.FINISH,0.34,0.68,Vector3.UP*0.78)
		turn(bottle,[0,1.684,0.167,1.659,0.236,1.462,0.236,0.596,0,0.483],ALLOY,0,24)
		belt(bottle,0.78,0.073,0.242,SEA)
		belt(bottle,1.36,0.073,0.242,STEEL)
	var hatch := pivot(base)
	ring(hatch,3.708,0.141,0.976,STEEL)
	belt(hatch,3.78,0.052,0.981,ALLOY)
	living.mount(hatch,Sequence.FRAME,0.78,1.0,Vector3.DOWN*0.68)
	mast = pivot(base)
	receive_dish(mast,Vector3(-0.289,4.017,0),1.196,0.75)
	strut(mast,Vector3(0.529,3.781,0),Vector3(0.529,5.115,0),0.023,INCONEL)
	light_capsule(mast,Vector3(0.529,5.119,0),0.055,HONEY)
	living.mount(mast,Sequence.FINISH,0.53,1.0,Vector3.ZERO,Vector3.RIGHT,1.18,Vector3.UP*3.79)
	var recycler := pivot(base,Vector3(-1.046,1.838,1.929),-0.499)
	living.mount(recycler,Sequence.FINISH,0.23,0.58,recycler.basis.z*0.42)
	plate(recycler,Vector3.ZERO,Vector3(0.674,0.738,0.217),CARBON,0.063)
	plate(recycler,Vector3(0,0,0.112),Vector3(0.63,0.68,0.028),STEEL,0.043)
	fan = pivot(recycler,Vector3(0,0,0.16))
	for i in range(7):
		var blade := pivot(fan)
		blade.rotation.z = TAU*i/7
		block(blade,Vector3(0,0.162,0),Vector3(0.084,0.218,0.021),ALLOY)
	plate(fan,Vector3(0,0,0.021),Vector3(0.152,0.152,0.036),HONEY,0.041)
	for i in range(-2,3):
		strut(recycler,Vector3(-0.299,i*0.102,0.226),Vector3(0.299,i*0.102,0.226),0.012,SHADOW)
	instance_fittings(base,living.parts+[fan])
	return base


func dome(parent: Node3D) -> Node3D:
	var base := pivot(parent,Vector3(Ground.FARM.x,0,Ground.FARM.y))
	var r := Size.DOME_RADIUS
	foundation(base,r-0.108,8)
	turn(base,[0,0.764,r,0.76,r,0.45,r-0.27,0.274,0,0.274],CERAMIC,1,32)
	belt(base,0.594,0.108,r+0.016,SEA)
	belt(base,0.779,0.127,r+0.025,STEEL)
	glass = StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.157,0.363,0.45,0.24)
	glass.metallic = 0.31
	glass.roughness = 0.16
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glass_profile := PackedVector2Array()
	for k in range(10,-1,-1):
		var t := k*PI/20
		glass_profile.append(Vector2(r*cos(t),r*1.24*sin(t)))
	var pane := revolution(glass_profile,6,TAU/12)
	for j in range(12):
		var rib := pivot(base,Vector3(0,0.80,0),j*TAU/12)
		var skin := place(base,pane,rib.position,SEA)
		skin.rotation.y = rib.rotation.y
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skin.material_override = glass
		botany.track(skin,j,12,0.031)
		botany.mount(rib,Sequence.FRAME,(j%3)*0.083,0.72+(j%3)*0.083,Vector3.ZERO,Vector3.RIGHT,0.74,Vector3(0,0,r))
		for k in range(5):
			var a := k*PI/10.0
			var b := (k+1)*PI/10.0
			strut(rib,Vector3(0,r*1.24*sin(a),r*cos(a)),Vector3(0,r*1.24*sin(b),r*cos(b)),0.028,ALLOY)
		if j%2==0:
			strut(rib,Vector3(0,0.15,1.869),Vector3(0,1.53,1.361),0.032,STEEL)
			strut(rib,Vector3(0,1.53,1.361),Vector3(0,1.64,0.52),0.047,Color("d4a875"))
	for j in range(1,5):
		var a := j*PI/10.0
		var hoop := pivot(base)
		belt(hoop,0.8+r*1.24*sin(a),0.048,r*cos(a)+0.014,ALLOY)
		botany.mount(hoop,Sequence.FRAME,0.29+0.101*j,0.57+0.10*j,Vector3.DOWN*r*1.2*sin(a))
	var cap := pivot(base)
	ring(cap,3.349,0.148,0.441,CERAMIC)
	ring(cap,3.428,0.071,0.314,STEEL)
	botany.mount(cap,Sequence.FRAME,0.73,1.0,Vector3.DOWN*0.75)
	crops = pivot(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8272
	# Leaf pairs share one rigid mesh batch per colour. Grow beds are
	# lit from overhead rails so plants remain visible on a night landing.
	for i in range(3):
		var x := (i-1)*0.921
		var length_m := 3.25 if i==1 else 2.436
		var bed := pivot(base,Vector3(x,0,0))
		botany.mount(bed,Sequence.FRAME,0.12*i,0.48+0.12*i,Vector3.DOWN*0.448)
		plate(bed,Vector3(0,1.148,0),Vector3(0.745,0.305,length_m),ALLOY)
		block(bed,Vector3(0,1.318,0),Vector3(0.67,0.052,length_m-0.095),CARBON)
		for d: float in [-1,1]:
			strut(bed,Vector3(d*0.302,0.76,0),Vector3(d*0.302,1.08,0),0.055,STEEL)
			block(bed,Vector3(0,1.251,d*length_m*0.506),Vector3(0.581,0.058,0.054),MINT,true)
		var runway := pivot(base)
		botany.mount(runway,Sequence.FINISH,0.09*i,0.35+0.09*i,Vector3.UP*0.315)
		var bar := block(runway,Vector3(x,2.218,0),Vector3(0.13,0.05,length_m*0.52),WARM,true)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for d in [-1,1]:
			strut(runway,Vector3(x,2.243,d*0.242*length_m),Vector3(x*0.89,2.87,d*0.17*length_m),0.012,STEEL)
		# Each pair of full-size seedlings comes on a rigid nursery plug.
		for j in range(7):
			var plug := pivot(crops,Vector3(x,1.346,(j-3.0)*length_m*0.128))
			seedlings.append(plug)
			plate(plug,Vector3.ZERO,Vector3(0.545,0.038,length_m*0.111),Color("504537"),0.014)
		for j in range(14):
			var plant := pivot(seedlings[i*7+floori(j/2.0)],Vector3(0.158*(-1 if j%2 else 1),0.018,(j%2-0.5)*length_m*0.064),j*2.39)
			var h := rng.randf_range(0.128,0.462)
			strut(plant,Vector3.ZERO,Vector3.UP*h,0.017,GREEN,6)
			for k in range(5):
				var leaves := pivot(plant,Vector3(0,h*(0.39+0.154*k),0),k*2.37)
				var leaf := block(leaves,Vector3(0,0.061,0.092),Vector3(0.084,0.021,0.211),GREEN if k%2 else SEED)
				leaf.rotation.x = rng.randf_range(-0.88,-0.23)
	lamps = OmniLight3D.new()
	lamps.light_color = Color("ffe6a1")
	lamps.position.y = 2.7
	lamps.omni_range = 3.061
	lamps.light_energy = 1.48
	base.add_child(lamps)
	ring(cap,3.474,0.031,0.307,MINT,true)
	instance_fittings(base,botany.parts+seedlings)
	return base


func orient(node: Node3D, spec: Array) -> void:
	node.position = Vector3(spec[0],0,spec[1])
	node.rotation.y = spec[2]


func show_supply(e: Dictionary, time: float) -> void:
	var needed: bool = e.get("phase")=="build" and e.build.stage in ["frame","pave"]
	var paving: bool = needed and e.build.stage=="pave"
	if not needed and not magazine: return
	if not magazine:
		magazine = pivot(camp,Vector3(Ground.STORES.x,0,Ground.STORES.y+0.632))
		plate(magazine,Vector3(0,0.23,0),Vector3(1.514,0.104,0.477),STEEL,0.029)
		for d in [-1,1]:
			strut(magazine,Vector3(d*0.667,0.02,-0.052),Vector3(d*0.667,0.769,-0.052),0.032,ALLOY)
			var pack := Case.new()
			add_child(pack)
			pack.build()
			bundles.append(pack)
		strut(magazine,Vector3(-0.667,0.768,-0.06),Vector3(0.667,0.768,-0.06),0.02,BRASS)
		instance_fittings(magazine)
	magazine.visible = needed and not paving
	for i in 2:
		var pack := bundles[i]
		pack.visible = needed and e.build.courses[i]<Build.Work.STOPS
		if paving: pack.visible = i in e.build.fired and i not in e.build.laid
		if not pack.visible: continue
		# A moving case is drawn by the astronaut carrying it, including
		# travel between their gloves and the fixture on the wall.
		pack.visible = Build.Work.carried(e,i)=="" and not Build.Work.reserved(e,"","lift" if paving else "take",i)
		if not pack.visible: continue
		if paving: pack.show_blocks(i,e.build.feed[i])
		else: pack.show_pack(e.project,i,e.build.courses[i])
		pack.transform = Case.at_supply(turf,e,i,time)


func update(e: Dictionary, time: float) -> void:
	for i in range(sensors.size()):
		flags[i].visible = i in e.cores
		sensors[i].present(e,i)
	var index: int = e.site if e.site>=0 else e.chosen
	if index<0: return
	if not camp: camp = pivot(self)
	if last_site!=index:
		last_site = index
		var site: Dictionary = Ground.site(index,e)
		camp.position = Vector3(site.at.x,site.height,site.at.y)
		beacon = marker(camp)
	var kit: String = e.project
	if Build.Work.Soil.equipped(e):
		if not press:
			press = Press.new()
			camp.add_child(press)
			press.build()
		press.visible = true
		press.update(e,time)
	elif press: press.visible = false
	show_supply(e,time)
	show_bin(e)
	for part: String in Plan.KINDS:
		if part not in construction and (part in e.modules or (kit==part and e.get("phase")=="build")):
			var builder := Build.new()
			camp.add_child(builder)
			builder.make(part)
			construction[part] = builder
		if part in construction: construction[part].update(e,time)
	var test: bool = e.get("phase")=="commission"
	var live: Array = Commission.dials(e) if test else []
	var a: float = e.setup.setting[0] if test else 1.0
	var b: float = e.setup.setting[1] if test else 1.0
	var raising: bool = e.get("phase")=="build" and e.build.stage in ["frame","ready"]
	if "grid" in e.modules or (kit=="grid" and raising):
		if not energy: energy = utilities(camp)
		orient(energy,e.layout.grid)
		var stages := Sequence.progress(e,"grid",time)
		grid.show_at(stages)
		var tilt: float = a*live[0].limit if test and kit=="grid" else Ground.site(index,e).tilt
		var depth: float = b*live[1].limit if test and kit=="grid" else Ground.site(index,e).depth
		unfold(stages.w,tilt)
		bit.position.y = -depth*0.51*stages.w
		bit.rotation.y = fmod(time*0.954,TAU) if stages.w>0 else 0
	if "habitat" in e.modules or (kit=="habitat" and raising):
		if not habitat: habitat = quarters(camp)
		orient(habitat,e.layout.habitat)
		living.show_at(Sequence.progress(e,"habitat",time))
		fan.rotation.z = fmod(time*8.9,TAU) if not test or kit!="habitat" or b>0.03 else 0.0
		if "annex" in e.modules or (kit=="annex" and raising):
			if not lab: laboratory()
			var stages := Sequence.progress(e,"annex",time)
			science.show_at(stages)
			mast.position.y = smoothstep(0.0,0.8,stages.x)*2.568
			science_beacon.rotation.y = b*TAU if test and kit=="annex" else fmod(time*0.279,TAU)
	if "garden" in e.modules or (kit=="garden" and raising):
		if not greenhouse: greenhouse = dome(camp)
		orient(greenhouse,e.layout.garden)
		var stages := Sequence.progress(e,"garden",time)
		botany.show_at(stages)
		var priming: bool = test and kit=="garden"
		crops.visible = e.crop!="idle" and stages.w>0.04
		var planted := minf(1.0,a*2.35) if priming else 1.0
		for i in seedlings.size():
			var index_in_row := (i%7)*3+floori(i/7.0)
			var start := 0.038*index_in_row
			var t := smoothstep(start,start+0.19,minf(planted,stages.w))
			seedlings[i].visible = t>0.01
			seedlings[i].position.y = 1.346+0.165*(1.0-t)
		lamps.light_energy = (2.5*b if priming else (1.48 if crops.visible else 0.0))*stages.w
	if "crew" in e.modules and not occupants:
		occupants = pivot(camp,Vector3(Ground.HAB.x,0,Ground.HAB.y),Ground.HAB_ANGLE)
		orient(occupants,e.layout.habitat)
		# Two occupied bunks turn on the pair of EVA porch lamps.
		for d: float in [-1,1]:
			light_capsule(occupants,Vector3(d*0.715,2.483,2.386),0.073,MINT)
		var light := OmniLight3D.new()
		light.light_energy = 0.75
		light.light_color = WARM
		light.omni_range = 3.0
		light.position = Vector3(0,2.796,2.68)
		occupants.add_child(light)
	field_stock(e)


func unfold(amount: float, tilt: float) -> void:
	# Two rigid leaves per wing. The hinge pin sits above the cells,
	# leaving room for both backs and the ribs when folded face to face.
	for i in 2:
		var side := -1.0 if i==0 else 1.0
		var open := smoothstep(0.09+0.125*i,0.78+0.125*i,amount)
		panels[i].rotation.x = lerpf(-0.16,deg_to_rad(tilt)-PI/2,smoothstep(0.45,1.0,amount))
		var turn_out := Basis(Vector3.UP,-side*PI*(1.0-open))
		var pin := Vector3.BACK*0.071
		outer[i].transform = Transform3D(turn_out,Vector3.RIGHT*side*0.984+pin-turn_out*pin)


func laboratory() -> void:
	# The expandable science loft uses the roof mounting ring and the
	# two existing service pedestals. Lift the aerial with the roof.
	lab = pivot(habitat,Vector3.UP*3.745)
	var flange := turn(lab,[0,0.27,1.511,0.27,1.579,0.136,1.518,0.052,0.979,-0.05,0,-0.05],BRASS,0,32)
	insulate(flange)
	var roof := pivot(lab)
	ring(roof,2.532,0.069,0.989,STEEL)
	science.mount(roof,Sequence.FRAME,0,0.8,Vector3.DOWN*2.568)
	for y: float in [0.26,0.534,1.67,2.26]:
		var band := pivot(lab)
		belt(band,y,0.094,1.469,STEEL if y!=1.67 else SEA)
		fasteners(band,28,y,1.476,0.021,ALLOY,true)
		science.mount(band,Sequence.FRAME,0.14*y,0.60+0.14*y,Vector3.DOWN*(y-0.24))
	for j in range(12):
		var rib := pivot(lab,Vector3.ZERO,j*TAU/12)
		science.mount(rib,Sequence.FRAME,0.05*(j%3),0.75,Vector3.ZERO,Vector3.RIGHT,-0.72,Vector3(0,0.21,1.51))
		var panel := pivot(lab,Vector3.ZERO,j*TAU/12)
		turn(panel,[0.885,2.525,0.937,2.525,1.347,2.401,1.451,2.226,1.451,0.4,1.389,0.23,1.33,0.23,1.39,0.4,1.39,2.196,1.313,2.331,0.885,2.456],CERAMIC,1,6,TAU/12)
		var n := j if j<6 else 11-j
		var start := (n/2)/3.0
		science.mount(panel,Sequence.RIGHT if j<6 else Sequence.LEFT,start+(n%2)*0.067,start+0.218,(Basis(Vector3.UP,PI/12)*panel.basis.z)*0.317)
		strut(rib,Vector3(0,0.198,1.528),Vector3(0,2.285,1.453),0.025,ALLOY)
		if j%2==0:
			var pane := pivot(lab,Vector3.ZERO,(j+0.5)*TAU/12)
			science.mount(pane,Sequence.RIGHT if j<6 else Sequence.LEFT,start+0.205,start+0.331,pane.basis.z*0.196)
			plate(pane,Vector3(0,1.18,1.454),Vector3(0.674,0.638,0.132),STEEL,0.135)
			plate(pane,Vector3(0,1.18,1.529),Vector3(0.523,0.495,0.031),CARBON,0.086)
			var window := plate(pane,Vector3(0,1.18,1.549),Vector3(0.471,0.417,0.028),SEA,0.052)
			window.material_override = material(Color("8ebfc8"),true)
			block(pane,Vector3(0,1.18,1.567),Vector3(0.029,0.414,0.023),STEEL)
	for i in range(3):
		var badge := pivot(lab,Vector3.ZERO,TAU*i/3.0)
		science.mount(badge,Sequence.FINISH,0.13*i,0.56+0.13*i,badge.basis.z*0.28)
		plate(badge,Vector3(0,1.979,1.513),Vector3(1.0,0.357,0.089),Color("235362"),0.041)
		stencil(badge,Vector3(0,1.976,1.559),"ORU   /   LAB",0.116,WHITE)
	for d: float in [-1,1]:
		var station := pivot(habitat,Vector3.ZERO,d*5.0*Plan.TURN)
		strut(station,Vector3(0,0.544,2.262),Vector3(0,3.126,2.205),0.083,STEEL)
		strut(station,Vector3(0,3.126,2.205),Vector3(0,3.945,1.506),0.083,STEEL)
		for y: float in [0.958,1.694,2.74]:
			plate(station,Vector3(0,y,2.224),Vector3(0.244,0.106,0.212),HONEY,0.012)
	science_beacon = pivot(lab,Vector3(1.138,2.487,0))
	ring(science_beacon,0.195,0.418,0.059,STEEL)
	plate(science_beacon,Vector3(0,0.443,0),Vector3(0.354,0.132,0.178),ALLOY)
	block(science_beacon,Vector3(0,0.449,0.09),Vector3(0.298,0.054,0.011),MINT,true)
	science.mount(science_beacon,Sequence.FINISH,0.34,1.0,Vector3.DOWN*0.36)
	instance_fittings(lab,science.parts)


func show_bin(e: Dictionary) -> void:
	# A sealed feed bin fits below the two dies once the kit is unpacked.
	# It remains on the pad between flights as long as there is stock.
	var kg: float = e.regolith.kg
	var present: bool = kg>0 or e.get("phase")=="build"
	if cargo_pad: cargo_pad.visible = present
	if not present: return
	if not cargo_pad:
		cargo_pad = pivot(camp,Vector3(Ground.STORES.x,0,Ground.STORES.y))
		plate(cargo_pad,Vector3(0,0.038,0),Vector3(1.7,0.074,1.04),STEEL,0.074)
		plate(cargo_pad,Vector3(0,0.242,0),Vector3(1.427,0.317,0.726),ALLOY,0.041)
		plate(cargo_pad,Vector3(0,0.417,0),Vector3(1.46,0.044,0.764),CARBON,0.016)
		for d: float in [-1,1]:
			plate(cargo_pad,Vector3(0.534*d,0.245,0),Vector3(0.078,0.337,0.74),HONEY,0.019)
			for y: float in [0.147,0.338]:
				strut(cargo_pad,Vector3(0.534*d,y,0.364),Vector3(0.534*d,y,0.382),0.019,STEEL,6)
			block(cargo_pad,Vector3(0.793*d,0.079,0),Vector3(0.055,0.019,0.93),HONEY)
		plate(cargo_pad,Vector3(0,0.245,0.364),Vector3(0.91,0.249,0.022),CARBON,0.012)
		bin_meter = stencil(cargo_pad,Vector3(0,0.283,0.378),"",0.061,WHITE)
		for i in 6:
			bin_bars.append(block(cargo_pad,Vector3((i-2.5)*0.134,0.19,0.376),Vector3(0.115,0.027,0.013),MINT,true))
		instance_fittings(cargo_pad,bin_bars)
	if bin_reading!=floori(kg):
		bin_reading = floori(kg)
		bin_meter.text = "REGOLITH    /    %03d kg" % bin_reading
		for i in bin_bars.size(): bin_bars[i].visible = bin_reading>=(i+1)*Build.Work.Soil.BATCH


func tank_farm() -> void:
	# Propellant goes on the rear deck below the array. Sealed stores
	# have their own side shelf, clear of the drill and the press.
	tank = pivot(energy,Vector3(0,0.567,-1.398),PI)
	for d: float in [-1,1]:
		for z: float in [-0.214,0.18]:
			strut(tank,Vector3(d*0.52,-0.19,z),Vector3(d*0.52,0.031,z),0.055,STEEL)
	for y: float in [0.08,1.674]:
		plate(tank,Vector3(0,y,0),Vector3(1.525,0.124,0.895),STEEL,0.04)
	for x: float in [-0.484,0,0.484]:
		var pod := pivot(tank,Vector3(x,0,0.053))
		turn(pod,[0,1.542,0.156,1.486,0.212,1.351,0.212,0.332,0.155,0.198,0,0.154],ALLOY,1,24)
		for y: float in [0.373,1.35]: belt(pod,y,0.094,0.218,HONEY)
		ring(pod,1.536,0.136,0.043,BRASS)
		strut(pod,Vector3(0,1.532,0),Vector3(0,1.532,-0.336),0.023,BRASS)
		strut(pod,Vector3(0,1.532,-0.336),Vector3(0,0.109,-0.336),0.022,ALLOY)
		for j in range(4):
			indicators.append(block(pod,Vector3(0,0.604+j*0.154,0.215),Vector3(0.136,0.077,0.022),MINT,true))
	for d: float in [-1,1]:
		for z: float in [-0.388,0.388]:
			strut(tank,Vector3(d*0.703,0.091,z),Vector3(d*0.703,1.697,z),0.034,STEEL)
		var label := pivot(tank,Vector3(0,1.512,d*0.407),PI if d<0 else 0)
		plate(label,Vector3.ZERO,Vector3(1.115,0.214,0.038),CARBON,0.023)
		stencil(label,Vector3(0,0,0.021),"PROPELLANT   /   360",0.077,HONEY)
	instance_fittings(tank,indicators)


func field_stock(e: Dictionary) -> void:
	var stock: Dictionary = e.get("trip",e.get("stock",{}))
	var fuel: float = stock.get("fuel",0.0)-stock.get("taken",0.0)
	if fuel>0:
		if not tank: tank_farm()
		for i in range(indicators.size()): indicators[i].visible = fuel>30*i
	if tank: tank.visible = fuel>0
	var kind := ""
	if stock.get("parts",[]).size()==1 and "annex" not in e.modules:
		kind = stock.parts.front()
	elif e.placed>=0 and (e.job=="crew" or e.get("cargo","") in Commission.Outpost.SUPPLIES):
		kind = e.cargo
	if inventory_key!=kind:
		inventory_key = kind
		if stores:
			stores.free()
			stores = null
		if kind!="":
			stores = Freight.new()
			energy.add_child(stores)
			stores.build(kind)
			stores.position = Vector3(1.512,1.045,-0.14)
			stores.rotation.y = PI*0.5
			plate(stores,Vector3(0,-0.375,0),Vector3(1.488,0.052,0.807),STEEL,0.024)
			for d: float in [-1,1]:
				strut(stores,Vector3(d*0.521,-0.668,-0.157),Vector3(d*0.521,-0.394,-0.157),0.051,ALLOY)
