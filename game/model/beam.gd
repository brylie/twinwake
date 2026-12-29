# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Power truss team lift. The host owns the member, both catches and
## the two drivers. A seat can only operate its own end in a linked game.
const Motion := preload("res://game/model/beam_motion.gd")
const Walk := Motion.Walk
const Assembly := Walk.Assembly
const Objectives := preload("res://game/model/objectives.gd")
const HOLD := Vector3(0,0.10,0.69)
const SIDE := ["Left","Right"]
const TORQUE := [28,36]
const RATE := 16.0
const BAND := 4.0
const CAPTURE := 0.18
const MAX_RATE := 0.22
const TILT := 0.22
const BOLT_X := 1.81
const REEL_SPEED := 1.45


static func initial() -> Dictionary:
	var b := {"phase":"rack","body":{},"pin":-1,"closure":0.0,"ends":[]}
	Motion.write(b.body,Motion.RACK,Motion.banked())
	for i in 2:
		b.ends.append({"held":false,"brake":false,"level":false,"driver":0,
			"started":-1.0,"result":"","done":false})
	return b


static func active(f: Dictionary) -> bool:
	return "beam" in f and not f.verified


static func bolt(i: int) -> Vector3:
	return Motion.GOAL+Vector3(-BOLT_X if i==0 else BOLT_X,0,0.126)


static func side(b: Dictionary, suit: Dictionary, paired: bool) -> int:
	if not paired:
		if b.phase=="bolts" and b.ends[0].done: return 1
		if b.phase=="flight" and b.pin==0 and suit.coupled: return 1
	return int(suit.end_id)


static func facing(b: Dictionary) -> Quaternion:
	if b.phase=="bolts": return Quaternion(Vector3.UP,-1.12)
	return Walk.attitude(b.body)*Quaternion(Vector3.UP,PI)


static func pose(suit: Dictionary, body: Dictionary) -> void:
	# Both handholds of each astronaut share the exact beam transform.
	# Also used by the guest after interpolating the *one* rigid body.
	var q := Walk.attitude(body)*Quaternion(Vector3.UP,PI)
	var p := Motion.point(body,suit.end_id)-q*HOLD
	var omega := Walk.angular(body)
	var v := Walk.velocity(body)+omega.cross(p-Walk.position(body))
	Motion.write(suit,p,q,v,q.inverse()*omega)


static func can_pin(b: Dictionary, i: int) -> bool:
	return b.phase=="flight" and b.pin!=i and Motion.point(b.body,i).distance_to(Motion.target(i))<CAPTURE \
		and Motion.velocity(b.body,i).length()<MAX_RATE and Walk.angular(b.body).length()<0.18 \
		and Walk.attitude(b.body).angle_to(Quaternion.IDENTITY)<TILT


static func telemetry(b: Dictionary, suit: Dictionary, paired: bool) -> Dictionary:
	var i := side(b,suit,paired)
	var station := "beam_bolt" if b.phase=="bolts" else "beam"
	var q := facing(b)
	var p := Walk.position(suit)
	var target := Motion.point(b.body,i)
	var aim := target-q*HOLD
	var angle := Walk.attitude(suit).angle_to(q)
	var stable: bool = not suit.auto and angle<0.32 and Walk.angular(suit).length()<0.24
	var ready: bool = stable and b.phase in ["rack","flight"] and aim.distance_to(p)<0.25 \
		and Walk.velocity(suit).distance_to(Motion.velocity(b.body,i))<0.40
	var gap := aim.distance_to(p)
	if station=="beam_bolt":
		target = bolt(i)
		aim = target+Vector3(0.612,0,0.469)
		gap = aim.distance_to(p)
		ready = stable and not b.ends[i].done and gap<0.19 and Walk.velocity(suit).length()<MAX_RATE
	elif suit.coupled:
		target = Motion.target(i)
		aim = target-Quaternion(Vector3.UP,PI)*HOLD
		angle = Walk.attitude(b.body).angle_to(Quaternion.IDENTITY)
		ready = can_pin(b,i)
		gap = Motion.point(b.body,i).distance_to(target)
	var axis := Walk.attitude(b.body)*Vector3.RIGHT
	return {"station":station,"ready":ready,"range":gap,"tx":target.x,"ty":target.y,"tz":target.z,
		"gx":aim.x,"gy":aim.y,"gz":aim.z,"angle":angle,"roll":atan2(axis.y,axis.x),"pad":i}


static func torque(end: Dictionary, time: float) -> float:
	return 0.0 if end.driver==0 else maxf(0.0,time-end.started)*RATE


static func stop(end: Dictionary, result: String="") -> void:
	end.driver = 0
	end.started = -1.0
	end.result = result


static func drop(b: Dictionary, eva: Walk, player: int) -> void:
	var end: Dictionary = b.ends[player-1]
	if not end.held: return
	end.held = false
	end.level = false
	end.brake = false
	var who := str(player)
	var suit: Dictionary = eva.suits[who]
	suit.load_kg = 0.0
	suit.coupled = false
	eva.inputs.erase(who)
	eva.torques.erase(who)
	eva.coast(who)


static func interrupt(b: Dictionary, eva: Walk, player: int) -> void:
	drop(b,eva,player)
	for end: Dictionary in b.ends:
		if end.driver==player: stop(end,"interrupted")
	# Losing the guest while waiting for the second grip should leave
	# the solo crew in charge with the powered sling holding steady.
	if player==2 and b.phase=="rack" and b.ends[0].held:
		eva.move(1,{"op":"brake"})
		b.ends[0].brake = true
		b.phase = "flight"


static func reconnect(b: Dictionary, eva: Walk) -> void:
	# Take the solo tag line offline as soon as the second seat joins.
	if b.ends[1].driver==1: stop(b.ends[1],"interrupted")
	if b.phase=="flight" and b.pin<0 and b.ends[0].held:
		eva.move(1,{"op":"brake"})
		b.ends[0].brake = true


static func finish(s: Dictionary, events: Array, f: Dictionary, i: int) -> void:
	var b: Dictionary = f.beam
	var end: Dictionary = b.ends[i]
	var reading := torque(end,s.time)
	var difference: float = reading-TORQUE[i]
	if absf(difference)>BAND:
		stop(end,"early" if difference<0 else "slip")
		return
	stop(end,"seated")
	end.done = true
	Objectives.record(events,s,"beam_bolt","%s truss bolt · %d N·m" % [SIDE[i],roundi(reading)])
	if b.ends[0].done and b.ends[1].done:
		b.phase = "fixed"
		f.verified = true
		Objectives.record(events,s,"beam_fixed","Crossbeam secure · both ends torqued")


static func command(s: Dictionary, events: Array, eva: Walk, player: int, cmd: Dictionary, paired: bool) -> String:
	var f: Dictionary = s.ops.fit
	var b: Dictionary = f.beam
	var who := str(player)
	var suit: Dictionary = eva.suits[who]
	var grip: Dictionary = b.ends[player-1]
	var i := side(b,suit,paired)
	var end: Dictionary = b.ends[i]
	if cmd.op in ["move","spin","brake","board"]:
		if grip.held and cmd.op=="board": return "Release your end with G before boarding."
		var issue := eva.move(player,cmd)
		if issue!="": return issue
		if cmd.op=="brake":
			if grip.held: grip.brake = true
		elif cmd.op=="board" or not Vector3(cmd.x,cmd.y,cmd.z).is_zero_approx():
			if end.driver==player: stop(end,"interrupted")
			grip.brake = false
			if cmd.op=="spin": grip.level = false
		return ""
	if cmd.op=="release_driver":
		if end.driver==player: finish(s,events,f,i)
		return ""
	if end.driver==player: return "Release your driver first."
	var info := telemetry(b,suit,paired)
	match cmd.op:
		"approach":
			if grip.held: return "Fly your end with the pack. X brakes, F catches."
			if b.phase in ["reel","lock"]: return "Wait for the beam to settle."
			if end.done: return "Your bolt is secure. Your partner has the other end."
			eva.navigate_to(who,Vector3(info.gx,info.gy,info.gz),facing(b))
		"grab":
			if grip.held:
				if b.phase=="lock": return "The catches are pulling in. Stand by."
				drop(b,eva,player)
				return ""
			if info.station!="beam" or not info.ready: return "Approach your own handholds and match their speed."
			eva.move(player,{"op":"brake"})
			grip.held = true
			grip.brake = false
			suit.coupled = true
			suit.load_kg = Motion.KG*0.5
			pose(suit,b.body)
			if b.phase=="rack" and (not paired or b.ends[0].held and b.ends[1].held):
				b.phase = "flight"
				Objectives.record(events,s,"beam_lift","Crossbeam free · match thrust to translate")
		"recall":
			if b.phase!="flight" or b.pin>=0 or b.ends[0].held or b.ends[1].held:
				return "Both crew must release the free beam before recall."
			b.phase = "reel"
		"index_unit":
			if not grip.held or b.phase!="flight": return "Grip the free beam first."
			eva.torques.erase(who)
			grip.level = not grip.level
		"pulse_in","pulse_out":
			if not grip.held or b.phase!="flight": return "Grip the free beam first."
			grip.brake = false
			return eva.move(player,{"op":"move","x":0.0,"y":0.0,"z":-0.64 if cmd.op=="pulse_in" else 0.64})
		"seat":
			if not grip.held or not info.ready: return "Bring your end within 18 cm and brake below 0.22 m/s. Level with Z."
			# One catch is a pivot. The second player must still fly and
			# latch the opposite shoe. Solo drives the tag line after pin 1.
			if b.pin<0:
				b.pin = i
				Objectives.record(events,s,"beam_pin",SIDE[i]+" catch engaged · swing about this end")
			else:
				b.phase = "lock"
				Objectives.record(events,s,"beam_seat","Both catches engaged · drawing in")
			eva.move(player,{"op":"brake"})
			grip.brake = true
		"drive":
			if info.station!="beam_bolt" or not info.ready: return "Seat both ends, then approach your bolt."
			eva.move(player,{"op":"brake"})
			end.driver = player
			end.started = s.time
			end.result = ""
		_:
			return "Left and right ends stay assigned to their own crew."
	return ""


static func intercept(b: Dictionary, eva: Walk) -> void:
	# Continue tracking a drifting grip during a guided recovery. Only
	# adjust the last waypoint so the hull-clear transit stays intact.
	for who: String in eva.suits:
		var suit: Dictionary = eva.suits[who]
		if suit.coupled or suit.mode!="panel" or who not in eva.paths: continue
		var path: Array = eva.paths[who]
		if path.is_empty(): continue
		var q := facing(b)
		var aim := Motion.point(b.body,suit.end_id)-q*HOLD
		var speed := Motion.velocity(b.body,suit.end_id)-Walk.angular(b.body).cross(q*HOLD)
		path[-1] = aim+speed/3.2
		eva.attitudes[who] = q
		if path.size()==1 and Walk.position(suit).distance_to(aim)<0.085 and Walk.velocity(suit).distance_to(speed)<0.12:
			if Walk.attitude(suit).angle_to(q)<0.1: eva.coast(who)


static func advance(s: Dictionary, events: Array, eva: Walk, dt: float, paired: bool) -> void:
	var b: Dictionary = s.ops.fit.beam
	var body: Dictionary = b.body
	match b.phase:
		"flight":
			Motion.fly(b,eva,paired,dt)
			intercept(b,eva)
		"reel":
			var p := Walk.position(body)
			var q := Walk.attitude(body)
			var aim := Motion.RACK
			if p.z<Motion.RACK.z and p.distance_to(Motion.RACK)>0.12:
				aim = Vector3(p.x,p.y,Motion.RACK.z)
			var next := p.move_toward(aim,REEL_SPEED*dt)
			var turn := q.slerp(Motion.banked(),minf(1.0,dt*1.1/maxf(0.001,q.angle_to(Motion.banked()))))
			Motion.write(body,next,turn,(next-p)/dt)
			if next.is_equal_approx(Motion.RACK) and turn.angle_to(Motion.banked())<0.003:
				b.phase = "rack"
				Motion.write(body,Motion.RACK,Motion.banked())
		"lock":
			# Short mechanical draw-in follows the actual residual offset.
			var fraction := minf(1.0,dt/(1.0-b.closure)*1.6)
			b.closure = minf(1.0,b.closure+dt*1.6)
			Motion.write(body,Walk.position(body).lerp(Motion.GOAL,fraction),Walk.attitude(body).slerp(Quaternion.IDENTITY,fraction))
			if b.closure>=1.0:
				Motion.write(body,Motion.GOAL,Quaternion.IDENTITY)
				for player in [1,2]:
					if not b.ends[player-1].held: continue
					pose(eva.suits[str(player)],body)
					drop(b,eva,player)
					eva.move(player,{"op":"brake"})
				b.phase = "bolts"
				Objectives.record(events,s,"beam_clamp","Saddles locked · fit the two end bolts")
		"bolts":
			for i in 2:
				var end: Dictionary = b.ends[i]
				if not end.driver: continue
				var suit: Dictionary = eva.suits.get(str(end.driver),{})
				if suit.is_empty() or not telemetry(b,suit,paired).ready:
					stop(end,"interrupted")
				elif torque(end,s.time)>TORQUE[i]+BAND:
					stop(end,"slip")
	for i in 2:
		if not b.ends[i].held: continue
		var suit: Dictionary = eva.suits[str(i+1)]
		pose(suit,body)
		if b.phase!="flight":
			suit.ax = 0.0
			suit.ay = 0.0
			suit.az = 0.0
			suit.jet_x = 0.0
			suit.jet_y = 0.0
			suit.jet_z = 0.0
		suit.mode = "brake" if b.ends[i].brake else ("hold" if Walk.velocity(suit).length()<0.01 else "drift")


static func valid(f: Dictionary, time: float) -> bool:
	var b: Variant = f.beam
	if f.kind!="truss" or f.item!="fitted" or f.bolts!=2 or f.checker or f.driver: return false
	if not b is Dictionary or b.get("phase") not in ["rack","flight","reel","lock","bolts","fixed"]: return false
	if f.verified!=(b.phase=="fixed") or not Assembly.whole(b.get("pin"),-1,1): return false
	if b.phase in ["rack","reel"] and b.pin!=-1: return false
	if b.phase in ["lock","bolts","fixed"] and b.pin<0: return false
	if not Assembly.number(b.get("closure"),0,1): return false
	if (b.closure==1)!=(b.phase in ["bolts","fixed"]): return false
	if b.phase in ["rack","flight","reel"] and b.closure!=0: return false
	var body: Variant = b.get("body")
	if not body is Dictionary: return false
	for k: String in ["x","y","z","vx","vy","vz"]:
		if not Assembly.number(body.get(k),-25,25): return false
	for k: String in ["qx","qy","qz","qw","wx","wy","wz"]:
		if not Assembly.number(body.get(k),-1.001,1.001): return false
	if absf(Quaternion(body.qx,body.qy,body.qz,body.qw).length_squared()-1)>0.0002: return false
	var p := Walk.position(body)
	var q := Walk.attitude(body)
	if p.distance_to(Motion.RACK)>11 or Walk.velocity(body).length()>3.0 or Walk.angular(body).length()>Motion.RATE+0.001: return false
	if b.phase=="rack" and (not p.is_equal_approx(Motion.RACK) or q.angle_to(Motion.banked())>0.003): return false
	if b.phase in ["bolts","fixed"] and (not p.is_equal_approx(Motion.GOAL) or q.angle_to(Quaternion.IDENTITY)>0.003): return false
	if b.phase in ["rack","bolts","fixed"] and (not Walk.velocity(body).is_zero_approx() or not Walk.angular(body).is_zero_approx()): return false
	if b.pin>=0 and Motion.point(body,b.pin).distance_to(Motion.target(b.pin))>CAPTURE+0.01: return false
	if not b.get("ends") is Array or b.ends.size()!=2: return false
	for i in 2:
		var end: Variant = b.ends[i]
		if not end is Dictionary: return false
		for k: String in ["held","brake","level","done"]:
			if not end.get(k) is bool: return false
		if end.held and b.phase not in ["rack","flight","lock"]: return false
		if (end.brake or end.level) and not end.held: return false
		if end.get("result") not in ["","seated","early","slip","interrupted"]: return false
		if not Assembly.whole(end.get("driver"),0,2) or not Assembly.number(end.get("started"),-1,time): return false
		if end.driver and (b.phase!="bolts" or end.done or end.result!="" or end.started<0): return false
		if not end.driver and end.started!=-1: return false
		if end.done!=(end.result=="seated") or (end.done and b.phase not in ["bolts","fixed"]): return false
	return f.verified==(b.ends[0].done and b.ends[1].done)


static func valid_crew(b: Dictionary, suits: Dictionary) -> bool:
	# Network snapshots always have a linked pair, even if one is aboard.
	if b.get("assist",false)!=false: return false
	for i in 2:
		var end: Dictionary = b.ends[i]
		var suit: Dictionary = suits.get(str(i+1),{})
		if suit.is_empty():
			if end.driver or end.held: return false
			continue
		if end.driver and (end.driver!=i+1 or not suit.ready): return false
		if end.held!=suit.coupled or suit.load_kg!=(Motion.KG*0.5 if end.held else 0.0): return false
		if not end.held: continue
		var expected := suit.duplicate()
		pose(expected,b.body)
		if suit.auto or suit.mode=="board" or Walk.position(suit).distance_to(Walk.position(expected))>0.005: return false
		if Walk.velocity(suit).distance_to(Walk.velocity(expected))>0.005: return false
		if Walk.attitude(suit).angle_to(Walk.attitude(expected))>0.005: return false
	return true
