# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Two docking faces, twin descent engines and a two-seat cabin.
## The foot contact plane is FEET metres below the vehicle origin.
const Exhaust := preload("res://game/world/exhaust.gd")
const Freight := preload("res://game/world/freight.gd")
const Cargo := preload("res://game/model/cargo.gd")
const Rendezvous := preload("res://game/model/rendezvous.gd")
const FEET := Size.FEET
const ENGINE_X := 0.873
const BELL_Y := -1.726
var legs: Array[Node3D] = []
var plumes: Array[Exhaust] = []
var wisps: Array[MeshInstance3D] = []
var sample_drill: Node3D
var sample_lamp: MeshInstance3D
var rack: Node3D
var berths: Array[Node3D] = []
var inventory := []
var ring_slide: Node3D
var dogs: Array[Node3D] = []


func build(load: String="empty", manifest: Dictionary={}) -> void:
	# The descent pallet, crew cabin and docking interface have separate
	# datums. Only the pressure barrel encloses the measured seats.
	var pallet := pivot(self)
	pallet.scale = Vector3.ONE*Size.DECK
	var deck := turn(pallet,[0.312,-0.082, 0.828,-0.088, 0.904,-0.173,
		0.902,-0.651, 0.791,-0.77, 0.282,-0.791,0.28,-0.095],BRASS,0,8)
	insulate(deck)
	belt(pallet,-0.116,0.071,0.856,CARBON)
	ring(pallet,-0.749,0.047,0.786,STEEL)
	drive_section()
	var r := Size.LARK_RADIUS
	turn(self,[0,Size.LARK_TOP, 0.41,Size.LARK_TOP, 0.93,1.89, r-0.017,1.771, r,1.61,
		r,0.096,r-0.03,Size.LARK_FLOOR,0,-0.151],CERAMIC,1,24)
	belt(self,0.037,0.129,r+0.009,STEEL)
	belt(self,0.154,0.071,r+0.007,OXIDE)
	belt(self,1.722,0.045,r-0.003,ALLOY)
	belt(self,1.856,0.026,1.035,CARBON)
	ring_slide = pivot(self,Vector3.UP*(Size.PORT-0.02))
	belt(self,Size.PORT-0.111,0.158,0.302,INCONEL)
	port(ring_slide,Vector3.ZERO)
	instance_fittings(ring_slide)
	for i in range(6):
		var bracket := pivot(self,Vector3(0,Size.PORT-0.087,0),(i+0.5)*TAU/6.0)
		var dog := pivot(bracket,Vector3(0,0,0.393))
		dogs.append(dog)
		strut(bracket,Vector3(0,-0.052,0.32),dog.position,0.024,STEEL)
		block(dog,Vector3(0,0.061,0),Vector3(0.072,0.154,0.035),STEEL)
		block(dog,Vector3(0,0.132,-0.024),Vector3(0.073,0.033,0.073),HONEY)
	collar(0.0,0.0)
	for d: float in [-1,1]:
		var cabin := pivot(self,Vector3.ZERO,d*0.386)
		var frame := pivot(cabin,Vector3(0,1.271,r-0.022))
		frame.rotation.x = -0.025
		plate(frame,Vector3.ZERO,Vector3(0.472,0.457,0.112),STEEL,0.072,0.79)
		plate(frame,Vector3(0,0,0.064),Vector3(0.409,0.396,0.031),ALLOY,0.054,0.79)
		plate(frame,Vector3(0,0,0.087),Vector3(0.367,0.348,0.036),SHADOW,0.048,0.79)
		port_glass.shader = PortGlass
		var glass := plate(frame,Vector3(0,0,0.11),Vector3(0.313,0.307,0.014),GLASS,0.039,0.79)
		glass.material_override = port_glass
		for i in range(3):
			strut(frame,Vector3(0.201*d,0.12-i*0.117,0.038),Vector3(0.201*d,0.12-i*0.117,0.075),0.012,INCONEL,6)
		var cylinder_mount := pivot(self,Vector3((r+0.14)*d,0.638,-0.27))
		turn(cylinder_mount,[0,0.429,0.104,0.402,0.173,0.334,0.189,0.238,0.19,-0.201,
			0.172,-0.264,0.074,-0.323,0,-0.334],ALLOY,0,24)
		for cap: float in [-0.152,0.19]:
			belt(cylinder_mount,cap,0.048,0.2,STEEL)
		plate(self,Vector3(d*0.88,0.45,0.817),Vector3(0.221,0.18,0.163),CARBON,0.047)
		light_capsule(self,Vector3(d*0.887,0.45,0.901),0.043,WHITE)
		var bank := pivot(self,Vector3(d*(r+0.041),1.38,-0.11),d*PI/2)
		plate(bank,Vector3.ZERO,Vector3(0.278,0.134,0.242),STEEL)
		for j in [-1,1]:
			var nozzle := pivot(bank,Vector3(j*0.077,0,0.102))
			nozzle.rotation.x = -PI/2.0
			turn(nozzle,[0.026,0,0.059,-0.117,0.047,-0.12,0,-0.03],DARK,3,16)
		for angle: float in [1.01,PI-1.01]:
			var quad := pivot(self,Vector3.ZERO,angle*d)
			plate(quad,Vector3(0,1.129,r+0.024),Vector3(0.201,0.205,0.163),STEEL,0.038)
			for tilt: float in [-PI/2,0,PI]:
				var motor := pivot(quad,Vector3(0,1.129,r+0.126))
				motor.rotation.x = tilt
				turn(motor,[0.031,0.006,0.029,-0.053,0.054,-0.17,0.047,-0.17,0.019,-0.05,0,-0.047],INCONEL,3,12)
				var jet := cylinder(motor,-0.432,0.53,0.048,0.004,Color("98d6fd"),true,10)
				jet.visible = false
				wisps.append(jet)
	var hatch := pivot(self,Vector3(0,0.886,-r+0.021),PI)
	plate(hatch,Vector3.ZERO,Vector3(1.059,1.39,0.168),STEEL,0.176)
	plate(hatch,Vector3(0,0,0.082),Vector3(0.961,1.288,0.085),CERAMIC,0.163)
	strut(hatch,Vector3(-0.15,0,0.131),Vector3(0.15,0,0.131),0.029,OXIDE)
	stencil(self,Vector3(0,0.748,r+0.002),"LARK   /   LM",0.082,CARBON)
	receive_dish(self,Vector3(-0.753,1.813,-0.531),0.473,0.755)
	strut(self,Vector3(1.12,1.515,-0.27),Vector3(1.176,2.117,-0.28),0.016,SILVER)
	light_capsule(self,Vector3(1.176,2.117,-0.28),0.033,MINT)
	for i in range(4):
		var socket := pivot(pallet,Vector3.ZERO,TAU*(i+0.5)/4.0)
		plate(socket,Vector3(0,-0.343,0.873),Vector3(0.318,0.411,0.194),STEEL,0.053)
		var knee := pivot(socket,Vector3(0,-0.323,0.884))
		legs.append(knee)
		strut(knee,Vector3(-0.18,0,0),Vector3(0.18,0,0),0.082,ALLOY)
		strut(knee,Vector3.ZERO,Vector3(0,-0.823,0.669),0.058,BRASS)
		strut(knee,Vector3(0,-0.64,0.520),Vector3(0,-1.131,0.92),0.043,ALLOY)
		for d: float in [-1,1]:
			strut(knee,Vector3(0.129*d,-0.282,-0.01),Vector3(0,-0.749,0.61),0.023,STEEL)
			strut(knee,Vector3(0.129*d,0,0),Vector3(0.129*d,-0.29,0),0.019,SILVER)
		var foot := pivot(knee,Vector3(0,-1.15,0.93))
		turn(foot,[0,0.072,0.057,0.072,0.113,0.026,0.196,-0.011,0.196,-0.038,0.168,-0.057,
			0,-0.057],ALLOY,0,24)
		belt(foot,-0.028,0.021,0.199,BRASS)
		if i==1:
			# Ladder, standoffs and foot share the leg pivot during extension.
			for d: float in [-1,1]:
				strut(knee,Vector3(0.164*d,0.151,0.071),Vector3(0.164*d,0,0.147),0.016,HONEY)
				strut(knee,Vector3(0.164*d,0,0.147),Vector3(0.164*d,-1.02,0.969),0.015,STEEL)
				for j: int in [0,3,6]:
					strut(knee,Vector3(0,-0.17*j,j*0.137),Vector3(0.164*d,-0.17*j,0.147+j*0.137),0.013,ALLOY)
			for j in range(7):
				strut(knee,Vector3(-0.164,-0.17*j,0.147+j*0.137),Vector3(0.164,-0.17*j,0.147+j*0.137),0.016,SILVER)
	plate(pallet,Vector3(0,-0.572,0.812),Vector3(0.276,0.226,0.17),STEEL,0.03)
	var guide := pivot(pallet,Vector3(0,-0.615,0.80))
	ring(guide,-0.051,0.209,0.124,ALLOY)
	ring(guide,-0.144,0.051,0.135,INCONEL)
	sample_drill = pivot(pallet,Vector3(0,-0.679,0.80))
	ring(sample_drill,0.252,0.54,0.052,SILVER)
	ring(sample_drill,-0.115,0.302,0.093,STEEL)
	ring(sample_drill,-0.265,0.165,0.067,BRASS)
	for j in range(5):
		ring(sample_drill,-0.284+j*0.026,0.009,0.077,INCONEL)
	sample_lamp = block(pallet,Vector3(0,-0.418,0.867),Vector3(0.062,0.087,0.038),MINT,true)
	if not manifest.is_empty():
		build_racks(manifest)
	elif load!="empty":
		rack = pivot(self)
		for d: float in [-1,1]:
			if load!="scout" and d<0: continue
			var mount := pivot(self,Vector3(0,-0.588,0),d*PI/2)
			for k: float in [-1,1]:
				strut(mount,Vector3(k*0.482,-0.294,1.08),Vector3(k*0.482,-0.294,1.56),0.051,ALLOY)
			var pack := Freight.new()
			rack.add_child(pack)
			pack.position = Vector3(d*(1.60 if load=="scout" else Size.RACK_X),Size.RACK_Y,0)
			pack.rotation.y = d*PI/2
			if load=="scout": pack.cassette(d)
			else: pack.build(load)
	instance_fittings(self,legs+wisps+dogs+[ring_slide,sample_drill,sample_lamp,rack])
	sample_lamp.visible = false
	gear(0.0)


func collar(extension: float, locked: float) -> void:
	ring_slide.position.y = Size.PORT-0.02+extension
	for i in range(6):
		dogs[i].rotation.x = lerpf(1.16,-0.11,smoothstep(0.65+i*0.034,0.82+i*0.034,locked))


func drive_section() -> void:
	# The pressure tunnel links the two cabins through the orbiter nose.
	# The engine pair leaves its centre clear, including the bell lips.
	turn(self,[0.42,-0.127,0.427,-1.133,0.544,-1.208,0.532,-1.302,
		0.435,-1.378,0.422,-1.703,0.362,-1.781,0.263,-1.781,0.263,-0.127],ALLOY,1,48)
	belt(self,-1.237,0.057,0.548,CARBON)
	belt(self,-1.627,0.103,0.439,STEEL)
	belt(self,-1.715,0.041,0.431,OXIDE)
	port(self,Vector3.DOWN*(Size.LARK_AFT-0.02),true)
	for z: float in [-1,1]:
		for x: float in [-1,1]:
			strut(self,Vector3(0.526*x,-1.118,0.809*z),Vector3(0.171*x,-1.653,0.365*z),0.041,STEEL)
			strut(self,Vector3(0.29*x,-1.16,0.997*z),Vector3(0.171*x,-1.653,0.365*z),0.021,BRASS)
		var bell := pivot(self,Vector3(ENGINE_X*z,BELL_Y,0))
		bell.name = "EngineLeft" if z<0 else "EngineRight"
		turn(bell,[0.19,0.666,0.194,0.531,0.121,0.443,0.14,0.402,0.299,0.14,
			0.348,0.032,0.351,0.0,0.33,0.0,0.297,0.088,0.102,0.392,0.078,0.453,0.0,0.461],INCONEL,3,48)
		belt(bell,0.522,0.083,0.202,ALLOY)
		belt(bell,0.033,0.042,0.355,STEEL)
		belt(bell,0.427,0.024,0.153,BRASS)
		for i in range(12):
			var rib := pivot(bell,Vector3.ZERO,TAU*i/12.0)
			strut(rib,Vector3(0,0.456,0.112),Vector3(0,0.068,0.334),0.008,ALLOY,6)
		var jet := Exhaust.new()
		bell.add_child(jet)
		jet.visible = false
		jet.scale = Vector3(0.508,0.603,0.508)
		plumes.append(jet)


func build_racks(manifest: Dictionary) -> void:
	rack = pivot(self)
	for i in range(manifest.slots.size()):
		var d := 1.0 if i==0 else -1.0
		var bay := pivot(rack,Vector3(d*Size.RACK_X,Size.RACK_Y,0),d*PI/2)
		berths.append(bay)
		for k: float in [-1,1]:
			strut(bay,Vector3(k*0.484,-0.314,-0.675),Vector3(k*0.484,-0.322,0.368),0.033,STEEL)
			block(bay,Vector3(k*0.634,-0.36,0),Vector3(0.089,0.06,0.834),ALLOY)
			strut(bay,Vector3(k*0.63,-0.345,-0.375),Vector3(k*0.376,0.272,-0.542),0.032,STEEL)
			strut(bay,Vector3(k*0.635,-0.357,0.394),Vector3(k*0.635,-0.263,0.394),0.037,HONEY)
		block(bay,Vector3(0,-0.352,0.38),Vector3(1.43,0.091,0.076),STEEL)
		stencil(bay,Vector3(0,-0.353,0.42),"LARK    /    "+("A" if i==0 else "B"),0.056,WHITE)
		instance_fittings(bay)
	if Cargo.wide(manifest):
		# Two external feed tanks and their bands on the open quadrants.
		for d: float in [-1,1]:
			var bottle := pivot(self,Vector3(d*0.543,-0.522,-1.203))
			bottle.rotation.z = PI*0.5
			var pod := turn(bottle,[0,0.51,0.143,0.45,0.244,0.322,0.249,-0.324,0.143,-0.457,0,-0.517],BRASS,0,24)
			insulate(pod)
			for j: float in [-1,1]:
				belt(bottle,0.252*j,0.058,0.257,STEEL)
				strut(bottle,Vector3(0,0.252*j,0.221),Vector3(0,0.252*j,0.45),0.028,ALLOY)
			belt(bottle,0,0.04,0.258,CARBON)
	stow(Cargo.loaded(manifest))


func stow(loads: Array) -> void:
	if inventory==loads: return
	for i in range(loads.size()):
		if inventory.size()>i and inventory[i]==loads[i]: continue
		var old := berths[i].get_node_or_null("Pallet")
		if old: old.free()
		if loads[i]=="empty": continue
		var pack := Freight.new()
		pack.name = "Pallet"
		berths[i].add_child(pack)
		pack.build(loads[i])
	inventory = loads


func gear(t: float) -> void:
	for joint: Node3D in legs:
		joint.rotation.x = 0.63*(1.0-t)


func coast() -> void:
	collar(0.0,0.0)
	gear(0.0)
	if not berths.is_empty(): stow(["empty","empty"].slice(0,berths.size()))
	elif rack: rack.visible = false
	sample_lamp.visible = false
	for jet: MeshInstance3D in wisps: jet.visible = false
	for plume: Exhaust in plumes: plume.burn(0.0,0.0,1.0)


func motion(s: Dictionary, seconds: float, translation: Vector3=Vector3.ZERO) -> void:
	var l: Dictionary = s.lander
	if "approach" in l:
		var o: Dictionary = l.approach
		collar(Rendezvous.capture_extension(o,s.time),Rendezvous.lock_fraction(s))
		translation = Vector3(-o.translation,o.jet_ahead,o.jet_side)
	elif l.phase=="berth":
		collar(Rendezvous.TRAVEL*smoothstep(0.0,0.74,s.time-l.burn_at),0.0)
	else:
		collar(0.0,0.0)
	if not berths.is_empty(): stow(Cargo.aboard(s))
	elif rack: rack.visible = l.cargo_kg>0
	var slide := smoothstep(0.0,2.0,s.time-l.gear_at)
	gear(slide if l.gear else (1.0-slide if l.gear_at>=0.0 else 0.0))
	var flash := 1.0-smoothstep(0.0,0.82,s.time-l.burn_at) if l.burn_at>=0.0 else 0.0
	for i in range(plumes.size()):
		plumes[i].burn(maxf(s.throttle,flash),seconds+i*3.761,1.0)
	var torque := Vector3(s.rcs.jet_heading,0,s.rcs.jet_pitch)
	for jet: MeshInstance3D in wisps:
		var motor := jet.get_parent() as Node3D
		var socket: Transform3D = motor.get_parent().transform*motor.transform
		var demand := socket.basis.y.dot(translation+torque.cross(socket.origin))
		jet.visible = demand>0.042 and sin(seconds*27.0)>-0.57
		jet.scale.y = clampf(demand,0.24,1.0)
		jet.position.y = -0.162-jet.scale.y*0.265
	sample_lamp.visible = l.sample
	var time: float = s.time-l.sample_at
	var dip := smoothstep(0,0.95,time)*(1.0-smoothstep(1.7,2.71,time))
	sample_drill.position.y = -0.679-(0.514*dip if l.sample_at>=0.0 and l.phase=="surface" else 0.0)
	sample_drill.rotation.y = dip*seconds*2.0 if l.sample_at>=0.0 else 0.0
