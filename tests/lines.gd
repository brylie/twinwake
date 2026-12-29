# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## A short recording can hide a self-excited line. Check individual
## particles after the work pose has settled, and through a suit spin.
const Cable := preload("res://game/world/umbilical.gd")
const Walk := preload("res://game/model/spacewalk.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Work := preload("res://game/model/maintenance.gd")
const Suit := preload("res://game/world/suit.gd")
var failures := 0
var checks := 0


func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL: ",why)
		failures += 1


func check_site(kind: String, hz: int) -> void:
	var ship := Walk.new(Assembly.starter())
	var w := Work.initial()
	w.kind = "wing" if kind=="desk" else kind
	var site := "desk" if kind=="desk" else "site"
	var seat := "1" if site=="desk" else "2"
	var cable := Cable.new()
	var top := ship.height*0.5
	var shift := Vector3.UP*(top-Walk.HATCH)
	var spot := ship.spot(w,site,seat)+shift
	var port := ship.contact(w,site)+shift
	var reel := Walk.anchor(seat,kind=="kite")+shift
	var level := port.y if kind=="wing" else INF
	var prev := PackedVector3Array()
	var turning := 0.0
	var idle := 0.0
	var slack := INF
	var nearest := INF
	var endpoints := true
	var step := 1.0/hz
	for tick in range(10*hz):
		var time := tick*step
		var yaw := clampf((time-5.0)*0.2,0.0,1.0)*TAU
		var trim := Vector3(-0.109,0,0.063+0.034*sin(time*1.14))
		var suit := Transform3D(Basis(Walk.work_attitude(w,site,seat))*Basis(Vector3.UP,yaw)*Basis.from_euler(trim),spot)
		var eye := suit*Suit.EYE
		cable.tether(reel,eye,suit,step,ship.panel_radius-Walk.PANEL_OFFSET,top,level,Walk.LINE_LENGTH)
		endpoints = endpoints and cable.points[0]==reel and cable.points[-1]==eye
		if time>2.5:
			var length := 0.0
			for i in range(1,cable.points.size()):
				var p := cable.points[i]
				var speed := p.distance_to(prev[i])/step
				length += p.distance_to(cable.points[i-1])
				if time<=5.0:
					idle = maxf(idle,speed)
					nearest = minf(nearest,p.distance_to(port))
				else:
					turning = maxf(turning,speed)
			if time<=5.0: slack = minf(slack,length-eye.distance_to(reel))
		prev = cable.points.duplicate()
	var context := "%s %d Hz" % [kind,hz]
	print("  ",context,"   peak idle %.3f m/s    turning %.2f m/s    slack %.2f m" % [idle,turning,slack])
	check(endpoints,context+" ends on fairlead and backpack")
	check(slack>0.15,context+" slack")
	check(nearest>0.205,context+" clear of the tool")
	check(idle<0.064,context+" no self-excited motion")
	check(turning<2.8,context+" no jump on a full turn")
	cable.free()


func _initialize() -> void:
	for kind: String in ["wing","kite","desk"]:
		for hz: int in [24,60,144]:
			check_site(kind,hz)
	print(checks," live tether checks: ",failures," failures")
	quit(1 if failures else 0)
