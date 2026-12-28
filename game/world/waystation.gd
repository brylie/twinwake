# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/orbiting_asset.gd"
## Local +Y is along the station axis. Keep the port face at the origin
## while the folded pressure shell deploys behind the hard dock.
const Relay := preload("res://game/world/orbiting_asset.gd")
const Freight := preload("res://game/world/freight.gd")
const Cargo := preload("res://game/model/cargo.gd")
const Payload := preload("res://game/model/payload.gd")
const Loader := preload("res://game/world/station_arm.gd")
const Terminal := preload("res://game/world/terminal.gd")
const Yard := Terminal.Yard
const LOFT := Transform3D(Basis(Vector3.UP,PI),Vector3(0,1.05,-1.02))
var terminal := Terminal.new()
var relay := Relay.new()
var barrel: Node3D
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
	section(barrel,2.214,4.52,1.281,Color("3b7582"),true)
	# Circumferential fabric restraints and a pair of pressurisation lines.
	for j in range(10):
		if j in [4,5]: continue
		belt(barrel,0.757+0.317*j,0.056,1.289,ALLOY)
	for side: float in [-1,1]:
		var sill := pivot(barrel,Vector3.ZERO,0 if side>0 else PI)
		plate(sill,Vector3(0,1.407,1.294),Vector3(1.47,0.373,0.064),STEEL,0.041)
		stencil(sill,Vector3(0,1.413,1.331),"WAYSTATION",0.146,WHITE)
		strut(sill,Vector3(0.715,0.485,1.124),Vector3(0.715,3.985,1.124),0.041,BRASS)
		strut(sill,Vector3(0.812,0.485,1.063),Vector3(0.812,3.985,1.063),0.028,STEEL)
		var frame := pivot(barrel,Vector3(side*1.912,0,-0.55))
		for k: float in [-1,1]:
			strut(frame,Vector3(k*0.478,0.37,-0.036),Vector3(k*0.478,3.967,-0.036),0.053,STEEL)
			strut(frame,Vector3(-side*0.911,1.409+k*0.533,0.39),Vector3(side*0.478,1.409-k*0.533,-0.078),0.039,ALLOY)
	for i in range(Cargo.RACK):
		var side := 1.0 if i%2 else -1.0
		var berth := pivot(barrel,Vector3(side*1.912,1.075+floori(i/2.0)*1.98,-1.042),PI)
		storage.append(berth)
		berth.rotation.z = PI*0.5
		plate(berth,Vector3(0,0,-0.45),Vector3(1.501,0.861,0.105),CARBON,0.033)
		for d: float in [-1,1]:
			block(berth,Vector3(0,d*0.413,-0.277),Vector3(1.52,0.065,0.402),ALLOY)
			block(berth,Vector3(0.628*d,0,-0.356),Vector3(0.074,0.775,0.098),HONEY)
		stencil(berth,Vector3(0,0,-0.393),"BERTH   /   0"+str(i+1),0.103,WHITE)
		instance_fittings(berth)
	instance_fittings(barrel,storage)
	add_child(loader)
	loader.build()
	instance_fittings(self,[relay,barrel,collar,loader])
	add_child(terminal)
	terminal.build()
	terminal.show_stock({})


func stocking(deployed: float, rack: Array, moving_index: int=-1) -> void:
	relay.position.y = lerpf(1.25,5.748,deployed)
	barrel.visible = deployed>0.001
	barrel.scale = Vector3(lerpf(0.24,1.0,deployed),maxf(0.014,deployed),lerpf(0.24,1.0,deployed))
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
				phase = lerpf(Loader.PUT,1.0,smoothstep(0,0.46,progress))
				deployed = smoothstep(0.23,1.0,progress)
	terminal.show_stock(t,o.get("fit",{}),phase,deployed,s.time)
	terminal.lockers(t.cold)
	stocking(deployed if loft else 1.0,t.rack,at if fetching else -1)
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
