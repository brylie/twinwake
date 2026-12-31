# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/studio.gd"
## Scale model of the actual vehicle. Test the brakes on a level stand at
## Oru gravity with two crew-equivalent masses, without changing a save.
const Trail := preload("res://game/world/trail.gd")
const Rover := Trail.Rover
const Kit := Rover.Kit
const DISPLAY := Rect2(27,98,755,489)
const TEST_SPEED := 5.0
const STEP := 1.0/60.0
var vehicle: Trail
var setup_parts := {}
var ballast := false
var test_car := {}
var testing := false
var elapsed := 0.0
var tick_time := 0.0
var supports: Node3D
var floor_material: ShaderMaterial
var dragging := false
var ground := Rollers.new()


class Rollers extends Rover.Ground:
	func tyre_height(_point: Vector2) -> float:
		return 0.0

	func elevation(_point: Vector2) -> float:
		return 0.0


func start() -> void:
	setup(Vector2i(DISPLAY.size))
	ground.boulders = []
	key_light.rotation_degrees = Vector3(-42,-39,0)
	key_light.light_energy = 0.92
	fill.light_energy = 0.64
	world_3d.environment.ambient_light_energy = 0.62
	floor_material = measurement_floor(-0.004,true)
	floor_material.set_shader_parameter("axle",Vector2(Assembly.Size.TRACK,Assembly.Size.WHEELBASE)*0.5)
	for i in 64:
		room.radial(room,i*TAU/64,-0.0005,2.29,Vector3(0.016,0.006,0.072 if i%4==0 else 0.034),room.ALLOY)
	supports = room.pivot(room)
	for x: float in [-0.48,0.48]:
		for z: float in [-0.76,0.76]:
			room.plate(supports,Vector3(x,0.094,z),Vector3(0.22,0.188,0.22),room.OXIDE,0.023)
			room.block(supports,Vector3(x,0.228,z),Vector3(0.117,0.16,0.117),room.STEEL)
	Rig.instance_fittings(room,[supports])
	reset_camera()


func reset_camera() -> void:
	yaw = 0.90
	elevation = 0.36
	bay_offset = 1.14
	zoom = BAY_SPAN/4.08
	orbit_camera()


func change(parts: Dictionary, loaded: bool) -> void:
	if vehicle and setup_parts==parts and ballast==loaded: return
	if vehicle: vehicle.free()
	setup_parts = parts.duplicate()
	ballast = loaded and Kit.valid(parts)
	supports.visible = not "wheels" in parts or not "drive" in parts
	floor_material.set_shader_parameter("fitted","wheels" in parts)
	vehicle = Trail.new()
	add_child(vehicle)
	test_car = Rover.initial("habitat" if ballast else "empty",parts)
	test_car.rover_kit = setup_parts
	test_car.x = 30.0
	test_car.z = 0.0
	test_car.spring = Rover.sag(test_car)
	vehicle.build(test_car.cargo,false,parts)
	vehicle.headlights.visible = false
	testing = false
	elapsed = 0
	draw_vehicle()


func draw_vehicle() -> void:
	vehicle.update(ground,test_car,false,false,1,"drums" in setup_parts and not ballast,elapsed)
	vehicle.position = Vector3.ZERO
	render_target_update_mode = SubViewport.UPDATE_ONCE


func brake() -> void:
	if testing or not Kit.valid(setup_parts): return
	test_car.speed = TEST_SPEED
	test_car.odometer = 0.0
	test_car.z = 0.0
	test_car.brake = true
	testing = true
	elapsed = 0.0
	tick_time = 0.0


func _process(delta: float) -> void:
	if not testing: return
	tick_time += minf(delta,0.2)
	while tick_time>=STEP and testing:
		Rover.step(ground,test_car,[],STEP)
		elapsed += STEP
		tick_time -= STEP
		testing = test_car.speed>0.0
	draw_vehicle()


func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and dragging:
			dragging = false
			return true
		if not event.pressed or not DISPLAY.has_point(event.position): return false
		if event.button_index==MOUSE_BUTTON_LEFT: dragging = true
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom*(1.09 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.09),2.6,8.0)
	elif event is InputEventMouseMotion and dragging:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			dragging = false
			return false
		yaw -= event.relative.x*0.008
		elevation = clampf(elevation+event.relative.y*0.007,0.04,1.52)
	else: return false
	orbit_camera()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	return true
