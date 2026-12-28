# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Finite-burn guidance for departure, capture and a direct return to Ardin.
const Orbit := preload("res://game/model/orbit.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const LEAD := 1.85
const NOTICE := 40.0
const RETURN_PE := -2000.0
const EXIT_SPEED := 160.0
const MAX_INCLINATION := 0.04
const ENTRY_LEAD := 28.0
# Training corridor for this fictional atmosphere. A negative periapsis
# describes the projected path without drag or a solid surface.
const TRIAL_LOW := -3500.0
const TRIAL_HIGH := -500.0


static func plan(s: Dictionary, stages: Array) -> Dictionary:
	if s.throttle > 0.0 or s.mode != "manual":
		return {"error": "Cut thrust before planning."}
	if s.body == Orbit.HOME:
		if Orbit.metrics(s).inclination > MAX_INCLINATION:
			return equator(s, stages)
		return transfer(s, stages)
	if Orbit.stable(s):
		return homeward(s, stages)
	return capture(s, stages)


static func can_try(s: Dictionary) -> bool:
	return s.body==Orbit.HOME and s.mode=="manual" and s.recovery.phase=="stowed" and s.ops.state=="" and s.plan.is_empty() and not s.impacted and Orbit.stable(s)


static func trial(s: Dictionary, change: float) -> Dictionary:
	# Instantaneous impulse along the predicted velocity, at the same
	# epoch as the centre of the real burn. Never edit the vessel.
	var p := Orbit.after(s,ENTRY_LEAD)
	var factor := 1.0+change/Orbit.speed(p)
	for axis: String in ["vx","vy","vz"]:
		p[axis] *= factor
	return p


static func in_corridor(low: float) -> bool:
	return low>=TRIAL_LOW and low<=TRIAL_HIGH


static func deorbit(s: Dictionary, stages: Array) -> Dictionary:
	# Burn opposite the horizontal velocity, in the actual orbital plane.
	# Vis-viva gives a first estimate. Correct for finite thrust and any
	# residual radial motion with the same propagator used by the vehicle.
	if s.body != Orbit.HOME or s.mode != "manual" or not Orbit.stable(s):
		return {"error":"Start the entry burn from a stable orbit of Ardin."}
	if not s.recovery.chutes or not s.recovery.shield:
		return {"error":"A safe entry needs a shield and parachutes."}
	var mid := Orbit.after(s,ENTRY_LEAD)
	if s.training.id=="orbit":
		# Fly the speed change the engineer actually chose. Recheck it
		# with the fuel-consuming engine integrator before sending to pilot.
		var change: float = s.training.trial
		if change>=0 or not in_corridor(Orbit.metrics(trial(s,change)).pe):
			return {"error":"In M, slow down until the trial low point is between −3.5 and −0.5 km."}
		var factor := change/Orbit.speed(mid)
		var selected := maneuver(s,stages,mid,"deorbit",mid.vx*factor,mid.vy*factor,mid.vz*factor)
		if "error" in selected: return selected
		selected.pe = Orbit.metrics(selected.departure).pe
		if not in_corridor(selected.pe):
			return {"error":"The full burn missed the entry band. Aim nearer −2 km."}
		return selected
	var a := Orbit.metrics(mid)
	var rp := Orbit.R+RETURN_PE
	var speed := sqrt(Orbit.MU*(2.0/a.r-2.0/(a.r+rp)))
	var direction := {}
	for k: String in ["x","y","z"]:
		direction[k] = (mid["v"+k]-mid[k]*a.vr/a.r)/a.vt
	var dv: float = a.vt-speed
	var result := {}
	for iteration in range(4):
		result = maneuver(s,stages,mid,"deorbit",-direction.x*dv,-direction.y*dv,-direction.z*dv)
		if "error" in result:
			return result
		var pe: float = Orbit.metrics(result.departure).pe
		result.pe = pe
		if absf(pe-RETURN_PE)<0.5:
			return result
		var low := Orbit.R + pe
		dv += (pe-RETURN_PE)*speed*a.r/(2.0*low*(a.r+low))
	return result if absf(result.pe-RETURN_PE)<5.0 else {"error":"Circularize in a low orbit before deorbiting."}


static func equator(s: Dictionary, stages: Array) -> Dictionary:
	# A survey orbit crosses Oru's plane twice per revolution. Center a
	# finite burn on the next accessible node. Use the actual stage and
	# integrated trajectory, including the cost of changing inclination.
	var a := Orbit.metrics(s)
	if not Orbit.stable(s) or a.ap > 25000 or a.e > 0.035:
		return {"error": "Plane changes need a low, nearly circular orbit."}
	var lo := NOTICE
	var hi := lo
	var sign_z := signf(Orbit.after(s, lo).z)
	for step in range(10):
		hi += a.period / 12.0
		if sign_z * Orbit.after(s, hi).z <= 0.0:
			break
		lo = hi
	for step in range(32):
		var t := (lo + hi) * 0.5
		if sign_z * Orbit.after(s, t).z <= 0.0:
			hi = t
		else:
			lo = t
	var mid := Orbit.after(s, hi)
	var east := Orbit.direction(mid, 0.0, 0.0)
	var v := sqrt(Orbit.MU / Orbit.distance(mid))
	var dx: float = v * east.x - mid.vx
	var dy: float = v * east.y - mid.vy
	var dz: float = -mid.vz
	var result := {}
	# A long burn in the rotating local horizon leaves radial velocity
	# and a small cross-track offset. Correct both using the simulated end.
	for iteration in range(4):
		result = maneuver(s, stages, mid, "align", dx, dy, dz)
		if "error" in result:
			return {"error": "Insufficient fuel to align. Drop the core or launch east for Oru."}
		var stop: Dictionary = result.departure
		east = Orbit.direction(stop, 0.0, 0.0)
		v = sqrt(Orbit.MU / Orbit.distance(stop))
		dx += v * east.x - stop.vx
		dy += v * east.y - stop.vy
		dz -= stop.vz
		if absf(mid.vz) > 0.1:
			mid = Orbit.after(s, mid.time - s.time - clampf(stop.z / mid.vz, -1.0, 1.0))
	var predicted := Orbit.metrics(result.departure)
	if not Orbit.stable(result.departure) or predicted.inclination > MAX_INCLINATION or predicted.e > 0.035:
		return {"error": "Unable to align safely. Try a launch closer to the equator."}
	result.pe = predicted.pe
	return result


static func transfer(s: Dictionary, stages: Array) -> Dictionary:
	var a := Orbit.metrics(s)
	if not Orbit.stable(s) or a.ap > 25000 or a.e > 0.035 or a.inclination > MAX_INCLINATION:
		return {"error": "Use a low, near-circular equatorial orbit. Ascent assist can fly one."}
	# Find the next epoch when Oru leads by the desired angle. Newton adjusts
	# the mean-rate estimate for the actual eccentricity of the parking orbit.
	var relative_rate: float = TAU / a.period - Orbit.RATE
	var phase: float = Orbit.PHASE + s.time * Orbit.RATE - a.angle
	var wait := fposmod(phase - LEAD, TAU) / relative_rate
	for i in range(8):
		var future := Orbit.after(s, wait)
		var residual := wrapf(Orbit.PHASE + Orbit.RATE * future.time - atan2(future.y, future.x) - LEAD, -PI, PI)
		wait += residual / relative_rate
		if wait < NOTICE:
			wait += TAU / relative_rate
	var mid := Orbit.after(s, wait)
	var r := Orbit.distance(mid)
	var speed := sqrt(Orbit.MU * (2.0 / r - 2.0 / (r + Orbit.DISTANCE)))
	var east := Orbit.direction(mid, 0.0, 0.0)
	var result := maneuver(s, stages, mid, "transfer", speed * east.x - mid.vx,
		speed * east.y - mid.vy, speed * east.z - mid.vz)
	if "error" in result:
		return result
	var encounter := predict_entry(result.departure, 3800.0)
	if encounter.is_empty() or Orbit.metrics(encounter).pe < Orbit.LUNAR_CLEAR + 500:
		return {"error": "No safe intercept. Try a lower, more circular parking orbit."}
	result.arrival = encounter.time
	result.pe = Orbit.metrics(encounter).pe
	return result


static func predict_entry(departure: Dictionary, horizon: float) -> Dictionary:
	# The planner examines a copy. Real events are always located again in flight.
	for i in range(0, ceili(horizon), 10):
		var point := Orbit.after(departure, float(i))
		var when := Orbit.crossing(point, "enter", 10.0)
		if when != INF:
			var entry := Orbit.after(point, when)
			Orbit.switch_frame(entry)
			return entry
	return {}


static func capture(s: Dictionary, stages: Array) -> Dictionary:
	var a := Orbit.metrics(s)
	if a.vr >= 0.0 or a.pe < Orbit.LUNAR_CLEAR + 250.0 or a.pe + Orbit.LUNAR_R >= Orbit.SOI - 1000:
		return {"error": "Capture needs an inbound pass with at least 2.25 km of clearance."}
	# The closest approach is the inbound-to-outbound radial velocity zero.
	var lo := 0.0
	var hi := 10.0
	while hi < 5000 and Orbit.dot_rv(Orbit.after(s, hi)) < 0:
		hi *= 1.5
	for i in range(45):
		var mid := (lo + hi) / 2.0
		if Orbit.dot_rv(Orbit.after(s, mid)) < 0:
			lo = mid
		else:
			hi = mid
	var at_peri := Orbit.after(s, hi)
	var fraction := sqrt(Orbit.LUNAR_MU / Orbit.distance(at_peri)) / Orbit.speed(at_peri) - 1.0
	var result := maneuver(s, stages, at_peri, "capture",
		fraction * at_peri.vx, fraction * at_peri.vy, fraction * at_peri.vz)
	if "error" in result:
		return result
	if not Orbit.stable(result.departure):
		return {"error": "Predicted capture would be unsafe."}
	result.pe = Orbit.metrics(result.departure).pe
	return result


static func homeward(s: Dictionary, stages: Array) -> Dictionary:
	if not s.recovery.chutes or not s.recovery.shield:
		return {"error": "A safe return needs a heat shield and parachutes."}
	var a := Orbit.metrics(s)
	if not Orbit.stable(s) or a.e > 0.1 or a.ap > 40000.0:
		return {"error": "Use a low, circular orbit of Oru to plan the return."}
	# Search two synodic periods for an outbound lunar asymptote which
	# subtracts orbital velocity from Oru and aims down toward Ardin.
	var synodic: float = TAU / (TAU / a.period - Orbit.RATE)
	var previous := {}
	var left := NOTICE
	for i in range(65):
		var right := NOTICE + i * synodic / 32.0
		var trial := escape_trial(s, stages, right, false)
		if not previous.is_empty() and not trial.is_empty() and trial.vr < -20.0:
			if (previous.pe - RETURN_PE) * (trial.pe - RETURN_PE) <= 0.0:
				var plan := refine_return(s, stages, left, right)
				if not plan.is_empty():
					return plan
		left = right
		previous = trial
	return {"error": "No return corridor. Check fuel, inclination and lunar orbit."}


static func escape_trial(s: Dictionary, stages: Array, wait: float, finite: bool) -> Dictionary:
	var mid := Orbit.after(s, wait)
	var r := Orbit.distance(mid)
	var required := sqrt(EXIT_SPEED ** 2 + 2.0 * Orbit.LUNAR_MU * (1.0 / r - 1.0 / Orbit.SOI))
	var scale := required / Orbit.speed(mid)
	var trial := {}
	if finite:
		trial = maneuver(s, stages, mid, "return", (scale - 1.0) * mid.vx,
			(scale - 1.0) * mid.vy, (scale - 1.0) * mid.vz)
		if "error" in trial:
			return trial
	else:
		for k: String in ["vx", "vy", "vz"]:
			mid[k] *= scale
		trial.departure = mid
	# An escaping hyperbola has just one outbound crossing.
	var lo := 0.0
	var hi := 1500.0
	for i in range(36):
		var dt := (lo + hi) / 2.0
		if Orbit.distance(Orbit.after(trial.departure, dt)) < Orbit.SOI:
			lo = dt
		else:
			hi = dt
	var exit_state := Orbit.after(trial.departure, hi)
	Orbit.switch_frame(exit_state)
	var arrival := Orbit.metrics(exit_state)
	trial.pe = arrival.pe
	trial.vr = arrival.vr
	trial.exit = exit_state
	return trial


static func refine_return(s: Dictionary, stages: Array, lo: float, hi: float) -> Dictionary:
	# Refine the approximate bracket with the same finite motor burn used in
	# flight. A small allowance covers the displacement during long burns.
	lo = maxf(15.0, lo - 3.0)
	hi += 3.0
	var left := escape_trial(s, stages, lo, true)
	if "error" in left:
		return left
	var trial := {}
	for i in range(22):
		var mid := (lo + hi) / 2.0
		trial = escape_trial(s, stages, mid, true)
		if "error" in trial:
			return trial
		if absf(trial.pe - RETURN_PE) < 0.15:
			break
		if (trial.pe - RETURN_PE) * (left.pe - RETURN_PE) > 0.0:
			lo = mid
		else:
			hi = mid
	if absf(trial.pe - RETURN_PE) > 2.0 or trial.vr >= 0.0:
		return {}
	for i in range(0, 4200, 10):
		var state := Orbit.after(trial.exit, i)
		var event := Orbit.next_event(state, 10.0)
		if event.kind == "enter":
			return {}
		if event.kind == "air":
			trial.arrival = state.time + event.dt
			return trial
	return {}


static func maneuver(s: Dictionary, stages: Array, mid: Dictionary, kind: String,
		dx: float, dy: float, dz: float) -> Dictionary:
	var dv := Orbit.norm(dx, dy, dz)
	if dv > Vehicle.delta_v(s, stages) - 0.1:
		return {"error": "Not enough fuel in this stage. Try separating the booster."}
	var duration := Vehicle.burn_time(s, stages, dv)
	var start: float = mid.time - duration * 0.5
	if start - s.time < 2.0:
		return {"error": "Too late for this window. Fly manually or retry from a save."}
	var aim := Orbit.attitude(mid, dx, dy, dz)
	var trial := s.duplicate(true)
	trial.merge(Orbit.after(s, start - s.time), true)
	trial.merge(aim, true)
	trial.throttle = 1.0
	var remaining := duration
	while remaining > 1e-10:
		var step := minf(1.0 / 60.0, remaining)
		trial = Vehicle.integrate(trial, stages, step)
		remaining -= step
	return {"kind": kind, "start": start, "dv": dv, "duration": duration,
		"pitch": aim.pitch, "heading": aim.heading, "armed": false,
		"departure": Orbit.after(trial, 0.0)}
