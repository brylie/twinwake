# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/studio.gd"
## Map labels are projected from the physical buildings. The offshore pad
## previews the actual common design, including its loaded equipment.
const Port := preload("res://game/world/spaceport.gd")
const Launch := preload("res://game/world/launch_site.gd")
const SUN := Vector3(-0.664,0.539,-0.515)
var spaceport := Port.new()
var pad: Launch
var start_time := -1.0


func start() -> void:
	setup(Vector2i(1600,1000),false)
	transparent_bg = false
	camera.fov = 42.6
	camera.near = 1.15
	camera.far = 1550.0
	key_light.basis = Basis.looking_at(-SUN.normalized(),Vector3.UP)
	key_light.light_color = Color("ffe6bc")
	key_light.light_energy = 1.24
	key_light.directional_shadow_max_distance = 276.0
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key_light.shadow_normal_bias = 0.41
	key_light.shadow_bias = 0.017
	fill.light_energy = 0.32
	world_3d.environment.ambient_light_energy = 0.619
	world_3d.environment.background_color = Color("9dc6d6")
	add_child(spaceport)
	spaceport.build()


func update(design: Dictionary, seconds: float, aspect: float) -> void:
	if start_time<0: start_time = seconds
	var t := seconds-start_time
	var pixels := Vector2i(roundi(1000*aspect),1000)
	if pixels!=size: size = pixels
	var key := hash([design.parts,Assembly.fittings(design)])
	if key!=design_key:
		design_key = key
		if pad: pad.free()
		pad = Launch.new()
		add_child(pad)
		var d: Dictionary = design if Assembly.check(design)=="" else Assembly.starter()
		craft.build(d,d.parts.size(),true)
		craft.fire(0.0,0.0,0.0)
		pad.position = Port.WATER+Vector3.UP*1.02
		var shape := Assembly.geometry(d)
		var pair := Assembly.kit(d,"radial")
		pad.assemble(craft.height,shape.offset,pair.get("diameter",0.0)*0.5)
		craft.position = pad.position+Vector3.UP*(craft.height*0.5+0.32)
	var focus := Vector3(0,3.8,-1.2)
	var ratio := maxf(aspect/1.6,1.6/aspect)
	var pos := Vector3(29.7+3.46*sin(t*0.058),91.4,118.5)
	camera.position = focus+pos*ratio
	camera.look_at(focus,Vector3.UP)
	spaceport.animate(t)
	pad.update_site(0.0,45,SUN.normalized(),t,camera.basis)
