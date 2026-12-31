# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Spatial non-rotating body frames, metres, seconds, radians. All state and
## intermediate arithmetic uses 64-bit GDScript float, never scene vectors.
const HOME := "Ardin"
const MOON := "Oru"
const R := 100000.0
const MU := 4.0e10
const AIR := 6500.0
const HOME_CLEAR := 8000.0
const LUNAR_R := 14000.0
const LUNAR_MU := 6.0e8
const LUNAR_CLEAR := 2000.0
const DISTANCE := 480000.0
const SOI := 85000.0
const PHASE := 2.45
const RATE := sqrt(MU / (DISTANCE * DISTANCE * DISTANCE))


static func mu(body: String) -> float:
	return MU if body == HOME else LUNAR_MU


static func radius(body: String) -> float:
	return R if body == HOME else LUNAR_R


static func norm(x: float, y: float, z: float = 0.0) -> float:
	return sqrt(x * x + y * y + z * z)


static func distance(s: Dictionary) -> float:
	return norm(s.x, s.y, s.z)


static func speed(s: Dictionary) -> float:
	return norm(s.vx, s.vy, s.vz)


static func dot_rv(s: Dictionary) -> float:
	return s.x * s.vx + s.y * s.vy + s.z * s.vz


# Direction frame for small, metre-scale offsets before adding them to
# a double-precision position. Local axes are east, up and south.
static func horizon(s: Dictionary) -> Basis:
	var a := atan2(s.y,s.x)
	var latitude := atan2(s.z,norm(s.x,s.y))
	return Basis(Vector3(-sin(a),cos(a),0),Vector3(cos(latitude)*cos(a),cos(latitude)*sin(a),sin(latitude)),
		Vector3(sin(latitude)*cos(a),sin(latitude)*sin(a),-cos(latitude)))


static func direction(s: Dictionary, pitch: float, heading: float) -> Dictionary:
	# Local east, north, up. At a pole use longitude zero.
	var longitude := atan2(s.y, s.x)
	var latitude := atan2(s.z, norm(s.x, s.y))
	var east := cos(pitch) * cos(heading)
	var north := cos(pitch) * sin(heading)
	var up := sin(pitch)
	var outward := cos(latitude) * up - sin(latitude) * north
	return {"x": outward * cos(longitude) - east * sin(longitude),
		"y": outward * sin(longitude) + east * cos(longitude),
		"z": up * sin(latitude) + north * cos(latitude)}


static func attitude(s: Dictionary, x: float, y: float, z: float) -> Dictionary:
	var longitude := atan2(s.y, s.x)
	var latitude := atan2(s.z, norm(s.x, s.y))
	var outward := x * cos(longitude) + y * sin(longitude)
	var east := y * cos(longitude) - x * sin(longitude)
	var north := z * cos(latitude) - outward * sin(latitude)
	var up := z * sin(latitude) + outward * cos(latitude)
	return {"pitch": atan2(up, norm(east, north)), "heading": atan2(north, east)}


static func moon_at(t: float) -> Dictionary:
	var angle := PHASE + t * RATE
	var x := DISTANCE * cos(angle)
	var y := DISTANCE * sin(angle)
	return {"x": x, "y": y, "z": 0.0, "vx": -RATE * y, "vy": RATE * x, "vz": 0.0}


static func switch_frame(s: Dictionary) -> void:
	var moon := moon_at(s.time)
	var aim := direction(s, s.pitch, s.heading) if "pitch" in s else {}
	var sign_change := -1.0 if s.body == HOME else 1.0
	for k: String in ["x", "y", "z", "vx", "vy", "vz"]:
		s[k] += sign_change * moon[k]
	s.body = MOON if s.body == HOME else HOME
	if not aim.is_empty():
		s.merge(attitude(s, aim.x, aim.y, aim.z), true)


static func metrics(s: Dictionary) -> Dictionary:
	var m := mu(s.body)
	var r := distance(s)
	var floor_radius := radius(s.body)
	var hz: float = s.x * s.vy - s.y * s.vx
	var h := norm(s.y * s.vz - s.z * s.vy, s.z * s.vx - s.x * s.vz, hz)
	var vr := dot_rv(s) / r
	var vt := h / r
	var v2 := vr * vr + vt * vt
	var e := norm(vt * h / m - 1.0, vr * h / m)
	var inv_a := 2.0 / r - v2 / m
	var bound := inv_a > 0.0
	var ap := (1.0 + e) / inv_a - floor_radius if bound else -1.0
	var pe := h * h / (m * (1.0 + e)) - floor_radius
	var period := TAU / sqrt(m * inv_a ** 3) if bound else 0.0
	return {"alt": r - floor_radius, "r": r, "speed": sqrt(v2), "vr": vr, "vt": vt,
		"circular": sqrt(m / r), "ap": ap, "pe": pe, "e": e, "period": period,
		"bound": bound, "angle": atan2(s.y, s.x),
		"inclination": acos(clampf(hz / h, -1.0, 1.0)) if h > 0 else 0.0}


static func stable(s: Dictionary) -> bool:
	var a := metrics(s)
	if not a.bound or s.get("throttle", 0.0) > 0.0:
		return false
	if s.body == HOME:
		return a.pe >= HOME_CLEAR and a.ap + R < DISTANCE - SOI
	return a.pe >= LUNAR_CLEAR and a.ap + LUNAR_R < SOI


static func stumpff(z: float) -> Array[float]:
	# Power series near the parabolic limit avoids cancellation.
	if absf(z) < 0.001:
		return [0.5 - z * (1.0 / 24.0 - z * (1.0 / 720.0 - z / 40320.0)),
			1.0 / 6.0 - z * (1.0 / 120.0 - z * (1.0 / 5040.0 - z / 362880.0))]
	var q := sqrt(absf(z))
	if z > 0.0:
		return [(1.0 - cos(q)) / z, (q - sin(q)) / (q * z)]
	return [(cosh(q) - 1.0) / -z, (sinh(q) - q) / (-q * z)]


static func coast(s: Dictionary, seconds: float) -> Dictionary:
	# Solve the universal Kepler equation, then apply Lagrange f and g.
	# Returns only the six translational components. The caller owns the epoch.
	var r := distance(s)
	var m := mu(s.body)
	var root := sqrt(m)
	var alpha: float = 2.0 / r - (s.vx * s.vx + s.vy * s.vy + s.vz * s.vz) / m
	var rv: float = dot_rv(s) / root
	var dt := seconds
	if alpha > 1.0e-12:
		dt = fmod(dt, TAU / sqrt(m * alpha ** 3))
	var chi := root * dt / r
	if alpha > 1.0e-8:
		chi = root * dt * alpha
	elif alpha < -1.0e-8:
		var a := -1.0 / alpha
		chi = sqrt(a) * asinh(chi / sqrt(a))
	var u2 := 0.0
	var u3 := 0.0
	for i in range(64):
		var z := alpha * chi * chi
		var cs := stumpff(z)
		u2 = chi * chi * cs[0]
		u3 = chi * chi * chi * cs[1]
		var residual := rv * u2 + (1.0 - alpha * r) * u3 + r * chi - root * dt
		var derivative := rv * (chi - alpha * u3) + (1.0 - alpha * r) * u2 + r
		if absf(residual) < 1.0e-8 or i == 63:
			break
		var correction := residual / derivative
		chi -= correction
		if absf(correction) < 1.0e-13:
			break
	var f := 1.0 - u2 / r
	var g := dt - u3 / root
	var x: float = f * s.x + g * s.vx
	var y: float = f * s.y + g * s.vy
	var pos_z: float = f * s.z + g * s.vz
	var r1 := norm(x, y, pos_z)
	var df := root * (alpha * u3 - chi) / (r * r1)
	var dg := 1.0 - u2 / r1
	return {"x": x, "y": y, "z": pos_z, "vx": df * s.x + dg * s.vx,
		"vy": df * s.y + dg * s.vy, "vz": df * s.z + dg * s.vz}


static func after(s: Dictionary, dt: float) -> Dictionary:
	var future := coast(s, dt)
	future.time = s.time + dt
	future.body = s.body
	return future


static func boundary(s: Dictionary, kind: String) -> Array[float]:
	# Signed distance to the next unsafe side and its first time derivative.
	var x: float = s.x
	var y: float = s.y
	var vx: float = s.vx
	var vy: float = s.vy
	var limit := radius(s.body)
	match kind:
		"enter":
			var moon := moon_at(s.time)
			x -= moon.x
			y -= moon.y
			vx -= moon.vx
			vy -= moon.vy
			limit = SOI
		"exit":
			limit = SOI
		"air":
			limit = R + AIR
	var r := norm(x, y, s.z)
	var side := -1.0 if kind == "exit" else 1.0
	return [side * (r - limit), side * (x * vx + y * vy + s.z * s.vz) / r]


static func crossing(s: Dictionary, kind: String, horizon: float) -> float:
	# Called with short lookaheads (at most 10 s). Check a minimum inside
	# the bracket too, so a grazing pass cannot hide between two endpoints.
	var start := boundary(s, kind)
	var relative_speed := speed(s) + (RATE * DISTANCE if kind == "enter" else 0.0)
	if start[0] > horizon * (relative_speed + 5.0 * horizon):
		return INF
	var finish := boundary(after(s, horizon), kind)
	var lo := 0.0
	var hi := horizon
	if finish[0] > 0.0:
		if start[1] >= 0.0 or finish[1] <= 0.0:
			return INF
		for i in range(36):
			var mid := 0.5 * (hi + lo)
			if boundary(after(s, mid), kind)[1] > 0:
				hi = mid
			else:
				lo = mid
		if boundary(after(s, hi), kind)[0] > 0.0:
			return INF
		lo = 0.0
	for i in range(42):
		var mid := 0.5 * (hi + lo)
		if boundary(after(s, mid), kind)[0] > 0.0:
			lo = mid
		else:
			hi = mid
	return hi


static func next_event(s: Dictionary, horizon: float) -> Dictionary:
	var event := {"kind": "", "dt": INF}
	var boundaries := ["air", "enter"] if s.body == HOME else ["impact", "exit"]
	for kind: String in boundaries:
		var when := crossing(s, kind, horizon)
		if when < event.dt:
			event = {"kind": kind, "dt": when}
	return event
