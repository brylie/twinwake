# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/suit.gd"
## Reuse the flight suit's skinned skeleton and measured limb lengths.
## The host sends motion, the client solves for boot and glove positions.
const Field := preload("res://game/model/fieldwork.gd")
const Ground := Field.Ground
const Seismometer := preload("res://game/world/seismometer.gd")
const Case := preload("res://game/world/field_case.gd")
const HandTool := preload("res://game/world/field_tool.gd")
const StepMark := preload("res://game/world/bootprint.gdshader")
const WalkOnOru := Field.Walk
const Grain := preload("res://game/world/wheel_dust.gdshader")
const STRIDE := 0.92 # Only used for small, grounded adjustments.
const GRAINS := 192
var implement: HandTool
var pack_case: Case
var prints: MultiMesh
var footprints := 0
var step_index := -1
var last_touch := -1
var last_flight := false
var stride_blend := 0.0
var loaded := 0.0
var flight_phase := 0.0
var dust := ShaderMaterial.new()
var soil: MultiMesh
var grains := 0
var epoch := 0.0
var rng := RandomNumberGenerator.new()
var air := 0.0
var work_fold := 0.0
var gait := 0.0
var last_time := -1.0


func build_surface(is_host: bool) -> void:
	build_suit(is_host)
	for jet: Node3D in thrusters: jet.visible = false
	implement = HandTool.new()
	add_child(implement)
	implement.build()
	implement.visible = false
	pack_case = Case.new()
	add_child(pack_case)
	pack_case.build()
	pack_case.visible = false
	var track := MultiMeshInstance3D.new()
	get_parent().add_child(track)
	track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	track.custom_aabb = AABB(Vector3(-104,-24,-104),Vector3(208,48,208))
	var line := PlaneMesh.new()
	line.size = Vector2(0.218,0.368)
	var mat := ShaderMaterial.new()
	mat.shader = StepMark
	track.material_override = mat
	prints = MultiMesh.new()
	prints.transform_format = MultiMesh.TRANSFORM_3D
	prints.mesh = line
	prints.instance_count = 440
	prints.visible_instance_count = 0
	track.multimesh = prints
	rng.seed = 98713 if is_host else 7654
	var spray := MultiMeshInstance3D.new()
	get_parent().add_child(spray)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.custom_aabb = track.custom_aabb
	dust.shader = Grain
	dust.set_shader_parameter("gravity",Ground.G)
	soil = MultiMesh.new()
	soil.transform_format = MultiMesh.TRANSFORM_3D
	soil.use_custom_data = true
	soil.instance_count = GRAINS
	soil.visible_instance_count = 0
	soil.mesh = QuadMesh.new()
	spray.multimesh = soil
	spray.material_override = dust


func contact(ground: Ground, point: Vector2, axis: Vector2) -> Basis:
	var across := axis.orthogonal()
	var x := (ground.point(point+across*0.094)-ground.point(point-across*0.094)).normalized()
	var z := (ground.point(point+axis*0.14)-ground.point(point-axis*0.14)).normalized()
	var y := z.cross(x).normalized()
	return Basis(x,y,x.cross(y)).orthonormalized()


func imprint(ground: Ground, point: Vector2, axis: Vector2) -> void:
	var pose := contact(ground,point,axis)
	prints.set_instance_transform(footprints%prints.instance_count,Transform3D(pose,ground.point(point,0.008)))
	footprints += 1
	prints.visible_instance_count = mini(footprints,prints.instance_count)


func kick_dust(ground: Ground, point: Vector2, axis: Vector2, strength: float, now: float) -> void:
	# Individual grains follow ballistic paths in vacuum. No smoke, wind
	# or hanging dust cloud. The emitter stays at the last planted toe.
	var base := ground.point(point,0.02)
	for j in roundi(21+27*strength):
		var spot := base+Vector3(rng.randf_range(-0.09,0.09),0,rng.randf_range(-0.09,0.09))
		var spray := axis.orthogonal()*rng.randf_range(-0.64,0.64)-axis*rng.randf_range(0.10,1.30)
		var v := Vector3(spray.x,rng.randf_range(0.23,1.18),spray.y)*strength
		soil.set_instance_transform(grains%GRAINS,Transform3D(Basis.IDENTITY,spot))
		soil.set_instance_custom_data(grains%GRAINS,Color(v.x,v.y,v.z,now))
		grains += 1
	soil.visible_instance_count = mini(grains,GRAINS)


func leg(ground: Ground, w: Dictionary, i: int, phase: float) -> void:
	var d := -1.0 if i==0 else 1.0
	var axis := Ground.forward(w.yaw)
	var foot := phase+i*PI
	var swing := maxf(0.0,-sin(foot))
	var along := 0.222*gait*cos(foot)+work_fold*0.095*d
	var lift := 0.103*gait*swing
	var pitch_toe := 0.10*swing*gait
	var centre := WalkOnOru.position(w)
	var at := centre+axis*(along-0.012)+axis.orthogonal()*d*0.136
	var toe := Vector2(w.foot_x,w.foot_z)
	var support := i==int(w.touches)%2
	var stride := 0.0
	var clearance := 0.0
	var angle := 0.0
	if not w.grounded:
		# The old support boot trails behind. The other knee comes
		# through, extends, then points the sole at the new landing site.
		var arc := sin(PI*flight_phase)
		if w.arc>1.0: # Deliberate jump
			stride = d*0.164*arc
			clearance = (0.154+0.067*d)*arc
			angle = arc*0.24
		elif support:
			stride = -0.216-0.048*arc
			clearance = 0.12*arc+0.066*flight_phase
			angle = 0.35*arc+0.08*flight_phase
		else:
			stride = lerpf(0.042,lerpf(0.256,0.315,smoothstep(WalkOnOru.SPEED,WalkOnOru.BOUND,Vector2(w.vx,w.vz).length())),smoothstep(0.0,0.85,flight_phase))
			clearance = 0.11*(1.0-flight_phase)+0.089*arc
			angle = 0.13-0.24*flight_phase
	elif not support:
		stride = lerpf(-0.215,0.042,smoothstep(0.0,1.0,loaded))
		clearance = 0.066+0.051*loaded+0.09*sin(loaded*PI)
		angle = 0.093+0.23*sin(loaded*PI)
	var path := centre+axis*(stride-0.012)+axis.orthogonal()*d*0.136
	if w.grounded and support:
		# The planted boot stays in world space while the hip passes it.
		path = at+(toe-at).limit_length(0.36)
	at = at.lerp(path,stride_blend)
	lift = lerpf(lift,clearance,stride_blend)
	pitch_toe = lerpf(pitch_toe,angle,stride_blend)
	var y := ground.elevation(at)
	if not w.grounded: y = maxf(y,w.h)
	var ankle := Vector3(at.x,y+Size.SOLE+lift,at.y)
	var hip := legs[i].position
	var v := basis.inverse()*(ankle-position)-hip
	var span := clampf(v.length(),0.32,Size.THIGH+Size.SHIN-0.00001)
	var knee := acos(clampf((span*span-Size.THIGH*Size.THIGH-Size.SHIN*Size.SHIN)/(2*Size.THIGH*Size.SHIN),-1.0,1.0))
	var back := atan2(Size.SHIN*sin(knee),Size.THIGH+Size.SHIN*cos(knee))
	var pitch := -atan2(v.z,-v.y)-back
	var spread := atan2(v.x,-v.y)
	legs[i].basis = Basis(Vector3.BACK,spread)*Basis(Vector3.RIGHT,pitch)
	knees[i].basis = Basis(Vector3.RIGHT,knee)
	var sole := contact(ground,at,axis)*Basis(Vector3.UP,d*0.056)*Basis(Vector3.RIGHT,pitch_toe)
	boots[i].basis = (basis*legs[i].basis*knees[i].basis).inverse()*sole
	Pressure.drive(rig,false,d,legs[i],knees[i])


func move_case(ground: Ground, w: Dictionary, e: Dictionary, phase: float) -> bool:
	var take: bool = w.tool in ["take","lift"]
	pack_case.visible = w.bundle>=0 or take
	if not pack_case.visible: return false
	var i: int = w.index if take else w.bundle
	var used: int = e.build.courses[i]
	var held := Transform3D(Basis.IDENTITY,Case.GRIP+Vector3.UP*(0.007*gait*sin(phase)))
	var travel := 0.0
	var feed := 0.0
	var fixture := held
	if take:
		var start := 0.18
		if w.tool=="lift" and e.build.dropped[i].is_empty():
			var wait := maxf(0.0,e.build.fired_at[i]+0.92-(last_time-w.age))
			start = clampf(wait/Field.SECONDS.lift,0.18,0.6)
		travel = 1.0-smoothstep(start,0.95,w.age/Field.SECONDS[w.tool])
		fixture = transform.affine_inverse()*Case.at_supply(ground,e,i,last_time)
	elif w.tool=="lay":
		travel = smoothstep(0.0,Field.INSERT,w.age)
		var mouth := ground.point(Field.point(e,"lay",i),0.874)
		var axis := Field.Plan.axis(e.layout,e.project,(-5 if i==0 else 5)*Field.Plan.TURN)
		fixture = transform.affine_inverse()*Transform3D(Basis(Vector3.UP,atan2(axis.x,axis.y)),mouth)
	elif w.tool=="mount":
		feed = w.age/Field.SECONDS.mount
		travel = smoothstep(0.0,0.21,feed)
		if used<Case.Work.STOPS-1: travel -= smoothstep(0.78,1.0,feed)
		fixture = transform.affine_inverse()*Case.at_feed(ground,e,i)
	if e.build.stage=="pave": pack_case.show_blocks(i,e.build.feed[i])
	else: pack_case.show_pack(e.project,i,used,feed)
	pack_case.transform = held.interpolate_with(fixture,travel)
	pack_case.position.y += 0.12*sin(PI*travel)
	return travel<0.24


func arms_and_tool(ground: Ground, w: Dictionary, e: Dictionary, phase: float, dt: float) -> void:
	var carrying := move_case(ground,w,e,phase)
	var active: bool = w.tool!="" and not carrying
	var current := Transform3D.IDENTITY
	implement.visible = active and w.age>0.11
	if active:
		var goal := Field.point(e,w.tool,w.index)
		var dist := goal.distance_to(Field.Walk.position(w))
		var tip_y: float = {"core":Ground.OUTCROP_HEIGHT-0.04,"welder":0.535+0.61*w.age/Field.SECONDS.welder,
			"driver":0.62-0.083*minf(1.0,w.age/Field.LOW),"level":0.06,
			"take":0.61,"mount":0.94,"sinter":0.861,"lift":0.991,"lay":0.874,
			"pressure":1.02,"crimp":0.88,"align":1.06}.get(w.tool,0.0)
		var socket_world := Seismometer.socket(ground,w) if w.tool=="sensor" else ground.point(goal,tip_y)
		var depth := clampf(0.286+0.195*dist,0.40,0.569)
		var at := Vector3(0,0.101 if w.tool=="welder" else -0.02,depth)
		at.y += sin(w.age*28.0)*0.004
		var point := basis.inverse()*(socket_world-position)
		if w.tool in ["take","lift","lay"]: point = pack_case.position
		var z := (point-at).normalized()
		var up := Vector3.UP
		if absf(z.dot(up))>0.94: up = Vector3.BACK
		var x := up.cross(z).normalized()
		if x.x<0: x = -x
		current = Transform3D(Basis(x,z.cross(x),z).orthonormalized(),at)
		implement.transform = current
		implement.operate(w.tool,point.distance_to(at),w.age,w.index)
		implement.visible = w.age>0.12 and point.z>0
	for i in range(2):
		var d := -1.0 if i==0 else 1.0
		var arm_swing := cos(phase)*gait*d
		# Limited pressure-suit shoulder travel, elbows out for balance.
		var arm := Basis.from_euler(Vector3(-0.02-0.259*arm_swing+0.087*air,0,d*(0.195+0.118*gait+0.213*air)))
		var forearm := Basis(Vector3.RIGHT,-0.28-0.393*gait-0.211*air)*Basis(Vector3.UP,-d*SLEEVE_TWIST)
		var palm := relaxed_palm(d)
		if implement.visible or carrying:
			var handle := pack_case.transform if carrying else current
			var grip := handle*Vector3((Case.WIDTH if carrying else 0.188)*d,0,0)
			var pose := grasp(i,grip,handle.basis.x,Vector3(d*0.91,-0.86,-0.34))
			arm = pose[0]
			forearm = pose[1]
			palm = pose[2]
		var amount := 1.0 if implement.visible or carrying or not initialized else (1.0-exp(-dt*15.0))
		arms[i].basis = arms[i].basis.slerp(arm,amount).orthonormalized()
		elbows[i].basis = elbows[i].basis.slerp(forearm,amount).orthonormalized()
		gloves[i].basis = gloves[i].basis.slerp(palm,amount).orthonormalized()
		flex_hand(i,implement.visible or carrying,0.0,dt,not initialized)
		Pressure.drive(rig,true,d,arms[i],elbows[i])


func update_surface(ground: Ground, w: Dictionary, e: Dictionary, time: float) -> void:
	var dt := clampf(time-last_time,0.0,0.1)
	if last_time<0 or time<last_time: dt = 0.1
	last_time = time
	var smooth := 1.0-exp(-dt*13.0) if initialized else 1.0
	var speed := Vector2(w.vx,w.vz).length()
	if not initialized or time<epoch:
		epoch = time
		grains = 0
		soil.visible_instance_count = 0
		last_touch = int(w.touches)
		last_flight = not w.grounded
	var axis := Ground.forward(w.yaw)
	var toe := Vector2(w.foot_x,w.foot_z)
	dust.set_shader_parameter("clock",time-epoch)
	if last_touch!=int(w.touches):
		imprint(ground,toe+axis*0.064,axis)
		last_touch = int(w.touches)
	if not w.grounded and not last_flight:
		var launch := toe if w.arc<1.0 else WalkOnOru.position(w)
		kick_dust(ground,launch,axis,clampf(0.47+speed*0.15,0,1),time-epoch)
	last_flight = not w.grounded
	var loping: bool = not w.grounded or w.stance>0
	flight_phase = clampf(0.5-w.vertical/(Ground.G*w.arc),0.0,1.0) if not w.grounded else 0.0
	loaded = clampf(w.stance/WalkOnOru.support(speed),0.0,1.0)
	air = sin(PI*flight_phase)
	stride_blend = lerpf(stride_blend,1.0 if loping else 0.0,smooth)
	gait = lerpf(gait,smoothstep(0.08,1.72,speed),smooth)
	var fold := 0.51 if w.tool in ["welder","mount","crimp","pressure","align","sinter","lift","lay"] else 1.0
	work_fold = lerpf(work_fold,0.0 if w.tool=="" else fold,smooth)
	var phase := fmod(w.metres/STRIDE,1.0)*TAU
	var index := floori(w.metres*2.0/STRIDE)
	if loping:
		phase = PI*(int(w.touches)%2+(loaded*0.40 if w.grounded else 0.40+flight_phase*0.60))
	elif index>step_index and initialized and speed>0.08 and speed<=WalkOnOru.SHUFFLE:
		var shoe := WalkOnOru.position(w)+axis*0.205+axis.orthogonal()*(0.136 if index%2 else -0.136)
		imprint(ground,shoe,axis)
	step_index = index
	var compression := sin(PI*loaded)*0.096+0.028*(1.0-loaded) if w.grounded else 0.025*flight_phase
	var crouch := lerpf(0.034*gait*pow(cos(phase),2.0),compression,stride_blend)
	var waist := Size.WAIST-0.042-0.225*work_fold-crouch
	var lean := 0.181*work_fold+0.092*gait+0.22*crouch
	position = Vector3(w.x,w.h+waist,w.z)
	basis = Basis(Vector3.UP,PI-w.yaw)*Basis(Vector3.RIGHT,lean)*Basis(Vector3.BACK,0.037*gait*cos(phase))
	for i in range(2): leg(ground,w,i,phase)
	helmet.rotation = Vector3(0.066+work_fold*0.494,0.082*gait*sin(phase),-0.021*gait*sin(phase))
	arms_and_tool(ground,w,e,phase,dt)
	readout.text = w.tool.to_upper() if w.tool!="" else "EVA"
	initialized = true
