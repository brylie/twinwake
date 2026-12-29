# SPDX-License-Identifier: Apache-2.0
extends MeshInstance3D
## A small swept tube for EVA webbing or a coax lead. Tethers keep their
## own Verlet particles in the ship frame. The camera has no effect on them.
const Size := preload("res://game/model/dimensions.gd")
const LINKS := 32
const SIDES := 7
const BEND := 2.0-2.0*cos(PI/LINKS)
const H := 1.0/90.0
var curve := ImmediateMesh.new()
var nodes := PackedVector3Array()
var points := PackedVector3Array()
var past := PackedVector3Array()
var bend_weight := PackedFloat32Array()
var bow := Vector3.ZERO
var length := 0.0
var accumulator := 0.0
var shade := Color("cebda7")
var marker := Color("da6928")
var chest := Vector3.ZERO
var head := Vector3.ZERO
var hip := Vector3.ZERO
var lark := false
var freight := false
var station_port := INF
var loft := false
var truss := false
var pier := false
var work_y := 0.0


func _init() -> void:
	mesh = curve
	for i in range(LINKS+1):
		bend_weight.append(sin(PI*i/LINKS))
	var nylon := StandardMaterial3D.new()
	nylon.vertex_color_use_as_albedo = true
	nylon.roughness = 0.69
	nylon.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = nylon
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func reset() -> void:
	nodes.clear()
	points.clear()
	past.clear()
	accumulator = 0.0
	length = 0.0
	bow = Vector3.ZERO
	curve.clear_surfaces()


func tether(a: Vector3, b: Vector3, suit: Transform3D, dt: float, hull: float, top: float, wing: float, limit: float) -> void:
	chest = suit*Vector3(0,0.038,-0.057)
	hip = suit*Vector3(0,-0.34,0)
	head = suit*Vector3(0,0.424,0)
	var distance := a.distance_to(b)
	var payout := minf(limit,distance+clampf(0.25+distance*0.117,0.27,1.06))
	if points.is_empty() or points[LINKS].distance_to(b)>2.0 or a.distance_to(points[0])>0.1:
		reset()
		length = payout
		bow = free_arc(a,b)
		for i in range(LINKS+1):
			var t := float(i)/LINKS
			points.append(a.lerp(b,t)+bow*bend_weight[i])
		nodes = points.duplicate()
		past = points.duplicate()
	accumulator += minf(0.077,dt)
	var start := nodes[LINKS]
	var steps := floori(accumulator/H)
	for i in range(steps):
		length = maxf(distance,move_toward(length,payout,H*(4.1 if length<payout else 1.33)))
		var end := start.lerp(b,float(i+1)/steps)
		solve(a,end,hull,top,wing)
		accumulator -= H
	# Render between fixed steps, even on a high-refresh display. Keep
	# both endpoints attached to this frame's moving suits and airlocks.
	var fraction := clampf(accumulator/H,0.0,1.0)
	for i in range(1,LINKS):
		points[i] = past[i].lerp(nodes[i],fraction)
	points[0] = a
	points[LINKS] = b
	sweep(points,0.0085)


func free_arc(a: Vector3, b: Vector3) -> Vector3:
	# The fairlead guides slack away from the work. A gradual change of
	# bow direction avoids a pole flip when the suit flies over the reel.
	var axis := a.direction_to(b)
	var guide := Vector3(signf(a.x)*0.42,-0.83,signf(a.z)*0.51).slide(axis)
	if guide.length_squared()<0.03:
		guide = bow.slide(axis)
		if guide.length_squared()<0.001: guide = axis.cross(Vector3.RIGHT)
	var excess := maxf(0.0,length*length-a.distance_squared_to(b))
	return guide.normalized()*sqrt(excess)*0.445


func solve(a: Vector3, b: Vector3, hull: float, top: float, wing: float) -> void:
	var board := Size.BOARD+Vector3.UP*top
	bow = bow.move_toward(free_arc(a,b),H*1.75)
	# Friction at the suit limits how fast a slack loop can slip past a
	# shoulder. A fast translation can still tow the line at pack speed.
	var slip := maxf(H*2.35,nodes[LINKS].distance_to(b)*1.25)
	# All curvature terms must use one instant. Mixing a just-advanced
	# left neighbour with an old right neighbour pumps the tether even
	# when both endpoints are perfectly still.
	var old := nodes[0]
	for i in range(1,LINKS):
		var p := nodes[i]
		var step := (p-past[i])*0.923
		past[i] = p
		# Low bending stiffness plus the webbing's gentle shape memory.
		var rest := a.lerp(b,float(i)/LINKS)+bow*bend_weight[i]
		var curve_error := nodes[i+1]+old-p*2.0+bow*bend_weight[i]*BEND
		nodes[i] = p+step.limit_length(0.066)+curve_error*0.064+(rest-p)*0.0026
		old = p
	var spacing := length/LINKS
	for iteration in range(7):
		nodes[0] = a
		nodes[LINKS] = b
		for j in range(LINKS):
			var i := j if iteration%2==0 else LINKS-1-j
			var axis := nodes[i+1]-nodes[i]
			# Webbing carries tension only. Pushing neighbouring points
			# apart under compression would buckle a slack line violently.
			if axis.length_squared()<=spacing*spacing: continue
			var delta := axis*(1.0-spacing/axis.length())
			if i>0: nodes[i] += delta*(1.0 if i==LINKS-1 else 0.5)
			if i<LINKS-1: nodes[i+1] -= delta*(1.0 if i==0 else 0.5)
		for j in range(1,LINKS):
			var p := nodes[j]
			var axis := Vector3(0,clampf(p.y,-top+0.38,top-0.77),0)
			var radius := Size.radius_at(top-p.y,hull)+0.028
			var radial := p-axis
			if radial.length_squared()<radius*radius: p = axis+radial.normalized()*radius
			if lark: p = Size.clear_lark(p,top,0.028,freight)
			if is_finite(station_port): p = Size.clear_station(p,station_port,0.028,loft,truss,pier,work_y)
			if wing<INF and absf(p.y-wing)<0.56 and absf(p.x)<hull+3.01 and absf(p.z)<0.102:
				p.z = 0.102 if past[j].z>=0 else -0.102
			if p.distance_squared_to(board)<0.053:
				p = board+board.direction_to(p)*0.231
			# The line wraps around the backpack and helmet when the suit
			# spins. The webbing never pulls the authoritative suit along.
			if p.distance_squared_to(chest)<0.132:
				p = chest+chest.direction_to(p)*0.364
			if p.distance_squared_to(hip)<0.096:
				p = hip+hip.direction_to(p)*0.311
			if p.distance_squared_to(head)<0.088:
				p = head+head.direction_to(p)*0.297
			nodes[j] = past[j]+(p-past[j]).limit_length(slip)


func sweep(path: PackedVector3Array, radius: float, bands: bool=true) -> void:
	curve.clear_surfaces()
	if path.size()<2: return
	var old := PackedVector3Array()
	var u := Vector3.UP
	var strip := PackedVector3Array()
	strip.resize(SIDES+1)
	curve.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(path.size()):
		var axis := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		u = u.slide(axis)
		if u.length_squared()<0.00001:
			u = (Vector3.RIGHT if absf(axis.x)<0.8 else Vector3.BACK).slide(axis)
		u = u.normalized()
		var v := axis.cross(u)
		for k in range(SIDES+1):
			var angle := TAU*k/SIDES
			strip[k] = u*cos(angle)+v*sin(angle)
		if i>0:
			curve.surface_set_color(marker if bands and i%9==2 else shade)
			for k in range(SIDES):
				for index: int in [0,1,2,2,1,3]:
					var normal := strip[k+index%2] if index>=2 else old[k+index%2]
					curve.surface_set_normal(normal)
					curve.surface_add_vertex(path[i if index>=2 else i-1]+normal*radius)
		old = strip.duplicate()
	curve.surface_end()
