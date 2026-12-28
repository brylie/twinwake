# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Aster is the origin of the system. The patched-conic solver still works
## exclusively in the two smaller inertial frames.
const Orbit := preload("res://game/model/orbit.gd")
const DISTANCE := 84000000.0
const YEAR := 1600000.0
const START := 1.22 # morning at the offshore pad
const ANGLE := 0.015 # apparent radius in radians
const FLUX := 1280.0 # W/m² at Ardin's orbital distance


static func ardin_at(t: float) -> Dictionary:
	var a := START + TAU * fmod(t, YEAR) / YEAR
	return {"x": -DISTANCE * cos(a), "y": -DISTANCE * sin(a), "z": 0.0}


static func star(s: Dictionary) -> Dictionary:
	var home := ardin_at(s.time)
	var m := Orbit.moon_at(s.time)
	var x: float = s.x + (m.x if s.body == Orbit.MOON else 0.0)
	var y: float = s.y + (m.y if s.body == Orbit.MOON else 0.0)
	var sx: float = -home.x - x
	var sy: float = -home.y - y
	var sz: float = -s.z
	var d := Orbit.norm(sx, sy, sz)
	var light := {"x": sx / d, "y": sy / d, "z": sz / d}
	var visible := minf(visibility(light, -x, -y, -s.z, Orbit.R),
		visibility(light, m.x - x, m.y - y, -s.z, Orbit.LUNAR_R))
	light.visible = visible
	light.flux = visible * FLUX * (DISTANCE / d) ** 2
	return light


static func visibility(sun: Dictionary, x: float, y: float, z: float, radius: float) -> float:
	var d := Orbit.norm(x, y, z)
	var separation := acos(clampf((x * sun.x + y * sun.y + z * sun.z) / d, -1.0, 1.0))
	var limb := separation - asin(clampf(radius / d, 0.0, 1.0))
	return smoothstep(-ANGLE, ANGLE, limb)
