# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/orbiting_asset.gd"
## Local +Y is along the station axis. Keep the port face at the origin
## while the folded pressure shell deploys behind the hard dock.
const Relay := preload("res://game/world/orbiting_asset.gd")
const Freight := preload("res://game/world/freight.gd")
const Cargo := preload("res://game/model/cargo.gd")
const Payload := preload("res://game/model/payload.gd")
const Loader := preload("res://game/world/station_arm.gd")
const Sequence := preload("res://game/world/assembly_sequence.gd")
const Terminal := preload("res://game/world/terminal.gd")
const Yard := Terminal.Yard
const LOFT := Transform3D(Basis(Vector3.UP,PI),Vector3(0,1.05,-1.02))
var terminal := Terminal.new()
var relay := Relay.new()
var build_order := Sequence.new()
var barrel: Node3D
var cage: Array[Node3D] = []
var trays: Array[Node3D] = []
var slides: Array[Node3D] = []
const BAR := 1.395
const RISE := 3.766
var storage: Array[Node3D] = []
var pockets := []
var moving: Freight
var loader := Loader.new()
var last_target := -1


func construct() -> void:
	type = "waystation"
	collar = Dock.new()
	add_child(collar)
	collar.build()
	ring(self,0.357,0.131,0.548,STEEL)
	ring(self,0.505,0.173,0.416,CERAMIC)
	belt(self,0.448,0.051,0.452,HONEY)
	fasteners(self,18,0.36,0.555,0.035,ALLOY,true)
	add_child(relay)
	relay.build("platform")
	relay.extend(1.0)
	relay.rotation.x = PI
	barrel = pivot(self,Vector3.UP*0.54)
	build_shell()
	for side: float in [-1,1]:
		var sill := pivot(barrel,Vector3.ZERO,0 if side>0 else PI)
		build_order.mount(sill,Sequence.FINISH,0.01,0.42,sill.basis.z*0.274)
		plate(sill,Vector3(0,1.407,1.294),Vector3(1.47,0.373,0.064),STEEL,0.041)
		stencil(sill,Vector3(0,1.413,1.331),"WAYSTATION",0.146,WHITE)
		strut(sill,Vector3(0.715,0.485,1.124),Vector3(0.715,3.985,1.124),0.041,BRASS)
		strut(sill,Vector3(0.812,0.485,1.063),Vector3(0.812,3.985,1.063),0.028,STEEL)
		var frame := pivot(barrel,Vector3(side*1.912,0,-0.55))
		build_order.mount(frame,Sequence.FINISH,0.08,0.58,Vector3.ZERO,Vector3.UP,-side*1.12,Vector3(-side*0.854,0,0.3))
		for k: float in [-1,1]:
			strut(frame,Vector3(k*0.478,0.37,-0.036),Vector3(k*0.478,3.967,-0.036),0.053,STEEL)
			strut(frame,Vector3(-side*0.911,1.409+k*0.533,0.39),Vector3(side*0.478,1.409-k*0.533,-0.078),0.039,ALLOY)
	for i in range(Cargo.RACK):
		var side := 1.0 if i%2 else -1.0
		var berth := pivot(barrel,Vector3(side*1.912,1.075+floori(i/2.0)*1.98,-1.042),PI)
		storage.append(berth)
		berth.rotation.z = PI*0.5
		build_order.mount(berth,Sequence.FINISH,0.47+0.071*i,1.0,Vector3.FORWARD*0.37)
		plate(berth,Vector3(0,0,-0.45),Vector3(1.501,0.861,0.105),CARBON,0.033)
		for d: float in [-1,1]:
			block(berth,Vector3(0,d*0.413,-0.277),Vector3(1.52,0.065,0.402),ALLOY)
			block(berth,Vector3(0.628*d,0,-0.356),Vector3(0.074,0.775,0.098),HONEY)
		stencil(berth,Vector3(0,0,-0.393),"BERTH   /   0"+str(i+1),0.103,WHITE)
		instance_fittings(berth)
	instance_fittings(barrel,build_order.parts+cage+trays+slides)
	add_child(loader)
	loader.build()
	instance_fittings(self,[relay,barrel,collar,loader])
	add_child(terminal)
	terminal.build()
	terminal.show_stock({})


func panel_tray(side: float) -> void:
	# A pair of guide shoes takes the load from the two lower corners
	# of the nested panels. The two captive slides each have 36 cm of
	# travel. They retract as the racks settle into their separate bays.
	var base := pivot(barrel,Vector3.ZERO,0 if side>0 else PI)
	trays.append(base)
	var inner := pivot(base)
	var outer := pivot(base)
	slides.append(inner)
	slides.append(outer)
	strut(base,Vector3(0.913,0,-0.557),Vector3(0.913,0,0.557),0.041,STEEL)
	for d: float in [-1,1]:
		var z := d*0.552
		plate(base,Vector3(1.093,0,z),Vector3(0.564,0.106,0.074),STEEL,0.014)
		block(inner,Vector3(1.191,0,z),Vector3(0.526,0.081,0.059),ALLOY)
		block(outer,Vector3(1.351,0,z),Vector3(0.53,0.051,0.044),BRASS)
		block(outer,Vector3(1.404,0.028,d*0.499),Vector3(0.414,0.04,0.168),CARBON)
		block(outer,Vector3(1.431,0.037,d*0.562),Vector3(0.383,0.079,0.045),ALLOY)
		hinge(outer,Vector3(1.552,0.045,d*0.595),0.046)


func build_shell() -> void:
	# Four three-bay scissor towers lift a rigid upper pressure ring.
	# Each crossed pair has the same centre-to-centre length at all times.
	for i in 4:
		var quadrant := pivot(barrel,Vector3.ZERO,i*PI/2)
		for j in 3:
			for side in [-1,1]:
				var member := pivot(quadrant)
				cage.append(member)
				strut(member,Vector3.DOWN*BAR*0.5,Vector3.UP*BAR*0.5,0.033,ALLOY)
				for at: float in [-0.5,0.0,0.5]:
					var pin := Vector3.UP*BAR*at
					strut(member,pin-Vector3.BACK*0.051,pin+Vector3.BACK*0.051,0.062,BRASS,16)
	var cap := pivot(barrel)
	turn(cap,[0,4.474,0.86,4.474,1.089,4.384,1.254,4.244,1.281,4.097,1.179,4.086,0,4.211],CERAMIC,1)
	turn(barrel,[0,0.184,1.174,0.376,1.281,0.331,1.254,0.184,1.089,0.044,0.86,-0.046,0,-0.046],CERAMIC,1)
	build_order.mount(cap,Sequence.FRAME,0.0,Sequence.LIFT_UP,Vector3.DOWN*(RISE-3*Sequence.STOWED_RISE))
	for top in [false,true]:
		var parent := cap if top else barrel
		var y := 4.097 if top else 0.331
		belt(parent,y,0.104,1.306,ALLOY)
		belt(parent,y+(-0.122 if top else 0.122),0.111,1.298,Color("3b7582"))
		fasteners(parent,32,y,1.303,0.031,STEEL,true)
	for j in 3:
		panel_tray(-1)
		panel_tray(1)
		var low := 0.331+j*RISE/3
		var high := low+RISE/3
		var start := j/3.0
		for i in 8:
			var face := pivot(barrel,Vector3.ZERO,(i-0.5)*PI/4)
			var r := 1.281
			var ri := r-0.052
			turn(face,[ri,high,r,high,r,low,ri,low,ri,high],CERAMIC,1,9,PI/4)
			strut(face,Vector3(0,low,r),Vector3(0,high,r),0.024,STEEL)
			build_order.lift_track(face,i,j,RISE/3)
		if j<2:
			var hoop := pivot(barrel)
			belt(hoop,high,0.08,1.312,STEEL)
			belt(hoop,high+0.06,0.022,1.301,BRASS)
			build_order.mount(hoop,Sequence.FINISH,start,start+0.29,Vector3.UP*0.312)
	for j in 8:
		var bay := pivot(barrel,Vector3(0,2.214,0),j*PI/4)
		strut(bay,Vector3(0,0,1.233),Vector3(0,0,1.355),0.314,BRASS,28)
		strut(bay,Vector3(0,0,1.293),Vector3(0,0,1.396),0.271,STEEL,28)
		strut(bay,Vector3(0,0,1.38),Vector3(0,0,1.404),0.219,Color("0f3349"),28)
		strut(bay,Vector3(-0.091,0.122,1.406),Vector3(0.09,0.122,1.406),0.012,GLASS)
		var rail := pivot(bay,Vector3.ZERO,PI/8)
		strut(rail,Vector3(0,-1.83,1.383),Vector3(0,1.83,1.383),0.021,BRASS)
		for d in [-1,1]:
			strut(rail,Vector3(0,d*1.83,1.26),Vector3(0,d*1.83,1.396),0.024,STEEL)
		build_order.mount(bay,Sequence.RIGHT if j<4 else Sequence.LEFT,0.515+(j%4)*0.018,0.665,bay.basis.z*0.228)


func stocking(deployed: float, rack: Array, moving_index: int=-1, f: Dictionary={}, time: float=0.0) -> void:
	var stages := Vector4.ONE*deployed
	if f.get("kind")=="loft" and "install" in f:
		stages = Vector4(Yard.Install.frame(f,time),Yard.Install.progress(f,0,time),Yard.Install.progress(f,1,time),deployed)
	var lift := smoothstep(0,Sequence.LIFT_UP,stages.x)
	relay.position.y = lerpf(1.25,5.748,lift)
	barrel.visible = stages.x>0.0
	loader.rail_top.visible = stages.x>0.86
	if barrel.visible and stages!=build_order.last:
		build_order.show_at(stages)
		var rise := lerpf(Sequence.STOWED_RISE,RISE/3.0,lift)
		var angle := acos(rise/BAR)
		for i in trays.size():
			var j := floori(i/2.0)
			var fed := smoothstep(j/3.0+0.23,j/3.0+0.295,stages[Sequence.LEFT+i%2])
			var reach := j*Sequence.BANK_PITCH*(1.0-smoothstep(Sequence.LIFT_UP,1.0,stages.x))
			trays[i].position.y = 0.331+j*rise-0.048
			slides[2*i].position.x = reach*0.5-0.12*fed
			slides[2*i+1].position.x = reach-0.35*fed
		for i in cage.size():
			var side := 1.0 if i%2 else -1.0
			cage[i].rotation.z = side*angle
			cage[i].position = Vector3(0,0.331+(floori(i/2.0)%3+0.5)*rise,0.873+side*0.041)
	if pockets==rack and last_target==moving_index: return
	for i in range(storage.size()):
		var kind: String = rack[i] if i<rack.size() and i!=moving_index else "empty"
		var old := storage[i].get_node_or_null("Pallet") as Freight
		if old and old.load_kind==kind: continue
		if old: old.free()
		if kind=="empty": continue
		var pack := Freight.new()
		pack.name = "Pallet"
		storage[i].add_child(pack)
		pack.build(kind)
	pockets = rack.duplicate()
	last_target = moving_index


static func mount(kind: String) -> Transform3D:
	if kind=="loft": return LOFT
	return Transform3D(Basis(Vector3.UP,PI),Vector3(0,Yard.LEVEL[kind],-1.771))


func display(t: Dictionary, change: int=0, fraction: float=0.0) -> void:
	stocking(1.0 if t.get("depot",false) else 0.0,t.get("rack",[]))
	terminal.show_stock(t)
	terminal.lockers(t.get("cold",0),change,fraction)


func present(s: Dictionary, lark: Node3D) -> void:
	var o: Dictionary = s.ops
	var t: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
	collar.update(s)
	if (o.operation!="transfer_pallet" and not "fit" in o) or not lark:
		loader.park()
		if moving:
			moving.free()
			moving = null
		if o.operation=="transfer_cases":
			var change: int = -o.collect if "collect" in o else o.cases
			display(t,change,(s.time-o.arm_at)/Payload.CASE_TIME)
		else:
			display(t)
		return
	var bay := Cargo.transfer_bay(o.manifest,o.exchanged)
	var order: Dictionary = o.manifest.slots[bay]
	var fetching: bool = order.route=="fetch"
	var hardware: bool = order.kind in Cargo.HARDWARE
	var loft: bool = order.kind=="loft"
	var at: int = t.rack.find(order.kind) if fetching else t.rack.size()
	var phase := clampf((s.time-o.arm_at)/Cargo.TRANSFER,0,1)
	var deployed := 0.0
	if hardware:
		# Hold the mass on the arm until both suits have gone inside.
		phase = Loader.PUT
		match o.fit.stage:
			"lift": phase *= clampf((s.time-o.arm_at)/Yard.LIFT,0,1)
			"deploy":
				var progress := clampf((s.time-o.arm_at)/Yard.UNFOLD,0,1)
				phase = lerpf(Loader.PUT,1.0,clampf(progress/0.46,0,1))
				deployed = clampf((progress-0.18)/0.82,0.0,1.0)
	terminal.show_stock(t,o.get("fit",{}),phase,deployed,s.time)
	terminal.lockers(t.cold)
	stocking(deployed if loft else 1.0,t.rack,at if fetching else -1,o.get("fit",{}),s.time)
	if moving and moving.load_kind!=order.kind:
		moving.free()
		moving = null
	if not moving:
		moving = Freight.new()
		add_child(moving)
		moving.build(order.kind)
	var from_ship: Transform3D = global_transform.affine_inverse()*lark.berths[bay].global_transform
	var to_station := mount(order.kind) if hardware else barrel.transform*storage[at].transform
	moving.transform = Loader.pallet_pose(from_ship,to_station,phase,fetching,loft)
	moving.visible = deployed<0.24
	loader.handle(moving.transform,phase)
	if phase>=Loader.TAKE and phase<=Loader.PUT:
		moving.position = loader.wrist.position-moving.basis.z*Loader.GRIP
