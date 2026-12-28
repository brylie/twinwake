# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Site-relative metres. A building's local +Z faces its door or service
## side. The same transform drives the drawing board, anchors and solids.
const Ground := preload("res://game/model/lunar_ground.gd")
const Assembly := preload("res://game/model/assembly.gd")
const KINDS := ["grid","habitat","garden"]
const NAMES := {"grid":"Power and ice","habitat":"Habitat","garden":"Greenhouse","annex":"Field laboratory"}
const RADIUS := {"grid":2.17,"habitat":2.41,"garden":2.26}
const RING := {"grid":1.94,"habitat":2.25,"garden":2.18}
const ZONE := 13.0
const STEP := 0.5
const TURN := PI/12.0
const ACCESS := 2.45
const SEISMIC := Vector2(-1.68,0.42)


static func default_layout(legacy: bool=false) -> Dictionary:
	if legacy:
		return {"grid":[Ground.SUN_BANK.x,Ground.SUN_BANK.y,0.0],
			"habitat":[Ground.HAB.x,Ground.HAB.y,Ground.HAB_ANGLE],"garden":[Ground.FARM.x,Ground.FARM.y,0.0]}
	return {"grid":[-6.5,-1.5,0.0],"habitat":[7.0,-3.0,-PI/3.0],"garden":[2.0,-9.5,0.0]}


static func offset(layout: Dictionary, kind: String) -> Vector2:
	if kind=="annex": kind = "habitat"
	var spec: Array = layout[kind]
	return Vector2(spec[0],spec[1])


static func axis(layout: Dictionary, kind: String, delta: float=0.0) -> Vector2:
	if kind=="annex": kind = "habitat"
	var angle: float = layout[kind][2]+delta
	return Vector2(sin(angle),cos(angle))


static func socket(layout: Dictionary, kind: String, i: int, stand: bool=false) -> Vector2:
	if kind=="annex": kind = "habitat"
	var direction := axis(layout,kind,(-5 if i==0 else 5)*TURN)
	return offset(layout,kind)+direction*(RING[kind]+(1.05 if stand else 0.0))


static func fitting(layout: Dictionary, kind: String, i: int, step: int) -> float:
	# The cassette rail has sockets every 15 degrees. Fit front, middle
	# and aft panels from the corresponding part of the ring. On a tight
	# plan, use the nearest clear service position. The anchor at 75
	# degrees has already passed the drawing board's clearance checks.
	if kind=="annex": kind = "habitat"
	var sign_x := -1.0 if i==0 else 1.0
	var ideal := 3+step*3
	var centre := offset(layout,kind)
	var fixed := [Vector3(Ground.PROBE.x,0.98,Ground.PROBE.y),Vector3(Ground.STORES.x,0.94,Ground.STORES.y),
		Vector3(SEISMIC.x,0.4,Ground.PROBE.y+SEISMIC.y)]
	for other: String in KINDS:
		if other!=kind: fixed.append_array(bodies(layout,other))
	if kind=="habitat": fixed.append(bodies(layout,kind)[1])
	for n in [ideal,ideal+1,ideal-1,ideal+2,ideal-2]:
		if n<3 or n>10: continue
		var angle: float = n*sign_x*TURN
		var foot: Vector2 = centre+axis(layout,kind,angle)*(RING[kind]+1.05)
		if foot.length()>ZONE: continue
		var free := true
		for body: Vector3 in fixed:
			if foot.distance_to(Vector2(body.x,body.z))<body.y+0.70:
				free = false
				break
		if free: return angle
	return sign_x*5*TURN


static func steps(layout: Dictionary) -> Vector2:
	return offset(layout,"habitat")+axis(layout,"habitat")*3.08


static func bodies(layout: Dictionary, kind: String) -> Array:
	if kind=="annex": kind = "habitat"
	var p := offset(layout,kind)
	var result := [Vector3(p.x,RADIUS[kind],p.y)]
	if kind=="habitat":
		var door := steps(layout)
		result.append(Vector3(door.x,0.84,door.y))
	return result


static func safe_shape(layout: Variant) -> bool:
	if not layout is Dictionary or layout.size()!=KINDS.size(): return false
	for k: String in KINDS:
		var spec: Variant = layout.get(k)
		if not spec is Array or spec.size()!=3: return false
		for i in range(3):
			var limit := PI+0.00001 if i==2 else ZONE
			if not Assembly.number(spec[i],-limit,limit): return false
	return true


static func issue(layout: Variant) -> String:
	if not safe_shape(layout): return "Keep all three buildings on the site plan."
	# Reserve the loading lane, supply pallet, sample and sensor even
	# before the corresponding equipment has flown.
	var fixed := [Vector3(Ground.PROBE.x,0.98,Ground.PROBE.y),Vector3(Ground.STORES.x,0.94,Ground.STORES.y),
		Vector3(SEISMIC.x,0.4,Ground.PROBE.y+SEISMIC.y)]
	for kind: String in KINDS:
		for body: Vector3 in bodies(layout,kind):
			var p := Vector2(body.x,body.z)
			if p.length()+body.y>ZONE: return "Move the foundation inside the graded circle."
			if Vector2(p.x,minf(0,p.y)).length()<ACCESS+body.y: return "Leave the south approach open for Trail."
			for other: Vector3 in fixed:
				if p.distance_to(Vector2(other.x,other.z))<body.y+other.y+0.1: return "Leave the rock, sensor and supply pad clear."
			for k: String in KINDS:
				if kind==k: continue
				for other: Vector3 in bodies(layout,k):
					if p.distance_to(Vector2(other.x,other.z))<body.y+other.y+0.76: return "Leave a path between buildings."
		for i in range(2):
			var foot := socket(layout,kind,i,true)
			if foot.length()>ZONE: return "Turn both tool stations toward the site."
			for other: Vector3 in fixed:
				if foot.distance_to(Vector2(other.x,other.z))<other.y+0.55: return "Turn the anchors clear of the equipment."
			for k: String in KINDS:
				if kind==k: continue
				for other: Vector3 in bodies(layout,k):
					if foot.distance_to(Vector2(other.x,other.z))<other.y+0.55: return "Leave both anchors accessible on foot."
	return ""


static func edit(layout: Dictionary, locked: Array, cmd: Dictionary) -> String:
	var kind: Variant = cmd.get("kind")
	if kind not in KINDS or kind in locked: return "That foundation is fixed."
	var spec: Variant = cmd.get("spec")
	var proposed := layout.duplicate()
	proposed[kind] = spec
	var reason := issue(proposed)
	if reason!="": return reason
	# Snap sent values on the host as well. A client cannot smuggle an
	# invalid near-overlap between two cells on the planning grid.
	proposed[kind] = [snappedf(spec[0],STEP),snappedf(spec[1],STEP),snappedf(spec[2],TURN)]
	reason = issue(proposed)
	if reason!="": return reason
	layout[kind] = proposed[kind]
	return ""


static func installed(o: Dictionary) -> Array:
	var result := []
	for k: String in KINDS:
		if o[k]: result.append(k)
	return result
