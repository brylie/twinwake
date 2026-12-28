# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each connected seat owns one suit. Controls specify a desired direction
## on the ground, never a position, a time step or a second player's seat.
const Rover := preload("res://game/model/rover.gd")
const Ground := Rover.Ground
const Assembly := Rover.Assembly
const Plan := preload("res://game/model/site_plan.gd")
const SPEED := 2.15
const BOUND := 3.85
const HOP := 2.05
const BOARD := 3.15
const RADIUS := 0.41
const NOTICE := 2.1
const PAD_ROCK := Vector2(-6.0,-6.5)
const ROCKS := ["Amber breccia","Frosted glass","Iron basalt","Landing basalt"]
const TOOLS := ["level","driver","welder","core","sensor"]
const RESULTS := ["","Core sealed","Station online","Pad level","Anchor set","Seam sealed","Too loose","Too tight","Tool free"]


static func position(w: Dictionary) -> Vector2:
	return Vector2(w.x,w.z)


static func rock(index: int) -> Vector2:
	return Ground.site_at(index)+Ground.PROBE if index<3 else PAD_ROCK


static func sensor(index: int) -> Vector2:
	return rock(index)+Plan.SEISMIC


static func stopped(r: Dictionary) -> bool:
	return r.grounded and absf(r.speed)<0.12


static func can_board(w: Dictionary, r: Dictionary) -> bool:
	return w.grounded and stopped(r) and position(w).distance_to(Rover.position(r))<=BOARD and w.tool==""


static func cancel(w: Dictionary) -> void:
	w.tool = ""
	w.index = -1
	w.age = 0.0
	w.trigger = 0.0


static func interrupt(w: Dictionary) -> void:
	w.east = 0.0
	w.south = 0.0
	w.fast = false
	w.ttl = 0.0
	cancel(w)


static func report(w: Dictionary, what: String) -> void:
	w.result = what
	w.fade = NOTICE
	cancel(w)


static func clear(p: Vector2, e: Dictionary, who: String, blocks: Array, margin: float=0.0) -> bool:
	if p.length()>Ground.LIMIT or p.length()<3.35: return false
	if not Rover.clears_person(Rover.position(e.rover),e.rover.yaw,p,margin): return false
	for k: String in e.walkers:
		if who!=k and position(e.walkers[k]).distance_squared_to(p)<0.86*0.86: return false
	for piece: Vector3 in blocks:
		if p.distance_squared_to(Vector2(piece.x,piece.z))<pow(piece.y+RADIUS+margin,2): return false
	for stone: Vector3 in Ground.ROCKS:
		if p.distance_squared_to(Vector2(stone.x,stone.z))<pow(stone.y+RADIUS,2): return false
	return true


static func exit_rover(ground: Ground, e: Dictionary, who: String, blocks: Array) -> String:
	var r: Dictionary = e.rover
	if r.remote or who in e.walkers: return "There is no astronaut in this seat."
	if not stopped(r): return "Stop on the ground to step out."
	if e.working>=0: return "Finish unloading or scanning before leaving."
	var nose := Ground.forward(r.yaw)
	var side := nose.orthogonal()*(1.0 if who=="1" else -1.0)
	# Try the seat's own side first. A blocked door must not put a suit
	# inside a rock, a wheel, a foundation or the partner's suit.
	for offset: Vector2 in [side*1.98,-side*1.98,side*1.89+nose*1.39,-side*1.89+nose*1.39,
			side*1.89-nose*1.39,-side*1.89-nose*1.39,-nose*2.35,nose*2.35]:
		var p := Rover.position(r)+offset
		if not clear(p,e,who,blocks): continue
		var w := {"x":p.x,"z":p.y,"h":ground.elevation(p),"yaw":r.yaw,"vx":0.0,"vz":0.0,
			"vertical":0.0,"grounded":true,"metres":0.0,"result":"","fade":0.0}
		interrupt(w)
		e.walkers[who] = w
		r.away = int(r.away)|int(who)
		Rover.interrupt(r)
		return ""
	return "No room to step out. Move Trail onto open ground."


static func enter_rover(e: Dictionary, who: String) -> String:
	if who not in e.walkers: return "You are already aboard Trail."
	if not can_board(e.walkers[who],e.rover): return "Finish work and walk within 3 m of stopped Trail."
	e.walkers.erase(who)
	e.rover.away = int(e.rover.away)&~int(who)
	Rover.interrupt(e.rover)
	return ""


static func input(w: Dictionary, cmd: Dictionary) -> String:
	if cmd.op=="hop":
		if w.tool!="" or not w.grounded: return "Plant your boots before jumping."
		w.grounded = false
		w.vertical = HOP
		return ""
	if not Assembly.number(cmd.get("east"),-1,1) or not Assembly.number(cmd.get("south"),-1,1) or not cmd.get("fast") is bool:
		return "Check the suit controls."
	var move := Vector2(cmd.east,cmd.south).limit_length()
	w.east = move.x
	w.south = move.y
	w.fast = cmd.fast
	w.ttl = Rover.TIMEOUT
	if move.length_squared()>0.03: cancel(w)
	return ""


static func step(ground: Ground, e: Dictionary, who: String, blocks: Array, dt: float) -> void:
	var w: Dictionary = e.walkers[who]
	w.fade = maxf(0,w.fade-dt)
	w.ttl = maxf(0,w.ttl-dt)
	if w.ttl<=0:
		w.east = 0.0
		w.south = 0.0
		w.fast = false
	var vel := Vector2(w.vx,w.vz)
	var start := position(w)
	if w.grounded:
		var move := Vector2(w.east,w.south)
		var desired := move*(BOUND if w.fast else SPEED) if w.tool=="" else Vector2.ZERO
		var accel := 5.2 if desired.length()>vel.length() else 9.0
		vel = vel.move_toward(desired,accel*dt)
		if move.length()>0.01 and w.tool=="": w.yaw = wrapf(rotate_toward(w.yaw,Ground.bearing(move),dt*8.6),-PI,PI)
	var next := start+vel*dt
	# Slide along a wheel, boulder or a curved wall at a glancing angle.
	if not clear(next,e,who,blocks):
		var a := Vector2(next.x,start.y)
		var b := Vector2(start.x,next.y)
		next = start
		if clear(a,e,who,blocks): next = a
		if absf(b.y-start.y)>next.distance_to(start) and clear(b,e,who,blocks): next = b
		var along := Ground.forward(e.rover.yaw)
		for axis: Vector2 in [along,along.orthogonal()]:
			var slide := start+axis*vel.dot(axis)*dt
			if slide.distance_to(start)>next.distance_to(start) and clear(slide,e,who,blocks): next = slide
		vel = (next-start)/dt
	w.x = next.x
	w.z = next.y
	w.vx = vel.x
	w.vz = vel.y
	w.metres += start.distance_to(next)
	var floor_y := ground.elevation(next)
	if w.grounded:
		w.h = floor_y
		return
	# A boot push sets a launch velocity. Gravity acts throughout the hop.
	w.h += w.vertical*dt-Ground.G*dt*dt*0.5
	w.vertical -= Ground.G*dt
	if w.h<=floor_y:
		w.h = floor_y
		w.grounded = true
		w.vertical = 0.0


static func valid(e: Dictionary) -> bool:
	if not e.get("walkers") is Dictionary or e.walkers.size()>2: return false
	var mask := 0
	for who: Variant in e.walkers:
		if who not in ["1","2"]: return false
		mask |= int(who)
		var w: Variant = e.walkers[who]
		if not w is Dictionary or not w.get("grounded") is bool or not w.get("fast") is bool: return false
		if w.get("tool") not in TOOLS+[""] or w.get("result") not in RESULTS: return false
		if not Assembly.whole(w.get("index"),-1,3) or (w.tool=="")!=(w.index==-1): return false
		if w.tool in ["level","driver","welder"] and (w.index>1 or e.phase!="build"): return false
		if w.tool!="" and not w.grounded: return false
		for k: String in ["x","z","h","yaw","vertical","vx","vz"]:
			if not Assembly.number(w.get(k),-100,100): return false
		if position(w).length()>Ground.LIMIT+0.001: return false
		for k: String in ["east","south"]:
			if not Assembly.number(w.get(k),-1,1): return false
		for k: String in ["ttl","trigger"]:
			if not Assembly.number(w.get(k),0,Rover.TIMEOUT+0.00001): return false
		if not Assembly.number(w.get("metres"),0,1e10) or not Assembly.number(w.get("fade"),0,NOTICE): return false
		if not Assembly.number(w.get("age"),0,4): return false
	if e.rover.is_empty(): return mask==0
	return e.rover.get("away")==mask and (not mask or (not e.rover.get("remote",true) and e.phase!="done"))
