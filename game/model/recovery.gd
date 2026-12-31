# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A detachable recovery capsule. Chute drag grows as the canopies inflate.
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Payload := preload("res://game/model/payload.gd")
const IMPACT_LIMIT := 12.0
const ABLATOR := 36.0 # kg of the 72 kg heat shield
const DROGUE := 23.0 # effective Cd * area in m²
const MAINS := 465.0


static func initial(design: Dictionary) -> Dictionary:
	return {"phase": "stowed", "chutes": not Assembly.kit(design, "chute").is_empty(),
		"shield": not Assembly.kit(design, "shield").is_empty(), "ablator": ABLATOR if not Assembly.kit(design, "shield").is_empty() else 0.0,
		"heat": 0.0, "peak": 0.0, "released": -1.0, "drogue": -1.0, "mains": -1.0,
		"speed": 0.0, "auto": true}


static func capsule(s: Dictionary) -> bool:
	return s.recovery.released >= 0.0


static func mass(s: Dictionary) -> float:
	var rec: Dictionary = s.recovery
	var kg: float = Assembly.FIXED.command[2]
	if "ops" in s: kg += s.ops.get("cases",0)*Assembly.Cargo.CASE_KG
	if "ops" in s and s.ops.get("remote",false): kg -= Assembly.Size.CREW_PAIR
	if "ops" in s and "cabin" in s.ops.kits:
		kg += Assembly.KIT_MASS.cabin + Payload.passenger_mass(s.ops)
	if rec.chutes:
		kg += Assembly.KIT_MASS.chute
	if rec.shield:
		kg += Assembly.KIT_MASS.shield - ABLATOR + rec.ablator
	return kg


static func can_release(s: Dictionary) -> bool:
	if s.body != Orbit.HOME or s.mode != "manual" or s.throttle > 0.0 or not s.plan.is_empty() or capsule(s):
		return false
	var a := Orbit.metrics(s)
	return a.vr < 0.0 and a.pe < Orbit.AIR and a.alt > 1200.0


static func release_pod(s: Dictionary) -> void:
	s.recovery.released = s.time
	s.recovery.phase = "capsule"
	s.cool_until = s.time + 2.0
	s.throttle = 0.0
	s.plan = {}
	s.mode = "manual"
	s.fuel.fill(0.0)


static func deploy(s: Dictionary) -> void:
	s.recovery.phase = "mains" if s.recovery.drogue >= 0 else "drogue"
	s.recovery[s.recovery.phase] = s.time


static func density(altitude: float) -> float:
	return 0.11 * exp(-maxf(0.0, altitude) / 1350.0) if altitude < Orbit.AIR else 0.0


static func inflation(s: Dictionary, kind: String) -> float:
	var deployed: float = s.recovery[kind]
	if deployed < 0.0:
		return 0.0
	return smoothstep(0.0, 2.5 if kind == "drogue" else 4.5, s.time - deployed)


static func drag_area(s: Dictionary, q: float, kg: float) -> float:
	var reefed := lerpf(DROGUE * inflation(s, "drogue"), MAINS, inflation(s, "mains"))
	# Load-limited lines progressively unreef as dynamic pressure falls.
	return 3.8 + minf(reefed, 52.0 * kg / maxf(q, 0.001))


static func heat(s: Dictionary, dt: float) -> void:
	var rec: Dictionary = s.recovery
	var rho := density(Orbit.distance(s) - Orbit.R)
	var load := sqrt(rho / 0.11) * (Orbit.speed(s) / 800.0) ** 3
	rec.heat = load
	rec.peak = maxf(rec.peak, load)
	rec.ablator = maxf(0.0, rec.ablator - dt * 2.25 * load)


static func can_deploy(s: Dictionary) -> bool:
	if not capsule(s) or s.recovery.phase == "splash" or not s.recovery.chutes or s.recovery.mains >= 0.0:
		return false
	var a := Orbit.metrics(s)
	if s.recovery.drogue < 0:
		return a.alt <= 4000.0 and a.speed < 760.0
	return s.time-s.recovery.drogue >= 2.5 and a.alt <= 1300.0 and a.speed < 155.0


static func auto_deploy(s: Dictionary) -> bool:
	if not s.recovery.auto or not can_deploy(s):
		return false
	var alt := Orbit.distance(s) - Orbit.R
	return alt <= (3100.0 if s.recovery.drogue < 0.0 else 510.0)
