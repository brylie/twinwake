# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/rig.gd"
## Articulated pressure suit in rocket space. +Y is the head, +Z the chest.
const Walk := preload("res://game/model/spacewalk.gd")
const Visor := preload("res://game/world/visor.gdshader")
const Textile := preload("res://game/world/suit_fabric.gdshader")
const Shell := preload("res://game/world/suit_mesh.gd")
const Pressure := preload("res://game/world/pressure_suit.gd")
const Glove := preload("res://game/world/glove_mesh.gd")
const Grip := preload("res://game/world/glove.gdshader")
const Tool := preload("res://game/world/service_station.gd")
const Frame := preload("res://game/world/service_frame.gd")
const EYE := Vector3(0,-0.094,-0.465)
const FABRIC := Color("dddcd4")
const FOLD := Color("b4b5ac")
const RUBBER := Color("262c34")
const UPPER := Pressure.ARM
const FOREARM := 0.303
const KNUCKLE := Vector3(0,-0.1395,0.029)
const BELT := Vector3(-0.299,-0.204,-0.014)
const HOLDER := Basis(Vector3.RIGHT,0.10)*Basis(Vector3.BACK,-1.23)
const CARRY := Basis(Vector3.UP,-0.25)*Basis(Vector3.RIGHT,-1.23)*Basis(Vector3.BACK,1.14)
const TAKE := 0.34
const PROBE_SIZE := 192
# Split the relaxed hand's inward turn between the sleeve and glove ring.
# Both rotations are around the forearm, so the wrist stays on the cuff.
const SLEEVE_TWIST := 0.56
const GLOVE_TWIST := 0.91
var stripe: Color
var side: float
var helmet: Node3D
var headlight: SpotLight3D
var readout: Label3D
var visor: MeshInstance3D
var visor_material := ShaderMaterial.new()
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var gloves: Array[Node3D] = []
var shells: Array[MeshInstance3D] = []
var legs: Array[Node3D] = []
var knees: Array[Node3D] = []
var boots: Array[Node3D] = []
var thrusters: Array[Node3D] = []
var initialized := false
var reflection: SubViewport
var lens: Camera3D
var reflective := false
var layer: int
var garments := {}
var rig := Skeleton3D.new()
var cloth: MeshInstance3D
var gear: Tool
var engaging := 0.0
var carrying := 0.0
var lifting := 0.0
var socket := Transform3D.IDENTITY


func oval(parent: Node3D, at: Vector3, radii: Vector3, tint: Color, glow: bool = false) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 36
	mesh.rings = 20
	var body := place(parent,mesh,at,tint,glow)
	body.scale = radii
	return body


func garment(n: Node3D, rows: Array, tint: Color = FABRIC, wrinkle: float = 1.0, phase: float = 0.0) -> void:
	if not tint in garments:
		var mat := ShaderMaterial.new()
		mat.shader = Textile
		mat.set_shader_parameter("tint",tint)
		mat.set_shader_parameter("fibers",FinishNoise.volume())
		garments[tint] = mat
	var item := place(n, Shell.loft(rows,wrinkle,phase),Vector3.ZERO,tint)
	item.material_override = garments[tint]


func build_suit(host: bool, wear_pack: bool = true) -> void:
	stripe = Color("c8542d") if host else Color("158b8a")
	side = -1.0 if host else 1.0
	layer = 2 if host else 4
	if wear_pack: pack()
	torso()
	head()
	for dir: float in [-1,1]:
		limbs(dir)
	add_child(rig)
	cloth = Pressure.fit(rig,stripe,FinishNoise.volume())
	instance_fittings(self, arms + elbows + gloves + legs + knees + boots + [helmet])
	# Each visor camera sees only the other astronaut's physical geometry,
	# never another viewport texture, the sky, HUD, hull or its own glass.
	for instance: Node in find_children("*","VisualInstance3D",true,false):
		instance.layers = layer if instance != visor else 1


func pack() -> void:
	var box := pivot(self,Vector3(0,0.139,-0.252),PI)
	plate(box,Vector3.ZERO,Vector3(0.371,0.591,0.212),RUBBER,0.041)
	plate(box,Vector3(0,0.016,0.066),Vector3(0.385,0.569,0.177),FABRIC,0.047)
	plate(box,Vector3(0,-0.022,0.165),Vector3(0.308,0.395,0.046),FOLD,0.024)
	plate(box,Vector3(0,0.213,0.153),Vector3(0.31,0.079,0.022),CARBON)
	stencil(box,Vector3(0,0.211,0.166),"TW  /  %02d" % (1 if side < 0 else 2),0.034,CERAMIC)
	for i in range(7):
		block(box,Vector3(0.002,0.119-i*0.018,0.189),Vector3(0.225,0.009,0.008),STEEL)
	plate(box,Vector3(0,-0.101,0.189),Vector3(0.247,0.106,0.019),FABRIC)
	block(box,Vector3(0,-0.103,0.199),Vector3(0.244,0.022,0.004),stripe)
	for d: float in [-1,1]:
		var bottle := pivot(box,Vector3(d*0.193,-0.024,0.043))
		turn(bottle,[0,0.257, 0.04,0.249, 0.055,0.22, 0.056,-0.209, 0.04,-0.24, 0,-0.246],ALLOY,0,24)
		belt(bottle,0,0.252,0.057,FABRIC)
		belt(bottle,0.084,0.034,0.058,stripe)
		for y: float in [-0.154,0.154]:
			ring(bottle,y,0.041,0.062,STEEL)
			var port := pivot(bottle,Vector3(d*0.064,y,0.01))
			plate(port,Vector3.ZERO,Vector3(0.092,0.091,0.108),CARBON,0.025)
			strut(port,Vector3(0,0,0.05),Vector3(0,0,0.075),0.031,INCONEL)
			strut(port,Vector3(0,0,0.072),Vector3(0,0,0.078),0.022,SHADOW)
			var flame_tip := cylinder(port,-0.138,0.275,0.023,0.0,Color("9de8ff"),true,12)
			flame_tip.visible = false
			thrusters.append(flame_tip)
	strut(box,Vector3(0.15,0.245,0),Vector3(0.15,0.502,0),0.009,STEEL)
	oval(box,Vector3(0.15,0.505,0),Vector3.ONE*0.014,HONEY,true)
	plate(self,EYE+Vector3.BACK*0.048,Vector3(0.085,0.067,0.081),STEEL)
	strut(self,EYE+Vector3.LEFT*0.037,EYE+Vector3.RIGHT*0.037,0.02,BRASS)


func torso() -> void:
	ring(self,-0.091,0.059,0.214,RUBBER).scale.z = 0.829
	plate(self,Vector3(0,-0.091,0.181),Vector3(0.106,0.068,0.035),STEEL)
	plate(self,Vector3(0,-0.091,0.199),Vector3(0.069,0.043,0.013),INCONEL)
	# A waist keeper supports the steel neck behind the rubber grip.
	var seat := BELT-HOLDER.z*0.078
	strut(self,Vector3(-0.182,-0.09,-0.071),seat+Vector3.RIGHT*0.023,0.019,RUBBER)
	plate(self,seat+Vector3.RIGHT*0.026,Vector3(0.05,0.075,0.036),STEEL,0.012)
	for d: int in [-1,1]:
		plate(self,seat+Vector3.UP*(0.036*d),Vector3(0.052,0.015,0.028),INCONEL,0.006)
	for spec: Array in [[0.38,0.175,FOLD],[0.408,0.178,RUBBER],[0.423,0.177,ALLOY],[0.438,0.173,DARK]]:
		ring(self,spec[0],0.022,spec[1],spec[2])
	fasteners(self,24,0.409,0.177,0.016,ALLOY,true)
	var control := pivot(self,Vector3(0,0.229,0.184))
	control.rotation.x = -0.14
	plate(control,Vector3.ZERO,Vector3(0.262,0.175,0.067),RUBBER,0.025)
	plate(control,Vector3(0,0,0.033),Vector3(0.245,0.159,0.035),ALLOY)
	plate(control,Vector3(-0.027,0.017,0.055),Vector3(0.138,0.067,0.019),DARK,0.01)
	readout = stencil(control,Vector3(-0.025,0.016,0.065),"HOLD",0.021,MINT)
	readout.shaded = false
	for x: float in [-0.084,-0.043,-0.002,0.039,0.08]:
		strut(control,Vector3(x,-0.042,0.051),Vector3(x,-0.042,0.074),0.012,STEEL,8)
		oval(control,Vector3(x,-0.042,0.075),Vector3.ONE*0.01,HONEY if x < -0.07 else FOLD)
	for i in range(3):
		oval(control,Vector3(0.078,0.043-i*0.024,0.061),Vector3(0.013,0.008,0.009),MINT if i == 0 else DARK,i == 0)
	for d: float in [-1,1]:
		strut(self,Vector3(0.086*d,0.375,0.116),Vector3(0.163*d,0.276,0.132),0.019,FOLD)
		var patch := pivot(self,Vector3(0.163*d,0.17,0.123),d*0.62)
		plate(patch,Vector3.ZERO,Vector3(0.063,0.075,0.014),RUBBER,0.008)
		stencil(patch,Vector3(0,0,0.0085),"1" if side < 0 else "2",0.041,WHITE)
		var a := Vector3(d*0.099,0.076,0.162)
		strut(self,a-Vector3.BACK*0.038,a+Vector3.BACK*0.033,0.039,STEEL)
		strut(self,a+Vector3.BACK*0.033,a+Vector3.BACK*0.05,0.031,BRASS,8)
		a += Vector3.BACK*0.049
		for j in range(24):
			var t := (j+1.0)/24.0
			var b := Vector3(d*(0.099+0.145*sin(t*PI*0.86)+t*0.04),0.076-0.142*sin(t*PI),0.211-0.441*t+sin(t*TAU)*0.047)
			strut(self,a,b,0.014 if j%2 else 0.015,FOLD if j%2 else RUBBER,9)
			a = b


func head() -> void:
	helmet = pivot(self,Vector3(0,Size.HELMET,0.006))
	oval(helmet,Vector3(0,0.011,-0.01),Vector3(0.201,0.211,0.211),CERAMIC)
	oval(helmet,Vector3(0,-0.013,0.059),Vector3(0.199,0.171,0.184),STEEL)
	oval(helmet,Vector3(0,-0.013,0.074),Vector3(0.196,0.166,0.187),RUBBER)
	oval(helmet,Vector3(0,-0.013,0.084),Vector3(0.187,0.156,0.188),BRASS if side < 0 else STEEL)
	visor = oval(helmet,Vector3(0,-0.013,0.089),Vector3(0.189,0.158,0.19),RUBBER)
	visor_material.shader = Visor
	visor_material.set_shader_parameter("vapor",FinishNoise.volume())
	visor_material.set_shader_parameter("tint", Color("f5aa46") if side < 0 else Color("80d5d4"))
	visor.material_override = visor_material
	for d: float in [-1,1]:
		var ear := pivot(helmet,Vector3(d*0.184,0.006,-0.008),d*PI/2)
		strut(ear,Vector3(0,0,-0.031),Vector3(0,0,0.022),0.073,STEEL,28)
		strut(ear,Vector3(0,0,0.018),Vector3(0,0,0.035),0.057,CERAMIC,28)
		strut(ear,Vector3(0,0,0.031),Vector3(0,0,0.04),0.021,INCONEL,12)
		var lamp := pivot(helmet,Vector3(d*0.137,0.134,0.098),d*0.35)
		plate(lamp,Vector3.ZERO,Vector3(0.068,0.057,0.097),CARBON,0.014)
		for i in [-1,1]:
			strut(lamp,Vector3(0.014*i,0,0.045),Vector3(0.014*i,0,0.057),0.012,SILVER)
			oval(lamp,Vector3(0.014*i,0,0.058),Vector3.ONE*0.009,WHITE,true)
		var ridge := pivot(helmet,Vector3(0.073*d,0.201,0.001))
		ridge.rotation.z = -d*0.36
		plate(ridge,Vector3.ZERO,Vector3(0.034,0.017,0.116),FOLD,0.006)
	var shield := pivot(helmet,Vector3(0,0.162,0.115))
	shield.rotation.x = -0.65
	plate(shield,Vector3.ZERO,Vector3(0.211,0.055,0.029),CERAMIC,0.021,0.93)
	block(shield,Vector3(0,-0.005,0.014),Vector3(0.183,0.01,0.005),stripe)


func limbs(d: float) -> void:
	var shoulder := pivot(self,Pressure.bind_frame(true,d).origin)
	arms.append(shoulder)
	var insignia := pivot(shoulder,Vector3(d*0.071,-0.059,0.075),d*0.76)
	plate(insignia,Vector3.ZERO,Vector3(0.081,0.071,0.008),CARBON,0.018)
	plate(insignia,Vector3(0,0,0.006),Vector3(0.063,0.053,0.007),Color("274762"),0.018)
	oval(insignia,Vector3(-0.006,0.002,0.011),Vector3(0.018,0.018,0.003),SKY_PATCH)
	strut(insignia,Vector3(-0.032,-0.016,0.015),Vector3(0.033,0.017,0.016),0.005,HONEY)
	var elbow := pivot(shoulder,Vector3.DOWN*UPPER)
	elbows.append(elbow)
	var patch := pivot(elbow,Vector3(0.048*d,-0.141,0.063),d*0.62)
	plate(patch,Vector3.ZERO,Vector3(0.079,0.104,0.013),FOLD)
	plate(patch,Vector3(0,0.005,0.008),Vector3(0.071,0.090,0.007),CERAMIC)
	for i in range(3):
		block(patch,Vector3(0,0.025-i*0.021,0.012),Vector3(0.056,0.006,0.003),STEEL)
	for spec: Array in [[0.233,0.018,0.076,STEEL],[0.253,0.023,0.077,RUBBER],[0.274,0.018,0.072,ALLOY],[0.292,0.021,0.067,stripe]]:
		ring(elbow,-spec[0],spec[1],spec[2],spec[3])
	var hand := pivot(elbow,Vector3.DOWN*FOREARM)
	# A dark, flexible wrist seal closes the exposed face of the hard ring
	# when the wearer bends the wrist for the panel or a knuckle tap.
	turn(elbow,[0.064,-0.295,0.064,-0.301,0.061,-0.305,0.058,-0.317,0.052,-0.324,0.045,-0.329,0,-0.331],RUBBER,0,32)
	gloves.append(hand)
	glove(hand,d)
	var hip := pivot(self,Pressure.bind_frame(false,d).origin)
	legs.append(hip)
	var pouch := pivot(hip,Vector3(d*0.091,-0.183,0.075),d*0.98)
	plate(pouch,Vector3.ZERO,Vector3(0.13,0.157,0.042),FOLD,0.027)
	plate(pouch,Vector3(0,0.03,0.025),Vector3(0.124,0.074,0.013),FABRIC,0.018,0.93)
	block(pouch,Vector3(0,0.005,0.035),Vector3(0.041,0.032,0.006),STEEL)
	var knee := pivot(hip,Vector3.DOWN*Pressure.LEG)
	knees.append(knee)
	ring(knee,-0.334,0.036,0.096,STEEL).scale.z = 1.14
	ring(knee,-0.353,0.022,0.097,RUBBER).scale.z = 1.14
	var boot := pivot(knee,Vector3(0,-Size.SHIN,0),d*0.09)
	boots.append(boot)
	boot.rotation.x = 0.17
	garment(boot,[0.046,0.083,0.094,0,-0.016,0.093,0.125,0.016,-0.055,0.10,0.158,0.052,
		-0.092,0.104,0.175,0.069,-0.134,0.101,0.172,0.07],FOLD,0.40)
	plate(boot,Vector3(0,-0.093,0.197),Vector3(0.145,0.084,0.095),RUBBER,0.037,0.85)
	plate(boot,Vector3(0,-0.133,0.068),Vector3(0.2,0.34,0.043),RUBBER,0.056,0.95).rotation.x = PI/2.0
	for i in range(8):
		block(boot,Vector3(0,-0.154,-0.057+i*0.04),Vector3(0.148,0.013,0.019),STEEL)


const SKY_PATCH := Color("78bcdd")


func glove(hand: Node3D, d: float) -> void:
	var shell := place(hand, Glove.new().mesh_for(d), Vector3.ZERO, FABRIC)
	var coating_mat := ShaderMaterial.new()
	coating_mat.shader = Grip
	coating_mat.set_shader_parameter("fibers",FinishNoise.volume())
	coating_mat.set_shader_parameter("trim",stripe)
	shell.material_override = coating_mat
	shells.append(shell)


func work_light(energy: float) -> void:
	# A single soft beam from the two visor lamps. Exclude the suit
	# itself so the visor rim and backpack cannot cast onto the task.
	if not headlight and energy>0:
		headlight = SpotLight3D.new()
		helmet.add_child(headlight)
		headlight.position = Vector3(0,0.134,0.237)
		headlight.rotation = Vector3(-0.19,PI,0)
		headlight.light_cull_mask = 7 & ~layer
		headlight.light_color = Color("e2f1ff")
		headlight.spot_range = 4.5
		headlight.spot_attenuation = 0.62
		headlight.spot_angle = 43.0
		headlight.spot_angle_attenuation = 0.83
	if headlight: headlight.light_energy = energy


func flex_hand(i: int, working: bool, bump: float, dt: float, snap: bool) -> void:
	var shell := shells[i]
	var factor := 1.0 if snap else 1.0-exp(-dt*13.0)
	var fist := smoothstep(0.01,0.58,bump)
	var grip := (1.0-fist) if working else 0.0
	var relaxed := 1.0-fist-grip
	shell.set_blend_shape_value(0,lerpf(shell.get_blend_shape_value(0),relaxed,factor))
	shell.set_blend_shape_value(1,lerpf(shell.get_blend_shape_value(1),grip,factor))
	shell.set_blend_shape_value(2,lerpf(shell.get_blend_shape_value(2),fist,factor))


static func elbow_offset(to_wrist: Vector3, pole: Vector3) -> Vector3:
	var axis := to_wrist.normalized()
	var reach_m := clampf(to_wrist.length(),0.065,UPPER+FOREARM-0.00001)
	var along := (UPPER*UPPER-FOREARM*FOREARM+reach_m*reach_m)/(2.0*reach_m)
	var fold := pole.slide(axis)
	if fold.length_squared()<0.0001: fold = Vector3.RIGHT.slide(axis)
	return axis*along+fold.normalized()*sqrt(maxf(0.0,UPPER*UPPER-along*along))


static func around_handle(offset: Vector3, across: Vector3, pole: Vector3) -> Basis:
	# The shaft crosses the palm along X. Rotate the grip around that
	# shaft toward the incoming forearm, leaving the wrist nearly straight.
	var forward := offset.slide(across)
	if forward.length_squared()<0.0001: forward = -pole.slide(across)
	if forward.length_squared()<0.0001: forward = Vector3.RIGHT.slide(across)
	forward = forward.normalized()
	var grip := Basis(across,-forward,forward.cross(across))
	for pass_index in range(3):
		var wrist := offset-grip*Glove.HANDLE
		var approach := (offset-elbow_offset(wrist,pole)).slide(across)
		if approach.length_squared()<0.0001: break
		forward = forward.lerp(approach.normalized(),0.64).normalized()
		grip = Basis(across,-forward,forward.cross(across))
	return grip


func pose(suit: Dictionary, body_height: float, seconds: float, point: Vector3,
		partner: Vector3, working: bool, celebration: float, dt: float, w: Dictionary={}) -> void:
	readout.text = suit.mode.to_upper()
	readout.modulate = HONEY if suit.mode == "rescue" else MINT
	var destination := Walk.position(suit)+Vector3.UP*(body_height*0.5-Walk.HATCH)
	var coupled: bool = suit.get("coupled",false)
	var blend := 1.0 if coupled else 1.0-exp(-dt*22.0)
	var first := not initialized or position.distance_to(destination) > 0.8
	position = destination if first else position.lerp(destination,blend)
	initialized = true
	var v := Walk.velocity(suit)
	# Work from the outside shoulder of the selected station. Seat colour
	# stays with the wearer, even when the crew switch jobs.
	var facing := side if suit.get("station","meet")=="meet" else (-1.0 if suit.station=="desk" else 1.0)
	var drift := sin(seconds*1.14+facing)
	var desk: bool = suit.get("station","meet")=="desk"
	var bolt: bool = suit.get("station","") in ["bolt","beam_bolt","install"]
	var probe: bool = w.get("kind")=="probe"
	var tech: bool = (suit.get("station","meet")=="site" or bolt or probe) and not w.is_empty()
	var rear: bool = tech and w.kind=="kite"
	var station := Basis(Vector3.UP,PI if rear else 0.0)
	if probe: station = Basis(w.socket)
	if tech and (not gear or gear.kind!=w.kind):
		if gear: gear.free()
		gear = Tool.new()
		add_child(gear)
		gear.tool(w.kind)
		engaging = 0.0
		carrying = 0.0
		for item: Node in gear.find_children("*","VisualInstance3D",true,false):
			item.layers = layer
	var equipped: bool = tech and working and not w.packed and (suit.ready or suit.mode=="panel" or w.surveyed or suit.mode=="drift")
	var fitted: bool = equipped and suit.ready and w.fitted
	# A solo repair changes the assigned station as soon as the tool
	# comes free. Withdraw from the last socket, never from the newly
	# assigned control stick several metres away.
	if fitted:
		socket = Transform3D(station,point)
		if not rear and not bolt and not probe: socket.basis *= Basis(Vector3.BACK,Work.crank(w))
	if bolt and gear: gear.spindle.rotation.z = -TAU*2.0*w.turns
	if gear: gear.visible = tech or carrying>0.0
	var lifting_now: bool = suit.get("load_kg",0.0)>0
	lifting = float(lifting_now) if first else move_toward(lifting,float(lifting_now),dt*4.9)
	if first:
		engaging = 1.0 if fitted else 0.0
		carrying = 1.0 if equipped else 0.0
	else:
		if not fitted: engaging = move_toward(engaging,0.0,dt*2.7)
		if engaging==0.0:
			carrying = move_toward(carrying,1.0 if equipped else 0.0,dt*1.82)
		if fitted and carrying>=1.0: engaging = move_toward(engaging,1.0,dt*2.7)
	var reach: bool = (desk and suit.ready and working) or fitted
	var bump := smoothstep(0.16,0.98,celebration)*(1.0-smoothstep(1.12,1.87,celebration))
	# Use the two shoulders facing the camera, on the clear side of the
	# life-support consoles. Only offer the tap across a reachable gap.
	var gap := partner-position
	var paired := celebration >= 0.0 and absf(gap.x*side+1.26) < 0.125 and absf(gap.y)<0.12 and absf(gap.z)<0.09
	if not paired:
		bump = 0.0
	var stance := 1.0-smoothstep(1.17,2.1,celebration) if paired else 0.0
	var orient := Basis(Walk.attitude(suit))
	var lean := Vector3(-0.109-v.z*0.07,-facing*0.82*stance,facing*0.063+0.034*drift-v.x*0.074)
	var target := orient if lifting_now else orient*Basis.from_euler(lean)
	basis = target if first or coupled else basis.slerp(target,1.0-exp(-dt*15.0)).orthonormalized()
	var amount := smoothstep(0,1,engaging)
	# First reach down to the keeper. From pickup until release the
	# tool and glove share one moving handle, including during stowage.
	var pickup := smoothstep(TAKE,1,carrying)
	var frame := (basis*HOLDER.slerp(CARRY,pickup)).slerp(socket.basis,amount).orthonormalized()
	for i in range(2):
		var d := -1.0 if i == 0 else 1.0
		var inside := d == -facing
		var up := Basis.from_euler(Vector3(-0.37-0.18*d*drift,0.0,d*(0.39+drift*0.083)))
		var fore := Basis.from_euler(Vector3(-0.96-d*0.13,0.0,-0.29*d))
		if not inside and reach:
			up = Basis.from_euler(Vector3(0.13+0.07*drift,0.0,d*0.49))
			fore = Basis.from_euler(Vector3(-0.69,0.0,-0.22*d))
		# +Z is the grip, so roll the forearms toward the midline.
		# A touch of pronation brings the thumbs in over the index fingers.
		var hand := Basis.from_euler(Vector3(-0.12,-d*(1.91+0.06*drift),0.0))
		var weight := 0.0
		var wrist := Vector3.ZERO
		var palm := Basis.IDENTITY
		var holding := i==0 and carrying>0.0
		var at_stick := i==1 and desk and reach
		var pole := Vector3(0,-1,0.46)
		if lifting>0.0:
			# One transform drives both handles and the carried part. Keep
			# the elbows outside the chest unit at every RCS attitude.
			var touch := Frame.Yard.HOLD+Vector3(d*Frame.HANDLE_X,0,-Frame.HANDLE_Z)
			var lift := grasp(i,touch,Vector3.UP*d,Vector3(d*0.5,-1.0,0.1))
			var amount_held := smoothstep(0,1,lifting)
			up = up.slerp(lift[0],amount_held)
			fore = fore.slerp(lift[1],amount_held)
			hand = hand.slerp(lift[2],amount_held)
		elif holding or at_stick:
			# Keep the instrument outside the chest console through the
			# whole motion. The shoulder starts on its anatomical socket.
			var touch := point
			if holding:
				var path := BELT.lerp(Vector3(-0.45,0.028,0.39),pickup)
				path.x -= 0.106*sin(PI*pickup)
				touch = (position+basis*path).lerp(socket*gear.grip,amount)
				var outside := Vector3(-0.95,-0.28,-0.24).lerp(Vector3(-0.66,-0.92,0.3),pickup)
				pole = (basis*outside).lerp(Vector3.DOWN-socket.basis.z*0.04,amount)
			var radial := frame.z if holding else Basis.from_euler(Vector3(-w.get("drive_y",0.0)*0.44,w.get("drive_x",0.0)*0.44,0)).y
			palm = around_handle(touch-(position+basis*arms[i].position),d*radial.normalized(),pole)
			wrist = touch-palm*Glove.HANDLE
			weight = smoothstep(0,TAKE,carrying) if holding else 1.0
		elif not inside and bump > 0:
			# Approach on the line between the two suits at chest height.
			# The whole forearm carries the knuckles into contact.
			var axis := (partner-position).normalized()
			var radial := Vector3(0,1.0,0.17).slide(axis).normalized()
			if radial.length_squared() > 0.98:
				palm = Basis(d*radial,-axis,(d*radial).cross(-axis))
				var meeting := (partner+position)*0.5 + Vector3(0,0.17,0.367)
				wrist = meeting-palm*KNUCKLE
				weight = bump
		if weight > 0:
			var start := position+basis*arms[i].position
			var axis := (wrist-start).normalized()
			var reach_m := clampf(wrist.distance_to(start),0.065,UPPER+FOREARM-0.00001)
			if bump > 0.0 and not reach and palm.y.slide(axis).length() > 0.01:
				pole = palm.y
			var bend := elbow_offset(wrist-start,pole)
			var upper_aim := Basis(Quaternion(Vector3.DOWN,basis.inverse()*bend.normalized()))
			var fore_aim := Basis(Quaternion(Vector3.DOWN,basis.inverse()*(axis*reach_m-bend).normalized()))
			up = up.slerp(upper_aim,weight)
			fore = fore.slerp(upper_aim.inverse()*fore_aim,weight)
			hand = hand.slerp(fore_aim.inverse()*basis.inverse()*palm,weight)
		var quick := 1.0 if first or (not inside and bump >= 0.98) or holding or lifting>0 else blend
		flex_hand(i, lifting>0.45 or at_stick or (holding and carrying>0.21), bump if not inside else 0.0, dt, first or (quick == 1.0 and not holding and lifting==0))
		arms[i].basis = arms[i].basis.slerp(up,quick).orthonormalized()
		elbows[i].basis = elbows[i].basis.slerp(fore,quick).orthonormalized()
		gloves[i].basis = gloves[i].basis.slerp(hand,quick).orthonormalized()
		legs[i].rotation = Vector3(-0.23 + d*(side*0.23 + drift*0.12),-d*0.1,d*0.14)
		knees[i].rotation.x = 0.55+d*(0.13*drift-side*0.186)
		Pressure.drive(rig,true,d,arms[i],elbows[i])
		Pressure.drive(rig,false,d,legs[i],knees[i])
	var gaze := Vector3(0.081+0.059*drift-0.07*bump,-facing*0.09*stance,side*0.049)
	var focus := basis.transposed()*(point-position)
	if gear:
		var grip_at := to_local(gloves[0].to_global(Glove.HANDLE)) if carrying>=TAKE else BELT
		gear.basis = basis.inverse()*frame
		if engaging>=1.0: grip_at = basis.inverse()*(socket*gear.grip-position)
		gear.position = grip_at-gear.basis*gear.grip
		if engaging>0.0:
			# Keep following the old joint when solo guidance switches to
			# the other station halfway through lifting the socket clear.
			focus = grip_at.lerp(basis.transposed()*(socket.origin-position),0.64*amount)
	if (suit.ready and (desk or tech or suit.get("station")=="rig")) or engaging>0.0 or lifting>0:
		if lifting>0: focus = Frame.Yard.HOLD
		# +Z is the centre of the visor. Follow the actual work, with
		# limited travel at the collar and time to turn between targets.
		var ray := focus-helmet.position
		gaze.x = clampf(atan2(-ray.y,Vector2(ray.x,ray.z).length()),-0.30,0.63)
		gaze.y = clampf(atan2(ray.x,ray.z),-1.10,1.10)
		gaze.z *= 0.54
	var response := helmet.rotation.lerp(gaze,1.0-exp(-dt*10.0))
	helmet.rotation = gaze if first else helmet.rotation.move_toward(response,dt*2.7)
	var thrust := Vector3(suit.ax,suit.ay,suit.az)
	var torque := Vector3(suit.jet_x,suit.jet_y,suit.jet_z)
	for jet: Node3D in thrusters:
		var offset := to_local(jet.get_parent_node_3d().global_position)
		var impulse := basis.inverse()*thrust+torque.cross(offset)*3.2
		jet.visible = impulse.length() > 0.08 and sin(seconds*32) > -0.62
		if jet.visible:
			var direction := jet.get_parent_node_3d().global_basis.inverse()*global_basis*impulse.normalized()
			jet.position = -direction*0.136
			jet.basis = Basis(Quaternion(Vector3.UP,direction))


# Return local shoulder, elbow and wrist rotations for this shaft.
# The same solution seats the fingers on portable tools and rover grips.
func grasp(i: int, grip: Vector3, shaft: Vector3, pole: Vector3) -> Array[Basis]:
	var offset := grip-arms[i].position
	var hand := around_handle(offset,shaft,pole)
	var wrist := offset-hand*Glove.HANDLE
	var bend := elbow_offset(wrist,pole)
	var arm := Basis(Quaternion(Vector3.DOWN,bend.normalized()))
	var fore := Basis(Quaternion(Vector3.DOWN,(wrist-bend).normalized()))
	return [arm,arm.inverse()*fore,fore.inverse()*hand]


func hold_controls(grips: Array[Node3D], seat: int, driving: bool) -> void:
	readout.text = "DRIVE" if driving else "SCAN"
	for i in range(2):
		var d := -1.0 if i==0 else 1.0
		var point := global_transform.affine_inverse()*grips[seat*2+i].global_transform
		# The index end of each grip points up. Both thumbs wrap inwards.
		var pose := grasp(i,point.origin,point.basis.y.normalized()*d,Vector3(d*0.24,-1,-0.04))
		arms[i].basis = pose[0]
		elbows[i].basis = pose[1]
		gloves[i].basis = pose[2]
		Pressure.drive(rig,true,d,arms[i],elbows[i])


static func relaxed_palm(d: float) -> Basis:
	# Glove +Z is the palm and the mirrored thumb is on the d*X edge.
	return Basis(Vector3.UP,-d*GLOVE_TWIST)*Basis(Vector3.RIGHT,0.055)


func ground_pose(seated: bool, driving: bool=false, steer: float=0.0, gaze: float=0.0) -> void:
	# The same skeleton, gloves and boots as EVA. Thighs rotate at the hip,
	# shins fold back and soles stay flat on the floor or pedals.
	readout.text = "DRIVE" if driving else ("SEAT" if seated else "OK")
	helmet.rotation = Vector3(0.075 if seated else 0.0,gaze,0.0)
	for i in range(2):
		var d := -1.0 if i==0 else 1.0
		legs[i].rotation = Vector3(-1.309 if seated else 0.0,0,0.0 if seated else d*0.038)
		knees[i].rotation.x = 1.309 if seated else 0.0
		boots[i].rotation = Vector3(0,d*0.025,0)
		var upper := -0.32 if seated else -0.024
		if driving: upper = -0.55+steer*d*0.12
		arms[i].rotation = Vector3(upper,0,d*(0.084 if seated else 0.205))
		if seated:
			elbows[i].rotation = Vector3(-1.02,-d*0.23,0)
			gloves[i].rotation = Vector3(0.14,d*0.08,-d*0.059)
		else:
			elbows[i].basis = Basis(Vector3.RIGHT,-0.148)*Basis(Vector3.UP,-d*SLEEVE_TWIST)
			gloves[i].basis = relaxed_palm(d)
		flex_hand(i,driving,0.0,0.0,true)
		Pressure.drive(rig,true,d,arms[i],elbows[i])
		Pressure.drive(rig,false,d,legs[i],knees[i])


func enable_probe(other_layer: int) -> void:
	reflection = SubViewport.new()
	reflection.size = Vector2i.ONE*PROBE_SIZE
	reflection.transparent_bg = true
	reflection.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	reflection.msaa_3d = Viewport.MSAA_2X
	add_child(reflection)
	lens = Camera3D.new()
	lens.cull_mask = other_layer
	lens.environment = Environment.new()
	lens.environment.background_mode = Environment.BG_COLOR
	lens.environment.background_color = Color(0,0,0,0)
	lens.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color = Color("bed0ec")
	lens.environment.ambient_light_energy = 0.60
	lens.near = 0.04
	lens.far = 35.0
	reflection.add_child(lens)
	lens.current = true
	visor_material.set_shader_parameter("crewmate",reflection.get_texture())


func update_visor(other: Node3D, light: float) -> void:
	visor_material.set_shader_parameter("daylight",light)
	var can_reflect := visible and is_instance_valid(other) and other.visible and position.distance_to(other.position) < 14.0
	if can_reflect and not reflection:
		enable_probe(4 if layer == 2 else 2)
	if can_reflect != reflective:
		reflective = can_reflect
		visor_material.set_shader_parameter("companion",can_reflect)
		reflection.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE if can_reflect else SubViewport.UPDATE_DISABLED
	if not can_reflect:
		return
	var origin := visor.global_position
	var ray := other.global_position-origin
	var up := global_basis.y if absf(ray.normalized().dot(global_basis.y)) < 0.96 else global_basis.x
	lens.global_transform = Transform3D(Basis.looking_at(ray.normalized(),up),origin)
	lens.fov = clampf(2.0*rad_to_deg(atan2(1.38,ray.length())),18.0,122.0)
	visor_material.set_shader_parameter("to_lens",lens.global_basis.transposed())
	visor_material.set_shader_parameter("focal",0.5/tan(deg_to_rad(lens.fov)*0.5))
