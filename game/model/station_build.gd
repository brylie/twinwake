# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Fitting out the freight loft and cold pier from their delivered pallets.
## Each side has its own captive feed screw, clutch and physical work sites.
## A pawl holds completed travel if the operator stops or drifts away.
const Beam := preload("res://game/model/beam.gd")
const Walk := Beam.Walk
const Assembly := Walk.Assembly
const Objectives := Beam.Objectives
const PORT := Beam.Motion.PORT
const PARTS := {"loft":["Lower shell","Window belt","Roof collar"],"pier":["Cold berth","Radiator"]}
const MARKS := {"loft":[25,19,32],"pier":[30,21]}
const SECONDS := {"loft":[2.4,2.95,2.12],"pier":[3.25,2.74]}
const RAISE := 3.4
const BOLT_X := 1.214


static func initial(time: float) -> Dictionary:
	var install := {"raised":time,"ends":[]}
	for i in 2:
		install.ends.append({"step":0,"feed":0.0,"driver":0,"started":-1.0,"result":""})
	return install


static func active(f: Dictionary) -> bool:
	return "install" in f and not f.verified


static func count(f: Dictionary) -> int:
	return PARTS[f.kind].size()


static func side(f: Dictionary, seat: int, paired: bool) -> int:
	if paired: return seat-1
	var ends: Array = f.install.ends
	return 1 if ends[1].step<ends[0].step else 0


static func point(kind: String, i: int, step: int) -> Vector3:
	var d := -1.0 if i==0 else 1.0
	if kind=="loft":
		return Vector3(d*BOLT_X,PORT+1.50+1.255*step,1.716)
	return Vector3(d*(1.213+step*0.794),PORT+1.129-step*0.34,1.716)


static func frame(f: Dictionary, time: float) -> float:
	return smoothstep(0,RAISE,time-f.install.raised) if f.kind=="loft" else 1.0


static func ready(f: Dictionary, i: int) -> bool:
	# Two courses must share a closed lower ring before advancing.
	return f.kind=="pier" or f.install.ends[i].step<=f.install.ends[1-i].step


static func torque(f: Dictionary, i: int) -> float:
	return MARKS[f.kind][mini(count(f)-1,f.install.ends[i].step)]+i*3


static func travel(f: Dictionary, i: int) -> float:
	return SECONDS[f.kind][mini(count(f)-1,f.install.ends[i].step)]


static func remaining(f: Dictionary, i: int) -> float:
	return (1.0-f.install.ends[i].feed)*travel(f,i)


static func load_at(f: Dictionary, i: int, time: float) -> float:
	var end: Dictionary = f.install.ends[i]
	return 0.0 if not end.driver else maxf(0.0,time-end.started-remaining(f,i))*Beam.RATE


static func progress(f: Dictionary, i: int, time: float) -> float:
	var end: Dictionary = f.install.ends[i]
	var feed: float = end.feed
	if end.driver: feed = minf(1,feed+maxf(0,time-end.started)/travel(f,i))
	return (end.step+feed)/count(f)


static func telemetry(f: Dictionary, suit: Dictionary, paired: bool, time: float) -> Dictionary:
	var i := side(f,suit.end_id+1,paired)
	var end: Dictionary = f.install.ends[i]
	var at := point(f.kind,i,mini(end.step,count(f)-1))
	# Both sockets take the same portable left-hand driver as the bus.
	var aim := at+Vector3(0.612,0,0.469)
	var angle := Walk.attitude(suit).angle_to(Quaternion(Vector3.UP,-1.12))
	var gap := Walk.position(suit).distance_to(aim)
	var stable: bool = not suit.auto and angle<0.24 and gap<0.20 and Walk.velocity(suit).length()<0.24 and Walk.angular(suit).length()<0.17
	var can_work: bool = stable and frame(f,time)>=1.0 and end.step<count(f) and ready(f,i)
	return {"station":"install","pad":i,"ready":can_work,"range":gap,"tx":at.x,"ty":at.y,"tz":at.z,
		"gx":aim.x,"gy":aim.y,"gz":aim.z,"angle":angle,"roll":0.0}


static func stop(f: Dictionary, i: int, time: float, reason: String) -> void:
	var end: Dictionary = f.install.ends[i]
	if not end.driver: return
	end.feed = minf(1,end.feed+(time-end.started)/travel(f,i))
	Beam.stop(end,reason)


static func interrupt(f: Dictionary, player: int, time: float) -> void:
	for i in 2:
		if f.install.ends[i].driver==player: stop(f,i,time,"interrupted")


static func release(s: Dictionary, events: Array, f: Dictionary, i: int) -> void:
	var end: Dictionary = f.install.ends[i]
	var diff := load_at(f,i,s.time)-torque(f,i)
	if absf(diff)>Beam.BAND:
		stop(f,i,s.time,"early" if diff<0 else "slip")
		return
	var piece: String = PARTS[f.kind][end.step]
	Beam.stop(end,"seated")
	end.feed = 0.0
	end.step += 1
	Objectives.record(events,s,"course_fit",Beam.SIDE[i]+" · "+piece.to_lower()+" secured")
	f.verified = f.install.ends[0].step==count(f) and f.install.ends[1].step==count(f)


static func command(s: Dictionary, events: Array, eva: Walk, player: int, cmd: Dictionary, paired: bool) -> String:
	var f: Dictionary = s.ops.fit
	var i := side(f,player,paired)
	var end: Dictionary = f.install.ends[i]
	var suit: Dictionary = eva.suits[str(player)]
	if cmd.op in ["move","board","brake","spin"]:
		var issue := eva.move(player,cmd)
		if issue=="" and (cmd.op=="board" or (cmd.op!="brake" and not Vector3(cmd.x,cmd.y,cmd.z).is_zero_approx())):
			interrupt(f,player,s.time)
		return issue
	if cmd.op=="release_driver":
		if end.driver==player: release(s,events,f,i)
		return ""
	if end.driver: return "Release the driver before changing tasks."
	if end.step>=count(f): return "Your bank is secure. Your partner has the other side."
	var info := telemetry(f,suit,paired,s.time)
	if cmd.op=="approach":
		eva.navigate_to(str(player),Vector3(info.gx,info.gy,info.gz),Quaternion(Vector3.UP,-1.12))
		return ""
	if not ready(f,i): return "Wait for your partner to close the other half of the ring."
	if cmd.op!="drive" or not info.ready: return "Settle at the marked feed screw before driving."
	eva.move(player,{"op":"brake"})
	end.driver = player
	end.started = s.time
	end.result = ""
	return ""


static func advance(s: Dictionary, eva: Walk, paired: bool) -> void:
	var f: Dictionary = s.ops.fit
	if f.kind=="loft": eva.loft = true
	for i in 2:
		var end: Dictionary = f.install.ends[i]
		if not end.driver: continue
		var suit: Dictionary = eva.suits.get(str(end.driver),{})
		if suit.is_empty() or not telemetry(f,suit,paired,s.time).ready:
			stop(f,i,s.time,"interrupted")
		elif load_at(f,i,s.time)>torque(f,i)+Beam.BAND: stop(f,i,s.time,"slip")


static func valid(f: Dictionary, time: float) -> bool:
	var install: Variant = f.install
	if f.kind not in PARTS or f.item!="fitted" or f.bolts!=2 or f.checker or f.driver: return false
	if not install is Dictionary or not Assembly.number(install.get("raised"),0,time): return false
	if not install.get("ends") is Array or install.ends.size()!=2: return false
	for i in 2:
		var end: Variant = install.ends[i]
		if not end is Dictionary or not Assembly.whole(end.get("step"),0,count(f)): return false
		if not Assembly.whole(end.get("driver"),0,2) or not Assembly.number(end.get("started"),-1,time): return false
		if not Assembly.number(end.get("feed"),0,1) or end.get("result") not in ["","seated","early","slip","interrupted"]: return false
		if end.driver and (end.result!="" or end.started<0 or end.started<install.raised): return false
		if not end.driver and end.started!=-1: return false
		if end.step==count(f) and (end.driver or end.feed>0 or end.result!="seated"): return false
	if f.kind=="loft" and absf(install.ends[0].step-install.ends[1].step)>1: return false
	for i in 2:
		if (install.ends[i].driver or install.ends[i].feed>0) and not ready(f,i): return false
	return f.verified==(install.ends[0].step==count(f) and install.ends[1].step==count(f))


static func valid_crew(f: Dictionary, suits: Dictionary) -> bool:
	for i in 2:
		var end: Dictionary = f.install.ends[i]
		if end.driver and (end.driver!=i+1 or not suits.get(str(i+1),{}).get("ready",false)): return false
	return true
