# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A virtual crew for the headless tests. Only commands read the workpiece
## and move it. UI tests separately drive the mouse against the actual mesh.
const Work := preload("res://game/model/maintenance.gd")


static func stick(w: Dictionary) -> Vector2:
	var speed := Vector2(w.vx,w.vy)
	var aim := Work.error(w)-speed*speed.length()/6.5
	return Vector2.ZERO if aim.length()<0.039 else (aim*4.6).limit_length()


static func pulse(w: Dictionary) -> Dictionary:
	var a := stick(w)
	return {"op":"drive","x":a.x,"y":a.y}


static func lead(w: Dictionary) -> Dictionary:
	var goal := Work.JACK if w.routed else Work.CLIP
	var p := Work.plug(w).move_toward(goal,0.038)
	return {"op":"route_lead","x":p.x,"y":p.y}


static func advance_crank(w: Dictionary) -> Dictionary:
	return {"op":"turn_tool","value":minf(1.0,w.stroke+0.078)}


static func align(host, operator: int) -> bool:
	var w: Dictionary = host.flight.s.work
	for tick in range(60):
		if Work.aligned(w): return true
		if host.command(operator,pulse(w))!="": return false
		host.advance(0.1)
	return false


static func use(host, operator: int, tech: int) -> bool:
	var w: Dictionary = host.flight.s.work
	for tick in range(90):
		if w.fastened: return true
		if w.kind=="kite":
			if host.command(tech,lead(w))!="": return false
		else:
			if operator!=tech and host.command(operator,pulse(w))!="": return false
			if Work.error(w).length()<=Work.MAX_LOAD or operator==tech:
				if host.command(tech,advance_crank(w))!="": return false
		host.advance(0.1)
	return false
