# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/rig.gd"
## Floating service platform. Its two arms retract when the pilot ignites.
const Sea := preload("res://game/world/sea.gd")
const Weather := preload("res://game/world/weather.gd")
const Steam := preload("res://game/world/steam.gdshader")
const Vehicle := preload("res://game/model/vehicle.gd")
var arms: Array[Node3D] = []
var clamps: Array[Node3D] = []
var sea := Sea.new(true)
var steam := MultiMeshInstance3D.new()


func assemble(h: float, offset: float, booster_radius: float) -> void:
	var half_width := offset+booster_radius
	add_child(sea)
	sea.position.y = -1.02
	ring(self, -0.75, 0.8, 8.0, STEEL)
	ring(self, -0.83, 0.20, 8.03, ORANGE)
	ring(self, -0.30, 0.12, 7.7, SILVER)
	ring(self, -0.23, 0.05, 6.7, DARK)
	ring(self, -0.17, 0.08, 3.45, HONEY)
	ring(self, -0.09, 0.17, 3.25, STEEL)
	var support := maxf(3.2,half_width+0.48)
	ring(self,0.059,0.109,support,STEEL)
	belt(self,0.054,0.071,support+0.014,DARK)
	for lane in range(-1 if offset > 0 else 0,2 if offset > 0 else 1):
		var engine := pivot(self,Vector3.RIGHT*lane*offset)
		var radius := 0.79 if lane == 0 else booster_radius
		ring(engine,0.123,0.027,radius*1.09,CARBON)
		ring(engine,0.14,0.017,radius*0.89,SHADOW)
		for i in range(13):
			var z := (i-6)*radius*0.129
			var half := sqrt((radius*0.86)**2-z*z)
			block(engine,Vector3(0,0.154,z),Vector3(half*2,0.021,0.023),STEEL)
		for side: int in [-1,1]:
			var arm := pivot(engine,Vector3(0,0.175,side*(radius+0.162)),0 if side > 0 else PI)
			clamps.append(arm)
			block(arm,Vector3(0,0.341,0),Vector3(0.20,0.691,0.153),STEEL)
			block(arm,Vector3(0,0.551,-0.147),Vector3(0.18,0.132,0.433),OXIDE)
			strut(arm,Vector3(0,0.016,0.27),Vector3(0,0.50,0.034),0.041,ALLOY)
			block(arm,Vector3(0,0.292,0.078),Vector3(0.146,0.106,0.021),HONEY)
	for i in range(12):
		var angle := i * TAU / 12.0
		radial(self, angle, -0.14, 4.8, Vector3(0.25, 0.10, 1.38), WHITE)
		radial(self, angle, -0.11, 7.48, Vector3(0.42, 0.23, 0.37), STEEL)
		radial(self, angle, 0.04, 7.48, Vector3(0.29, 0.09, 0.23), MINT, true)
		for j in range(3):
			var a := angle+j*TAU/36
			var b := a+TAU/36
			if i in [3,9] or i == 6 and j == 0 or i == 5 and j == 2:
				continue
			var column := Vector3(sin(a),0,cos(a))*7.72
			var next := Vector3(sin(b),0,cos(b))*7.72
			strut(self,column+Vector3.DOWN*0.26,column+Vector3.UP*0.591,0.026,STEEL)
			for y: float in [0.21,0.591]:
				strut(self,column+Vector3.UP*y,next+Vector3.UP*y,0.022,HONEY)
	# Bridge to a small fueling pontoon and two insulated storage tanks.
	block(self, Vector3(0,-0.41,-15),Vector3(3.2,0.32,16.0),STEEL)
	block(self, Vector3(0,-0.66,-25.5),Vector3(12.4,1.22,7.8),DARK)
	block(self, Vector3(0,-0.07,-25.5),Vector3(12.55,0.14,7.9),SILVER)
	for side: int in [-1, 1]:
		var tank_site := Node3D.new()
		add_child(tank_site)
		tank_site.position = Vector3(side*3.2,0,-25.5)
		ring(tank_site,1.65,3.3,1.74,WHITE)
		var dome := SphereMesh.new()
		dome.radius = 1.74
		dome.height = 3.48
		place(tank_site,dome,Vector3.UP*3.3,WHITE).scale.y = 0.64
		ring(tank_site,0.28,0.56,1.76,STEEL)
		ring(tank_site,2.77,0.23,1.76,ORANGE)
		belt(tank_site,2.03,0.071,1.753,STEEL)
		strut(tank_site,Vector3(0,4.35,0),Vector3(0,4.87,0),0.165,STEEL)
		strut(tank_site,Vector3(0,4.87,0),Vector3(-side*2.08,4.87,0),0.104,ALLOY)
		strut(tank_site,Vector3(-side*2.08,4.87,0),Vector3(-side*2.08,0,0),0.104,STEEL)
		stencil(tank_site,Vector3(0,1.49,1.76),"LOX" if side < 0 else "FUEL",0.29,DARK)
		block(self,Vector3(side*1.5,0.54,-15),Vector3(0.06,0.07,16),HONEY)
		for j in range(8):
			block(self,Vector3(side*1.5,0.14,-8.0-j*2.0),Vector3(0.08,0.8,0.08),SILVER)
		tower(side, maxf(4.35,half_width + 1.17),h)
	instance_fittings(self, arms + clamps)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = Steam
	mat.set_shader_parameter("vapor", Weather.volume())
	quad.material = mat
	var clouds := MultiMesh.new()
	clouds.transform_format = MultiMesh.TRANSFORM_3D
	clouds.use_custom_data = true
	clouds.mesh = quad
	clouds.instance_count = 143
	steam.multimesh = clouds
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(steam)


func tower(side: int, reach: float, h: float) -> void:
	var x := reach * side
	var floors := maxi(4, roundi((h-2.2)/1.2))
	var summit := floors*1.2+0.4
	for offset: float in [-0.5, 0.5]:
		block(self, Vector3(x + offset, summit*0.5, -1.5), Vector3(0.17, summit+0.35, 0.18), STEEL)
	for j in range(floors):
		var y := 0.5 + j * 1.2
		var beam := block(self, Vector3(x, y, -1.5), Vector3(0.10, 1.58, 0.16), SILVER)
		beam.rotation.z = 0.69 if j % 2 == 0 else -0.69
		block(self, Vector3(x, y + 0.61, -1.5), Vector3(1.14, 0.11, 0.21), STEEL)
		strut(self,Vector3(x-0.49,y-0.59,-1.58),Vector3(x+0.49,y+0.59,-1.58),0.042,STEEL)
		for rung in range(4):
			block(self,Vector3(x+0.72,y-0.58+rung*0.30,-1.48),Vector3(0.36,0.032,0.066),ALLOY)
	strut(self,Vector3(x+0.91,0,-1.5),Vector3(x+0.91,summit,-1.5),0.043,STEEL)
	strut(self,Vector3(x-0.728,0,-1.5),Vector3(x-0.728,summit,-1.5),0.094,BRASS)
	strut(self,Vector3(x,summit,-1.5),Vector3(x,summit+2.6,-1.5),0.033,SILVER)
	block(self, Vector3(x, summit, -1.5), Vector3(1.33, 0.28, 0.60), ORANGE)
	block(self, Vector3(x, summit + 0.23, -1.5), Vector3(0.24, 0.16, 0.23), HONEY, true)
	var arm := Node3D.new()
	arm.position = Vector3(x, h-2.76, -1.5)
	add_child(arm)
	arms.append(arm)
	var length := reach-0.71
	block(arm, Vector3(-side*length*0.5, 0.0, 0.0), Vector3(length,0.22,0.38), HONEY)
	block(arm, Vector3(-side*length*0.5, 0.30, 0.0), Vector3(length,0.35,0.22), DARK)
	block(arm, Vector3(-side*length, 0.14, 0.63), Vector3(0.19,0.34,1.36), STEEL)


func update_site(t: float, alt: float, light: Vector3, seconds: float, eye: Basis) -> void:
	sea.update_sea(alt,light,seconds)
	for i in range(2):
		arms[i].rotation.y = (1-2*i)*smoothstep(0.44,Vehicle.HOLD-0.16,t)*1.6
	for clamp_arm: Node3D in clamps:
		clamp_arm.rotation.x = smoothstep(Vehicle.HOLD-0.18,Vehicle.HOLD+0.21,t)*1.32
	steam.visible = t > 0.0 and t < 8.5
	if not steam.visible:
		return
	for i in range(steam.multimesh.instance_count):
		var born := fposmod(i*1.751,4.3)
		var age := clampf((t-born)/4.2,0.0,1.0)
		var a := i*2.39996323
		var reach := 0.7+(14+sin(a*0.34)*4.1)*pow(age,0.71)
		var point := Vector3(cos(a)*reach+age*2.4,0.29+age*(4.9+sin(i*1.5)*3.1),sin(a)*reach)
		var width := maxf(0.001,smoothstep(0.0,0.042,age)*(1.36+sqrt(age)*9.1))
		steam.multimesh.set_instance_transform(i,Transform3D(eye*Basis(Vector3.BACK,a+age*0.82)*Basis.from_scale(Vector3.ONE*width),point))
		steam.multimesh.set_instance_custom_data(i,Color(i/143.0,age,0.64,1))
