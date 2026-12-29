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


func _initialize() -> void:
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
