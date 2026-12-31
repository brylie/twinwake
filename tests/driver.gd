# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Closed-loop test driver. Uses only public telemetry and controls, so
## shared exercises can run at different frame rates and packet intervals.
const Session := preload("res://game/model/session.gd")
const Expedition := Session.Expedition
const Rover := Expedition.Rover
const Ground := Rover.Ground
const Commission := Expedition.Commission
const Hiker := preload("res://tests/hiker.gd")


static func steer(r: Dictionary, goal: Vector2, pace: float=5.6) -> Dictionary:
	var delta := goal-Rover.position(r)
	var error := angle_difference(r.yaw,Ground.bearing(delta))
	var direction := 1.0
	if absf(error)>1.86:
		direction = -1.0
		error = angle_difference(r.yaw+PI,Ground.bearing(delta))
	var d := delta.length()
	var limit := minf(pace,sqrt(maxf(0,d-0.65)*2.0*Rover.decel(r)*0.63))
	limit = minf(limit,lerpf(5.8,1.35,smoothstep(0.08,0.94,absf(error))))
	var turn := clampf(error*direction*2.15,-1,1)
	var brake: bool = d<1.38 or r.speed*direction>limit+0.12
	var gas := clampf((limit-r.speed*direction)*1.3,0.0,1.0)*direction
	return {"op":"drive_rover","gas":gas,"turn":turn,"brake":brake}


static func aim(r: Dictionary, site: int, e: Dictionary={}) -> Dictionary:
	var error := Expedition.error_angle(r,site,e)
	return {"op":"pan","value":clampf(4.0*error,-1.0,1.0)}


static func travel(host: Session, goal: Vector2, timeout: int=450) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if "region" in e and e.site>=0 and not Expedition.scouting(e):
		var centre := Ground.site_at(e.site,e)
		if goal==centre or goal==Ground.HOME:
			if not travel_leg(host,Expedition.approach(e),timeout): return false
	return travel_leg(host,goal,timeout)


static func travel_leg(host: Session, goal: Vector2, timeout: int) -> bool:
	var r: Dictionary = host.flight.s.expedition.rover
	for i in range(timeout):
		var cmd := steer(r,goal)
		if host.command(host.pilot,cmd)!="": return false
		host.advance(0.1)
		if Rover.position(r).distance_to(goal)<1.55 and Expedition.stopped(r):
			host.command(host.pilot,{"op":"drive_rover","turn":0,"gas":0,"brake":true})
			host.advance(0.4)
			return true
	print("Missed ",goal," at ",Rover.position(r),"  ",r.blocked,"  speed ",r.speed,"  yaw ",r.yaw)
	return false


static func scan(host: Session, index: int, commission: bool=true) -> bool:
	var e: Dictionary = host.flight.s.expedition
	var who := 3-host.pilot if host.crew.size()==2 else host.pilot
	for i in range(55):
		if host.command(who,aim(e.rover,index,e))!="": return false
		host.advance(0.1)
		if absf(Expedition.error_angle(e.rover,index,e))<0.03: break
	host.command(who,{"op":"pan","value":0.0})
	var issue := host.command(who,{"op":"field_work"})
	if issue!="":
		print("Scanner rejected ",issue)
		return false
	host.advance(Expedition.WORK_TIME+0.2)
	if e.phase=="build" and not Hiker.assemble(host,who): return false
	if e.phase=="commission": return configure(host) if commission else true
	return index in e.samples or e.phase in ["return","collect"]


static func adjust(e: Dictionary, i: int) -> Dictionary:
	var delta: float = Commission.dials(e)[i].fraction-e.setup.setting[i]
	var speed := 0.0 if absf(delta)<Commission.TOLERANCE*0.49 else clampf(delta*11.0,-1.0,1.0)
	return {"op":Commission.CONTROLS[i],"value":speed}


static func configure(host: Session) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if e.phase!="commission": return false
	for tick in range(75):
		for i in range(2):
			var who := 3-host.pilot if i==1 and host.crew.size()==2 else host.pilot
			if host.command(who,adjust(e,i))!="": return false
		host.advance(0.1)
		if e.phase in ["return","build","collect"]: return true
	return false
