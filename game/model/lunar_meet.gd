# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Fly to the actual relay released on the platform flight. Its epoch
## includes prior launches and research shifts. The target moves slightly
## out of the equatorial plane because the release spring has a normal kick.
const Orbit := preload("res://game/model/orbit.gd")
const Planner := preload("res://game/model/planner.gd")
const AXES := ["x","y","z"]
const REVS := 4
# A quarter turn keeps the two endpoint radii well conditioned while
# leaving room for a shorter-period ellipse even half a turn out of phase.
const SWEEP := TAU/4.0
const MU := Orbit.LUNAR_MU


static func position(a: Dictionary) -> Vector3:
	return Vector3(a.x,a.y,a.z)


static func velocity(a: Dictionary) -> Vector3:
	return Vector3(a.vx,a.vy,a.vz)


static func point(s: Dictionary, time: float, behind: float=0.0, closing: float=0.0,
		level: float=0.0, slide: float=0.0, lateral: float=0.0, drift: float=0.0) -> Dictionary:
	var epoch: Dictionary = s.expedition.platform
	var a := Orbit.after(epoch,time-epoch.time)
	if behind==0 and level==0 and lateral==0 and closing==0 and slide==0 and drift==0: return a
	# Differentiate the local rotating frame as well as the RCS offsets.
	var radial := position(a).normalized()
	var normal := radial.cross(velocity(a)).normalized()
	var along := normal.cross(radial)
	var rate := velocity(a).dot(along)/Orbit.distance(a)
	var delta := radial*level-along*behind+normal*lateral
	var dv := radial*(slide+rate*behind)+along*(closing+rate*level)+normal*drift
	for i in range(3):
		a[AXES[i]] += delta[i]
		a["v"+AXES[i]] += dv[i]
	return a


static func mean_anomaly(ec: float, es: float, e2: float) -> float:
	var y := sqrt(1.0-e2)*es
	return atan2(y,e2+ec)-y/(1.0+ec)


static func time_of_flight(p: float, r1: float, r2: float, c: float, sn: float) -> float:
	# Solve the two radius equations for e*cos(nu) and e*sin(nu).
	# The short arc plus complete phasing revolutions gives elapsed time.
	var a := p/r1-1.0
	var b := p/r2-1.0
	var h := (a*c-b)/sn
	var e2 := a*a+h*h
	if e2>=1: return INF
	var axis := p/(1.0-e2)
	var mean := acos(c)
	if e2>1.0e-17:
		mean = fposmod(mean_anomaly(b,h*c+a*sn,e2)-mean_anomaly(a,h,e2),TAU)
	return (REVS*TAU+mean)*sqrt(axis*axis*axis/MU)


static func injection(mid: Dictionary, goal: Dictionary) -> Vector3:
	var r1 := Orbit.distance(mid)
	var r2 := Orbit.distance(goal)
	var radial := position(mid).normalized()
	var up := position(goal).normalized()
	var normal := radial.cross(up).normalized()
	var along := normal.cross(radial)
	var c := clampf(radial.dot(up),-1.0,1.0)
	var sn := along.dot(up)
	if sn<0.25 or normal.z<0.85: return Vector3.INF
	var p := (r1+r2)*0.5
	var seconds: float = goal.time-mid.time
	for iteration in range(10):
		var duration := time_of_flight(p,r1,r2,c,sn)
		if not is_finite(duration): return Vector3.INF
		if absf(duration-seconds)<0.00001: break
		var slope := time_of_flight(p+1.0,r1,r2,c,sn)-duration
		if absf(slope)<0.00001: return Vector3.INF
		p += clampf((seconds-duration)/slope,-r1*0.04,r1*0.04)
	var vr := sqrt(MU/p)*((p/r1-1.0)*c-(p/r2-1.0))/sn
	return radial*vr+along*sqrt(MU*p)/r1-velocity(mid)


static func estimate(s: Dictionary, stages: Array, mid: Dictionary, goal: Dictionary, dv: Vector3) -> Dictionary:
	var burn := Planner.maneuver(s,stages,mid,"rendezvous",dv.x,dv.y,dv.z)
	if "error" in burn: return burn
	var end := Orbit.after(burn.departure,goal.time-burn.departure.time)
	# Subtract in double precision before narrowing to Vector3.
	var error := Vector3(end.x-goal.x,end.y-goal.y,end.z-goal.z)
	return {"burn":burn,"miss":error}


static func plan(s: Dictionary, stages: Array, behind: float, level: float) -> Dictionary:
	var epoch: Dictionary = s.expedition.get("platform",{})
	if s.body!=Orbit.MOON or epoch.is_empty() or not Orbit.stable(s):
		return {"error":"Capture into Oru orbit to meet Waystation."}
	var track := Orbit.metrics(epoch)
	var m := Orbit.metrics(s)
	if m.e>0.06 or m.inclination>0.14 or m.pe<5000 or m.ap>25000 or track.e>0.035:
		return {"error":"Use the near-circular 15 km Oru parking orbit."}
	var mid := Orbit.after(s,50.0)
	# Almost equal periods make waiting for a Hohmann window unreliable.
	# Choose a well-conditioned angle, then adjust the phasing ellipse
	# to gain or lose up to half a circuit over four revolutions.
	var axis: float = (m.r+track.r)*0.5
	var arrival: float = mid.time+(REVS+SWEEP/TAU)*TAU*sqrt(axis**3/MU)
	var aim := atan2(mid.y,mid.x)+SWEEP
	var goal := {}
	for iteration in range(6):
		goal = point(s,arrival,behind,0.0,level)
		arrival += angle_difference(atan2(goal.y,goal.x),aim)*track.period/TAU
	var best := {}
	# At very different altitudes the nearest passage can demand an
	# unsafe low point. A later passage gives the phasing ellipse room.
	for extra in range(2):
		if extra: goal = point(s,goal.time+track.period,behind,0.0,level)
		best = intercept(s,stages,mid,goal)
		if "error" not in best: break
	return best


static func intercept(s: Dictionary, stages: Array, mid: Dictionary, goal: Dictionary) -> Dictionary:
	var dv := injection(mid,goal)
	if not dv.is_finite(): return {"error":"No clear approach. Coast and try again."}
	# Correct the impulsive seed with the same finite motor and Kepler
	# propagation used by the simulation. The second burn is armed separately.
	for iteration in range(6):
		var trial := estimate(s,stages,mid,goal,dv)
		if "error" in trial: return trial
		var residual: Vector3 = trial.miss
		if residual.length()<0.035:
			var p: Dictionary = trial.burn
			if not Orbit.stable(p.departure): break
			p.target = "waystation"
			p.arrival = goal.time
			p.pe = Orbit.metrics(p.departure).pe
			return p
		var jacobian := Basis()
		for i in range(3):
			var test := dv
			test[i] += 0.0005
			var offset := estimate(s,stages,mid,goal,test)
			if "error" in offset: return offset
			jacobian[i] = (offset.miss-residual)/(test[i]-dv[i])
		if absf(jacobian.determinant())<0.001: break
		dv -= jacobian.inverse()*residual
	return {"error":"No clear phasing orbit. Coast a minute and recalculate."}
