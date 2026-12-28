# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/studio.gd"
## Orthographic cabin section. No resizing of people, even in the four-seat
## arrangement. The cut faces expose the liner, floor and pressure barrier.
const Size := Assembly.Size
const Suit := preload("res://game/world/suit.gd")
const DISPLAY := Rect2(26,104,896,608)
const BASE := Vector3(-0.74,0,0)
const STAND := Vector3(1.47,0,0)
var crew: Array[Suit] = []
var reference: Suit
var type := ""
var shell: Node3D
var seats := 0
var clear_height := 0.0
var bore := 0.0
var diameter := 0.0
var floor_level := 0.0
var length_m := 0.0


func start() -> void:
	setup(Vector2i(DISPLAY.size))
	yaw = -0.22
	elevation = 0.19
	bay_offset = 0.92
	zoom = BAY_SPAN/3.36
	orbit_camera()
	key_light.rotation_degrees = Vector3(-37,-31,0)
	key_light.light_energy = 0.94
	fill.light_energy = 0.81
	world_3d.environment.ambient_light_energy = 0.51
	key_light.directional_shadow_max_distance = 132
	room.ring(room,-0.28,0.16,8,Color("132433"))
	for i in range(-50,51):
		var color := Color("365566") if i%5==0 else Color("20394a")
		room.block(room,Vector3(i*0.1,-0.199,0),Vector3(0.002,0.002,10.0),color,true)
		room.block(room,Vector3(0,-0.199,i*0.1),Vector3(10.0,0.002,0.002),color,true)
	room.ring(room,-0.106,0.19,0.527,room.STEEL).position.x = STAND.x
	room.ring(room,-0.02,0.032,0.548,room.HONEY).position.x = STAND.x
	room.ring(room,-0.01,0.02,0.515,room.CARBON).position.x = STAND.x
	Rig.instance_fittings(room)
	reference = Suit.new()
	add_child(reference)
	reference.build_suit(true)
	reference.position = STAND+Vector3.UP*Size.WAIST
	reference.rotation.y = -0.43
	reference.ground_pose(false)


func show_cabin(kind: String) -> void:
	if kind==type: return
	if shell:
		shell.free()
		crew.clear()
	type = kind
	shell = craft.pivot(craft,BASE)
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


func build_shell() -> void:
	var r := diameter*0.5
	var inside := bore*0.5
	var thickness := r-inside
	craft.ring(shell,-floor_level*0.5,floor_level,r,craft.ALLOY)
	craft.ring(shell,-0.027,0.051,r+0.006,craft.OXIDE)
	craft.ring(shell,-0.004,0.015,inside,Color("263743"))
	for k in range(-10,11):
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
		yaw = clampf(yaw-event.relative.x*0.006,-1.2,1.2)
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


func draw_section(c) -> void:
	c.label(32,44,"Crew fit",26,c.PAPER,true)
	c.label(32,71,"Vehicle assembly building   /   Cross-section",15,c.MUTED)
	var tabs := [["command","Command pod"],["cabin","Rescue seats"],["lander","Lark lander"]]
	for i in range(tabs.size()):
		var tab: Array = tabs[i]
		c.button("section:"+tab[0],Rect2(399+157*i,29,148,42),tab[1],c.SEA if type==tab[0] else c.FIELD,true,16)
	c.button("fit_top",Rect2(925,29,132,42),"Front" if elevation>1.32 else "Overhead",c.FIELD,true,16)
	c.button("fit_close",Rect2(1068,29,184,42),"Back to build   U",c.FIELD,true,16)
	c.draw_texture_rect(get_texture(),DISPLAY,false)
	c.draw_rect(DISPLAY,c.EDGE,false)
	ruler(c,STAND+Vector3.RIGHT*0.49,Size.STANDING,"%.2f m   suited" % Size.STANDING,c.GOLD)
	ruler(c,BASE+Vector3.LEFT*(diameter*0.5+0.108),clear_height,"%.2f m   clear" % clear_height,c.SEA)
	var unit := DISPLAY.size.y/camera.size
	c.box(Rect2(41,656,unit+32,42),Color("08182bde"),5)
	c.line(57,686,57+unit,686,c.PAPER,2)
	for i in range(11):
		c.line(57+unit*i/10,686,57+unit*i/10,678 if i%5==0 else 682,c.PAPER)
	c.label(56,675,"1 metre",14,c.PAPER,true)
	var x := 949
	c.label(x,144,"CABIN DIMENSIONS",15,c.SEA,true)
	c.label(x,184,"%d seats" % seats,29,c.PAPER,true)
	var rows := [["Outer diameter",diameter],["Inside diameter",bore],["Clear height",clear_height],
		["Seat spacing",Size.SEAT_PITCH],["Seated height",Size.SEATED],["Head clearance",clear_height-Size.SEATED]]
	for i in range(rows.size()):
		var y := 223+43*i
		c.line(x,y+15,1250,y+15,c.EDGE)
		c.label(x,y,rows[i][0],16,c.MUTED)
		c.label(x+181,y,"%.2f m" % rows[i][1],17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,519,"AT THE SAME SCALE",15,c.GOLD,true)
	c.label(x,556,"Helmet to boot sole",16,c.MUTED)
	c.label(x+180,556,"%.2f m" % Size.STANDING,17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,594,"Suit and astronaut",16,c.MUTED)
	c.label(x+180,594,"%.0f kg" % (Size.SUIT_KG+Size.CREW_KG),17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,632,"EVA backpack",16,c.MUTED)
	c.label(x+180,632,"+%.0f kg" % Size.PACK_KG,17,c.PAPER,true,117,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,686,"Packs come off inside the cabin.",15,c.MUTED)
	c.line(28,750,1252,750)
	c.label(31,781,"Drag to look around    /    Scroll to zoom    /    T   Overhead    /    U   Back to build",15,c.MUTED)
