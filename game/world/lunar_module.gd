# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Four folding outriggers, insulated descent deck and a two-seat cabin.
## The foot contact plane is FEET metres below the vehicle origin.
const Exhaust := preload("res://game/world/exhaust.gd")
const Freight := preload("res://game/world/freight.gd")
const Cargo := preload("res://game/model/cargo.gd")
const FEET := Size.FEET
var legs: Array[Node3D] = []
var plume: Exhaust
var sample_drill: Node3D
var sample_lamp: MeshInstance3D
var rack: Node3D
var berths: Array[Node3D] = []
var inventory := []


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
	turn(pallet,[0.19,-0.662,0.173,-0.807,0.214,-0.878,0.356,-1.147,0.36,-1.181,
		0.325,-1.182,0.121,-0.851,0,-0.843],INCONEL,3)
	belt(pallet,-1.163,0.028,0.367,STEEL)
	ring(pallet,-0.815,0.069,0.18,SHADOW)
	var r := Size.LARK_RADIUS
	turn(self,[0,Size.LARK_TOP, 0.41,Size.LARK_TOP, 0.93,1.89, r-0.017,1.771, r,1.61,
		r,0.096,r-0.03,Size.LARK_FLOOR,0,-0.151],CERAMIC,1,24)
	belt(self,0.037,0.129,r+0.009,STEEL)
	belt(self,0.154,0.071,r+0.007,OXIDE)
	belt(self,1.722,0.045,r-0.003,ALLOY)
	belt(self,1.856,0.026,1.035,CARBON)
	port(self,Vector3(0,Size.PORT-0.02,0))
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
			pack.position = Vector3(d*(1.60 if load=="scout" else 1.729),-0.592,0)
			pack.rotation.y = d*PI/2
			if load=="scout": pack.cassette(d)
			else: pack.build(load)
	instance_fittings(self,legs+[sample_drill,sample_lamp,rack])
	gear(0.0)


func build_racks(manifest: Dictionary) -> void:
	rack = pivot(self)
	for i in range(manifest.slots.size()):
		var d := 1.0 if i==0 else -1.0
		var bay := pivot(rack,Vector3(d*1.729,-0.592,0),d*PI/2)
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
		joint.rotation.x = 0.592*(1.0-t)


func motion(s: Dictionary, seconds: float) -> void:
	var l: Dictionary = s.lander
	if not berths.is_empty(): stow(Cargo.aboard(s))
	elif rack: rack.visible = l.cargo_kg>0
	var slide := smoothstep(0.0,2.0,s.time-l.gear_at)
	gear(slide if l.gear else (1.0-slide if l.gear_at>=0.0 else 0.0))
	if not plume:
		plume = Exhaust.new()
		add_child(plume)
		plume.position.y = -1.16*Size.DECK
		plume.scale = Vector3(0.55,0.51,0.55)*Size.DECK
	var flash := 1.0-smoothstep(0.0,0.82,s.time-l.burn_at) if l.burn_at>=0.0 else 0.0
	plume.burn(maxf(s.throttle,flash),seconds,1.0)
	sample_lamp.visible = l.sample
	var time: float = s.time-l.sample_at
	var dip := smoothstep(0,0.95,time)*(1.0-smoothstep(1.7,2.71,time))
	sample_drill.position.y = -0.679-(0.514*dip if l.sample_at>=0.0 and l.phase=="surface" else 0.0)
	sample_drill.rotation.y = dip*seconds*2.0 if l.sample_at>=0.0 else 0.0
