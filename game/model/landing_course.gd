# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Body-fixed chart of Oru. Like Orbit, use double precision for the
## position, node times and burns. A chart fix is a millidegree (~24 cm).
const Orbit := preload("res://game/model/orbit.gd")
const Assembly := preload("res://game/model/assembly.gd")
const AXES := ["x","y","z"]
const OUTBOUND := ["plane_out","brake_point"]
const COAST := OUTBOUND+["plane_home"]
const LEAD := 0.175


static func fix(latitude: float, longitude: float) -> Dictionary:
	var lat := clampi(roundi(latitude*1000),-90000,90000)
	var lon := 0 if absi(lat)==90000 else wrapi(roundi(longitude*1000),-180000,180000)
	return {"lat":lat,"lon":lon}


static func same(a: Dictionary, b: Dictionary) -> bool:
	# JSON decodes numbers as floats. A saved pin and a fresh integer fix
	# can be the same coordinate even when their dictionaries hash differently.
	if a.is_empty() or b.is_empty(): return a.is_empty() and b.is_empty()
	return a.lat==b.lat and a.lon==b.lon


static func valid(p: Variant) -> bool:
	return p is Dictionary and p.size()==2 and Assembly.whole(p.get("lat"),-90000,90000) and \
		Assembly.whole(p.get("lon"),-180000,179999) and (absf(p.lat)!=90000 or p.lon==0)


static func coordinates(p: Dictionary) -> String:
	return "%.3f°%s   %.3f°%s" % [absf(p.lat)*0.001,"S" if p.lat<0 else "N",
		absf(p.lon)*0.001,"W" if p.lon<0 else "E"]


static func at(s: Dictionary) -> Dictionary:
	return fix(rad_to_deg(atan2(s.z,Orbit.norm(s.x,s.y))),rad_to_deg(atan2(s.y,s.x)))


static func direction(p: Dictionary) -> Dictionary:
	var a := deg_to_rad(p.lon*0.001)
	var b := deg_to_rad(p.lat*0.001)
	return {"x":cos(a)*cos(b),"y":sin(a)*cos(b),"z":sin(b)}


static func dot(a: Dictionary, b: Dictionary) -> float:
	return a.x*b.x+a.y*b.y+a.z*b.z


static func unit(a: Dictionary) -> Dictionary:
	var d := Orbit.distance(a)
	return {"x":a.x/d,"y":a.y/d,"z":a.z/d}


static func cross(a: Dictionary, b: Dictionary) -> Dictionary:
	return {"x":a.y*b.z-a.z*b.y,"y":a.z*b.x-a.x*b.z,"z":a.x*b.y-a.y*b.x}


static func node(target: Dictionary, normal: Dictionary) -> Dictionary:
	# The shortest change of inclination puts the target a quarter orbit
	# past the intersection. At a pole of this orbit any node will work.
	var axis := cross(target,normal)
	if Orbit.distance(axis)<1e-10:
		axis = cross({"x":1.0,"y":0.0,"z":0.0} if absf(normal.x)<0.8 else {"x":0.0,"y":1.0,"z":0.0},normal)
	return unit(axis)


static func angle(s: Dictionary, normal: Dictionary, aim: Dictionary) -> float:
	return atan2(dot(cross(normal,s),aim),dot(s,aim))


static func delay(s: Dictionary, normal: Dictionary, toward: Dictionary, lead: float=0.0) -> float:
	# Bracket the event on the Kepler ellipse rather than assuming a
	# constant angular velocity. Both nearly circular and inclined work.
	var start := unit(s)
	var tangent := cross(normal,start)
	var arc := fposmod(angle(s,normal,toward)-lead,TAU)
	var low := 0.0
	var high: float = Orbit.metrics(s).period
	for iteration in 44:
		var mid := 0.5*(low+high)
		var position := Orbit.coast(s,mid)
		var travel := fposmod(atan2(dot(position,tangent),dot(position,start)),TAU)
		if travel<arc: low = mid
		else: high = mid
	return 0.5*(low+high)


static func inclination(normal: Dictionary, p: Dictionary) -> float:
	return asin(clampf(absf(dot(normal,direction(p))),0.0,1.0))


static func schedule(s: Dictionary, returning: bool=false) -> void:
	var l: Dictionary = s.lander
	if returning:
		# The two planes determine the way back even if the landing missed
		# its pin. The parked craft never changed planes.
		var axis := unit(cross(l.normal,l.original))
		if angle(s,l.normal,axis)<0.0:
			for k: String in AXES: axis[k] *= -1.0
		l.phase = "plane_home"
		l.date = s.time+delay(s,l.normal,axis)
	elif inclination(l.normal,s.oru.target)>1e-9:
		var axis := node(direction(s.oru.target),l.normal)
		l.phase = "plane_out"
		l.date = s.time+delay(s,l.normal,axis)
	else:
		braking(s)


static func braking(s: Dictionary) -> void:
	var l: Dictionary = s.lander
	l.phase = "brake_point"
	l.date = s.time+delay(s,l.normal,direction(s.oru.target),LEAD)


static func plane_change(s: Dictionary) -> Dictionary:
	# An impulse turns only the transverse velocity at the common node.
	# Plan it without changing either plane until Lark can pay for it.
	var l: Dictionary = s.lander
	var up := unit(s)
	var previous := cross(l.normal,up)
	var normal: Dictionary = unit(cross(up,direction(s.oru.target))) if l.phase=="plane_out" else l.original
	var tangent := cross(normal,up)
	var vt: float = previous.x*s.vx+previous.y*s.vy+previous.z*s.vz
	var delta := {}
	for k: String in AXES:
		delta[k] = vt*(tangent[k]-previous[k])
	return {"normal":normal,"delta":delta}


static func range_m(s: Dictionary) -> float:
	return Orbit.distance(s)*angle(s,s.lander.normal,direction(s.oru.target))


static func follows_beacon(s: Dictionary) -> bool:
	# Older outposts have a site but no chart coordinate.
	return s.training.id!="" and s.expedition.get("site",-1)>=0 and s.expedition.job!="scout"


static func command(s: Dictionary, cmd: Dictionary) -> String:
	if not s.lander.is_empty() or s.ops.lander_gone or "lander" not in s.ops.kits:
		return "Choose the destination before releasing Lark."
	if s.body!=Orbit.MOON or not Orbit.stable(s): return "Enter Oru orbit to set a landing course."
	if follows_beacon(s):
		return "This delivery follows the outpost beacon. Fly a survey to explore elsewhere."
	if cmd.op=="aim_landing" and (not Assembly.number(cmd.get("latitude"),-90.0,90.0) or not Assembly.number(cmd.get("longitude"),-180.0,180.0)):
		return "Choose a point on Oru."
	if not "oru" in s: s.oru = {"target":{}}
	s.oru.target = fix(cmd.latitude,cmd.longitude) if cmd.op=="aim_landing" else {}
	return ""
