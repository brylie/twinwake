# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Optional time stops for two observers on a stable Ardin coast. These
## calculations sample the real conic and never create a second orbit.
const Orbit := preload("res://game/model/orbit.gd")
const Solar := preload("res://game/model/solar.gd")
const WIND := 0.000035
const SITES := 4
const AFTER := 12.0
const TARGETS := ["sunrise", "storm", "lightning", "reefs", "aurora"]
# Longitudes that bring the coastal shelf and the tilted auroral oval
# into view from a prograde equatorial orbit. Neither moves the vessel.
const SIGHTS := {"reefs": 0.12, "aurora": -2.44}


static func longitude(sector: int, epoch: float) -> float:
	return sector * PI / 2.0 + epoch * WIND + 0.48


static func storm(sector: int, epoch: float) -> Vector3:
	var a := longitude(sector,epoch)
	var latitude := 0.129 * cos(1.5 * PI * sector + 0.38) - 0.047
	return Vector3(cos(a),sin(a),latitude).normalized()


static func centers(epoch: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(SITES):
		result.append(storm(i,epoch))
	return result


static func pulse(sector: int, epoch: float) -> float:
	# Keep the visual peak in clouds.gdshader synchronized with this clock.
	return fposmod(fmod(epoch, 500000.0)*0.31 + storm(sector,epoch).dot(Vector3(3.0,13.4,6.1)), 1.0)


static func next_flash(sector: int, epoch: float) -> float:
	var at := epoch + fposmod(0.079 - pulse(sector, epoch), 1.0)/0.31
	return at + (0.079 - pulse(sector, at))/0.31


static func next(s: Dictionary, kind: String) -> Dictionary:
	if kind not in TARGETS or s.body != Orbit.HOME or not Orbit.stable(s) or s.mode != "manual" or not s.plan.is_empty():
		return {}
	var period: float = Orbit.metrics(s).period
	var last := 6.0
	var prev := Orbit.after(s,last)
	var light: float = Solar.star(prev).visible
	for i in range(1,151):
		var dt := 6.0 + i * (period * 1.10 / 150.0)
		var point := Orbit.after(s,dt)
		if kind in SIGHTS:
			var longitude_at: float = SIGHTS[kind]
			var before := angle_difference(longitude_at, atan2(prev.y,prev.x))
			var after := angle_difference(longitude_at, atan2(point.y,point.x))
			if before * after <= 0.0 and absf(before - after) < PI:
				var lo := last
				var hi := dt
				for j in range(24):
					var mid := 0.5 * (lo + hi)
					var midway := Orbit.after(s, mid)
					if angle_difference(longitude_at, atan2(midway.y,midway.x)) * before > 0.0:
						lo = mid
					else:
						hi = mid
				var above := Orbit.after(s,hi)
				var sun := Solar.star(above)
				var light_angle: float = (sun.x*above.x + sun.y*above.y + sun.z*above.z) / Orbit.distance(above)
				var visible := light_angle > 0.05 if kind == "reefs" else light_angle < -0.38
				if visible and absf(above.z) < Orbit.distance(above)*0.14:
					return {"kind":kind, "time":above.time}
		elif kind == "sunrise":
			var visible: float = Solar.star(point).visible
			if light < 0.5 and visible >= 0.5:
				var lo := last
				var hi := dt
				for j in range(25):
					var mid := 0.5*(lo+hi)
					if Solar.star(Orbit.after(s,mid)).visible < 0.5:
						lo = mid
					else:
						hi = mid
				return {"kind":kind, "time":s.time + hi}
			light = visible
		elif kind in ["storm", "lightning"]:
			for sector in range(SITES):
				var start := angle_difference(longitude(sector,prev.time),atan2(prev.y,prev.x))
				var end := angle_difference(longitude(sector,point.time),atan2(point.y,point.x))
				if start*end > 0.0 or absf(start-end) > PI:
					continue
				var at := lerpf(last,dt,absf(start)/maxf(absf(end-start),0.000001))
				var above := Orbit.after(s,at)
				var axis := storm(sector,above.time)
				var alignment: float = (axis.x*above.x+axis.y*above.y+axis.z*above.z) / Orbit.distance(above)
				if alignment <= 0.97:
					continue
				var sun := Solar.star(above)
				var illumination: float = axis.x*sun.x + axis.y*sun.y + axis.z*sun.z
				if kind == "lightning" and illumination < -0.18:
					return {"kind":kind, "time":next_flash(sector,above.time), "sector":sector}
				if kind == "storm" and illumination > 0.14:
					return {"kind":kind, "time":above.time, "sector":sector}
		last = dt
		prev = point
	return {}
