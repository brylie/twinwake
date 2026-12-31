# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Fly each axis past both poles, then hold a free attitude and brake
## independently of the partner. Check that the reel never drives a spiral.
const Walk := preload("res://game/model/spacewalk.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Work := preload("res://game/model/maintenance.gd")
const DT := 1.0/60
var failures := 0
var checks := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		if failures<6: printerr("FAIL: ",why)
		failures += 1


func pack_controls() -> void:
	var walk := Walk.new(Assembly.starter())
	walk.exit_pod(1,6.55,1.60)
	walk.exit_pod(2,6.55,1.60,true)
	var a: Dictionary = walk.suits["1"]
	var b: Dictionary = walk.suits["2"]
	var partner := b.duplicate()
	for suit: Dictionary in [a,b]:
		check((Walk.attitude(suit)*Vector3.BACK).dot(-Walk.position(suit).normalized())>0.999,"Face ship at either hatch")
	var origin := Vector3(3.0,2.0,7.0)
	var q := Quaternion.from_euler(Vector3(0.65,-1.34,1.22))
	Walk.set_attitude(a,q)
	for axis: Vector3 in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT,Vector3.UP,Vector3.DOWN,Vector3.ONE]:
		walk.commit(a,origin,Vector3.ZERO)
		check(walk.move(1,{"op":"thrust","x":axis.x,"y":axis.y,"z":axis.z})=="","Accept body command")
		for i in 30: walk.advance(DT)
		var along := q*(axis.normalized()*Vector3(-1,1,-1))
		check(Walk.velocity(a).distance_to(along*Walk.ACCEL*Walk.INPUT_WINDOW)<0.0001,"Body thrust including diagonal limit "+str(axis))
		check(walk.inputs.is_empty(),"Thrusters cut out without a refresh")
	walk.commit(a,origin,Vector3.ZERO)
	var expected := Vector3.ZERO
	for tick in 60:
		if tick%5==0:
			walk.move(1,{"op":"spin","x":0,"y":-1,"z":0})
			walk.move(1,{"op":"thrust","x":0,"y":0,"z":-1})
		walk.advance(DT)
		expected += Walk.attitude(a)*Vector3.BACK*Walk.ACCEL*DT
	check(Walk.velocity(a).distance_to(expected)<0.0001,"Thrust follows a turning visor between packets")
	walk.move(1,{"op":"thrust","x":0,"y":0,"z":0})
	walk.move(1,{"op":"spin","x":0,"y":0,"z":0})
	var drift := Walk.velocity(a)
	for tick in 25: walk.advance(DT)
	var start := Walk.attitude(a)
	check(walk.move(1,{"op":"look","yaw":-0.64,"pitch":-0.49})=="","Accept drag")
	var goal := start*Quaternion(Vector3.UP,-0.64)*Quaternion(Vector3.RIGHT,-0.49)
	check(Walk.attitude(a).angle_to(start)<0.001,"Pointer never snaps the suit")
	for tick in 120: walk.advance(DT)
	check(Walk.attitude(a).angle_to(goal)<0.003 and Walk.angular(a).length()<0.001,"Drag settles at the requested bearing")
	check(Walk.velocity(a).distance_to(drift)<0.0001,"Turning preserves drift")
	for i in 3: walk.move(1,{"op":"look","yaw":-1.6,"pitch":0})
	walk.advance(DT)
	check(a.wy<0,"A rapid drag never winds through 180 degrees and reverses the turn")
	walk.move(1,{"op":"brake"})
	walk.move(1,{"op":"look","yaw":-0.5,"pitch":0})
	for tick in 90: walk.advance(DT)
	check(Walk.velocity(a).is_zero_approx(),"Can look around while braking")
	for point: Vector3 in [origin,Vector3.UP*9.0,Vector3.DOWN*10.0,Vector3.FORWARD*5.0]:
		walk.commit(a,point,Vector3.ZERO)
		var initial := Walk.attitude(a)
		check(walk.move(1,{"op":"face_ship"})=="","Face capsule")
		check(Walk.attitude(a).angle_to(initial)<0.002,"Ship assist uses jets")
		for tick in 210: walk.advance(DT)
		check((Walk.attitude(a)*Vector3.BACK).dot(-point.normalized())>0.999,"Points at the capsule even over a pole")
		check(Walk.position(a).distance_to(point)<0.001,"Facing is independent of approach")
	check(b==partner,"Turning, firing and braking never change the other suit")
	var bearing := Quaternion.from_euler(Vector3(-0.2,0.8,0.37))
	var cmd_aim := {"op":"aim_suit","qx":bearing.x,"qy":bearing.y,"qz":bearing.z,"qw":bearing.w}
	var before := Walk.attitude(a)
	check(walk.move(1,cmd_aim)=="" and Walk.interrupts_work(cmd_aim),"aim with the shoulder camera")
	check(Walk.attitude(a).angle_to(before)<0.001,"aim supplies a goal without snapping the suit")
	for tick in 240: walk.advance(DT)
	check(Walk.attitude(a).angle_to(bearing)<0.002 and Walk.angular(a).length()<0.001,"jets settle on the camera bearing")
	check(b==partner,"local camera never steers the partner")
	for cmd: Dictionary in [{"op":"look","yaw":NAN,"pitch":0},{"op":"look","pitch":1},{"op":"look","yaw":0,"pitch":4},
			{"op":"aim_suit","qx":0,"qy":0,"qz":0,"qw":0},{"op":"aim_suit","qx":1,"qy":1,"qz":1,"qw":1},
			{"op":"aim_suit","qx":0,"qy":0,"qz":0},{"op":"aim_suit","qx":0,"qy":0,"qz":NAN,"qw":1},
			{"op":"thrust","x":0,"z":0},{"op":"thrust","x":0,"y":0,"z":-INF}]:
		check(walk.move(1,cmd)!="","Invalid pack control rejected")
	check(walk.inputs.is_empty() and walk.attitudes.is_empty(),"Invalid commands leave no pending goals")


func _initialize() -> void:
	pack_controls()
	var walk := Walk.new(Assembly.starter())
	for i in [1,2]: walk.exit_pod(i,6.55,1.60)
	var a: Dictionary = walk.suits["1"]
	var b: Dictionary = walk.suits["2"]
	var still := Walk.position(a)
	var spectator := Walk.position(b)
	var facing := Walk.attitude(b)
	for axis: Vector3 in [Vector3.RIGHT,Vector3.UP,Vector3.BACK,Vector3(-0.49,0.65,-0.36).normalized()]:
		var past := Walk.attitude(a)
		var total := 0.0
		var deviation := 0.0
		var worst := 0.0
		for i in range(345):
			if i%6==0 and i<300:
				walk.move(1,{"op":"spin","x":axis.x,"y":axis.y,"z":axis.z})
			walk.advance(DT)
			var q := Walk.attitude(a)
			var dq := (past.inverse()*q).normalized()
			total += Vector3(dq.x,dq.y,dq.z).dot(axis)*2.0
			worst = maxf(worst,dq.get_angle())
			deviation = maxf(deviation,Vector3(dq.x,dq.y,dq.z).cross(axis).length())
			past = q
		check(total>TAU and total<8.5,"Full continuous turn")
		check(deviation<0.0001 and worst<0.028,"No roll flips")
		check(Walk.angular(a).length()<0.001,"Stabilization")
		walk.advance(0.1)
		check(Walk.attitude(a).angle_to(past)<0.001,"No unwanted levelling")
	check(Walk.position(a)==still and Walk.position(b)==spectator and Walk.attitude(b).angle_to(facing)<0.001,"Independent seats and translation")
	check(walk.move(1,{"op":"spin","x":NAN,"y":0,"z":0})!="","Invalid spin")
	var reel := Walk.anchor("1",false)
	var max_range := 0.0
	for i in range(720):
		if i<210 and i%6==0: walk.move(1,{"op":"move","x":0,"y":0,"z":1})
		walk.advance(DT)
		max_range = maxf(max_range,Walk.position(a).distance_to(reel))
	check(max_range<=Walk.LINE_LENGTH+0.001 and max_range>Walk.LINE_LENGTH-1.0,"Last metre of line")
	check(absf(a.x-still.x)<0.09 and absf(a.y-still.y)<0.09,"No tether orbit")
	check(Walk.velocity(a).is_zero_approx(),"Brake after paying out")
	check(Walk.position(b)==spectator,"No force on partner")
	var w := Work.initial()
	walk.navigate("1",w,"desk")
	for i in range(900): walk.advance(DT)
	check(walk.on_site(w,"desk","1"),"Return to the port after free rotation")
	for length: float in [1.0,2.4,5.0]:
		for width: float in [1.2,1.6,2.6]:
			var d := Assembly.starter()
			d.parts[2].length = length
			d.parts[2].diameter = width
			var other := Walk.new(d)
			other.wings = true
			other.service = true
			other.exit_pod(1,other.height,width,true)
			w.kind = "kite"
			for place: String in ["site","desk","site","meet","site"]:
				other.navigate("1",w,place)
				for i in range(720): other.advance(DT)
				check(other.on_site(w,place,"1"),"Solo crossover %s %.1f × %.1f" % [place,length,width])
	print(checks," rotation, reel and cross-hull routes: ",failures," failures")
	quit(1 if failures else 0)
