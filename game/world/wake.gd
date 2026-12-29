# SPDX-License-Identifier: Apache-2.0
extends MultiMeshInstance3D
## A short history of atmospheric parcels in the body frame. The camera
## and rocket may tumble freely without steering smoke already deposited.
const Orbit := preload("res://game/model/orbit.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Steam := preload("res://game/world/steam.gdshader")
const Weather := preload("res://game/world/weather.gd")
const LIMIT := 1000
const LIFE := 3.8
var parcels := []
var previous := {}
var last_emit := -1.0
var count := 0


func _init() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Steam
	mat.set_shader_parameter("vapor",Weather.volume())
	mat.set_shader_parameter("high",true)
	mat.render_priority = -4
	var billboard := QuadMesh.new()
	billboard.size = Vector2.ONE
	billboard.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = billboard
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1200,-1300,-1200),Vector3(2400,2600,2400))


func update(state: Dictionary, ship: Node3D, altitude: float, body_frame: Basis, eye: Basis) -> void:
	var s: Dictionary = state.vessel
	if s.body != Orbit.HOME or altitude > Orbit.AIR+1000 or s.recovery.released >= 0.0:
		clear()
		return
	if previous.is_empty() or s.time - previous.time > 0.4 or s.time < previous.time:
		parcels.clear()
		previous = s
		last_emit = s.time-0.01
	var emitting: bool = s.throttle > 0 and altitude > 1.65 and altitude < Orbit.AIR and not s.impacted
	if emitting:
		var step := clampf(1.35/(Orbit.speed(s)+35.0),0.0065,0.035)
		var frame := body_frame*ship.basis
		var twin: bool = state.stages[s.stage].kind == "radial"
		var side := 0.0
		if twin:
			side = Assembly.geometry(state.design).offset
		while last_emit+step <= s.time:
			last_emit += step
			var weight := clampf((last_emit-previous.time)/maxf(0.00001,s.time-previous.time),0.0,1.0)
			var base := Vector3(lerpf(previous.x,s.x,weight),lerpf(previous.y,s.y,weight),lerpf(previous.z,s.z,weight))
			for j in range(2 if twin else 1):
				count += 1
				var nozzle := base+frame*Vector3(side*(2*j-1),-ship.height*0.5,0)
				var density := (1.0-smoothstep(1800,Orbit.AIR,altitude))*sqrt(s.throttle)
				parcels.append({"time":last_emit,"origin":nozzle,"axis":frame.y,
					"velocity":Vector3(s.vx,s.vy,s.vz),"angle":count*2.39996323,"density":density,"twin":twin})
	else:
		last_emit = s.time
	previous = s
	while not parcels.is_empty() and (s.time-parcels[0].time > LIFE or parcels.size() > LIMIT):
		parcels.pop_front()
	visible = not parcels.is_empty()
	if not visible:
		return
	var here := Vector3(s.x,s.y,s.z)
	var frame_inv := body_frame.transposed()
	# The jet expands quickly, then entrains air and drifts with the wind.
	var index := 0
	for puff: Dictionary in parcels:
		var t: float = s.time-puff.time
		var age := t/LIFE
		var angle: float = puff.angle
		# Gas inherits the rocket's forward speed and loses it to the air.
		# Integrate exponential entrainment rather than leaving dots at
		# discrete nozzle positions when the rocket is moving fast.
		var run := 0.171*(1.0-exp(-t/0.171))
		var exhaust: float = (0.55+0.45*puff.density)*(79.0*run+4.4*t)
		var pos: Vector3 = frame_inv*(puff.origin-here+puff.velocity*run-puff.axis*exhaust)
		var w := sin(angle*1.9)
		var spread := 0.20 + t*(1.60+0.39*w)
		pos += Vector3(cos(angle+t)*spread+t*1.32,t*(1.57+0.68*w),sin(angle+t)*spread)
		var radius := (1.55+pow(t,0.68)*7.18)*(1.0+0.22*w)*(0.82 if puff.twin else 1.0)
		var size_m := radius*2.0
		var opacity: float = puff.density*(1.0-smoothstep(0.43,1.0,age))*smoothstep(2.3,6.6,-pos.dot(ship.basis.y)-ship.height*0.5)
		var low := maxf(-altitude-ship.height*0.5+0.4,-1300.0)
		if opacity < 0.004 or pos.y < low:
			continue
		var pose := eye*Basis(Vector3.BACK,angle+age*w)*Basis.from_scale(Vector3(size_m,size_m,1))
		multimesh.set_instance_transform(index,Transform3D(pose,pos))
		multimesh.set_instance_custom_data(index,Color(fposmod(angle*0.733,1.0),age,w*0.5+0.5,opacity))
		index += 1
	multimesh.visible_instance_count = index


func clear() -> void:
	if not parcels.is_empty():
		parcels.clear()
	previous = {}
	visible = false
	multimesh.visible_instance_count = 0
