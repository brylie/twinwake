# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Trail is built around the seated waist and boot datums. Wheels are
## separate from the sprung deck so a loaded chassis sits visibly lower.
const Suit := preload("res://game/world/suit.gd")
const Freight := preload("res://game/world/freight.gd")
const Collector := preload("res://game/world/collector.gd")
const Rover := preload("res://game/model/rover.gd")
const Ground := Rover.Ground
const SEAT_Z := -0.096
const TYRE_COLOR := Color("24272b")
var deck: Node3D
var riders: Array[Suit] = []
var uprights: Array[Node3D] = []
var rims: Array[Node3D] = []
var rods: Array[Node3D] = []
var lights: Array[MeshInstance3D] = []
var mast: Node3D
var eye: MeshInstance3D
var cargo: Freight
var collector: Collector
var yoke: Node3D
var sticks: Array[Node3D] = []
var grips: Array[Node3D] = []
var driver := 0
var headlights: SpotLight3D
var last_steer := INF
var last_gaze := INF
var kit := Rover.Kit.STOCK
var battery: Node3D
var hubs: Array[Node3D] = []


func build(load: String="empty", crew: bool=true, equipment: Dictionary=Rover.Kit.STOCK) -> void:
	kit = equipment.duplicate()
	deck = pivot(self)
	if "battery" in kit:
		battery = pivot(deck)
		var long_range: bool = kit.battery=="reserve"
		var length_m := 2.38 if long_range else 1.77
		var cell := plate(battery,Vector3(0,-0.119,0.07),Vector3(1.09,0.20,length_m),BRASS,0.055)
		insulate(cell)
		for i in (4 if long_range else 2):
			var z := (i-(1.5 if long_range else 0.5))*0.56+0.07
			plate(battery,Vector3(0,-0.14,z),Vector3(1.14,0.225,0.052),STEEL,0.017)
		for d: float in [-1,1]:
			block(battery,Vector3(0,-0.115,0.07+d*length_m*0.5),Vector3(0.69,0.058,0.028),MINT if long_range else HONEY)
	plate(deck,Vector3(0,-0.027,0),Vector3(1.358,0.063,2.55),STEEL,0.025)
	for d: float in [-1,1]:
		var x := d*Size.SEAT_PITCH*0.5
		strut(deck,Vector3(0.612*d,-0.113,-1.318),Vector3(0.612*d,-0.113,1.31),0.068,ALLOY)
		block(deck,Vector3(0,0.012,1.262*d),Vector3(1.36,0.117,0.094),CERAMIC)
		var pane := pivot(deck,Vector3(0,0.16,d*1.262),0.0 if d>0 else PI)
		plate(pane,Vector3.ZERO,Vector3(1.29,0.287,0.097),CARBON,0.048)
		plate(pane,Vector3(0,0.011,0.052),Vector3(0.705,0.206,0.014),CERAMIC,0.023)
		stencil(pane,Vector3(0,0.015,0.061),"T R A I L   /   01",0.062,SHADOW)
		for s: float in [-1,1]:
			var lamp := plate(pane,Vector3(0.496*s,0,0.054),Vector3(0.182,0.104,0.021),WHITE,0.022)
			if d<0: lamp.material_override = material(Color("d4f4ff"),true)
			else: lights.append(lamp)
			strut(pane,Vector3(0.607*s,-0.19,-0.005),Vector3(0.607*s,0.163,0.051),0.026,ALLOY)
		block(deck,Vector3(x,0.001,-0.617),Vector3(0.467,0.012,0.638),CARBON)
		for i in range(9): block(deck,Vector3(x,0.011,-0.87+0.061*i),Vector3(0.396,0.014,0.017),STEEL)
		strut(deck,Vector3(d*0.641,-0.02,-0.46),Vector3(d*0.926,-0.115,-0.37),0.027,ALLOY)
		strut(deck,Vector3(d*0.926,-0.115,-0.37),Vector3(d*0.926,-0.115,0.36),0.027,ALLOY)
		strut(deck,Vector3(d*0.926,-0.115,0.36),Vector3(d*0.641,-0.02,0.44),0.027,ALLOY)
		seat(x,d)
		# An open arch behind the PLSS carries the radio and sensor.
		strut(deck,Vector3(d*0.687,0.02,0.39),Vector3(d*0.746,1.394,0.416),0.033,STEEL)
		strut(deck,Vector3(d*0.644,0.015,0.87),Vector3(d*0.739,1.36,0.416),0.025,INCONEL)
		strut(deck,Vector3(d*0.746,1.394,0.416),Vector3(d*0.605,1.503,0.416),0.033,ALLOY)
		strut(deck,Vector3(d*0.629,0.246,0.481),Vector3(d*0.629,0.242,1.16),0.03,ALLOY)
		var fender := pivot(deck,Vector3(d*0.862,0.413,1.038))
		plate(fender,Vector3.ZERO,Vector3(0.346,0.044,0.65),OXIDE,0.018)
		for j: float in [-1,1]:
			strut(fender,Vector3(-d*0.26,-0.355,j*0.16),Vector3(0,-0.024,j*0.211),0.021,STEEL)
	strut(deck,Vector3(-0.605,1.503,0.416),Vector3(0.605,1.503,0.416),0.033,ALLOY)
	instruments()
	if load!="empty":
		cargo = Freight.new()
		deck.add_child(cargo)
		cargo.build(load)
		cargo.position = Vector3(0,0.411,0.841)
	for wheel: Vector2 in Rover.WHEELS: build_wheel(wheel)
	instance_fittings(deck,[mast,yoke,cargo]+lights+sticks)
	if crew:
		for i in range(2):
			var suit := Suit.new()
			deck.add_child(suit)
			suit.build_suit(i==0)
			suit.rotation.y = PI
			suit.position = Vector3(Size.SEAT_PITCH*(i-0.5),Size.SEATED_WAIST,SEAT_Z)
			suit.ground_pose(true,true)
			riders.append(suit)
	headlights = SpotLight3D.new()
	headlights.position = Vector3(0,0.227,-1.397)
	headlights.rotation.x = -0.15
	headlights.spot_range = 16.0
	headlights.spot_angle = 33.0
	headlights.light_color = Color("d2ecff")
	headlights.light_energy = 1.36
	deck.add_child(headlights)


func seat(x: float, d: float) -> void:
	# Leave the centre of the backrest open for the life-support pack.
	var n := pivot(deck,Vector3(x,0,SEAT_Z))
	for s: float in [-1,1]:
		strut(n,Vector3(s*0.235,0.03,-0.23),Vector3(s*0.249,0.469,0.009),0.033,ALLOY)
		strut(n,Vector3(s*0.222,0,0.181),Vector3(s*0.257,0.488,-0.24),0.025,STEEL)
		strut(n,Vector3(s*0.24,0.436,0.079),Vector3(s*0.295,1.126,0.21),0.026,STEEL)
		plate(n,Vector3(s*0.282,0.875,0.20),Vector3(0.089,0.546,0.071),CARBON,0.023)
	plate(n,Vector3(0,0.497,-0.105),Vector3(0.553,0.142,0.46),CARBON,0.054)
	plate(n,Vector3(0,0.398,-0.18),Vector3(0.491,0.079,0.19),OXIDE if d<0 else STEEL,0.018)
	strut(n,Vector3(0,0.046,-0.87),Vector3(0,0.79,-0.712),0.038,ALLOY)
	var panel := pivot(n,Vector3(0,0.948,-0.714))
	panel.rotation.x = -0.56
	plate(panel,Vector3.ZERO,Vector3(0.489,0.274,0.105),STEEL,0.047)
	plate(panel,Vector3(0,0,0.056),Vector3(0.417,0.222,0.011),SHADOW,0.012)
	for i in range(5):
		block(panel,Vector3(-0.05,0.067-0.032*i,0.067),Vector3(0.207-0.032*(i%3),0.012,0.004),MINT,i<2)
		block(panel,Vector3(0.137,0.071-0.033*i,0.069),Vector3(0.074,0.017,0.004),HONEY,i==1)
	if d<0:
		yoke = pivot(n,Vector3(0,0.846,-0.574))
		strut(n,Vector3(0,0.805,-0.738),Vector3(0,0.846,-0.574),0.041,CARBON)
		strut(yoke,Vector3(-0.214,0,0),Vector3(0.214,0,0),0.024,STEEL)
		# The riders face -Z. Their local hand order is reversed on deck.
		for side: float in [1,-1]:
			var grip := pivot(yoke,Vector3(side*0.214,0,0))
			strut(grip,Vector3(0,-0.101,0),Vector3(0,0.117,0),0.028,SHADOW)
			grips.append(grip)
	else:
		# The scanner sticks double as steering and brake controls when
		# the right-hand seat takes over. The empty yoke stays centred.
		for side: float in [1,-1]:
			var stick := pivot(n,Vector3(0.22*side,0.685,-0.646))
			sticks.append(stick)
			strut(n,Vector3(0.22*side,0.541,-0.719),stick.position,0.031,STEEL)
			strut(stick,Vector3.ZERO,Vector3.UP*0.16,0.021,ALLOY)
			var grip := pivot(stick,Vector3.UP*0.172)
			strut(grip,Vector3.DOWN*0.091,Vector3.UP*0.095,0.028,DARK)
			ring(grip,0.101,0.015,0.026,HONEY)
			grips.append(grip)


func instruments() -> void:
	strut(deck,Vector3(-0.673,1.424,0.414),Vector3(-0.729,2.118,0.441),0.014,ALLOY)
	light_capsule(deck,Vector3(-0.729,2.118,0.441),0.029,HONEY)
	receive_dish(deck,Vector3(0.714,1.486,0.416),0.389,0.643)
	if not "scanner" in kit: return
	var post := pivot(deck,Vector3(0,1.511,0.416))
	ring(post,0.173,0.366,0.039,ALLOY)
	ring(post,0.344,0.091,0.09,CARBON)
	belt(post,0.367,0.025,0.092,HONEY)
	mast = pivot(post,Vector3(0,0.459,0))
	plate(mast,Vector3.ZERO,Vector3(0.395,0.189,0.201),CERAMIC,0.039)
	for d: float in [-1,1]:
		var tube := pivot(mast,Vector3(0.097*d,0,-0.09))
		tube.rotation.x = -PI/2
		ring(tube,0.028,0.081,0.078,STEEL)
		ring(tube,0.064,0.024,0.071,SHADOW)
		ring(tube,0.077,0.012,0.048,Color("19394f"))
		belt(tube,0.062,0.022,0.079,ALLOY)
		if kit.scanner=="range":
			ring(tube,0.14,0.128,0.076,CARBON)
			belt(tube,0.174,0.016,0.078,HONEY)
			ring(tube,0.215,0.032,0.086,ALLOY)
			ring(tube,0.233,0.011,0.065,Color("184d63"))
	eye = block(mast,Vector3(0,0,0.107),Vector3(0.269,0.052,0.023),MINT,true)


func build_wheel(wheel: Vector2) -> void:
	var d := wheel.x
	var upright := pivot(self)
	uprights.append(upright)
	var rim := pivot(upright)
	rims.append(rim)
	if "drive" in kit:
		var hub := pivot(upright)
		hubs.append(hub)
		hub.rotation.z = -d*PI/2
		var finish: Color = {"hauler":HONEY,"standard":OXIDE,"sprint":MINT}[kit.drive]
		ring(hub,0,0.186,0.20,CARBON)
		ring(hub,0.082,0.153,0.103,STEEL)
		ring(hub,0.167,0.022,0.069,BRASS)
		belt(hub,0.139,0.027,0.114,finish)
		if kit.drive=="hauler":
			ring(hub,0.193,0.068,0.084,STEEL)
			belt(hub,0.219,0.017,0.086,finish)
		instance_fittings(hub)
	if "wheels" in kit: build_tyre(rim,d)
	for i in range(3):
		rods.append(cylinder(self,0,1.0,0.027 if i<2 else 0.038,0.027 if i<2 else 0.038,ALLOY if i<2 else HONEY,false,10))


func build_tyre(rim: Node3D, d: float) -> void:
	var axle := pivot(rim)
	axle.rotation.z = -d*PI/2
	var bead := Size.TYRE_WIDTH*0.5
	var radius := Size.TYRE-0.011
	turn(axle,[0.164,bead-0.021,0.199,bead,0.304,bead,0.342,bead-0.019,
		radius,bead-0.057,radius,-bead+0.057,0.342,-bead+0.019,0.304,-bead,
		0.168,-bead+0.006,0.164,bead-0.021],TYRE_COLOR,3,44)
	belt(axle,0.138,0.016,0.27,STEEL,0,0.009)
	belt(axle,0.14,0.023,0.223,ALLOY,0,0.017)
	belt(axle,0.141,0.021,0.205,OXIDE)
	for i in range(10):
		radial(axle,i*TAU/10,0.114,0.139,Vector3(0.031,0.044,0.14),ALLOY)
		var pin := pivot(axle,Vector3(0.081*sin(i*TAU/10),0.164,0.081*cos(i*TAU/10)))
		cylinder(pin,0,0.013,0.011,0.011,SHADOW,false,6)
	var lugged: bool = kit.wheels=="cleats"
	var rows := 24 if lugged else 36
	for i in rows:
		var rib := pivot(axle,Vector3.ZERO,i*TAU/rows)
		for side: float in [-1,1]:
			var tread := Vector3(0.039,0.147,0.035) if lugged else Vector3(0.023,0.121,0.019)
			var cleat := block(rib,Vector3(0,side*0.052,radius),tread,STEEL if lugged else Color("52545a"))
			cleat.rotation.z = side*(0.62 if lugged else 0.40)
			block(rib,Vector3(0,side*0.113,radius-0.016),Vector3(0.031,0.026,0.018),CARBON)
	instance_fittings(rim)


func update(ground: Ground, r: Dictionary, aboard: bool, working: bool, pilot: int=1, mining: bool=false, time: float=0.0) -> void:
	position = Vector3(r.x,r.h,r.z)
	basis = Basis(Vector3.UP,-r.yaw)
	deck.transform = Rover.Soil.deck(r)
	var active := pilot if Rover.aboard(r,pilot) else 3-pilot
	if not aboard or not Rover.aboard(r,active): active = 0
	yoke.rotation.z = -0.424*r.steer if active==1 else 0.0
	for stick in sticks:
		stick.rotation = Vector3(0.345,0,-0.493*r.steer if active==2 else 0.0)
	if mast:
		mast.rotation.y = r.yaw-r.angle
		eye.material_override = material(MINT if working else HONEY,true)
	for lamp: MeshInstance3D in lights:
		lamp.material_override = material(Color("ed4527") if r.brake else Color("632b20"),r.brake)
	if r.cargo!="empty" and (not cargo or cargo.load_kind!=r.cargo):
		if cargo: cargo.free()
		cargo = Freight.new()
		deck.add_child(cargo)
		cargo.build(r.cargo)
		cargo.position = Vector3(0,0.411,0.841)
	if cargo: cargo.visible = r.cargo!="empty"
	if mining and not collector:
		collector = Collector.new()
		deck.add_child(collector)
		collector.build(kit.get("drums")=="sieve")
	if collector:
		collector.visible = mining
		if mining: collector.update(ground,r,time)
	for i in range(riders.size()): riders[i].visible = aboard and Rover.aboard(r,i+1)
	var gaze := clampf(angle_difference(r.angle,r.yaw),-0.64,0.64)
	if aboard and (active!=driver or absf(r.steer-last_steer)>0.001 or absf(gaze-last_gaze)>0.001):
		driver = active
		last_steer = r.steer
		last_gaze = gaze
		for i in range(riders.size()):
			var steering := driver==i+1
			riders[i].ground_pose(true,true,0.0,-0.27*r.steer if steering else gaze)
			riders[i].hold_controls(grips,i,steering)
	var heights := Rover.droop(r.pitch,r.roll)
	for i in range(4):
		var wheel: Vector2 = Rover.WHEELS[i]
		var point := Rover.axle(r,wheel)
		var height: float = ground.tyre_height(point)-r.h
		var offset := Vector3(wheel.x*Size.TRACK*0.5,height+Size.TYRE,wheel.y*Size.WHEELBASE*0.5)
		var droop: float = heights[i]+Size.TYRE-r.spring
		# Wheels hang at full droop in flight, then compress on contact.
		offset.y = clampf(offset.y,droop,droop+Rover.TRAVEL)
		uprights[i].position = offset
		uprights[i].rotation.y = -r.steer if i<2 else 0.0
		rims[i].rotation.x = -r.spin
		for j in range(3):
			var a := deck.transform*Vector3(wheel.x*0.49,0.144 if j==2 else -0.055,offset.z+(j-1)*0.245)
			var b := offset-Vector3(wheel.x*0.062,0,0)
			var rod := rods[i*3+j]
			rod.transform = Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())).scaled_local(Vector3(1,a.distance_to(b),1)),(a+b)*0.5)
