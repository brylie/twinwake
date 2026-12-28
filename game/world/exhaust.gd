# SPDX-License-Identifier: Apache-2.0
extends Node3D
const Streaks := preload("res://game/world/streaks.gd")
const Volume := preload("res://game/world/flame.gdshader")
const Particle := preload("res://game/world/jet_particles.gdshader")
const Weather := preload("res://game/world/weather.gd")
var core: MeshInstance3D
var jets: GPUParticles3D
var lamp: OmniLight3D
var motion := ShaderMaterial.new()
var streaks: Streaks
var volume := ShaderMaterial.new()
var gas := ShaderMaterial.new()


func assemble() -> void:
	volume.shader = Volume
	volume.set_shader_parameter("vapor",Weather.volume())
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	core = MeshInstance3D.new()
	core.mesh = box
	core.material_override = volume
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	lamp = OmniLight3D.new()
	lamp.light_color = Color("ff9c46")
	lamp.position.y = -0.035
	lamp.omni_range = 5.2
	lamp.omni_attenuation = 1.08
	add_child(lamp)
	gas.shader = Particle
	gas.set_shader_parameter("vapor",Weather.volume())
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = gas
	motion.shader = preload("res://game/world/jet_motion.gdshader")
	jets = GPUParticles3D.new()
	jets.process_material = motion
	jets.amount = 190
	jets.lifetime = 0.38
	jets.local_coords = true
	jets.fixed_fps = 60
	jets.visibility_aabb = AABB(Vector3(-5,-17,-5),Vector3(10,18,10))
	jets.draw_pass_1 = sheet
	jets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(jets)
	streaks = Streaks.new()
	add_child(streaks)
	streaks.setup(false)


func burn(power: float, seconds: float, vacuum: float) -> void:
	visible = power > 0.0001
	if not visible:
		if jets and jets.emitting:
			jets.emitting = false
			streaks.update(seconds,0.0)
		return
	if not core:
		assemble()
	var strength := sqrt(power)
	var reach := (1.21+6.85*strength)*(1.0+0.068*sin(seconds*11.0)+0.037*cos(seconds*27.0))
	core.scale = Vector3(3.71,reach,3.71)
	core.position.y = -reach*0.5+0.054
	lamp.light_energy = (0.71+2.35*strength)*(1.0+0.052*sin(seconds*21.0))
	lamp.light_color = Color("ff963f").lerp(Color("71c6ff"),vacuum)
	volume.set_shader_parameter("power",strength)
	for mat: ShaderMaterial in [volume,gas]:
		mat.set_shader_parameter("time",seconds)
		mat.set_shader_parameter("vacuum",vacuum)
	motion.set_shader_parameter("reach",reach)
	motion.set_shader_parameter("vacuum",vacuum)
	jets.emitting = true
	streaks.update(seconds,strength*(1.0-vacuum*0.95))
