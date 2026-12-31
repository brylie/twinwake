# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/workshop.gd"
## Shared by the recovery pod and spent stages reaching the ocean.
const Mist := preload("res://game/world/steam.gdshader")
var spray: MultiMeshInstance3D
var mist: MultiMeshInstance3D


func _init() -> void:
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
