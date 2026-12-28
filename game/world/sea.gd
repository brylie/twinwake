# SPDX-License-Identifier: Apache-2.0
extends MeshInstance3D
## A small, vessel-relative patch of detailed water. At altitude the
## spherical ocean in the sky shader takes over.
const Ocean := preload("res://game/world/ocean.gdshader")
const Weather := preload("res://game/world/weather.gd")
var water := ShaderMaterial.new()


func _init(platform: bool = false) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600,2600)
	plane.subdivide_depth = 173
	plane.subdivide_width = 173
	mesh = plane
	water.shader = Ocean
	water.render_priority = -10
	water.set_shader_parameter("turbulence", Weather.volume())
	water.set_shader_parameter("platform", platform)
	material_override = water
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func update_sea(alt: float, sun: Vector3, time: float, contact: float = -1.0) -> void:
	visible = alt < 180.0
	if not visible:
		return
	water.set_shader_parameter("time", fmod(time, 100000.0))
	water.set_shader_parameter("altitude", alt)
	water.set_shader_parameter("sun", sun)
	water.set_shader_parameter("touchdown", contact)
