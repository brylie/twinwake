# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A short-range EVA in the hard-docked frame. The boom bears the main
## pallet. The crew carry a removable service unit and torque the frame.
## Positions are in metres from the hatch, just like Spacewalk.
const Install := preload("res://game/model/station_build.gd")
const Beam := preload("res://game/model/beam.gd")
const Walk := preload("res://game/model/spacewalk.gd")
const Assembly := Walk.Assembly
const Size := Assembly.Size
const Cargo := Assembly.Cargo
const Objectives := preload("res://game/model/objectives.gd")
const OPS := ["grab","recall","pulse_in","pulse_out","index_unit","seat","drive","release_driver","test_joint","switch_job"]
const PART := {"loft":"Air manifold","truss":"Bus bar","pier":"Coolant pump"}
const MASS := {"loft":22.0,"truss":14.0,"pier":32.0}
const CHECK := {"loft":"Pressure test","truss":"Continuity test","pier":"Flow test"}
const TESTED := {"loft":"Seal holds","truss":"Circuit closed","pier":"Loop primed"}
const LEVEL := {"loft":2.52,"truss":3.92,"pier":1.12}
const ROLL := {"loft":0.0,"truss":PI/4,"pier":-PI/6}
const TEST_TIME := 1.8
const TORQUE := {"loft":[22,30],"truss":[26,34],"pier":[32,24]}
const RATE := Beam.RATE
const BAND := Beam.BAND
const HOLD := Beam.HOLD
const PORT := Size.HATCH+Size.LARK_FORE
const CRADLE := Vector3(-0.68,Size.HATCH+Size.LARK_ORIGIN-0.18,1.71)
const STANDOFF := 0.52
const PULSE := 0.18
const MAX_RATE := 0.24
const CAPTURE := 0.15
const LIFT := Cargo.TRANSFER*0.80
const UNFOLD := 8.8
const REEL_SPEED := 1.65
const RESCUE := 6.0


static func docked(o: Dictionary) -> bool:
	return o.target=="waystation" and o.state=="docked"


static func frame(kind: String) -> Vector3:
	return Vector3(0,PORT+LEVEL[kind],1.53)


static func socket(kind: String) -> Vector3:
	return frame(kind)+Vector3(-0.68,0,0.13)


static func fastener(kind: String, index: int) -> Vector3:
	return frame(kind)+Vector3(0.65,0.47 if index==0 else -0.47,0.11)


static func grip(suit: Dictionary) -> Vector3:
	return Walk.position(suit)+Walk.attitude(suit)*HOLD


static func motion(suit: Dictionary) -> Vector3:
	# The hand shares the pack's linear velocity plus the velocity of
	# the grip about the pack when the astronaut lets go during a turn.
	return Walk.velocity(suit)+Walk.attitude(suit)*Walk.angular(suit).cross(HOLD)


static func set_part(f: Dictionary, p: Vector3, v: Vector3=Vector3.ZERO, q: Quaternion=Quaternion.IDENTITY, w: Vector3=Vector3.ZERO) -> void:
	f.part = {"x":p.x,"y":p.y,"z":p.z,"vx":v.x,"vy":v.y,"vz":v.z,"wx":w.x,"wy":w.y,"wz":w.z}
	Walk.set_attitude(f.part,q)


static func carry(f: Dictionary, suit: Dictionary) -> void:
	# The handholds face the astronaut. Convert body rates to dock axes
	# once, so a released object retains its own spin even as the suit stops.
	var q := Walk.attitude(suit)
	set_part(f,grip(suit),motion(suit),q*Quaternion(Vector3.UP,PI),q*Walk.angular(suit))


static func keyed(kind: String) -> Quaternion:
	return Quaternion(Vector3.BACK,-ROLL[kind])


static func initial(kind: String) -> Dictionary:
	var f := {"kind":kind,"stage":"lift","item":"rack","holder":0,"bolts":0,
		"driver":0,"started":-1.0,"result":"","checker":0,"testing":-1.0,"verified":false,"leg":0}
	set_part(f,CRADLE)
	return f


static func requested(f: Dictionary) -> float:
	return TORQUE[f.kind][mini(1,f.bolts)]


static func torque(f: Dictionary, time: float) -> float:
	return Beam.torque(f,time)


static func facing(place: String) -> Quaternion:
	return Quaternion(Vector3.UP,-1.12 if place=="bolt" else PI)


static func enter(s: Dictionary, eva: Walk, player: int, pilot: int) -> void:
	var t: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
	eva.station_port = PORT if eva.lark else Size.HATCH+Size.COLLAR
	eva.loft = t.get("depot",false) or ("install" in s.ops.get("fit",{}) and s.ops.fit.kind=="loft")
	eva.truss = t.get("truss",false)
	eva.pier = t.get("pier",false)
	eva.work_y = LEVEL[s.ops.fit.kind] if "fit" in s.ops else 0.0
	var suit: Dictionary = eva.suits[str(player)]
	var other: Dictionary = eva.suits.get(str(3-player),{})
	suit.end_id = player-1
	suit.coupled = false
	suit.job = "rig" if player==pilot else "bolt"
	if "job" in other: suit.job = "bolt" if other.job=="rig" else "rig"
	suit.load_kg = 0.0


static func task(f: Dictionary, suit: Dictionary, paired: bool) -> String:
	if f.is_empty() or f.verified: return "inspect"
	if Install.active(f): return "install"
	if Beam.active(f): return "beam_bolt" if f.beam.phase=="bolts" else "beam"
	if not paired:
		if f.item!="fitted": return "rig"
		return "bolt" if f.bolts<2 else "rig"
	return suit.job


static func desired(f: Dictionary, place: String) -> Quaternion:
	if place=="rig":
		if f.item=="loose": return Walk.attitude(f.part)*facing(place)
		if f.item in ["carried","fitted"]: return keyed(f.kind)*facing(place)
	return facing(place)


static func telemetry(s: Dictionary, suit: Dictionary, paired: bool) -> Dictionary:
	var f: Dictionary = s.ops.get("fit",{})
	if Install.active(f): return Install.telemetry(f,suit,paired,s.time)
	if Beam.active(f): return Beam.telemetry(f.beam,suit,paired)
	var place := task(f,suit,paired)
	var at := Vector3.ZERO
	var aim := Vector3.ZERO
	var ready := false
	var speed := Walk.velocity(suit).length()
	var target := desired(f,place)
	var q := Walk.attitude(suit)
	var angle := q.angle_to(target)
	var delta := q.inverse()*target
	var roll := wrapf(2.0*atan2(delta.z,delta.w),-PI,PI)
	var stable: bool = not suit.auto and speed<MAX_RATE and Walk.angular(suit).length()<0.17 and angle<0.24
	if place=="rig":
		at = socket(f.kind) if f.item in ["carried","fitted"] else Walk.position(f.part)
		aim = at-target*HOLD
		if f.item=="loose":
			stable = not suit.auto and motion(suit).distance_to(Walk.velocity(f.part))<0.48 and angle<0.56
		ready = stable and f.item!="reeling" and grip(suit).distance_to(at)<(CAPTURE if f.item=="carried" else 0.29)
	elif place=="bolt":
		at = fastener(f.kind,mini(1,f.bolts))
		aim = at+Vector3(0.612,0,0.469)
		ready = stable and Walk.position(suit).distance_to(aim)<0.20 and f.bolts<2
	var remaining := Walk.position(suit).distance_to(aim)
	return {"station":place,"ready":ready,"range":remaining,"tx":at.x,"ty":at.y,"tz":at.z,
		"gx":aim.x,"gy":aim.y,"gz":aim.z,"angle":angle,"roll":roll}


static func stop(f: Dictionary, result: String="") -> void:
	Beam.stop(f,result)


static func release(f: Dictionary, suit: Dictionary) -> void:
	carry(f,suit)
	f.item = "loose"
	f.holder = 0
	suit.load_kg = 0.0


static func interrupt(s: Dictionary, eva: Walk, player: int) -> void:
	var f: Dictionary = s.ops.get("fit",{})
	if f.is_empty(): return
	if Install.active(f): Install.interrupt(f,player,s.time)
	if Beam.active(f): Beam.interrupt(f.beam,eva,player)
	if f.driver==player: stop(f,"interrupted")
	if f.checker==player: cancel_test(f)
	if f.holder==player:
		release(f,eva.suits[str(player)])
		f.item = "reeling"
		f.leg = 0


static func finish_driver(s: Dictionary, f: Dictionary, events: Array) -> void:
	var reading := torque(f,s.time)
	var difference := reading-requested(f)
	if absf(difference)>BAND:
		stop(f,"early" if difference<0 else "slip")
		return
	f.bolts += 1
	stop(f,"seated")
	Objectives.record(events,s,"bolt","%s bolt seated · %d N·m" % ["Upper" if f.bolts==1 else "Lower",roundi(reading)])


static func cancel_test(f: Dictionary) -> void:
	f.checker = 0
	f.testing = -1.0


static func command(s: Dictionary, events: Array, eva: Walk, player: int, cmd: Dictionary, paired: bool) -> String:
	var who := str(player)
	var suit: Dictionary = eva.suits[who]
	var f: Dictionary = s.ops.get("fit",{})
	if Install.active(f): return Install.command(s,events,eva,player,cmd,paired)
	if Beam.active(f): return Beam.command(s,events,eva,player,cmd,paired)
	if cmd.op in ["move","board","brake","spin"]:
		if cmd.op=="board" and f.get("holder")==player: return "Seat the unit or release it before boarding."
		var issue := eva.move(player,cmd)
		if issue=="" and (cmd.op=="board" or (cmd.op in ["move","spin"] and not Vector3(cmd.x,cmd.y,cmd.z).is_zero_approx())):
			if f.get("driver")==player: stop(f,"interrupted")
			if f.get("checker")==player: cancel_test(f)
		return issue
	if f.is_empty() or f.stage!="work" or f.verified:
		return "Board the ship to operate the station arm."
	var info := telemetry(s,suit,paired)
	var rig: bool = info.station=="rig"
	if cmd.op=="release_driver":
		# The clutch can cut power before the guest's key-up arrives.
		if not f.driver and not rig and f.result in ["slip","interrupted"]: return ""
		if f.driver!=player: return "Only the astronaut holding the driver can release it."
		finish_driver(s,f,events)
		return ""
	if f.driver==player: return "Release the driver first."
	if f.checker==player: return "Keep the probe steady during the test."
	match cmd.op:
		"switch_job":
			if not paired: return "Solo work follows the next open job."
			if f.holder==player: return "Put the unit down before changing tools."
			if suit.auto: eva.move(player,{"op":"brake"})
			suit.job = "bolt" if rig else "rig"
		"recall":
			if f.item!="loose": return "Only a drifting unit can be reeled in."
			f.item = "reeling"
			f.leg = 0
		"approach":
			if rig and f.holder!=0 and f.holder!=player: return "Your partner has the unit."
			if rig and f.item=="reeling": return "Wait for the retrieval line."
			if not rig and f.bolts==2: return "Both bolts seated. Test the service connection."
			var aim := Vector3(info.gx,info.gy,info.gz)
			# The last half metre is always flown by the player. A loose
			# unit is intercepted at its current position, never magnetised.
			var q := desired(f,info.station)
			if f.holder==player:
				aim.z += STANDOFF
				q = facing("rig")
			eva.navigate_to(who,aim,q)
		"index_unit":
			if f.holder!=player or suit.auto: return "Hold the unit clear of the rack first."
			eva.torques.erase(who)
			eva.attitudes[who] = desired(f,"rig")
		"grab":
			if f.holder==player:
				release(f,suit)
				if suit.auto: eva.coast(who)
				return ""
			if not rig or f.item not in ["rack","loose"]: return "The unit is unavailable. Check your job and the retrieval line."
			if not info.ready: return "Match the handholds and slow relative motion before grabbing."
			var body := Size.CREW_KG+Size.SUIT_KG+Size.PACK_KG
			suit.load_kg = MASS[f.kind]
			var v := Walk.velocity(suit).lerp(Walk.velocity(f.part),suit.load_kg/(body+suit.load_kg))
			eva.commit(suit,Walk.position(suit),v)
			f.item = "carried"
			f.holder = player
			carry(f,suit)
		"pulse_in","pulse_out":
			if f.holder!=player or suit.auto: return "Grip the unit and finish approach first."
			# Calibrated pack burst. It adds velocity and does not steer
			# or stop for the player, even if they miss the receiver.
			var thrust: float = PULSE*(1.0+suit.load_kg/(Size.CREW_KG+Size.SUIT_KG+Size.PACK_KG))
			return eva.move(player,{"op":"move","x":0.0,"y":0.0,"z":(-1 if cmd.op=="pulse_in" else 1)*thrust/(Walk.ACCEL*Walk.INPUT_WINDOW)})
		"seat":
			if f.holder!=player or not info.ready: return "Match the key, centre within 15 cm and slow below 0.24 m/s."
			eva.move(player,{"op":"brake"})
			f.item = "fitted"
			f.holder = 0
			suit.load_kg = 0.0
			set_part(f,socket(f.kind),Vector3.ZERO,keyed(f.kind))
			Objectives.record(events,s,"seated",PART[f.kind]+" latched")
		"drive":
			if rig or f.driver!=0 or not info.ready: return "Settle at the open bolt with the driver."
			if f.bolts==1 and f.item!="fitted": return "Seat the service unit before torquing the lower bolt."
			eva.move(player,{"op":"brake"})
			f.driver = player
			f.started = s.time
			f.result = ""
		"test_joint":
			if not rig or not info.ready or f.bolts!=2 or f.item!="fitted" or f.checker:
				return "Seat both bolts, then test the connection at the service unit."
			eva.move(player,{"op":"brake"})
			f.checker = player
			f.testing = s.time
		_:
			return "Use the tools for this assembly."
	return ""


static func advance(s: Dictionary, events: Array, eva: Walk, dt: float, paired: bool) -> void:
	var f: Dictionary = s.ops.get("fit",{})
	if f.is_empty() or f.stage!="work": return
	if Install.active(f):
		Install.advance(s,eva,paired)
		return
	if Beam.active(f):
		Beam.advance(s,events,eva,dt,paired)
		return
	if f.checker:
		var tester: Dictionary = eva.suits.get(str(f.checker),{})
		if tester.is_empty() or not telemetry(s,tester,paired).ready:
			cancel_test(f)
		elif s.time-f.testing>=TEST_TIME:
			cancel_test(f)
			Objectives.record(events,s,"tested_joint",TESTED[f.kind]+" · both bolts secure")
			if f.kind=="truss":
				f.beam = Beam.initial()
			else:
				f.install = Install.initial(s.time)
	if f.driver:
		var operator: Dictionary = eva.suits.get(str(f.driver),{})
		if operator.is_empty() or not telemetry(s,operator,paired).ready:
			stop(f,"interrupted")
		elif torque(f,s.time)>requested(f)+BAND:
			stop(f,"slip")
	if f.item=="carried":
		var suit: Dictionary = eva.suits[str(f.holder)]
		carry(f,suit)
	elif f.item=="loose":
		var v := Walk.velocity(f.part)
		var p := Walk.position(f.part)+v*dt
		var clear := Size.clear_station(Size.clear_lark(p,Size.HATCH,0.28,true),PORT,0.28,eva.loft,eva.truss,eva.pier,eva.work_y)
		if clear!=p:
			var n := p.direction_to(clear)
			v -= n*minf(0.0,v.dot(n))*1.12
		var q := Walk.attitude(f.part)
		var w := Walk.angular(f.part)
		if w.length()>0.0001: q = (Quaternion(w.normalized(),w.length()*dt)*q).normalized()
		set_part(f,clear,v,q,w)
		if clear.distance_to(CRADLE)>=RESCUE or clear.z<0.92:
			f.item = "reeling"
			f.leg = 0
	elif f.item=="reeling":
		var p := Walk.position(f.part)
		var goal := CRADLE
		if f.leg==0: goal = Vector3(p.x,p.y,3.55)
		if f.leg==1: goal = Vector3(CRADLE.x,CRADLE.y,3.55)
		var next := p.move_toward(goal,REEL_SPEED*dt)
		var q := Walk.attitude(f.part)
		set_part(f,next,(next-p)/dt,q.slerp(Quaternion.IDENTITY,minf(1.0,dt*4.5)))
		if next.is_equal_approx(goal):
			if f.leg<2: f.leg += 1
			else:
				f.leg = 0
				f.item = "rack"
				set_part(f,CRADLE)


static func valid(o: Dictionary, time: float) -> bool:
	var f: Variant = o.get("fit")
	if not f is Dictionary or not docked(o) or "manifest" not in o or o.lander_gone: return false
	var orders := Cargo.transfers(o.manifest)
	if o.exchanged>=orders.size() or f.get("kind") not in PART or orders[int(o.exchanged)].kind!=f.kind: return false
	if f.get("stage") not in ["lift","work","deploy"] or o.operation!=("" if f.stage=="work" else "transfer_pallet"): return false
	if f.get("item") not in ["rack","loose","reeling","carried","fitted"] or not f.get("verified") is bool: return false
	if f.get("result") not in ["","seated","early","slip","interrupted"]: return false
	for k: String in ["bolts","holder","driver","checker","leg"]:
		if not Assembly.whole(f.get(k),0,2): return false
	if f.holder and f.driver==f.holder: return false
	if (f.item=="carried")!=(f.holder!=0) or (f.leg and f.item!="reeling"): return false
	if (f.bolts==2 or (f.bolts==1 and f.driver)) and f.item!="fitted": return false
	if (f.verified and f.bolts!=2) or (f.stage=="deploy" and not f.verified): return false
	if f.stage=="lift" and (f.driver or f.bolts or f.item!="rack"): return false
	if not Assembly.number(f.get("started"),-1,time) or (f.started<0)!=(f.driver==0): return false
	if f.driver and f.bolts==2: return false
	if not Assembly.number(f.get("testing"),-1,time) or (f.testing<0)!=(f.checker==0): return false
	if f.checker and (f.bolts!=2 or f.verified): return false
	if "beam" in f:
		if "install" in f or not Beam.valid(f,time): return false
	elif "install" in f:
		if not Install.valid(f,time): return false
	elif f.verified: return false
	if not f.get("part") is Dictionary: return false
	for k: String in ["x","y","z","vx","vy","vz"]:
		if not Assembly.number(f.part.get(k),-100,100): return false
	for k: String in ["qx","qy","qz","qw","wx","wy","wz"]:
		if not Assembly.number(f.part.get(k),-1.6,1.6): return false
	if absf(Quaternion(f.part.qx,f.part.qy,f.part.qz,f.part.qw).length_squared()-1)>0.0002: return false
	if f.item=="fitted" and not Walk.position(f.part).is_equal_approx(socket(f.kind)): return false
	if f.item=="rack" and not Walk.position(f.part).is_equal_approx(CRADLE): return false
	return true


static func valid_crew(s: Dictionary, suits: Dictionary) -> bool:
	var f: Dictionary = s.ops.get("fit",{})
	if not f.is_empty():
		for id: int in [int(f.driver),int(f.holder),int(f.checker)]:
			if id!=0 and str(id) not in suits: return false
	for who: String in suits:
		var suit: Dictionary = suits[who]
		var carries: bool = f.get("holder")==int(who)
		if suit.get("job") not in ["rig","bolt"] or suit.meeting or suit.aft: return false
		if suit.station!=task(f,suit,true) or not Assembly.number(suit.get("angle"),0,PI+0.001): return false
		if not Assembly.number(suit.get("roll"),-PI-0.001,PI+0.001): return false
		if suit.get("end_id")!=int(who)-1 or not suit.get("coupled") is bool: return false
		if Beam.active(f):
			if suit.get("pad")!=suit.end_id or not Assembly.number(suit.get("load_kg"),0,Beam.Motion.KG): return false
			continue
		if Install.active(f) and suit.get("pad")!=suit.end_id: return false
		if suit.coupled: return false
		if suit.get("load_kg")!=(MASS[f.kind] if carries else 0.0): return false
		if carries and (suit.job!="rig" or suit.mode=="board" or Walk.position(f.part).distance_to(grip(suit))>0.01): return false
		if f.get("driver")==int(who) and (suit.job!="bolt" or not suit.ready): return false
		if f.get("checker")==int(who) and (suit.job!="rig" or not suit.ready): return false
	if Install.active(f): return Install.valid_crew(f,suits)
	return not Beam.active(f) or Beam.valid_crew(f.beam,suits)
