# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Bolt-on equipment for Trail's empty freight rack. The drums, mounting
## forks, hopper and hydraulic cylinders each pivot about physical pins.
const Rover := preload("res://game/model/rover.gd")
const Soil := Rover.Soil
const Aggregate := preload("res://game/world/lunar_aggregate.gdshader")
const PIN := Soil.PIN
const ARM := Soil.ARM
const BED := Vector3(0,0.365,1.203)
const BASE := Vector3(0,0.126,1.171)
const LUG := Vector3(0,0,-0.588)
var bin: Node3D
var cradle: Node3D
var drums: Array[Node3D] = []
var powder: MeshInstance3D
var cylinders: Array[Node3D] = []
var pistons: Array[Node3D] = []
var lamps: Array[MeshInstance3D] = []
var encoder := 0.0
var last_time := -1.0
var outlet: Node3D


func build(sieve: bool=false) -> void:
	# Two forks with a single cross shaft. Bucket lips face opposite
	# directions to feed the central return elevator.
	cradle = pivot(self,PIN)
	for x: float in [-0.581,0.0,0.581]:
		strut(cradle,Vector3(x,0,0),Vector3(x,0,ARM),0.041,STEEL)
		strut(cradle,Vector3(x-0.032,0,0),Vector3(x+0.032,0,0),0.074,BRASS)
		strut(cradle,Vector3(x-0.035,0,ARM),Vector3(x+0.035,0,ARM),0.072,STEEL)
		strut(cradle,Vector3(x-0.042,0,ARM),Vector3(x+0.042,0,ARM),0.04,ALLOY)
	var trunk := plate(cradle,Vector3(0,0,0.194),Vector3(0.118,0.124,0.327),CARBON,0.026)
	insulate(trunk)
	for d: float in [-1,1]:
		var drum := pivot(cradle,Vector3(d*Soil.SPACING,0,ARM))
		drums.append(drum)
		var rotor := pivot(drum)
		rotor.rotation.z = PI*0.5
		ring(rotor,0.0,0.478,0.124,SHADOW)
		for y: float in [-0.232,0.0,0.232]:
			ring(rotor,y,0.021,0.149,BRASS if y!=0 else STEEL)
			ring(rotor,y,0.008,0.151,CARBON)
		for i in 12:
			var blade := pivot(rotor,Vector3.ZERO,i*TAU/12)
			var sign_y := -1.0 if i%2 else 1.0
			var blade_base := Vector3(0,0.115*sign_y,0.131)
			var lip := plate(blade,blade_base,Vector3(0.105,0.203,0.024),INCONEL,0.009)
			lip.rotation.y = -0.39*d
			for j in 3:
				block(blade,blade_base+Vector3(d*0.047,0.061*(j-1),0.028),Vector3(0.033,0.042,0.019),SILVER)
		# Bed hinge, jack base and fixed outer sleeve.
		var rib := Vector3.RIGHT*(0.512*d)
		strut(self,rib+Vector3(0,0.003,0.62),rib+BED,0.037,STEEL)
		strut(self,rib+BASE,rib+BED,0.044,ALLOY)
		strut(self,rib+BED-Vector3.RIGHT*0.062,rib+BED+Vector3.RIGHT*0.062,0.045,BRASS)
		var sleeve := pivot(self,rib+BASE)
		var ram := pivot(self)
		cylinders.append(sleeve)
		pistons.append(ram)
		strut(sleeve,Vector3.ZERO,Vector3.BACK*0.534,0.031,HONEY)
		strut(sleeve,Vector3.BACK*0.498,Vector3.BACK*0.549,0.039,STEEL)
		strut(ram,Vector3.ZERO,Vector3.FORWARD*0.414,0.019,ALLOY)
	bin = pivot(self,BED)
	if sieve:
		# A slotted screen on the leading half of the transfer bed.
		for i in range(-9,10):
			block(bin,Vector3(i*0.051,0.302,-0.517),Vector3(0.023,0.019,0.205),INCONEL)
		strut(bin,Vector3(-0.512,0.312,-0.412),Vector3(0.512,0.312,-0.412),0.023,HONEY)
	plate(bin,Vector3(0,0,-0.309),Vector3(1.09,0.052,0.655),STEEL,0.017)
	for d: float in [-1,1]:
		var wall := plate(bin,Vector3(d*0.526,0.157,-0.311),Vector3(0.047,0.315,0.658),ALLOY,0.015)
		wall.rotation.z = -d*0.072
		plate(bin,Vector3(0,0.158,-0.311+d*0.307),Vector3(1.085,0.313,0.04),STEEL,0.02,0.94)
		strut(bin,Vector3(d*0.534,0.321,-0.633),Vector3(d*0.534,0.321,0.019),0.022,HONEY)
		strut(bin,Vector3(-0.541,0.32,-0.31+d*0.314),Vector3(0.541,0.32,-0.31+d*0.314),0.022,ALLOY)
		for k in range(3):
			block(bin,Vector3(d*0.55,0.161,-0.06-0.25*k),Vector3(0.044,0.299,0.047),CARBON)
		for k in range(4):
			block(bin,Vector3(d*(0.303+k*0.055),0.151,0.025),Vector3(0.021,0.19,0.031),HONEY).rotation.z = -0.27
	plate(bin,Vector3(0,0.145,0.022),Vector3(0.475,0.219,0.021),CARBON)
	stencil(bin,Vector3(0,0.18,0.037),"S O I L   /   180 kg",0.033,WHITE)
	for i in 12:
		lamps.append(block(bin,Vector3((i-5.5)*0.032,0.102,0.039),Vector3(0.024,0.028,0.01),STEEL))
	powder = bed_surface()
	# The returned soil travels through a covered feeder to the site bin.
	outlet = pivot(self,Vector3(0.647,0.327,1.168))
	strut(self,BED,outlet.position,0.066,CARBON)
	strut(outlet,Vector3.RIGHT*0.024,Vector3.LEFT*0.078,0.073,BRASS)
	strut(outlet,Vector3.RIGHT*0.035,Vector3.LEFT*0.013,0.056,SHADOW)
	instance_fittings(self,[cradle,bin,powder]+lamps+drums+cylinders+pistons)


func bed_surface() -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8715
	var grid := PackedVector3Array()
	for j in 17:
		for i in 25:
			var p := Vector2(i/24.0,j/16.0)
			var swell := sin(PI*p.x)*sin(PI*p.y)
			grid.append(Vector3(p.x-0.50,swell*0.066+rng.randf_range(-0.015,0.012),p.y*0.56-0.59))
	for j in 16:
		for i in 24:
			for n in [0,1,25,25,1,26]: mesh.add_vertex(grid[j*25+i+n])
	mesh.generate_normals()
	var item := place(bin,mesh.commit(),Vector3.ZERO,STEEL)
	var dust := ShaderMaterial.new()
	dust.shader = Aggregate
	item.material_override = dust
	item.custom_aabb = AABB(Vector3(-0.51,-0.025,-0.61),Vector3(1.02,0.36,0.61))
	item.position.y = 0.028
	return item


func update(ground: Rover.Ground, r: Dictionary, time: float) -> void:
	var lower := smoothstep(0.0,1.0,r.depth)
	cradle.rotation.x = Soil.angle(ground,r,Soil.mount(r))
	var dt := clampf(time-last_time,0.0,0.12) if last_time>0 else 0.0
	last_time = time
	encoder = fmod(encoder+(2.6+3.1*absf(r.speed))*dt*lower,TAU)
	for i in 2: drums[i].rotation.x = (1-2*i)*encoder
	var cycle: float = 1.0-r.unload/Soil.TIP
	var lift := smoothstep(0.13,0.46,cycle)-smoothstep(0.74,0.96,cycle)
	bin.rotation.x = 0.942*lift
	for i in 2:
		var sleeve := cylinders[i]
		var ram := pistons[i]
		var lug := LUG+Vector3.RIGHT*sleeve.position.x
		ram.position = bin.transform*lug
		var axis := (ram.position-sleeve.position).normalized()
		sleeve.basis = Basis(Quaternion(Vector3.BACK,axis))
		ram.basis = sleeve.basis
	var fill := Soil.in_bin(r)/Soil.HOPPER
	powder.visible = fill>0.005
	if powder.visible:
		var dust := powder.material_override as ShaderMaterial
		dust.set_shader_parameter("fill",fill)
		dust.set_shader_parameter("tilt",bin.rotation.x)
	for i in lamps.size():
		var on := i<ceili(fill*lamps.size())
		lamps[i].material_override = material((MINT if i<8 else HONEY) if on else SHADOW,on)
