# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Propulsion and short, powered steps. No physics bodies or scene coordinates.
const Assembly := preload("res://game/model/assembly.gd")
const Attitude := preload("res://game/model/attitude.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Program := preload("res://game/model/program.gd")
const Payload := preload("res://game/model/payload.gd")
const Maintenance := preload("res://game/model/maintenance.gd")
const Orbit := preload("res://game/model/orbit.gd")
const STEP := 1.0 / 60.0
const TARGET_ALT := 12000.0
const FLOW := Assembly.THRUST / Assembly.EXHAUST
const HOLD := 2.8
const RAMP := 6.5
const IDLE := 0.025
const ARC_PITCH := deg_to_rad(38.0)
# Ground tracks through the launch site, measured from east toward north.
const COURSES := [0, 30, 60, 90, -60, -30]


static func on_pad(stages: Array, design: Dictionary, guided: bool) -> Dictionary:
	var fuel := []
	for stage: Dictionary in stages:
		fuel.append(stage.fuel)
	return {"time": 0.0, "body": Orbit.HOME, "x": Orbit.R + 0.5, "y": 0.0, "z": 0.0,
		"vx": 0.0, "vy": 0.0, "vz": 0.0, "stage": 0, "fuel": fuel, "throttle": 0.0,
		"pitch": PI / 2.0, "heading": 0.0, "mode": "pad", "guided": guided, "course": 0,
		"ascent": "climb", "insert_at": -1.0, "release_at": -1.0, "release_power": 0.0,
		"rcs": Attitude.initial(PI / 2.0, 0.0), "recovery": Recovery.initial(design), "science": {},
		"revision": design.revision, "beam": 0, "panel": "intact", "cool_until": 0.0, "impacted": false, "plan": {},
		"training": Program.initial(), "ops":Payload.initial(design), "lander":{},"work":Maintenance.initial()}


static func mass(s: Dictionary, stages: Array) -> float:
	if Recovery.capsule(s):
		return Recovery.mass(s)
	var result := 0.0
	for i in range(s.stage, stages.size()):
		result += stages[i].dry + s.fuel[i]
	# Flight seats stay in the orbiter. The suited crew travel in Lark
	# until docking, or stay on Oru on a remote return.
	if not s.get("lander",{}).is_empty() and not s.ops.remote:
		result -= Assembly.Size.CREW_PAIR
	return result + Payload.mass_change(s.ops)


static func delta_v(s: Dictionary, stages: Array) -> float:
	if Recovery.capsule(s):
		return 0.0
	var m := mass(s, stages)
	return stages[s.stage].exhaust * log(m / (m - s.fuel[s.stage]))


static func burn_time(s: Dictionary, stages: Array, dv: float) -> float:
	return mass(s, stages) * (1.0 - exp(-dv / stages[s.stage].exhaust)) / flow(s, stages)


static func flow(s: Dictionary, stages: Array) -> float:
	return stages[s.stage].flow


static func ignite(s: Dictionary, stages: Array) -> bool:
	if Assembly.solid(stages[0]):
		# Pipit lights at clamp release. The crew can cancel the
		# countdown, but there is no throttle valve after ignition.
		s.release_power = 1.0
		s.release_at = s.time + HOLD
		s.throttle = 0.0
		s.mode = "spool"
		return true
	var weight := mass(s, stages) * Orbit.MU / (Orbit.R * Orbit.R)
	var power := clampf(1.45 * weight / stages[0].thrust, IDLE, 1.0)
	if s.fuel[0] <= (IDLE + power) * 0.5 * HOLD * flow(s, stages):
		return false
	s.release_power = power
	s.release_at = s.time + HOLD
	s.throttle = IDLE
	s.mode = "spool"
	return true


static func hold_down(s: Dictionary, stages: Array, dt: float) -> void:
	if Assembly.solid(stages[0]):
		s.time += dt
		if s.release_at-s.time<=1e-10: s.throttle = 1.0
		return
	# Integrate the smoothstep exactly. Propellant is consumed against the
	# pad clamps even when the pilot cuts power before release.
	var a := clampf(1.0 - (s.release_at - s.time) / HOLD, 0.0, 1.0)
	var b := minf(1.0, a + dt / HOLD)
	var integral := b ** 3 * (1.0 - b * 0.5) - a ** 3 * (1.0 - a * 0.5)
	s.fuel[0] -= flow(s, stages) * (IDLE * dt + (s.release_power - IDLE) * HOLD * integral)
	s.time += dt
	s.throttle = lerpf(IDLE, s.release_power, smoothstep(0.0, 1.0, b))


static func power_limit(s: Dictionary) -> float:
	return lerpf(s.release_power, 1.0, smoothstep(0.0, RAMP, s.time - s.release_at))


static func ascent_heading(s: Dictionary) -> float:
	if s.course == 0:
		return 0.0
	# Normal (0, -sin(i), cos(i)) crossed with position gives the tangent
	# along the selected great circle, even as the local horizon rotates.
	var i := deg_to_rad(s.course)
	return Orbit.attitude(s, -sin(i) * s.z - cos(i) * s.y, cos(i) * s.x, sin(i) * s.x).heading


static func guide_ascent(s: Dictionary, stages: Array) -> void:
	if Assembly.solid(stages[s.stage]):
		s.throttle = 1.0
		Attitude.target(s,ARC_PITCH if s.training.turn else PI/2.0,0.0,"ascent")
		return
	if s.training.id in Program.SUBORBITAL:
		practice(s,stages)
		return
	# Aim for a ballistic apex. The cutoff depends on the achieved orbit, so
	# the same profile adapts to two strap-ons, a core or a single engine.
	var a := Orbit.metrics(s)
	var gravity: float = Orbit.MU / (a.r * a.r) - a.vt * a.vt / a.r
	var maximum: float = stages[s.stage].thrust / mass(s, stages)
	var available := maximum * power_limit(s)
	var heading := ascent_heading(s)
	if s.ascent in ["climb", "turn"]:
		if a.ap < TARGET_ALT + 140.0 and a.bound:
			# Clear the tower, then tip progressively as the vehicle gains
			# speed. Blend into vertical-speed feedback before the coast.
			var arc := lerpf(PI/2.0,deg_to_rad(13.0),smoothstep(35.0,267.0,a.speed))
			var trim := clampf((195.0 - a.vr) * 0.075 + gravity, 0.0, available)
			var up := lerpf(available*sin(arc),trim,smoothstep(180.0,285.0,a.speed))
			var sideways := minf(sqrt(maxf(0, available ** 2 - up ** 2)), maxf(0, (425 - a.vt) * 0.55 + a.vr * a.vt / a.r))
			if sideways > 0.1:
				s.ascent = "turn"
			s.throttle = minf(1.0, Orbit.norm(up, sideways) / maximum)
			Attitude.target(s, atan2(up, sideways), heading, "ascent")
			return
		s.ascent = "coast"
		s.throttle = 0.0
		Attitude.target(s, 0, heading, "ascent")
	if s.ascent == "coast":
		Attitude.target(s, 0, heading, "ascent")
		# Predict the radial velocity zero only after drag has ended.
		if a.alt > Orbit.AIR and s.insert_at < 0:
			var lo := 0.0
			var hi := 300.0
			for i in range(32):
				var mid := (lo + hi) / 2.0
				if Orbit.dot_rv(Orbit.after(s, mid)) > 0:
					lo = mid
				else:
					hi = mid
			var top := Orbit.metrics(Orbit.after(s, hi))
			var duration := burn_time(s, stages, maxf(top.circular - top.speed, 0.0))
			s.insert_at = s.time + maxf(0.0, hi - duration * 0.32)
		if a.vr > 0.0 and (s.insert_at < 0 or s.time < s.insert_at - 1e-8):
			return
		s.ascent = "insert"
	# Finish at local circular speed and damp the last few m/s of descent.
	var east_error: float = a.circular - a.vt
	if absf(a.vr) < 1.6 and absf(east_error) < 0.25:
		s.throttle = 0.0
		Attitude.target(s, 0.0, heading)
		s.mode = "manual"
		s.ascent = "complete"
		return
	var east := clampf(east_error * 0.95 + a.vr * a.vt / a.r, 0.0, available)
	# Allow the stack time to pitch before requesting another correction.
	var up := clampf(gravity - a.vr * 0.28, -0.08 * east, 0.8 * available)
	if absf(east_error) < 0.25 and absf(a.vr) >= 1.6:
		up = -signf(a.vr) * minf(absf(a.vr), 2.0)
		east = 0.0
	east = minf(east, sqrt(maxf(0.0, available * available - up * up)))
	s.throttle = minf(1.0, Orbit.norm(up, east) / available)
	Attitude.target(s, atan2(up, east), heading, "ascent")


static func practice(s: Dictionary, stages: Array) -> void:
	# Use the actual stage and the same drag and integrator as hand flight.
	# Stop at a predicted (vacuum) high point, then let the coast play out.
	var a := Orbit.metrics(s)
	var hop: bool = s.training.id == "hop"
	var target := 2150.0 if hop else 8850.0
	if not a.bound or a.ap >= target:
		s.throttle = 0.0
		s.mode = "manual"
		s.ascent = "complete"
		Attitude.target(s,s.pitch,s.heading)
		return
	var available: float = stages[s.stage].thrust / mass(s,stages)
	var limit := minf(available*power_limit(s),19.0)
	var up := clampf(Orbit.MU/(a.r*a.r)+((91.0 if hop else 179.0)-a.vr)*0.46,0.0,limit)
	var east := 0.0
	if s.training.turn:
		s.ascent = "turn"
		# Start the arc on the crew's call. Waiting until the climb
		# speed saturates leaves no time to rotate before cutoff.
		up = minf(up,limit*sin(ARC_PITCH))
		east = clampf((213.0-a.vt)*0.51,0.0,sqrt(maxf(0.0,limit*limit-up*up)))
	s.throttle = Orbit.norm(up,east)/available
	Attitude.target(s,atan2(up,east),0.0,"ascent")


static func acceleration(s: Dictionary, mass_kg: float, stage: Dictionary) -> Dictionary:
	var r := Orbit.distance(s)
	var gravity := -Orbit.mu(s.body) / (r * r * r)
	var drag := 0.0
	if s.body == Orbit.HOME and r < Orbit.R + Orbit.AIR:
		var density := Recovery.density(r - Orbit.R)
		var speed := Orbit.speed(s)
		var covered: bool = s.ops.get("fairing_at",0.0)<0.0
		var diameter: float = stage.shrouded if covered else stage.diameter
		var cd: float = Assembly.NOSES.ogive.cd if covered else stage.cd
		var area: float = PI * diameter ** 2 * cd / 4.0
		if Recovery.capsule(s):
			area = Recovery.drag_area(s, 0.5 * density * speed * speed, mass_kg)
		drag = -0.5 * density * area * speed / mass_kg
	var thrust: float = s.throttle * stage.thrust / mass_kg
	var aim := Orbit.direction(s, s.pitch, s.heading)
	return {"x": gravity * s.x + drag * s.vx + thrust * aim.x,
		"y": gravity * s.y + drag * s.vy + thrust * aim.y,
		"z": gravity * s.z + drag * s.vz + thrust * aim.z}


static func integrate(s: Dictionary, stages: Array, dt: float) -> Dictionary:
	# Explicit midpoint, with mass evaluated halfway through the burn.
	var m := mass(s, stages)
	var d: Dictionary = stages[s.stage]
	var used: float = flow(s, stages) * s.throttle * dt
	var a := acceleration(s, m, d)
	var mid := s.duplicate()
	mid.time += dt * 0.5
	for k: String in ["x", "y", "z"]:
		mid[k] += s["v" + k] * dt * 0.5
		mid["v" + k] += a[k] * dt * 0.5
	var mid_a := acceleration(mid, m - used * 0.5, d)
	var next := s.duplicate()
	for k: String in ["x", "y", "z"]:
		next[k] += mid["v" + k] * dt
		next["v" + k] += mid_a[k] * dt
	next.time += dt
	next.fuel = s.fuel.duplicate()
	next.fuel[s.stage] = maxf(0.0, s.fuel[s.stage] - used)
	return next
