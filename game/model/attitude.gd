# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A rate-limited attitude controller in the ship's local horizon frame.
## Main-engine direction is always the achieved attitude, never the setpoint.
const Orbit := preload("res://game/model/orbit.gd")
const TORQUE := 1.65 # rad/s², normalized by rotational inertia
const RATE := 1.03 # rad/s
const CLIMB_RATE := PI/25.0 # 7.2°/s
const CLIMB_ACCEL := PI/45.0 # 4°/s²


static func initial(pitch: float, heading: float) -> Dictionary:
	return {"mode": "hold", "pitch": pitch, "heading": heading,
		"pitch_rate": 0.0, "heading_rate": 0.0, "jet_pitch": 0.0, "jet_heading": 0.0}


static func target(s: Dictionary, pitch: float, heading: float, mode: String = "hold") -> void:
	s.rcs.pitch = pitch
	s.rcs.heading = heading
	s.rcs.mode = mode


static func track(s: Dictionary, mode: String) -> void:
	if Orbit.speed(s) < 0.01:
		return
	var sign_change := 1.0 if mode == "prograde" else -1.0
	var aim := Orbit.attitude(s, s.vx * sign_change, s.vy * sign_change, s.vz * sign_change)
	target(s, aim.pitch, aim.heading, mode)


static func error(s: Dictionary) -> float:
	return maxf(absf(angle_difference(s.pitch, s.rcs.pitch)), absf(angle_difference(s.heading, s.rcs.heading)))


static func turning(s: Dictionary) -> bool:
	return error(s) > 0.002 or maxf(absf(s.rcs.pitch_rate), absf(s.rcs.heading_rate)) > 0.012


static func advance(s: Dictionary, dt: float) -> void:
	if s.rcs.mode in ["prograde", "retrograde"]:
		track(s, s.rcs.mode)
	for axis: String in ["pitch", "heading"]:
		var key := axis + "_rate"
		var old: float = s.rcs[key]
		var delta := angle_difference(s[axis], s.rcs[axis])
		var max_rate := RATE
		var acceleration := TORQUE
		var response := 9.0
		if s.mode == "ascent" or s.rcs.mode == "ascent":
			# The full stack pitches slowly under engine gimbal control.
			# Rolling onto a launch azimuth is quicker about the long axis.
			max_rate = CLIMB_RATE if axis=="pitch" else deg_to_rad(20.0)
			acceleration = CLIMB_ACCEL if axis=="pitch" else deg_to_rad(12.0)
			response = 1.5
		var braking := sqrt(2.0 * acceleration * absf(delta))
		var desired := clampf(delta * response, -minf(max_rate, braking), minf(max_rate, braking))
		var next := move_toward(old, desired, acceleration * dt)
		s.rcs["jet_" + axis] = (next - old) / maxf(acceleration * dt, 1e-12)
		var step := 0.5 * (old + next) * dt
		if absf(delta) < 0.00002 and absf(next) < 0.0003:
			s[axis] = s.rcs[axis]
			next = 0.0
		else:
			s[axis] = wrapf(s[axis] + step, -PI, PI)
		s.rcs[key] = next
