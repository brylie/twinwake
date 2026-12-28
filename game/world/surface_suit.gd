# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/suit.gd"
## Reuse the flight suit's skinned skeleton and measured limb lengths.
## The host sends motion, the client solves for boot and glove positions.
const Field := preload("res://game/model/fieldwork.gd")
const Ground := Field.Ground
const Seismometer := preload("res://game/world/seismometer.gd")
const HandTool := preload("res://game/world/field_tool.gd")
const StepMark := preload("res://game/world/bootprint.gdshader")
const STRIDE := 1.26
var implement: HandTool
var prints: MultiMesh
var footprints := 0
var step_index := -1
var next_foot := -1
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


func leg(ground: Ground, w: Dictionary, i: int, phase: float) -> void:
	var d := -1.0 if i==0 else 1.0
	var foot := phase+i*PI
	var swing := maxf(0.0,-sin(foot))
	var stride := 0.303*gait*cos(foot)
	var along := lerpf(stride,0.21*d,air)+work_fold*0.095*d
	var lift := (0.157*gait*swing+air*(0.175+0.078*d))
	var axis := Ground.forward(w.yaw)
	var at := Field.Walk.position(w)+axis*(along-0.012)+axis.orthogonal()*d*0.136
	var y := lerpf(ground.elevation(at),w.h,air)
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
	var sole := contact(ground,at,axis)*Basis(Vector3.UP,d*0.056)*Basis(Vector3.RIGHT,0.16*swing*gait+air*0.15)
	boots[i].basis = (basis*legs[i].basis*knees[i].basis).inverse()*sole
	Pressure.drive(rig,false,d,legs[i],knees[i])
	if next_foot==i and w.grounded:
		imprint(ground,at+axis*0.064,axis)
		next_foot = -1


func arms_and_tool(ground: Ground, w: Dictionary, e: Dictionary, phase: float, dt: float) -> void:
	var active: bool = w.tool!=""
	var current := Transform3D.IDENTITY
	implement.visible = active and w.age>0.11
	if active:
		var goal := Field.point(e,w.tool,w.index)
		var dist := goal.distance_to(Field.Walk.position(w))
		var tip_y: float = {"core":0.26,"welder":0.535+0.61*w.age/Field.SECONDS.welder,
			"driver":0.62-0.083*minf(1.0,w.age/Field.LOW),"level":0.06}.get(w.tool,0.0)
		var socket_world := Seismometer.socket(ground,w) if w.tool=="sensor" else ground.point(goal,tip_y)
		var depth := clampf(0.286+0.195*dist,0.40,0.569)
		var at := Vector3(0,0.101 if w.tool=="welder" else -0.02,depth)
		at.y += sin(w.age*28.0)*0.004
		var point := basis.inverse()*(socket_world-position)
		var z := (point-at).normalized()
		var up := Vector3.UP
		if absf(z.dot(up))>0.94: up = Vector3.BACK
		var x := up.cross(z).normalized()
		if x.x<0: x = -x
		current = Transform3D(Basis(x,z.cross(x),z).orthonormalized(),at)
		implement.transform = current
		implement.operate(w.tool,point.distance_to(at),w.age)
		implement.visible = w.age>0.12 and point.z>0
	for i in range(2):
		var d := -1.0 if i==0 else 1.0
		var arm_swing := cos(phase)*gait*d
		var arm := Basis.from_euler(Vector3(-0.02-0.367*arm_swing,0,d*(0.195+0.175*air)))
		var forearm := Basis.from_euler(Vector3(-0.28-0.248*gait-0.31*air,-d*0.075,0))
		var palm := Basis.from_euler(Vector3(0.092,0,-0.05*d))
		if active and implement.visible:
			var grip := current*Vector3(0.188*d,0,0)
			var pose := grasp(i,grip,current.basis.x,Vector3(d*0.91,-0.86,-0.34))
			arm = pose[0]
			forearm = pose[1]
			palm = pose[2]
		var amount := 1.0 if implement.visible or not initialized else (1.0-exp(-dt*15.0))
		arms[i].basis = arms[i].basis.slerp(arm,amount).orthonormalized()
		elbows[i].basis = elbows[i].basis.slerp(forearm,amount).orthonormalized()
		gloves[i].basis = gloves[i].basis.slerp(palm,amount).orthonormalized()
		flex_hand(i,implement.visible,0.0,dt,not initialized)
		Pressure.drive(rig,true,d,arms[i],elbows[i])


func update_surface(ground: Ground, w: Dictionary, e: Dictionary, time: float) -> void:
	var dt := clampf(time-last_time,0.0,0.1)
	if last_time<0 or time<last_time: dt = 0.1
	last_time = time
	var smooth := 1.0-exp(-dt*13.0) if initialized else 1.0
	var speed := Vector2(w.vx,w.vz).length()
	air = lerpf(air,0.0 if w.grounded else 1.0,smooth)
	gait = lerpf(gait,smoothstep(0.08,1.96,speed)*(1.0-air),smooth)
	var fold := 0.51 if w.tool=="welder" else 1.0
	work_fold = lerpf(work_fold,0.0 if w.tool=="" else fold,smooth)
	var phase := fmod(w.metres/STRIDE,1.0)*TAU
	var index := floori(w.metres*2.0/STRIDE)
	if w.grounded and index>step_index and initialized and speed>0.05: next_foot = index%2
	step_index = index
	var waist := Size.WAIST-0.031-0.225*work_fold-0.066*gait*pow(cos(phase),2.0)
	var lean := 0.181*work_fold+0.081*gait
	position = Vector3(w.x,w.h+waist,w.z)
	basis = Basis(Vector3.UP,PI-w.yaw)*Basis(Vector3.RIGHT,lean)*Basis(Vector3.BACK,0.041*gait*sin(phase))
	for i in range(2): leg(ground,w,i,phase)
	helmet.rotation = Vector3(0.066+work_fold*0.494,0.082*gait*sin(phase),-0.021*gait*sin(phase))
	arms_and_tool(ground,w,e,phase,dt)
	readout.text = w.tool.to_upper() if w.tool!="" else "EVA"
	initialized = true
