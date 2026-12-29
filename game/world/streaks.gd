# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Short-lived, moving trail heads. The rocket is stationary in the rendering
## frame, so trails follow individual parcels of exhaust or hot shield debris.
var paths: Array[Trail3D] = []
var ages := PackedFloat32Array()
var hot := false
var previous := -1.0


func setup(entry: bool) -> void:
	hot = entry
	var shape := Curve.new()
	shape.add_point(Vector2(0,0.12))
	shape.add_point(Vector2(0.13,0.87))
	shape.add_point(Vector2(0.40,0.67))
	shape.add_point(Vector2(1,0.0))
	var shades := Gradient.new()
	shades.offsets = PackedFloat32Array([0.0,0.18,0.68,1.0])
	shades.colors = PackedColorArray([Color(1.0,0.94,0.69,0.85),Color(1,0.72,0.30,0.97),
		Color(0.93,0.22,0.031,0.56),Color(0.78,0.15,0.015,0)])
	for i in range(44 if entry else 15):
		var path := Trail3D.new()
		path.mesh_alignment = LineBase3D.MESH_ALIGNMENT_BILLBOARD
		path.material_mode = LineBase3D.MATERIAL_MODE_ADD
		path.limit_mode = Trail3D.LIMIT_MODE_MAX_LENGTH
		path.max_length = (1.13 if hot else 0.95)+sin(18.21*i)*0.63
		path.width_curve = shape
		path.color_gradient = shades
		path.min_section_length = 0.05
		path.width = (0.026 if hot else 0.031)+sin(i*4.62)*0.012
		path.emitting = false
		path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(path)
		paths.append(path)
		ages.append(-1.0)


func update(time: float, intensity: float) -> void:
	var reset := previous < 0 or time-previous > 0.25 or time < previous
	previous = time
	for i in range(paths.size()):
		var path := paths[i]
		var phase := time*(1.71+0.38*sin(i*3.71)) + i*0.618
		var age := fposmod(phase,1.0)
		var sequence := floorf(phase)*91.47 + i*153.81
		var weight := intensity*0.93 - 0.48 - 0.47*sin(sequence*5.81)
		var enabled := intensity > 0.035 and weight > 0.0 and age < 0.91
		if not enabled:
			if path.emitting:
				path.emitting = false
				path.visible = false
				path.clear()
			ages[i] = -1.0
			continue
		var angle := sequence+0.21*sin(age*7.0+i)*age
		var dist := age*(7.6+3.4*cos(sequence*2.08))*(0.62+0.38*intensity)
		var radius := preload("res://game/model/dimensions.gd").SHIELD+0.24*(1-exp(-dist*2.3)) + dist*(0.09+0.072*sin(sequence*7.13))
		if not hot:
			radius = 0.39+0.14*sin(sequence*7.13) + 0.54*age
		path.position = Vector3(sin(angle)*radius,dist if hot else -dist,cos(angle)*radius)
		if reset or ages[i] < 0.0 or age < ages[i]:
			path.clear()
			path.emitting = true
			path.visible = true
		path.color = Color(1.0,1.0,1.0,(1.0-smoothstep(0.48,0.91,age))*smoothstep(0,0.14,weight))
		ages[i] = age
