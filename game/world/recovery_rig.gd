# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/rig.gd"
## Render-only fabric, lines, reentry sheath and local sea around the pod.
const Recovery := preload("res://game/model/recovery.gd")
const Plasma := preload("res://game/world/plasma.gdshader")
const Sea := preload("res://game/world/sea.gd")
const Streaks := preload("res://game/world/streaks.gd")
const Ember := preload("res://game/world/ablator.gdshader")
const Mist := preload("res://game/world/steam.gdshader")
var fabric: Array[Node3D] = []
var shrouds := ImmediateMesh.new()
var sheath := ShaderMaterial.new()
var plasma: MeshInstance3D
var sea := Sea.new()
var spray: MultiMeshInstance3D
var mist: MultiMeshInstance3D
var fragments := GPUParticles3D.new()
var streaks := Streaks.new()
var glow_light := OmniLight3D.new()
var splash_at := -1.0
var collar: MeshInstance3D


func setup(craft: Node3D) -> void:
	# A rounded bow shock leads into an expanding, turbulent wake.
	# Subdivide the wake so the vertex turbulence doesn't form angular
	# silhouettes when viewed from the side in a close tracking shot.
	var section := []
	for j in range(75):
		var along := 1.0 - j / 74.0
		section.append_array([1.03 + 1.43 * along * (1.29 - 0.29 * along), -0.66 + 8.19 * along])
	section.append_array([0.96,-0.819, 0.844,-0.936, 0.645,-1.013, 0.37,-1.054, 0,-1.076])
	plasma = turn(craft,section,ORANGE,0,128)
	plasma.scale = Vector3(Size.SHIELD/0.863,Size.POD/1.65,Size.SHIELD/0.863)
	sheath.shader = Plasma
	sheath.set_shader_parameter("vapor",FinishNoise.volume())
	sheath.render_priority = 1
	plasma.material_override = sheath
	plasma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	craft.add_child(glow_light)
	glow_light.position = Vector3(0,-Size.POD*0.5-0.31,0)
	glow_light.light_color = Color("ff6322")
	glow_light.omni_range = 3.1
	craft.add_child(streaks)
	streaks.position.y = -Size.POD*0.5+0.104
	streaks.setup(true)
	erosion(craft)
	add_child(sea)
	var tube := TorusMesh.new()
	tube.outer_radius = Size.POD_RADIUS+0.51
	tube.inner_radius = Size.POD_RADIUS-0.025
	collar = place(craft, tube, Vector3(0,-0.71,0), HONEY)
	var canopy := make_canopy()
	for i in range(4):
		var n := MeshInstance3D.new()
		n.mesh = canopy
		add_child(n)
		fabric.append(n)
	place(self, shrouds, Vector3.ZERO, WHITE)
	spray = MultiMeshInstance3D.new()
	var droplets := MultiMesh.new()
	droplets.transform_format = MultiMesh.TRANSFORM_3D
	droplets.instance_count = 460
	var bead := SphereMesh.new()
	bead.radius = 0.029
	bead.height = 0.058
	bead.radial_segments = 8
	bead.rings = 4
	bead.material = material(Color("c9f3ff"))
	droplets.mesh = bead
	spray.multimesh = droplets
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	mist = MultiMeshInstance3D.new()
	var water := ShaderMaterial.new()
	water.shader = Mist
	water.set_shader_parameter("vapor",FinishNoise.volume())
	water.set_shader_parameter("spray",true)
	var veil := QuadMesh.new()
	veil.material = water
	mist.multimesh = MultiMesh.new()
	mist.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mist.multimesh.use_custom_data = true
	mist.multimesh.mesh = veil
	mist.multimesh.instance_count = 150
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)


func erosion(craft: Node3D) -> void:
	var material_fx := ShaderMaterial.new()
	material_fx.shader = preload("res://game/world/jet_motion.gdshader")
	material_fx.set_shader_parameter("fragments",true)
	material_fx.set_shader_parameter("lip",Size.SHIELD)
	var piece := SphereMesh.new()
	piece.radial_segments = 6
	piece.rings = 3
	piece.radius = 0.011
	piece.height = 0.06
	var hot := ShaderMaterial.new()
	hot.shader = Ember
	hot.render_priority = 3
	piece.material = hot
	fragments.emitting = false
	fragments.local_coords = true
	fragments.position.y = -Size.POD*0.5+0.104
	fragments.lifetime = 0.63
	fragments.amount = 190
	fragments.process_material = material_fx
	fragments.draw_pass_1 = piece
	fragments.visibility_aabb = AABB(Vector3(-5,-1,-5),Vector3(10,15,10))
	fragments.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	craft.add_child(fragments)


func make_canopy() -> ArrayMesh:
	# The suspension lines meet the trough between two inflated fabric gores.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth := StandardMaterial3D.new()
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.vertex_color_use_as_albedo = true
	cloth.roughness = 0.9
	st.set_material(cloth)
	for i in range(96):
		var white := (i / 12) % 2 == 0
		for j in range(12):
			for corner: Vector2i in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(0,1),Vector2i(1,0)]:
				var u := (i + corner.x) / 96.0
				var v := (j + corner.y) / 12.0
				var a := u * TAU
				var theta := 0.075 + v * 1.397
				var rib := 0.5 - 0.5 * cos(a * 24)
				var h := 0.71 * cos(theta) + 0.038 * rib
				var r := sin(theta) * (0.956 + rib * 0.044)
				var color := WHITE if white else Color("f45325")
				if j in [0,11]:
					color = HONEY if white else Color("c83923")
				st.set_color(color.darkened(0.16 * (1.0 - rib)))
				st.set_normal(Vector3(cos(a) * sin(theta), cos(theta), sin(a) * sin(theta)).normalized())
				st.add_vertex(Vector3(cos(a) * r, h, sin(a) * r))
	return st.commit()


func update(craft: Node3D, s: Dictionary, alt: float, sun: Vector3, time: float) -> void:
	if s.recovery.phase == "splash" and splash_at < 0:
		splash_at = time
	var contact := time - splash_at if splash_at >= 0 else -1.0
	sea.position.y = -0.906 - alt
	sea.update_sea(alt, sun, time, contact)
	spray.visible = contact >= 0.0 and contact < 3.0
	mist.visible = spray.visible
	if spray.visible:
		burst(contact)
	collar.visible = contact >= 0
	if contact >= 0.0:
		collar.scale = Vector3.ONE * maxf(0.01,smoothstep(0.0,1.35,contact))
		craft.position.y = 0.065 * sin(contact * 2.5) - 0.17 * exp(-contact*2.0) * sin(6.7 * contact)
		craft.rotate_z(0.04 * sin(contact * 1.5))
	var glow := smoothstep(0.009,0.149,s.recovery.heat) if not s.impacted else 0.0
	glow_light.light_energy = glow*2.2
	if is_instance_valid(craft.disc):
		craft.disc.material_override.set_shader_parameter("temperature",glow)
		craft.disc.material_override.set_shader_parameter("charred",smoothstep(0,6,Recovery.ABLATOR-s.recovery.ablator))
	plasma.visible = glow > 0.001
	streaks.update(time,glow if s.recovery.ablator > 0.0 else 0.0)
	fragments.emitting = glow > 0.062 and s.recovery.ablator > 0.0
	fragments.amount_ratio = glow
	if plasma.visible:
		sheath.set_shader_parameter("heat", glow)
		sheath.set_shader_parameter("time", time)
	var main := Recovery.inflation(s,"mains")
	var pilot := Recovery.inflation(s,"drogue") * (1.0 - smoothstep(0.0,0.23,main))
	shrouds.clear_surfaces()
	if main < 0.001 and pilot < 0.001 or contact > 4.0:
		for piece: Node3D in fabric:
			piece.visible = false
		return
	shrouds.surface_begin(Mesh.PRIMITIVE_LINES)
	var fall := smoothstep(0.0,4.0,maxf(0.0,contact))
	for i in range(4):
		var amount := pilot if i == 0 else main
		var canopy := fabric[i]
		canopy.visible = amount > 0.001
		if not canopy.visible:
			continue
		var a := (i-1) * TAU / 3.0 + 0.51
		var lateral := Vector3(cos(a),0,sin(a))
		var size_m := (1.95 if i == 0 else 5.2) * amount
		var reach := (0.0 if i == 0 else 6.05 * amount) + fall * 3.0
		var altitude := lerpf(1.6, 8.8 if i == 0 else 17.2, sqrt(amount))
		var offset := lateral * reach + Vector3.UP * (altitude + 0.18 * sin(1.4*time+a))
		offset.x += 0.24 * sin(time * 1.3)
		offset = offset.lerp(lateral * 9.0 + Vector3(2,-0.54,0), fall)
		canopy.position = craft.basis * offset
		# As the lines go slack the cloth stays above the water, collapsing
		# onto the surface instead of pivoting vertically at the waterline.
		var tilt := Basis(Quaternion(Vector3.UP, offset.normalized())).slerp(Basis.IDENTITY,fall)
		canopy.basis = craft.basis * tilt * Basis.from_scale(Vector3(size_m, size_m * (1.0 - 0.90 * fall), size_m))
		for j in range(24):
			var angle := TAU * j / 24.0
			var edge := Vector3(cos(angle) * 0.95, 0.122, sin(angle) * 0.95)
			var hook := Vector3(cos(angle)*0.48,Size.POD*0.5+0.21,sin(angle)*0.48)
			shrouds.surface_add_vertex(craft.position + craft.basis * hook)
			shrouds.surface_add_vertex(canopy.transform * edge)
	shrouds.surface_end()


func burst(t: float) -> void:
	# Several breaking sheets at contact, followed by ballistic droplets.
	# Gravity here matches the surface acceleration on Ardin.
	for i in range(spray.multimesh.instance_count):
		var a := i*2.39996323
		var clock := maxf(0,t-fposmod(i*0.431,0.31))
		var outward := 1.87+1.57*sin(i*8.731)
		var up := 3.04+2.01*cos(i*7.24)
		var radius := Size.POD_RADIUS+outward*clock
		var h := up*clock-2.0*clock*clock
		var point := Vector3(cos(a)*radius,h-0.64,sin(a)*radius)
		var size_m := maxf(0.0001,smoothstep(0.01,0.22,h)*(0.76+0.61*cos(a*3.47)))
		var velocity := Vector3(cos(a)*outward,up-4*clock,sin(a)*outward)
		var shape := Basis(Quaternion(Vector3.UP,velocity.normalized()))*Basis.from_scale(Vector3(0.81,1.0+velocity.length()*0.43,0.81)*size_m)
		spray.multimesh.set_instance_transform(i,Transform3D(shape,point))
	var eye := get_viewport().get_camera_3d().basis
	for i in range(mist.multimesh.instance_count):
		var a := i*2.39996323
		var age := clampf((t-fposmod(0.0773*i,0.24))/(1.45+0.41*cos(a*6.37)),0,1)
		var radius := 0.79+age*(2.45+1.39*sin(a*3.26))
		var h := (0.65+0.57*cos(a*3.0)+0.23*sin(a*4.29))*sin(PI*age)
		var point := Vector3(cos(a)*radius,h-0.586,sin(a)*radius)
		var width := maxf(0.002,smoothstep(0.0,0.112,age)*(0.31+1.42*sqrt(age)))
		var fan := eye*Basis.from_scale(Vector3(width,width*1.36,1))
		mist.multimesh.set_instance_transform(i,Transform3D(fan,point))
		mist.multimesh.set_instance_custom_data(i,Color(i/150.0,age,0.9,0.91))
