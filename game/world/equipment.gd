# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Service modules share the first tank's frame, not the changing centre
## of the launch stack. Moving subassemblies keep independent pivots.
const Payload := preload("res://game/model/payload.gd")
const Asset := preload("res://game/world/orbiting_asset.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const Work := preload("res://game/model/maintenance.gd")
const Arm := preload("res://game/model/manipulator.gd")
const Robot := preload("res://game/world/cargo_arm.gd")
var hinge_lock: Node3D
var drive_pin: Node3D
var antenna_lock: Node3D
var box: Node3D
var arm: Robot
var rail: Node3D
var pallet: Node3D
var wings: Array[Node3D] = []
var doors: Array[Node3D] = []
var antenna: Node3D
var cargo: Node3D
var cradle: Node3D
var lander: Lark
var relay: Asset
var hub := 0.0
var radius := 0.8
var top := 0.0
var stored := Vector3.ZERO


func mount(d: Dictionary, tank_center: float, nose_top: float, r: float, h: float) -> void:
	hub = tank_center
	radius = r
	top = nose_top
	var o := Payload.initial(d)
	if "solar" in o.kits: solar(h)
	if "radio" in o.kits:
		var root := pivot(self,Vector3(0,hub-h*0.28,0),1.81)
		strut(root,Vector3(0,0,r-0.09),Vector3(0,0,r+0.19),0.103,STEEL)
		antenna = pivot(root,Vector3(0,0,r+0.189))
		strut(antenna,Vector3.ZERO,Vector3(0,0.249,0),0.036,SILVER)
		receive_dish(antenna,Vector3(0,0.244,0),0.484,1.22)
	if "bay" in o.kits: bay(o.cargo,"arm" in o.kits)
	if "lander" in o.kits:
		cradle = pivot(self,Vector3(0,hub,-r))
		plate(cradle,Vector3(0,0,-0.091),Vector3(0.75,1.627,0.33),STEEL,0.08)
		for y: float in [-0.61,0.562]:
			for d1: float in [-1,1]:
				strut(cradle,Vector3(d1*0.28,y,0),Vector3(d1*0.587,y,-1.18),0.079,ALLOY)
		lander = Lark.new()
		cradle.add_child(lander)
		lander.position = Vector3(0,0,-2.16)
		lander.rotation.y = PI
		lander.build(o.freight,o.get("manifest",{}))
	instance_fittings(self,wings+doors+[cargo,antenna,lander,arm,relay,rail,pallet,drive_pin])
	unfold(0.0)


func solar(h: float) -> void:
	for d: float in [-1,1]:
		var y := hub + minf(h*0.272,0.39)
		strut(self,Vector3((radius-0.093)*d,y,0),Vector3((radius+0.174)*d,y,0),0.147,STEEL)
		block(self,Vector3(d*(radius+0.156),y,0),Vector3(0.076,0.435,0.872),CARBON)
		for i in range(3):
			var node := pivot(self)
			wings.append(node)
			array_leaf(node,Vector3(0.455*d,0,0),0.87,0.936)
			for k: float in [-1,1]:
				strut(node,Vector3(0,k*0.294,0),Vector3(0,k*0.395,0),0.032,STEEL,10)
				block(node,Vector3(d*0.022,k*0.342,0),Vector3(0.048,0.065,0.055),INCONEL)
			# Every hinge has the same little hex socket and split
			# bearing. No special service handle lives on the wing.
			var joint := pivot(node,Vector3(0,0,0.038))
			strut(joint,Vector3(0,-0.133,-0.025),Vector3(0,0.133,-0.025),0.034,STEEL,16)
			for k: float in [-1,1]:
				strut(joint,Vector3(0,0.081*k,-0.025),Vector3(0,0.119*k,-0.025),0.038,ALLOY)
			strut(joint,Vector3(0,0,-0.036),Vector3(0,0,0.019),0.059,STEEL,24)
			strut(joint,Vector3.ZERO,Vector3(0,0,0.028),0.045,SILVER,18)
			var pin := pivot(joint)
			strut(pin,Vector3.ZERO,Vector3(0,0,0.035),0.034,INCONEL,6)
			strut(pin,Vector3.ZERO,Vector3(0,0,0.036),0.021,SHADOW,6)
			strut(pin,Vector3(0.026,0,0.031),Vector3(0.026,0,0.036),0.003,ALLOY,8)
			if i==2:
				light_capsule(node,Vector3(0.9*d,-0.404,0),0.012,MINT)
				if d>0:
					hinge_lock = joint
					drive_pin = pin
			node.position.y = y


func unfold(amount: float) -> void:
	if wings.is_empty(): return
	for j in range(2):
		var d := -1.0 if j==0 else 1.0
		var point := Vector3((radius+0.213)*d,wings[3*j].position.y,0.46*(1-amount))
		for k in range(3):
			var node := wings[3*j+k]
			node.position = point
			node.rotation.y = d*(1.0 if k%2==0 else -1.0)*1.486*(1.0-amount)
			point += node.basis*Vector3(0.91*d,0,0)



func bay(item: String, has_arm: bool) -> void:
	box = pivot(self,Vector3(0,hub,-radius),PI)
	var w := Arm.HALF_WIDTH if has_arm else 0.612
	var h := Arm.HALF_HEIGHT if has_arm else 0.847
	var depth := Arm.DEPTH if has_arm else 0.875
	plate(box,Vector3(0,0,0.037),Vector3(2*w+0.07,2*h+0.115,0.209),STEEL,0.092)
	plate(box,Vector3(0,0,0.165),Vector3(2*w-0.09,2*h-0.05,0.06),SHADOW,0.05)
	for d: float in [-1,1]:
		plate(box,Vector3(0,d*h,depth*0.49),Vector3(2*w+0.069,0.081,depth),ALLOY,0.038)
		plate(box,Vector3(d*w,0,depth*0.52),Vector3(0.065,2*h-0.07,depth*0.89),CARBON)
		strut(box,Vector3(d*(w-0.034),-h,depth-0.042),Vector3(d*(w-0.034),h,depth-0.042),0.026,BRASS)
		strut(box,Vector3(d*0.396,-h,0.239),Vector3(d*0.396,h,0.239),0.035,STEEL)
		for y: float in [-0.71,0.71]:
			strut(box,Vector3(-w,y,0.22),Vector3(w,y,0.22),0.018,ALLOY)
		var flap := pivot(box,Vector3(w*d,0,depth))
		doors.append(flap)
		plate(flap,Vector3(-0.5*w*d,0,0),Vector3(w-0.014,2*h-0.078,0.064),CERAMIC,0.044)
		plate(flap,Vector3(-0.5*w*d,0,-0.048),Vector3(w-0.093,2*h-0.16,0.036),ALLOY,0.046)
		for j in range(6):
			var y := (j-2.5)*h*0.307
			block(flap,Vector3(-0.5*w*d,y,-0.075),Vector3(w-0.134,0.023,0.034),STEEL)
			strut(flap,Vector3(0,y-0.057,0),Vector3(0,y+0.057,0),0.049,INCONEL)
		block(flap,Vector3(-0.5*w*d,0.652*h,0.039),Vector3(w-0.024,0.079,0.018),OXIDE)
		stencil(flap,Vector3(-0.5*w*d,-0.081,0.036),"CARGO" if d<0 else "TW / 4",0.087,CARBON)
		block(flap,Vector3(-0.84*w*d,-0.68*h,0.051),Vector3(0.087,0.197,0.038),CARBON)
		block(flap,Vector3(-0.84*w*d,-0.68*h,0.073),Vector3(0.028,0.111,0.018),HONEY)
	var storage := Arm.STOW-Arm.SUPPLY_PIN
	stored = box.transform*storage
	if item in ["relay","imager","platform"]:
		var vehicle := Asset.new()
		box.add_child(vehicle)
		vehicle.build(item)
		cargo = vehicle
	elif item in ["food","medical"]:
		cargo = pivot(box)
		for d: float in [-1,1]:
			var pack := pivot(cargo,Vector3(0,0.317*d,0))
			plate(pack,Vector3.ZERO,Vector3(0.81,0.596,0.449),CERAMIC,0.074)
			plate(pack,Vector3(0,0,0.224),Vector3(0.718,0.472,0.086),BRASS if item=="food" else OXIDE,0.038)
			stencil(pack,Vector3(0,0,0.269),"RATIONS" if item=="food" else "MED",0.075,SHADOW)
			for j in [-1,1]:
				block(pack,Vector3(j*0.263,0,0.018),Vector3(0.054,0.62,0.502),STEEL)
		grapple_bar(cargo,Arm.SUPPLY_PIN,0.119)
		if has_arm: build_rail()
	if cargo:
		cargo.position = storage
	if has_arm:
		arm = Robot.new()
		box.add_child(arm)
		arm.build()
		relay = Asset.new()
		box.add_child(relay)
		relay.build("relay")
		antenna_lock = relay.plug
		relay.visible = false


func build_rail() -> void:
	# Harbor's receiving trolley takes the pallet the rest of the way.
	# Its track is rigidly attached to the station frame, even on retreat.
	rail = pivot(self)
	var end := top-hub+2.01
	for d: int in [-1,1]:
		var x := 0.327*d
		strut(rail,Vector3(x,1.56,1.44),Vector3(x,end+0.63,1.44),0.049,ALLOY,8)
		for k in range(2):
			var a := Vector3(x,end-0.44+k*0.87,1.44)
			strut(rail,a,a-Vector3.BACK*2.03,0.059,STEEL)
			strut(rail,a-Vector3.UP*0.65,a-Vector3.BACK*1.22,0.034,BRASS)
	pallet = pivot(rail)
	plate(pallet,Vector3(0,0,-0.307),Vector3(0.89,1.177,0.077),CARBON,0.041)
	for d: int in [-1,1]:
		block(pallet,Vector3(d*0.327,0,-0.323),Vector3(0.168,1.307,0.113),STEEL)
		block(pallet,Vector3(d*0.327,0,-0.26),Vector3(0.083,1.321,0.041),HONEY)
	rail.visible = false


func align_rail(port: Transform3D) -> void:
	rail.visible = true
	rail.global_transform = port*Transform3D(Basis(Vector3.UP,PI),Vector3(0,hub-top-0.12,-radius))


func animate(s: Dictionary) -> void:
	var o: Dictionary = s.ops
	var w: Dictionary = s.work
	if not wings.is_empty():
		unfold(smoothstep(0.0,Payload.WING_TIME,s.time-o.wing_at) if o.power else 0.0)
		var bend := 0.0
		if w.kind=="wing":
			bend = Work.deflection(w)
		elif not w.begun and s.training.id=="eva" and s.panel!="fixed":
			bend = deg_to_rad(Work.preload_angle(s.revision)*15.0)
		wings[5].rotation.z = bend if o.power else 0.0
		drive_pin.rotation.z = Work.crank(w)-bend if w.kind=="wing" else Work.CRANK_START
	if antenna:
		antenna.rotation.x = 0.43 if o.link else -0.65
		antenna.rotation.y = 0.39*sin(s.time*0.069) if o.link else 0.0
	if lander:
		lander.visible = not o.lander_gone
		if lander.visible and "manifest" in o and "expedition" in s:
			lander.stow(Payload.Cargo.aboard(s))
	if not doors.is_empty():
		var opened := smoothstep(0,Payload.DOOR_TIME,s.time-o.door_at) if o.door_at>=0 else 1.0
		if not o.open: opened = 1.0-opened
		for i in range(2):
			doors[i].rotation.y = (-1 if i==0 else 1)*opened*2.15
	if cargo:
		cargo.visible = o.deployed.is_empty() and not o.delivered
	if not arm: return
	var t := clampf((s.time-o.arm_at)/Payload.ARM_TIME,0.0,1.0)
	var job: String = o.operation
	if job=="" and o.state=="grappled": job = "grappled"
	var trim := Work.trim(w)
	var p := Arm.placement(t,job,trim)
	arm.pose(p)
	relay.visible = job in ["grapple","release_sat","grappled"]
	if relay.visible:
		relay.position = p.kite
		relay.cable(w,w.fastened and w.kind=="kite")
		relay.dish.rotation.z = deg_to_rad(Work.DISH_LIMIT*w.tilt)
		relay.status_lamp.material_override = material(MINT if w.tested else HONEY,true)
	if rail:
		rail.visible = false
		var rack := Arm.HANDOFF-Arm.SUPPLY_PIN
		rack.y = lerpf(rack.y,top-hub+2.01,1.0 if o.delivered else p.rail)
		pallet.position = rack
		if o.delivered or (job=="unload" and t>=0.5):
			if cargo.get_parent()!=pallet: cargo.reparent(pallet,false)
			cargo.position = Vector3.ZERO
			cargo.visible = true
		else:
			if cargo.get_parent()!=box: cargo.reparent(box,false)
			cargo.position = p.cargo
