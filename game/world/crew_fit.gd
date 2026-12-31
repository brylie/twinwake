# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/studio.gd"
## Orthographic cabin section. No resizing of people, even in the four-seat
## arrangement. The cut faces expose the liner, floor and pressure barrier.
const Size := Assembly.Size
const Suit := preload("res://game/world/suit.gd")
const Trail := preload("res://game/world/trail.gd")
const Rover := Trail.Rover
const DISPLAY := Rect2(26,104,896,608)
const BASE := Vector3(-0.74,0,0)
const STAND := Vector3(1.47,0,0)
const FRONT_SPAN := 3.78
const OVERHEAD_SPAN := 4.82
var crew: Array[Suit] = []
var reference: Suit
var plinth: Node3D
var vehicle: Trail
var parked := {}
var level := Trail.Ground.new()
var type := ""
var shell: Node3D
var seats := 0
var clear_height := 0.0
var bore := 0.0
var diameter := 0.0
var floor_level := 0.0
var length_m := 0.0
var front_zoom := BAY_SPAN/FRONT_SPAN


func start() -> void:
	setup(Vector2i(DISPLAY.size))
	yaw = -0.22
	elevation = 0.19
	bay_offset = 0.92
	zoom = front_zoom
	orbit_camera()
	key_light.rotation_degrees = Vector3(-37,-31,0)
	key_light.light_energy = 0.94
	fill.light_energy = 0.81
	world_3d.environment.ambient_light_energy = 0.51
	key_light.directional_shadow_max_distance = 132
	measurement_floor(-0.20,false)
	plinth = room.pivot(room,STAND)
	room.ring(plinth,-0.106,0.19,0.527,room.STEEL)
	room.ring(plinth,-0.02,0.032,0.548,room.HONEY)
	room.ring(plinth,-0.01,0.02,0.515,room.CARBON)
	Rig.instance_fittings(room,[plinth])
	reference = Suit.new()
	add_child(reference)
	reference.build_suit(true)
	reference.position = STAND+Vector3.UP*Size.WAIST
	reference.rotation.y = -0.43
	reference.ground_pose(false)


func toggle_overhead() -> void:
	if elevation<=1.32:
		front_zoom = zoom
		zoom = BAY_SPAN/OVERHEAD_SPAN
		yaw = 0.0
		elevation = 1.535
	else:
		yaw = -0.66 if type=="rover" else 0.0
		elevation = 0.19
		zoom = front_zoom
	orbit_camera()


func show_cabin(kind: String, parts: Dictionary=Rover.Kit.STOCK) -> void:
	if kind==type and (kind!="rover" or vehicle.kit==parts): return
	if shell:
		shell.free()
		crew.clear()
		vehicle = null
		parked = {}
	type = kind
	shell = craft.pivot(craft,Vector3.ZERO if kind=="habitat" else BASE)
	reference.visible = kind!="habitat"
	plinth.visible = reference.visible
	bay_offset = 1.24 if kind=="habitat" else (1.05 if kind=="rover" else 0.92)
	if elevation<=1.32:
		if kind=="rover": yaw = -0.66
		elif kind=="habitat": yaw = -0.046
		elif absf(yaw)>1.2: yaw = -0.22
	orbit_camera()
	if kind=="rover":
		show_rover(parts)
		return
	if kind=="habitat":
		show_habitat()
		return
	var lark := kind=="lander"
	seats = 4 if kind=="cabin" else 2
	bore = (Size.LARK_INSIDE if lark else Size.POD_INSIDE)*2.0
	diameter = (Size.LARK_RADIUS if lark else Size.POD_RADIUS)*2.0
	clear_height = Size.LARK_CLEAR if lark else Size.POD_CLEAR
	floor_level = 0.08 if lark else Size.POD-Size.POD_FLOOR
	length_m = Size.LARK_TOP-Size.LARK_FLOOR+floor_level if lark else Size.POD
	build_shell()
	for index in range(seats):
		var occupant := Suit.new()
		shell.add_child(occupant)
		occupant.build_suit(index%2==0,false)
		occupant.transform = Size.seat(index,seats)
		occupant.ground_pose(true)
		crew.append(occupant)
		build_seat(occupant.transform,index)
	Rig.instance_fittings(shell)


func show_rover(parts: Dictionary) -> void:
	seats = 2
	shell.rotation.y = PI
	craft.ring(shell,-0.118,0.18,1.64,craft.STEEL)
	var surface := craft.ring(shell,-0.019,0.032,1.64,Color("263743"))
	surface.material_override = room.material(Color("132433"))
	vehicle = Trail.new()
	shell.add_child(vehicle)
	vehicle.build("habitat",true,parts)
	vehicle.headlights.visible = false
	crew.assign(vehicle.riders)
	parked = Rover.initial("empty",parts)
	parked.x = 0.0
	parked.z = 0.0
	parked.spring = Rover.sag(parked)
	vehicle.update(level,parked,true,false)


func preview_freight() -> void:
	if type!="rover": return
	parked.cargo = "habitat" if parked.cargo=="empty" else "empty"
	parked.spring = Rover.sag(parked)
	vehicle.update(level,parked,true,false)


func show_habitat() -> void:
	# The pressurised cylinder excludes the equipment in the curved roof.
	seats = 2
	bore = 2.0*Size.HAB_INSIDE
	diameter = 2.0*Size.HAB_RADIUS
	clear_height = Size.HAB_CLEAR
	floor_level = 0.18
	length_m = clear_height+floor_level+0.18
	build_shell()
	# Two 2.03 m berths run across the back bulkhead. Their actual plan
	# fits the circular liner, with the work bench on the opposite wall.
	var linen := Color("bdc8c8")
	for i in range(2):
		var y := 0.42+1.00*i
		var bed := craft.pivot(shell,Vector3(0,y,-1.147))
		craft.plate(bed,Vector3(0,-0.063,0),Vector3(2.121,0.111,0.766),craft.ALLOY,0.042)
		craft.plate(bed,Vector3.ZERO,Vector3(2.03,0.121,0.692),linen,0.052)
		craft.plate(bed,Vector3(0.191,0.086,0),Vector3(1.59,0.076,0.682),Color("465e75"),0.035)
		craft.plate(bed,Vector3(-0.783,0.111,0),Vector3(0.346,0.119,0.514),linen,0.054)
		craft.block(bed,Vector3(0,-0.121,0.353),Vector3(1.94,0.021,0.035),Color("faf4c4"),true)
		for x: float in [-0.28,0.605]:
			craft.block(bed,Vector3(x,0.14,0),Vector3(0.041,0.025,0.692),craft.HONEY)
	for d: float in [-1,1]:
		for z: float in [-0.799,-1.481]:
			craft.strut(shell,Vector3(d*1.03,0,z),Vector3(d*1.03,2.447,z),0.032,craft.STEEL)
	for k in range(5):
		craft.strut(shell,Vector3(-1.04,0.22+k*0.274,-0.744),Vector3(-0.721,0.22+k*0.274,-0.744),0.014,craft.ALLOY)
	craft.strut(shell,Vector3(-0.721,0,-0.744),Vector3(-0.721,1.437,-0.744),0.02,craft.HONEY)
	for side: float in [-1,1]:
		var rack := craft.pivot(shell,Vector3(1.526*side,0,-0.211),-1.42*side)
		craft.plate(rack,Vector3(0,0.442,0),Vector3(0.969,0.853,0.494),craft.STEEL,0.061)
		for j in range(4):
			var y := 0.128+j*0.204
			craft.plate(rack,Vector3(0,y,0.252),Vector3(0.871,0.179,0.046),linen,0.019)
			craft.block(rack,Vector3(0,y,0.283),Vector3(0.188,0.041,0.018),craft.CARBON)
		craft.plate(rack,Vector3(0,0.886,0.041),Vector3(1.042,0.05,0.619),craft.ALLOY,0.022)
		if side<0:
			craft.plate(rack,Vector3(0,1.316,-0.093),Vector3(0.765,0.556,0.074),craft.CARBON,0.026)
			for j in range(6):
				craft.block(rack,Vector3(-0.033,1.501-j*0.071,-0.043),Vector3(0.29+0.14*sin(j),0.017,0.008),craft.MINT,true)
		else:
			for j in range(4):
				var vial := craft.pivot(rack,Vector3(-0.335+j*0.219,0.92,0))
				craft.cylinder(vial,0.197,0.389,0.082,0.082,linen)
				craft.ring(vial,0.414,0.053,0.062,craft.OXIDE if j%2 else craft.MINT)
	# A gauge reproduces the clear opening of the actual external hatch.
	var door := craft.pivot(shell,Vector3(0.595,0,1.239))
	for side: float in [-1,1]:
		var x := side*(Size.HATCH_WIDTH+0.038)*0.5
		craft.block(door,Vector3(x,Size.HATCH_HEIGHT*0.5,0),Vector3(0.038,Size.HATCH_HEIGHT,0.051),craft.HONEY)
	craft.block(door,Vector3(0,Size.HATCH_HEIGHT+0.019,0),Vector3(Size.HATCH_WIDTH+0.076,0.038,0.051),craft.HONEY)
	craft.stencil(door,Vector3(0,Size.HATCH_HEIGHT+0.139,0.051),"HATCH   /   %.2f m" % Size.HATCH_HEIGHT,0.091,craft.HONEY)
	Rig.instance_fittings(shell)
	for index in range(2):
		var resident := Suit.new()
		shell.add_child(resident)
		resident.build_suit(index==0,false)
		resident.position = Vector3(-0.571 if index==0 else 0.595,Size.WAIST,0.239 if index==0 else 1.239)
		resident.rotation.y = 0.31 if index==0 else 0.0
		resident.ground_pose(false)
		crew.append(resident)


func build_shell() -> void:
	var r := diameter*0.5
	var inside := bore*0.5
	var thickness := r-inside
	craft.ring(shell,-floor_level*0.5,floor_level,r,craft.ALLOY)
	craft.ring(shell,-0.027,0.051,r+0.006,craft.OXIDE)
	craft.ring(shell,-0.004,0.015,inside,Color("263743"))
	for k in range(-floori(inside*10),floori(inside*10)+1):
		var length := sqrt(inside*inside-k*k*0.01)*1.95
		craft.block(shell,Vector3(0,0.004,k*0.1),Vector3(length,0.002,0.003),craft.STEEL)
	for j in range(32):
		craft.radial(shell,TAU*j/32,0.005,inside-0.059,Vector3(0.062,0.01,0.017),craft.ALLOY)

	# Aft cutaway, with fasteners at each end of the pressure ribs.
	for i in range(34):
		var angle := PI*(0.5+(i+0.5)/34.0)
		var rib := craft.pivot(shell,Vector3.ZERO,angle)
		var at := (r+inside)*0.5
		var span := r*PI/34.0
		craft.block(rib,Vector3(0,clear_height*0.5,at),Vector3(span+0.002,clear_height,thickness),Color("334856") if i%6!=0 else Color("273b4d"))
		var roof := length_m-clear_height-floor_level
		craft.block(rib,Vector3(0,clear_height+roof*0.5,at-0.017),Vector3(span,roof,thickness+0.061),craft.STEEL)
		if i in [0,33] or i%6==4:
			craft.block(rib,Vector3(0,clear_height*0.5,inside-0.013),Vector3(0.047,clear_height,0.042),craft.ALLOY)
			for j in range(7):
				craft.block(rib,Vector3(0,0.091+j*0.262,inside-0.034),Vector3(0.018,0.019,0.016),craft.BRASS)
		if i in [0,33]:
			craft.block(rib,Vector3((0.5 if i==33 else -0.5)*span,clear_height*0.5,at),
				Vector3(0.012,clear_height,thickness+0.01),craft.HONEY)
		for y: float in [0.19,clear_height-0.139]:
			craft.block(rib,Vector3(0,y,r+0.006),Vector3(span+0.002,0.065,0.023),craft.CARBON)
		if i in [6,7,8,25,26,27]:
			craft.block(rib,Vector3(0,clear_height-0.107,inside-0.045),Vector3(span,0.028,0.019),Color("8ce2f3"),true)


func build_seat(at: Transform3D, index: int) -> void:
	var n := craft.pivot(shell)
	n.transform = at
	var trim := craft.OXIDE if index%2==0 else Color("238b88")
	craft.plate(n,Vector3(0,-0.322,0.082),Vector3(0.617,0.101,0.526),craft.SHADOW,0.038)
	craft.plate(n,Vector3(0,0.135,-0.23),Vector3(0.553,0.941,0.083),craft.STEEL,0.062)
	craft.plate(n,Vector3(0,0.47,-0.226),Vector3(0.49,0.37,0.081),craft.SHADOW,0.056)
	for d: float in [-1,1]:
		var x := 0.251*d
		craft.strut(n,Vector3(x,-Size.SEATED_WAIST,0.277),Vector3(x,-0.329,-0.094),0.026,craft.ALLOY)
		craft.strut(n,Vector3(x,-Size.SEATED_WAIST,-0.115),Vector3(x,-0.329,0.249),0.026,craft.STEEL)
		craft.strut(n,Vector3(x,-Size.SEATED_WAIST+0.013,-0.167),Vector3(x,-Size.SEATED_WAIST+0.013,0.341),0.022,craft.CARBON)
		craft.plate(n,Vector3(0.297*d,-0.314,0.063),Vector3(0.019,0.059,0.464),trim,0.008)
		craft.plate(n,Vector3(0.115*d,-Size.SEATED_WAIST+0.004,0.426),Vector3(0.226,0.017,0.362),craft.STEEL,0.007)


func handle(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x*0.006
		if type!="rover": yaw = clampf(yaw,-1.2,1.2)
		elevation = clampf(elevation+event.relative.y*0.005,-0.07,1.32)
		orbit_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom*(1.09 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.09),3.0,8.0)
			orbit_camera()


func ruler(c, point: Vector3, height: float, title: String, tint: Color) -> void:
	var p := DISPLAY.position+camera.unproject_position(point)
	var head := DISPLAY.position+camera.unproject_position(point+Vector3.UP*height)
	if not DISPLAY.has_point(p) or not DISPLAY.has_point(head) or p.y-head.y<69.0: return
	c.line(p.x,p.y,head.x,head.y,tint,1.5)
	for i in range(1,ceili(height*10.0)):
		var h := p.lerp(head,i*0.1/height)
		c.line(h.x-2,h.y,h.x+(8 if i%5==0 else 3),h.y,tint)
	for v in [p,head]: c.line(v.x-8,v.y,v.x+8,v.y,tint,2)
	var rect := Rect2(clampf(head.x-67,30,784),maxf(109,head.y-37),134,28)
	c.box(rect,Color("091829ec"),5)
	c.centered(rect,title,15,tint)


static func crew_rover(state: Dictionary) -> Dictionary:
	var lark: Dictionary = state.design.get("lander",{})
	if lark.get("payload")!="scout": return state.outpost.get("rover_kit",Rover.Kit.STOCK)
	var parts: Dictionary = lark.get("rover_kit",Rover.Kit.STOCK)
	return parts if Rover.Kit.valid(parts) else Rover.Kit.STOCK


func draw_section(c) -> void:
	if type=="rover":
		var parts := crew_rover(c.link.state)
		if vehicle.kit!=parts:
			var loaded: bool = parked.cargo!="empty"
			show_cabin("rover",parts)
			if loaded: preview_freight()
	c.label(32,44,"Crew fit",26,c.PAPER,true)
	c.label(32,71,"Assembly   /   Metres",15,c.MUTED)
	var tabs := [["command","Command pod"],["cabin","Rescue seats"],["lander","Lark lander"],["rover","Trail rover"],["habitat","Habitat"]]
	for i in range(tabs.size()):
		var tab: Array = tabs[i]
		c.button("section:"+tab[0],Rect2(238+137*i,29,128,42),tab[1],c.SEA if type==tab[0] else c.FIELD,true,15)
	c.button("fit_top",Rect2(925,29,132,42),"Front" if elevation>1.32 else "Overhead",c.FIELD,true,16)
	c.button("fit_close",Rect2(1068,29,184,42),"Back to build   U",c.FIELD,true,16)
	c.draw_texture_rect(get_texture(),DISPLAY,false)
	c.draw_rect(DISPLAY,c.EDGE,false)
	var suit_at := Vector3(2.201,0,1.203) if type=="habitat" else STAND+camera.basis.x*0.611
	ruler(c,suit_at,Size.STANDING,"%.2f m   suited" % Size.STANDING,c.GOLD)
	if type=="rover":
		var contact := BASE
		for leg: Node3D in vehicle.uprights:
			var foot := leg.global_position-Vector3.UP*Size.TYRE
			if camera.unproject_position(foot).x<camera.unproject_position(contact).x: contact = foot
		ruler(c,contact-camera.basis.x*0.452,2.0*Size.TYRE,"%.2f m   tyre" % (2.0*Size.TYRE),c.SEA)
	else:
		ruler(c,shell.position+Vector3.LEFT*(diameter*0.5+0.108),clear_height,"%.2f m   clear" % clear_height,c.SEA)
	var unit := DISPLAY.size.y/camera.size
	c.box(Rect2(41,656,unit+32,42),Color("08182bde"),5)
	c.line(57,686,57+unit,686,c.PAPER,2)
	for i in range(11):
		c.line(57+unit*i/10,686,57+unit*i/10,678 if i%5==0 else 682,c.PAPER)
	c.label(56,675,"1 metre",14,c.PAPER,true)
	var x := 949
	var rows := [["Outer diameter",diameter],["Inside diameter",bore],["Clear height",clear_height],
		["Seat spacing",Size.SEAT_PITCH],["Seated height",Size.SEATED],["Head clearance",clear_height-Size.SEATED]]
	var title := "CABIN DIMENSIONS"
	var headline := "%d seats" % seats
	if type=="rover":
		var on_board: bool = c.link.state.design.get("lander",{}).get("payload")=="scout"
		var label := "TRAIL"
		if on_board: label = "LAUNCH BUILD" if Rover.Kit.valid(c.link.state.design.lander.get("rover_kit",Rover.Kit.STOCK)) else "STOCK EXAMPLE"
		elif "rover_kit" in c.link.state.outpost: label = "FIELD ROVER"
		title = "%s    /    %.2f m/s²" % [label,Trail.Ground.G]
		headline = "%d kg on Oru" % Rover.mass(parked)
		rows = [["Length",Size.ROVER_LENGTH],["Across tyres",Size.ROVER_WIDTH],["Wheelbase",Size.WHEELBASE],
			["Wheel track",Size.TRACK],["Seat spacing",Size.SEAT_PITCH],["Spring sag","%d mm" % roundi(1000*parked.spring)]]
	elif type=="habitat":
		title = "PRESSURE HABITAT"
		headline = "2 residents"
		rows = [["Outer diameter",diameter],["Inside diameter",bore],["Clear height",clear_height],
			["Cabin volume","%.1f m³" % Size.HAB_VOLUME],["Hatch width",Size.HATCH_WIDTH],["Hatch clearance",Size.HATCH_HEIGHT-Size.STANDING]]
	c.label(x,144,title,15,c.SEA,true)
	c.label(x,184,headline,29,c.PAPER,true)
	for i in range(rows.size()):
		var y := 223+43*i
		c.line(x,y+15,1250,y+15,c.EDGE)
		c.label(x,y,rows[i][0],16,c.MUTED)
		var number: String = rows[i][1] if rows[i][1] is String else "%.2f m" % rows[i][1]
		c.label(x+181,y,number,17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,519,"AT THE SAME SCALE",15,c.GOLD,true)
	c.label(x,556,"Helmet to boot sole",16,c.MUTED)
	c.label(x+180,556,"%.2f m" % Size.STANDING,17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,594,"Suit and astronaut",16,c.MUTED)
	c.label(x+180,594,"%.0f kg" % (Size.SUIT_KG+Size.CREW_KG),17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,632,"EVA backpack",16,c.MUTED)
	c.label(x+180,632,"+%.0f kg" % Size.PACK_KG,17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	if type=="rover":
		var kg := "   %d kg" % Assembly.CARGO_KG.habitat
		c.button("fit_load",Rect2(x,661,301,43),("Add habitat" if parked.cargo=="empty" else "Unload habitat")+kg,c.FIELD,true,16)
	else: c.label(x,686,"Packs come off inside the cabin.",15,c.MUTED)
	c.line(28,750,1252,750)
	c.label(31,781,"Drag to look around    /    Scroll to zoom    /    T   Overhead    /    U   Back to build",15,c.MUTED)
