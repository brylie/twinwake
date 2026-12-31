# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Local +Y points to the nose. A part begins at its upper socket.
const Exhaust := preload("res://game/world/exhaust.gd")
const Slipstream := preload("res://game/world/slipstream.gdshader")
const FlightAir := preload("res://game/model/recovery.gd")
const Trajectory := preload("res://game/model/orbit.gd")
const Modules := preload("res://game/world/equipment.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const Fairing := preload("res://game/world/lunar_fairing.gd")
const Station := preload("res://game/world/service_station.gd")
const Work := preload("res://game/model/maintenance.gd")
const BOOSTER_ENGINE_M := 1.15
const BOOSTER_NOSE_M := 1.08
var switchboard: Station
var equipment: Modules
var lander: Lark
var fairing: Fairing
var condensation: Array[MultiMeshInstance3D] = []
var parts: Array[Node3D] = []
var ports: Array[float] = []
var height := 0.0
var fore := 0.0
var radar_head: Node3D
var flame: Exhaust
var main_plumes: Array[Exhaust] = []
var crossfeed := false
var side_plumes: Array[Exhaust] = []
var jets: Array[MeshInstance3D] = []
var axial_jets: Array[MeshInstance3D] = []
var panel: Node3D
var latch: Node3D
var panel_light: MeshInstance3D
var disc: MeshInstance3D


func clear_parts() -> void:
	remove_meta(&"fittings_batched")
	for child: Node in get_children():
		child.free()
	parts.clear()
	ports.clear()
	side_plumes.clear()
	main_plumes.clear()
	condensation.clear()
	jets.clear()
	axial_jets.clear()
	panel = null
	latch = null
	panel_light = null
	disc = null
	radar_head = null
	equipment = null
	lander = null
	fairing = null
	fore = 0.0
	switchboard = null
	surfaces.clear()
	flame = null
	height = 0.0


func build(design: Dictionary, count: int, with_pair: bool = true) -> void:
	clear_parts()
	var service_index := -1
	var top := -1
	ports.append(0.0)
	for i in range(count):
		height += Assembly.length_m(design.parts[i])
		ports.append(-height)
	for i in range(count + 1):
		ports[i] += height * 0.5
	for i in range(count):
		var p: Dictionary = design.parts[i]
		var piece := Node3D.new()
		piece.name = "%s_%d" % [p.kind, p.id]
		piece.position.y = ports[i]
		add_child(piece)
		parts.append(piece)
		var r := Assembly.width_m(p) * 0.5
		var h := Assembly.length_m(p)
		coating = COATINGS[p.get("finish", "Porcelain")]
		match p.kind:
			"nose":
				if "lander" in design and p.id==Assembly.anchor(design.parts,"lander"):
					top = i
				nose(piece, r, h, top==i or not Assembly.kit(design, "port").is_empty(), top!=i, p.get("profile","ogive"))
			"command":
				pod(piece, r, h)
				pod_equipment(piece, design)
				if i+1<count and design.parts[i+1].kind=="tank":
					# The transition is part of the tank shoulder and separates with it.
					var neck := Assembly.width_m(design.parts[i+1])*0.5
					turn(piece,[neck,-h-0.302,neck+0.019,-h-0.303,r-0.061,-h-0.013,
						r-0.066,-h+0.019,neck,-h+0.019],ALLOY,0,64)
					belt(piece,-h-0.283,0.037,neck+0.057,INCONEL)
			"tank":
				tank(piece, r, h, "TW  /  %02d" % p.id)
				if p.get("option")=="composite":
					for zone: float in [0.23,0.5,0.77]:
						belt(piece,-h*zone,minf(0.113,h*0.061),r+0.006,INCONEL,3)
						belt(piece,-h*zone,0.017,r+0.008,STEEL)
				if design.has("kits") and Assembly.anchor(design.parts, "gravity") == p.get("id", -2):
					service_index = i
					instruments(piece, design, r, h)
			"decoupler":
				separator(piece, r, h)
				if i>=2 and design.parts[i-2].kind=="tank":
					belt(piece,-0.045,0.083,maxf(r,design.parts[i-2].diameter*0.5),STEEL)
				if i+1<count and design.parts[i+1].kind=="tank":
					belt(piece,-h+0.052,0.104,maxf(r,design.parts[i+1].diameter*0.5),ALLOY)
			"engine":
				engine(piece, r, h, p)
				if i + 1 < count and design.parts[i + 1].kind == "decoupler":
					var radius := maxf(0.90,Assembly.width_m(design.parts[i-1])*0.5) if i>0 else 0.9
					shroud(piece, h, design.parts[i+1].get("finish","Porcelain"),radius)
	if count>0 and design.parts[count-1].kind=="engine":
		outlets(self, -height / 2.0, design.parts[count-1], 1.0, main_plumes)
		flame = main_plumes[0]
	var pair := Assembly.kit(design, "radial")
	crossfeed = with_pair and pair.get("option")=="crossfeed"
	if with_pair and not pair.is_empty():
		var shape := Assembly.geometry(design)
		for side: int in [-1, 1]:
			var unit := side_unit(pair, side)
			unit.position = booster_base(side, shape.offset)
			var core_r := Assembly.width_m(Assembly.lookup(design, Assembly.anchor(design.parts, "radial"))) / 2.0
			var gap: float = shape.offset - core_r - pair.diameter * 0.5
			if crossfeed:
				for z in [-0.21,0.21]:
					var a := Vector3(side*(core_r-0.08),1.4-height/2,z)
					var b := a+Vector3(side*(gap+0.17),0,0)
					strut(self,a,b,0.046,BRASS)
					strut(self,a.lerp(b,0.42),a.lerp(b,0.58),0.067,STEEL)
			for y: float in [1.32, 0.94 + pair.length]:
				var x: float = side * (core_r + gap * 0.5)
				block(self, Vector3(x, y - height / 2, 0), Vector3(gap + 0.11, 0.33, 0.36), STEEL)
				block(self, Vector3(x, y - height / 2, 0.17), Vector3(gap + 0.09, 0.1, 0.07), HONEY)
	instance_fittings(self, [panel, panel_light, latch, radar_head])
	if top>=0:
		build_lunar_stage(parts[top],design.lander,design.parts[top].get("finish","Porcelain"))
	if count>=2 and design.parts[0].kind=="nose" and design.parts[1].kind=="command":
		switchboard = Station.new()
		add_child(switchboard)
		switchboard.position = Work.DESK+Vector3.UP*ports[0]-Vector3(0,0,0.093)
		switchboard.board()
		for aft: bool in [false,true]:
			for who: String in ["1","2"]:
				if aft and who=="2": continue
				var walk := preload("res://game/model/spacewalk.gd")
				var socket := walk.anchor(who,aft)+Vector3.UP*(ports[0]-walk.HATCH)
				var axis := Vector3(socket.x,0,socket.z).normalized()
				strut(self,socket-axis*0.148,socket,0.048,STEEL,18)
				strut(self,socket-axis*0.036,socket+axis*0.008,0.038,BRASS,16)
				strut(self,socket,socket+axis*0.013,0.026,SHADOW,16)
	if service_index >= 0 and not Modules.Payload.initial(design).kits.is_empty():
		var service: Dictionary = design.parts[service_index]
		equipment = Modules.new()
		add_child(equipment)
		equipment.mount(design, (ports[service_index] + ports[service_index+1]) * 0.5,
			ports[0], Assembly.width_m(service)*0.5, Assembly.length_m(service))


func build_lunar_stage(n: Node3D, stage: Dictionary, finish_name: String) -> void:
	lander = Lark.new()
	lander.name = "Lark_%d" % stage.id
	n.add_child(lander)
	lander.position.y = Size.LARK_ORIGIN
	lander.port_glass = port_glass
	lander.build(stage.payload,stage.get("manifest",{}))
	fairing = Fairing.new()
	fairing.name = "LaunchFairing"
	n.add_child(fairing)
	fairing.build(stage,COATINGS[finish_name])
	fore = Size.FAIRING_TIP
	var cap := pivot(fairing,Vector3.UP*fore)
	vapor(cap,fairing.radius,fore-Fairing.SHOULDER)


func docking_height() -> float:
	return height*0.5+(Size.LARK_FORE if lander and lander.visible else Size.COLLAR)


func plume(parent: Node3D, y: float) -> Exhaust:
	var jet := Exhaust.new()
	parent.add_child(jet)
	jet.position.y = y
	jet.visible = false
	return jet


# The same tooling pattern places the metal bell and the jet at each exit.
func pattern(p: Dictionary) -> Array[Vector3]:
	match p.get("motor","heron"):
		"kestrel": return [Vector3(-0.385,0,0),Vector3(0.385,0,0)]
		"osprey": return [Vector3(-0.35,0,0.35),Vector3(0.35,0,0.35),Vector3(-0.35,0,-0.35),Vector3(0.35,0,-0.35)]
	return [Vector3.ZERO]


func nozzle_radius(p: Dictionary) -> float:
	return {"swift":0.413,"kestrel":0.33,"ibis":0.604,"osprey":0.275,"heron":0.695,"pipit":0.52,"petrel":0.718}[p.get("motor","heron")]


func outlets(n: Node3D, y: float, p: Dictionary, scale_xz: float, jets_out: Array[Exhaust]) -> void:
	var size := nozzle_radius(p)/0.695
	for at: Vector3 in pattern(p):
		var jet := plume(n,y)
		jet.position += at*scale_xz
		jet.scale = Vector3(scale_xz*size,sqrt(size),scale_xz*size)
		jets_out.append(jet)


func fire(throttle: float, seconds: float, vacuum: float) -> void:
	if not is_instance_valid(flame):
		return
	for i in range(main_plumes.size()):
		main_plumes[i].burn(throttle if side_plumes.is_empty() or crossfeed else 0.0,seconds+i*3.958,vacuum)
	for i in range(side_plumes.size()):
		side_plumes[i].burn(throttle,seconds+i*7.916,vacuum)


func vapor(n: Node3D, r: float, h: float, profile: String="ogive") -> void:
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.use_custom_data = true
	cloud.mesh = QuadMesh.new()
	cloud.instance_count = 132
	for i in range(cloud.instance_count):
		cloud.set_instance_transform(i,Transform3D.IDENTITY)
		cloud.set_instance_custom_data(i,Color(fposmod(i*0.7351,1),fposmod(i*0.4167,1),fposmod(i*0.61803399,1),fposmod(i*0.176611,1)))
	var shock := MultiMeshInstance3D.new()
	shock.multimesh = cloud
	shock.custom_aabb = AABB(Vector3(-2*r,-3.3*h,-2*r),Vector3(4*r,3.8*h,4*r))
	n.add_child(shock)
	var layer := ShaderMaterial.new()
	layer.shader = Slipstream
	layer.set_shader_parameter("height",h)
	layer.set_shader_parameter("radius",r)
	layer.set_shader_parameter("profile",-1 if profile=="dome" else (1 if profile=="point" else 0))
	layer.set_shader_parameter("vapor",FinishNoise.volume())
	layer.render_priority = 1
	shock.material_override = layer
	shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shock.visible = false
	condensation.append(shock)


func nose(n: Node3D, r: float, h: float, docking: bool=false, exposed: bool=true, profile: String="ogive") -> void:
	if exposed: vapor(n,r,h,profile)
	if docking:
		var shoulder: Vector3 = {"dome":Vector3(0.90,0.98,1.0),"point":Vector3(0.54,0.76,0.94)}.get(profile,Vector3(0.76,0.93,0.995))
		turn(n,[0.236,-0.022, 0.383,-0.024, 0.392,-0.057, 0.433,-0.16*h, r*shoulder.x,-h*0.39,
			r*shoulder.y,-h*0.66, r*shoulder.z,-h*0.91, r,-h+0.009, 0,-h+0.009],coating,1)
		belt(n,-0.085,0.036,0.42,INCONEL)
		belt(n,-h+0.045,0.064,r+0.005,ALLOY)
		fasteners(n,30,-h+0.048,r+0.007,0.017,STEEL,true)
		port(n,Vector3.UP*0.10)
		# Recess the docking target into the pressure hatch. Its four
		# painted quadrants stay fixed to the ship, behind the sight.
		var hatch := pivot(n,Vector3.UP*0.023)
		ring(hatch,0.0,0.009,0.238,INCONEL)
		turn(hatch,[0.192,0.012,0.223,0.012,0.226,0.004],STEEL,0,48)
		fasteners(hatch,24,0.014,0.208,0.006,ALLOY)
		ring(hatch,0.008,0.007,0.183,CARBON)
		for i in range(4):
			var quadrant := pivot(hatch,Vector3.ZERO,PI*0.5*i)
			block(quadrant,Vector3(0,0.014,0.132),Vector3(0.013,0.004,0.093),WHITE)
			var sector := pivot(quadrant,Vector3.ZERO,0.164)
			turn(sector,[0.139,0.017,0.154,0.017,0.154,0.012],WHITE if i%2==0 else HONEY,0,16,PI/2-0.328)
		belt(hatch,0.017,0.008,0.056,ALLOY,0,0.009)
		ring(hatch,0.017,0.009,0.018,HONEY,true)
		instance_fittings(hatch)
		for i in range(6):
			var lug := pivot(n,Vector3.ZERO,i*TAU/6)
			plate(lug,Vector3(0,0.049,0.376),Vector3(0.103,0.046,0.055),INCONEL,0.01)
		return
	var shape := [0.0,0.0]
	for i in range(25):
		var t := i/24.0
		var radius := r*Assembly.nose_radius(profile,t)
		shape.append_array([maxf(0.022,radius),-0.007-t*(h-0.014)])
	turn(n,shape,coating,1)
	var tip := r*Assembly.nose_radius(profile,1.0/24.0)
	turn(n,[0,0.009, 0.026,0.006, tip*0.46,-0.009, tip*0.88,-h*0.034],INCONEL)
	belt(n,-h+0.043,0.068,r+0.005,ALLOY)
	belt(n,-h+0.012,0.021,r+0.011,DARK)
	fasteners(n,40,-h+0.043,r+0.005,0.015,STEEL,true)
	# Lightning diverters follow the curvature of the fairing.
	for i in range(6):
		var a := i*TAU/6.0
		var rail := pivot(n,Vector3.ZERO,a)
		var prev := Vector3.ZERO
		for j in range(1,25,2):
			var t := j/24.0
			var radius := r*Assembly.nose_radius(profile,t)
			var p := Vector3(0,-0.007-t*(h-0.014),radius+0.002)
			if j > 1:
				strut(rail,prev,p,0.0045,SILVER,6)
			prev = p


func pod(n: Node3D, r: float, h: float) -> void:
	# The inner liner in the hangar section uses the same floor and bore.
	# External frames sit proud of a pressure barrel with an inset belt.
	turn(n,[0,-0.012, Size.NOSE_RADIUS,-0.012, r-0.032,-0.154, r-0.026,-0.404,
		r-0.034,-1.152, r,-1.29, r,-h+0.058, r-0.047,-h+0.014, 0,-h+0.011],coating,1)
	turn(n,[r-0.048,-0.395, r-0.005,-0.428, r,-0.501,
		r,-1.122, r-0.012,-1.161, r-0.038,-1.194],CARBON,1)
	belt(n,-0.424,0.023,r,STEEL)
	belt(n,-1.156,0.029,r,SILVER)
	belt(n,-h+0.337,0.105,r+0.013,SHADOW,6)
	fasteners(n,56,-h+0.318,r+0.012,0.024,SILVER,true)
	# Two transfer doors, with pressure seals, recessed latches and a paired
	# set of handrails. The front drive is to the left of the lower sill.
	for d: int in [-1,1]:
		var door := pivot(n,Vector3.ZERO,0 if d==1 else PI)
		var hatch := pivot(door,Vector3(0,-1.00,r+0.004))
		plate(hatch,Vector3.ZERO,Vector3(0.984,1.235,0.103),STEEL,0.282,0.86)
		plate(hatch,Vector3(0,0,0.048),Vector3(0.902,1.157,0.067),SHADOW,0.254,0.86)
		plate(hatch,Vector3(0,0,0.079),Vector3(0.865,1.123,0.042),coating,0.23,0.88)
		for y: float in [-0.279,0.262]:
			plate(hatch,Vector3(0.427,y,0.072),Vector3(0.141,0.096,0.082),ALLOY,0.018)
			var pin := pivot(hatch,Vector3(0.422,y,0.115))
			ring(pin,0,0.141,0.023,INCONEL)
		strut(hatch,Vector3(0.244,-0.381,0.128),Vector3(0.343,-0.381,0.128),0.019,OXIDE)
		stencil(hatch,Vector3(0,-0.449,0.103),"T W I N W A K E",0.048,SHADOW if coating!=CARBON else WHITE)
		for side: int in [-1,1]:
			var rail := pivot(door,Vector3.ZERO,side*0.49)
			for y: float in [-0.587,-1.283]:
				strut(rail,Vector3(0,y,r-0.026),Vector3(0,y,r+0.098),0.018,STEEL)
			strut(rail,Vector3(0,-0.587,r+0.098),Vector3(0,-1.283,r+0.098),0.019,BRASS)
	port_glass.shader = PortGlass
	port_glass.set_shader_parameter("vapor",FinishNoise.volume())
	for i in range(6):
		var mount := pivot(n,Vector3.ZERO,i*TAU/6)
		var frame := pivot(mount,Vector3(0,-0.815,r+(0.119 if i in [0,3] else 0.012)))
		frame.rotation.x = -0.012
		var w := 0.528 if i in [0,3] else 0.459
		plate(frame,Vector3.ZERO,Vector3(w+0.108,0.507,0.112),STEEL,0.112,0.85)
		plate(frame,Vector3(0,0,0.057),Vector3(w+0.049,0.462,0.031),ALLOY,0.107,0.85)
		plate(frame,Vector3(0,0,0.071),Vector3(w,0.419,0.031),SHADOW,0.089,0.85)
		var glass := plate(frame,Vector3(0,0,0.085),Vector3(w-0.044,0.362,0.017),GLASS,0.081,0.85)
		glass.material_override = port_glass
		for side: int in [-1,1]:
			for j in range(5):
				var y := (j-2.0)*0.065
				var x := ((w+0.084)*0.461-0.082*y)*side
				strut(frame,Vector3(x,y,0.050),Vector3(x,y,0.064),0.008,INCONEL,6)
		if i not in [0,3]:
			var vents := pivot(mount,Vector3(0,-1.471,r+0.008))
			plate(vents,Vector3.ZERO,Vector3(0.326,0.178,0.043),STEEL)
			for j in range(6):
				block(vents,Vector3(0,j*0.023-0.056,0.023),Vector3(0.251,0.011,0.006),SHADOW)
			for y: float in [-1.794,-1.711]:
				radial(mount,0,y,r+0.008,Vector3(0.24,0.018,0.016),OXIDE)

	for i in range(4):
		var a := i * PI / 2.0 + PI / 4.0
		var block_frame := pivot(n, Vector3.ZERO, a)
		plate(block_frame,Vector3(0,-Size.JET,r+0.006),Vector3(0.216,0.242,0.113),STEEL,0.037)
		var nozzle := pivot(block_frame,Vector3(0,-Size.JET,r+0.061))
		nozzle.rotation.x = -PI / 2.0
		turn(nozzle,[0.038,0, 0.062,-0.083, 0.074,-0.09, 0.076,-0.084, 0.048,0],INCONEL,0,24)
		ring(nozzle,0,0.012,0.05,SHADOW)
		var jet := cylinder(n, -Size.JET, 0.72, 0.070, 0.005, Color("9ddcff"), true, 12)
		jet.position = Vector3(sin(a)*(r+0.501),-Size.JET,cos(a)*(r+0.501))
		jet.rotation = Vector3(-PI / 2,a,0)
		jet.visible = false
		jets.append(jet)
		for sign_y: float in [-1,1]:
			var axial := pivot(block_frame,Vector3(0,-Size.JET+0.117*sign_y,r+0.018))
			if sign_y>0: axial.rotation.x = PI
			turn(axial,[0.024,0, 0.041,-0.057, 0.046,-0.057, 0.029,0],INCONEL,0,16)
			var wisp := cylinder(axial,-0.31,0.52,0.045,0.003,Color("9ddcff"),true,10)
			wisp.visible = false
			axial_jets.append(wisp)


func pod_equipment(n: Node3D, design: Dictionary) -> void:
	var r := Size.POD_RADIUS
	if not Assembly.kit(design, "cabin").is_empty():
		for side: int in [-1,1]:
			var badge := pivot(n,Vector3.ZERO,side*PI/2)
			plate(badge,Vector3(0,-0.798,r+0.009),Vector3(0.318,0.344,0.046),CERAMIC,0.044)
			stencil(badge,Vector3(0,-0.706,r+0.034),"CREW  4",0.051,CARBON)
			for j in range(4):
				block(badge,Vector3((j-1.5)*0.065,-0.839,r+0.036),Vector3(0.049,0.118,0.012),OXIDE)
	if not Assembly.kit(design, "chute").is_empty():
		belt(n,-0.098,0.184,r+0.013,coating,1,0.051)
		for i in range(12):
			var a := TAU*i/12
			radial(n,a,-0.106,r+0.012,Vector3(0.056,0.14,0.032),INCONEL)
			radial(n,a,-0.079,r+0.027,Vector3(0.041,0.06,0.012),SILVER)
		belt(n,-0.211,0.045,r+0.011,DARK,0,0.05)
		belt(n,-0.237,0.018,r+0.006,OXIDE)
	if not Assembly.kit(design,"shield").is_empty():
		var b := -Size.POD
		var rim := Size.SHIELD
		belt(n,b+0.203,0.06,r+0.025,ALLOY,0,0.052)
		disc = turn(n,[r-0.031,b+0.161, rim-0.014,b+0.161, rim,b+0.118, rim-0.014,b+0.04,
			0.937*r,b-0.029, 0.818*r,b-0.081, 0.647*r,b-0.118, 0.371*r,b-0.142, 0,b-0.151],Color("58382e"),6)
		belt(n,b+0.13,0.022,rim+0.002,INCONEL)
		fasteners(n,54,b+0.20,r+0.026,0.018,STEEL,true)


func build_capsule(design: Dictionary) -> void:
	clear_parts()
	coating = COATINGS[design.parts[1].get("finish","Porcelain")]
	height = Size.POD
	var piece := pivot(self,Vector3.UP*height*0.5)
	pod(piece,Size.POD_RADIUS,height)
	pod_equipment(piece,design)
	turn(piece,[0,0.329, 0.426,0.329, 0.462,0.298, 0.48,0.173, 1.24,0.036, Size.NOSE_RADIUS,-0.024],ALLOY,1)
	belt(piece,0.244,0.089,0.491,DARK)
	belt(piece,0.302,0.052,0.473,INCONEL)
	ring(piece,0.333,0.022,0.37,SHADOW)
	turn(piece,[0,0.367, 0.187,0.365, 0.259,0.36, 0.279,0.38, 0.314,0.38, 0.323,0.364, 0.327,0.336],ALLOY,4)
	fasteners(piece,18,0.38,0.298,0.024,DARK)
	for x: float in [-0.121,0.121]:
		strut(piece,Vector3(x,0.364,-0.096),Vector3(x,0.385,0.082),0.014,STEEL)
	strut(piece,Vector3(-0.129,0.387,0.05),Vector3(0.129,0.387,0.05),0.017,INCONEL)
	fasteners(piece,24,0.34,0.402,0.027,STEEL)
	for i in range(8):
		var brace := radial(piece,i*PI/4,0.104,0.864,Vector3(0.056,0.72,0.042),STEEL)
		brace.rotate_object_local(Vector3.RIGHT,-1.39)
	instance_fittings(piece)


func booster_base(side: int, offset: float) -> Vector3:
	return Vector3(side * offset, -height * 0.5, 0)


func side_unit(pair: Dictionary, side: int) -> Node3D:
	coating = COATINGS[pair.get("finish","Porcelain")]
	var unit := pivot(self)
	var r: float = pair.diameter*0.5
	var motor := pivot(unit,Vector3.UP*BOOSTER_ENGINE_M)
	engine(motor,r,BOOSTER_ENGINE_M,pair)
	var casing := pivot(unit,Vector3.UP*(BOOSTER_ENGINE_M+pair.length))
	tank(casing,r,pair.length,"R  /  01" if side < 0 else "R  /  02")
	if Assembly.solid(pair):
		var bands := maxi(2,roundi(pair.length/0.55))
		for i in range(1,bands):
			var y: float = -pair.length*i/bands
			belt(casing,y,0.124,r+0.009,CARBON)
			belt(casing,y,0.067,r+0.014,HONEY)
			fasteners(casing,20,y,r+0.018,0.021,STEEL,true)
	var cap := pivot(unit,Vector3.UP*(casing.position.y+BOOSTER_NOSE_M))
	nose(cap,r,BOOSTER_NOSE_M)
	for edge: float in [1.32,casing.position.y-0.21]:
		belt(unit,edge,0.081,r+0.035,STEEL,0,0.042)
		block(unit,Vector3(-side*r,edge,0),Vector3(0.14,0.33,0.29),INCONEL)
		block(unit,Vector3(-side*r,edge,0.14),Vector3(0.14,0.081,0.052),OXIDE)
	outlets(unit,0.0,pair,r/0.825,side_plumes)
	instance_fittings(unit)
	return unit


func shroud(node: Node3D, h: float, finish_name: String = "Porcelain", radius: float=0.9) -> void:
	var n := pivot(node)
	n.scale = Vector3(radius/0.9,1,radius/0.9)
	# Hollow interstage stays with the departing core. The dark inward
	# surface and rolled lips never cover the exposed pressure dome.
	turn(n,[0.849,-0.008, 0.87,-0.010, 0.876,-0.028, 0.89,-h+0.036, 0.884,-h+0.012, 0.841,-h+0.007],COATINGS[finish_name],1)
	turn(n,[0.884,-h+0.011, 0.84,-h+0.012, 0.839,-h+0.028, 0.813,-0.036, 0.821,-0.007, 0.85,-0.008],STEEL,1)
	belt(n,-0.048,0.066,0.887,SILVER)
	belt(n,-h+0.069,0.106,0.903,CARBON)
	fasteners(n,48,-0.005,0.851,0.022,SILVER)
	for i in range(32):
		radial(n,i*TAU/32,-h*0.5,0.883,Vector3(0.024,h-0.22,0.027),ALLOY)
	for i in range(8):
		radial(n,i*TAU/8,-h*0.5,0.89,Vector3(0.078,h-0.2,0.034),STEEL)
		radial(n,i*TAU/8,-h*0.5,0.825,Vector3(0.044,h-0.09,0.026),INCONEL)
	instance_fittings(n)


func instruments(n: Node3D, design: Dictionary, r: float, h: float) -> void:
	panel = pivot(n,Vector3(0,-h/2,r+0.039))
	plate(panel,Vector3.ZERO,Vector3(0.61,0.455,0.106),CARBON,0.051)
	plate(panel,Vector3(0,0,0.048),Vector3(0.569,0.414,0.056),ALLOY,0.032)
	plate(panel,Vector3(-0.063,-0.01,0.082),Vector3(0.279,0.31,0.023),STEEL,0.047)
	plate(panel,Vector3(-0.063,-0.01,0.093),Vector3(0.226,0.262,0.021),SHADOW,0.061)
	for side: int in [-1,1]:
		for j in range(5):
			var x := 0.254*side
			var y := (j-2.0)*0.084
			strut(panel,Vector3(x,y,0.074),Vector3(x,y,0.085),0.012,INCONEL,6)
		var xx := side*0.354
		for y: float in [-0.181,0.181]:
			strut(panel,Vector3(xx,y,-0.174),Vector3(xx,y,0.063),0.024,STEEL)
		strut(panel,Vector3(xx,-0.19,0.06),Vector3(xx,0.19,0.06),0.021,BRASS)
	latch = pivot(panel,Vector3(-0.063,-0.01,0.118))
	strut(latch,Vector3(0,0,-0.023),Vector3(0,0,0.026),0.066,SILVER)
	strut(latch,Vector3(0,0,0.024),Vector3(0,0,0.038),0.044,STEEL,12)
	strut(latch,Vector3(0,0,0.03),Vector3(0,0,0.045),0.034,INCONEL,6)
	strut(latch,Vector3(0,0,0.032),Vector3(0,0,0.046),0.021,SHADOW,6)
	block(latch,Vector3(0.052,0,0.028),Vector3(0.022,0.009,0.003),OXIDE)
	stencil(panel,Vector3(0.152,0.128,0.083),"SCI",0.032,SHADOW)
	plate(panel,Vector3(0.152,0,0.083),Vector3(0.102,0.165,0.027),CARBON)
	panel_light = block(panel,Vector3(0.152,0.036,0.1),Vector3(0.067,0.054,0.014),MINT,true)
	for j in range(3):
		block(panel,Vector3(0.152,-0.019-j*0.019,0.098),Vector3(0.054,0.008,0.005),SILVER)
	stencil(panel,Vector3(0.152,-0.134,0.083),"LOCK",0.022,SHADOW)
	for side: int in [-1,1]:
		if Assembly.kit(design,"gravity" if side < 0 else "light").is_empty():
			continue
		var package := pivot(n,Vector3(0,-h*0.5,0),side*0.96)
		plate(package,Vector3(0,0,r),Vector3(0.322,0.464,0.18),STEEL,0.048)
		plate(package,Vector3(0,0,r+0.108),Vector3(0.282,0.388,0.064),BRASS if side > 0 else SILVER,0.035)
		if side > 0:
			for i in range(6):
				block(package,Vector3(0,-0.139+i*0.055,r+0.141),Vector3(0.234,0.048,0.015),Color("1a3656"))
		else:
			strut(package,Vector3(0,0,r+0.129),Vector3(0,0,r+0.172),0.108,DARK,36)
			strut(package,Vector3(0,0,r+0.17),Vector3(0,0,r+0.18),0.075,INCONEL,36)
			block(package,Vector3(0,0,r+0.18),Vector3(0.076,0.013,0.009),MINT,true)
	if not Assembly.kit(design,"mapper").is_empty():
		var radar := pivot(n,Vector3(0,-h*0.74,0),-2.12)
		plate(radar,Vector3(0,0,r+0.022),Vector3(0.346,0.455,0.129),STEEL)
		strut(radar,Vector3(0,0,r+0.08),Vector3(0,0,r+0.27),0.074,ALLOY)
		radar_head = pivot(radar,Vector3(0,0,r+0.27))
		radar_head.rotation.x = PI/2.0
		if Assembly.kit(design,"mapper").get("option")=="swath":
			for side: int in [-1,1]:
				strut(radar_head,Vector3.ZERO,Vector3(side*0.34,0,0),0.027,STEEL)
				plate(radar_head,Vector3(side*0.36,0,0),Vector3(0.16,0.049,0.41),ALLOY)
				for k in range(5):
					block(radar_head,Vector3(side*0.36,0.026,0.072*(k-2)),Vector3(0.13,0.012,0.049),DARK)
		turn(radar_head,[0,0.005, 0.09,0.014, 0.185,0.039, 0.248,0.081, 0.262,0.09,
			0.26,0.067, 0.15,0.002, 0.046,-0.034, 0,-0.039],ALLOY,4,40)
		belt(radar_head,0.083,0.023,0.267,INCONEL)
		for j in range(3):
			var a := j*TAU/3.0
			strut(radar_head,Vector3(sin(a)*0.252,0.08,cos(a)*0.252),Vector3.UP*0.246,0.008,STEEL)
		ring(radar_head,0.237,0.073,0.034,BRASS)
		ring(radar_head,0.276,0.013,0.028,DARK)


func work_point(suit: Dictionary, w: Dictionary) -> Vector3:
	# Return the physical contact in ship coordinates. The hand, the
	# carried tool and the local HUD all use the same point.
	if suit.station=="desk" and switchboard:
		return to_local(switchboard.lever.to_global(Vector3(0,0,0.091)))
	if suit.station=="site":
		match w.kind:
			"wing": return to_local(equipment.hinge_lock.to_global(Vector3(0,0,0.035)))
			"kite": return to_local(equipment.antenna_lock.global_position)
			"panel": return to_local(latch.to_global(Vector3(0,0,0.046)))
	return Vector3(suit.tx,suit.ty+height*0.5-preload("res://game/model/spacewalk.gd").HATCH,suit.tz)


func animate_systems(s: Dictionary, seconds: float) -> void:
	if lander:
		var age: float = s.time-s.ops.fairing_at if s.ops.fairing_at>=0.0 else -1.0
		fairing.separate(age)
		lander.visible = not s.ops.lander_gone
		fore = Size.FAIRING_TIP if age<0 else Size.LARK_FORE
		if not lander.visible:
			fore = 0.0
			fairing.visible = false
		elif "manifest" in s.ops and "expedition" in s:
			lander.stow(Modules.Payload.Cargo.aboard(s))
	if switchboard:
		switchboard.update(s.work)
	if equipment:
		equipment.animate(s)
	var q := 0.0
	if s.body == Trajectory.HOME:
		q = 0.5*FlightAir.density(Trajectory.distance(s)-Trajectory.R)*Trajectory.speed(s)**2
	for i in range(condensation.size()):
		var cone := condensation[i]
		cone.visible = q > 185.0 and not s.impacted
		if cone.visible:
			cone.material_override.set_shader_parameter("load",smoothstep(185.0,1260.0,q))
			cone.material_override.set_shader_parameter("time",seconds+3.83*i)
	if is_instance_valid(radar_head):
		radar_head.rotation.x = PI/2.0 + s.beam*0.40 + 0.08*sin(s.time*0.65)
	if is_instance_valid(panel):
		var loose: bool = s.panel in ["loose","inspected"] and s.work.kind=="panel" and not s.work.fastened and s.training.id!="eva" and s.training.id!="service"
		panel.rotation.x = -absf(Work.deflection(s.work)) if loose else 0.0
		latch.rotation.z = Work.crank(s.work) if s.work.kind=="panel" else 0.0
		panel_light.material_override = material(ORANGE if loose else MINT,true)
	for i in range(jets.size()):
		var strength: float = s.rcs.jet_pitch*(1 if i < 2 else -1) + s.rcs.jet_heading*(1 if i in [0,3] else -1)
		strength += s.ops.translation*(1.0 if i<2 else -1.0)
		strength += s.ops.jet_side*(1.0 if i in [1,2] else -1.0)
		jets[i].visible = s.lander.is_empty() and s.mode == "manual" and strength > 0.045 and sin(seconds*29) > -0.65
		jets[i].scale.y = clampf(absf(strength),0.25,1.0)
		var a := i*PI/2.0+PI/4.0
		var radius := Size.POD_RADIUS+0.146+0.36*jets[i].scale.y
		jets[i].position = Vector3(sin(a)*radius,-Size.JET,cos(a)*radius)
	for i in range(axial_jets.size()):
		var kick: float = s.ops.jet_ahead*(1 if i%2==0 else -1)
		axial_jets[i].visible = kick>0.04 and sin(seconds*26.0+PI*((i>>1)%2))>-0.53
		axial_jets[i].scale.y = clampf(absf(kick),0.30,1.0)
		axial_jets[i].position.y = -0.052-0.26*axial_jets[i].scale.y


func tank(n: Node3D, r: float, h: float, code: String) -> void:
	# Two turned surfaces meet below the split line. No cap shares a
	# depth plane with a rim, even when the tank is seen axially.
	var recess := minf(0.27,0.20*h)
	turn(n,[r*0.928,-recess-0.053, r*0.935,-0.026, r*0.945,-0.005, r-0.021,-0.005,
		r-0.004,-0.027, r,-0.044, r,-h+0.038, r-0.021,-h+0.011, 0,-h+0.011],coating,2,80)
	turn(n,[0,-0.054, r*0.22,-0.058, r*0.42,-recess*0.29-0.029, r*0.64,-recess*0.5,
		r*0.79,-recess*0.704, r*0.908,-recess*0.95, r*0.947,-recess-0.014],ALLOY,4,80)
	belt(n,-0.044,0.066,r+0.014,STEEL,0,0.036)
	belt(n,-h+0.068,0.098,r+0.016,STEEL,0,0.042)
	belt(n,-0.088,0.021,r+0.009,ALLOY)
	belt(n,-h+0.134,0.024,r+0.008,ALLOY)
	fasteners(n,56,-0.004,r*0.965,0.022,SILVER)
	fasteners(n,42,-h+0.068,r+0.016,0.024,ALLOY,true)
	ring(n,-0.052,0.031,0.19,STEEL)
	ring(n,-0.029,0.019,0.113,INCONEL)
	fasteners(n,10,-0.036,0.151,0.026,SILVER)
	for j in range(8):
		var at := pivot(n,Vector3.ZERO,j*TAU/8)
		strut(at,Vector3(0,-0.055,0.17),Vector3(0,-0.058,r*0.47),0.011,INCONEL)
		strut(at,Vector3(0,-0.058,r*0.47),Vector3(0,-recess*0.75,r*0.9),0.012,INCONEL)
		var connector := pivot(at,Vector3(0,-recess*0.71,r*0.832))
		ring(connector,0,0.054,0.052,STEEL)
		ring(connector,0.032,0.024,0.038,BRASS)
	# Feed lines, paired cable trays and clamps. The same scale is kept
	# when a player changes the length or diameter in the hangar.
	for i in range(4):
		var a := i*PI*0.5+0.666
		var track := pivot(n,Vector3.ZERO,a)
		var y1 := -0.117
		var y2 := -h+0.16
		strut(track,Vector3(0,y1,r+0.017),Vector3(0,y2,r+0.017),0.027,INCONEL)
		strut(track,Vector3(0.046,y1,r+0.013),Vector3(0.046,y2,r+0.013),0.012,SILVER)
		var clamps := maxi(2,roundi((h-0.3)/0.42))
		for j in range(clamps):
			var y := lerpf(y1-0.048,y2+0.043,float(j)/(clamps-1))
			block(track,Vector3(0.015,y,r+0.024),Vector3(0.105,0.034,0.058),STEEL)
			block(track,Vector3(0.015,y,r+0.053),Vector3(0.091,0.022,0.009),ALLOY)
	for a: float in [0.0,PI]:
		var decal := pivot(n,Vector3.ZERO,a)
		var ink := CERAMIC if coating in [CARBON,OXIDE] else DARK
		if h >= 2.85:
			stencil(decal,Vector3(0,-h*0.49,r+0.006),"T W I N W A K E",minf(0.139,h*0.034),ink,PI/2)
		if h > 1.58:
			stencil(decal,Vector3(0,-h*0.746,r+0.009),code,0.044,ink)
		if h > 1.25:
			var tag := pivot(n,Vector3.ZERO,a+0.391)
			plate(tag,Vector3(0,-h*0.24,r),Vector3(0.177,0.087,0.017),STEEL,0.013)
			stencil(tag,Vector3(0,-h*0.24,r+0.012),"LOX",0.031,CERAMIC)


func separator(n: Node3D, r: float, h: float) -> void:
	turn(n,[r-0.085,-h, r-0.085,-0.02, r-0.073,-0.006, r-0.018,-0.006,
		r,-0.024, r,-h+0.024, r-0.022,-h+0.011, r-0.087,-h+0.011],STEEL,1)
	belt(n,-0.069,0.066,r+0.018,ALLOY)
	belt(n,-h+0.069,0.066,r+0.018,ALLOY)
	belt(n,-h*0.5,0.115,r+0.006,coating)
	for i in range(16):
		var a := i*TAU/16
		radial(n,a,-h/2,r+0.016,Vector3(0.061,h*0.79,0.043),INCONEL)
		radial(n,a,-h/2,r+0.037,Vector3(0.078,h*0.27,0.031),OXIDE)


func engine(n: Node3D, r: float, h: float, p: Dictionary) -> void:
	var barrel := pivot(n)
	barrel.scale.x = r/0.825
	barrel.scale.z = barrel.scale.x
	if p.get("motor","heron")!="heron":
		powerhead(barrel,p,h)
		return
	turn(barrel,[0,-0.012,0.784,-0.012,0.817,-0.033,0.806,-0.104,0.65,-0.164,0.433,-0.208,0.395,-0.24,0,-0.247],coating,1)
	belt(barrel,-0.068,0.073,0.829,STEEL)
	fasteners(barrel,40,-0.057,0.83,0.026,ALLOY,true)
	ring(barrel,-0.266,0.172,0.337,STEEL)
	belt(barrel,-0.246,0.046,0.357,INCONEL)
	belt(barrel,-0.332,0.031,0.352,BRASS)
	var bell := [0.254,-0.287,0.222,-0.353,0.24,-0.409,0.298,-0.471,0.37,-0.538,
		0.456,-0.647,0.532,-0.782,0.604,-0.943,0.652,-1.068,0.675,-h+0.015]
	turn(barrel,bell,INCONEL,3)
	var inner := []
	for i in range(bell.size()-2,-1,-2):
		inner.append_array([bell[i]-0.019,bell[i+1]])
	inner.append_array([0,-0.286])
	turn(barrel,inner,SHADOW,3)
	for j in [6,10,14,16]:
		belt(barrel,bell[j+1],0.023,bell[j]+0.019,ALLOY,0,0.036)
	turn(barrel,[0.65,-h+0.059,0.688,-h+0.043,0.695,-h+0.009,0.684,-h,0.653,-h,0.646,-h+0.034],STEEL)
	for i in range(12):
		var a := i*TAU/12
		var manifold := pivot(barrel,Vector3.ZERO,a)
		var tint := BRASS if i%3 == 1 else ALLOY
		strut(manifold,Vector3(0,-0.13,0.682),Vector3(0.043,-0.542,0.375),0.021,STEEL)
		strut(manifold,Vector3(0,-0.155,0.49),Vector3(0,-0.32,0.49),0.037,tint)
		strut(manifold,Vector3(0,-0.32,0.49),Vector3(0,-0.461,0.29),0.031,tint)
		if i%2 == 0:
			var pump := pivot(manifold,Vector3(-0.103,-0.289,0.543))
			ring(pump,0,0.229,0.067,STEEL)
			ring(pump,-0.074,0.046,0.076,ALLOY)


func powerhead(barrel: Node3D, p: Dictionary, h: float) -> void:
	# All inline engines share a flanged 1.65 m mount. The single-bell
	# variants have exposed feed lines, the clusters a common manifold.
	var large: bool = p.motor in ["ibis","petrel"]
	var tint := BRASS if large else OXIDE
	turn(barrel,[0,0, 0.78,0, 0.821,-0.023, 0.821,-0.081, 0.776,-0.119, 0.72,-0.145, 0,-0.145],coating,1)
	belt(barrel,-0.067,0.042,0.826,STEEL)
	fasteners(barrel,36,-0.065,0.832,0.023,ALLOY,true)
	belt(barrel,-0.128,0.042,0.739,tint)
	ring(barrel,-0.168,0.052,0.607,DARK)
	var radius := nozzle_radius(p)
	var neck := -0.36 if large else (-0.55 if p.motor=="swift" else -0.61)
	for at: Vector3 in pattern(p):
		var head := pivot(barrel,at)
		head.name = "Nozzle"+str(barrel.get_child_count())
		var throat := radius*0.39
		ring(head,(neck-0.155)*0.5,-neck-0.15,throat,STEEL)
		for j in range(3):
			belt(head,lerpf(-0.218,neck,0.45*j),0.032,throat+0.026,BRASS if j==1 else ALLOY)
		for j in range(6):
			var mount := pivot(head,Vector3.ZERO,TAU*j/6.0)
			strut(mount,Vector3(0,-0.139,radius*0.89),Vector3(0,neck+0.012,throat),0.015,ALLOY)
			if j%2==0:
				strut(mount,Vector3(0,-0.145,radius*0.67),Vector3(0,neck+0.094,radius*0.67),0.024,tint)
				strut(mount,Vector3(0,neck+0.094,radius*0.67),Vector3(0,neck+0.05,throat),0.023,tint)
		var wall := [throat,neck+0.041, throat*0.77,neck-0.026, radius*0.42,neck-0.091,
			radius*0.61,lerpf(neck,-h,0.39), radius*0.78,lerpf(neck,-h,0.62),
			radius*0.905,lerpf(neck,-h,0.85),radius,-h]
		turn(head,wall,INCONEL,3,48)
		var liner := []
		for j in range(wall.size()-2,-1,-2):
			liner.append_array([wall[j]-0.016,wall[j+1]])
		liner.append_array([0,neck])
		turn(head,liner,SHADOW,3,48)
		for j in [6,8,10,12]:
			belt(head,wall[j+1]+0.012,0.024,wall[j]+0.009,ALLOY if j!=10 else STEEL,0,0.024)
		if large:
			belt(head,-h+0.035,0.046,radius+0.005,BRASS)
		if p.motor=="petrel":
			for i in range(8):
				var vane := pivot(head,Vector3.ZERO,TAU*i/8)
				strut(vane,Vector3(0,neck,throat),Vector3(0,-h+0.091,radius*0.966),0.012,STEEL)
	if p.motor=="swift":
		for side: int in [-1,1]:
			var pump := pivot(barrel,Vector3(side*0.507,-0.31,0.085))
			ring(pump,0,0.278,0.106,STEEL)
			belt(pump,0,0.069,0.118,OXIDE)
			strut(pump,Vector3(0,-0.112,0),Vector3(-side*0.309,-0.184,0),0.039,ALLOY)
