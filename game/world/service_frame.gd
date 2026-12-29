# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Forward-side interface for one Waystation pallet. The front of the
## cassette faces +Z. Anchors are supplied by the same model as the crew.
const Yard := preload("res://game/model/yard.gd")
const Line := preload("res://game/world/umbilical.gd")
const MARKS := {"loft":"PRESSURE","truss":"POWER","pier":"THERMAL"}
const PAINT := {"loft":Color("a35b36"),"truss":Color("346283"),"pier":Color("357779")}
const HANDLE_X := 0.263
const HANDLE_Z := 0.162
const TEST_PORT := Vector3(0.126,0,0.208)
const FOOT := 0.42
var job: String
var cradle: Node3D
var unit: Node3D
var heads: Array[Node3D] = []
var status: Array[MeshInstance3D] = []
var line: Line
var panel: Node3D
var lamps: Array[MeshInstance3D] = []


func build(kind: String) -> void:
	job = kind
	var at := Yard.frame(kind)
	position = at-Vector3.UP*Yard.PORT
	panel = pivot(self,Vector3.ZERO)
	# Conical alignment sockets, a lower stiffener and clamping jaws.
	for side: int in [-1,1]:
		var y := 0.47*side
		plate(panel,Vector3(0,y,-0.071),Vector3(1.75,0.144,0.147),ALLOY,0.024)
		for x: float in [-0.937,0.65]:
			strut(panel,Vector3(x,y,-0.096),Vector3(x*0.68,y,-0.61),0.052,STEEL)
			strut(panel,Vector3(x,y,0.017),Vector3(x,y,-0.178),0.112,INCONEL,24)
		strut(panel,Vector3(-0.15,y,-0.062),Vector3(-0.95,y,-0.045),0.029,BRASS)
		strut(panel,Vector3(-0.976,y,0.045),Vector3(-0.976,y,-0.022),0.074,STEEL,6)
		var pin := pivot(panel,Yard.fastener(kind,heads.size())-at)
		heads.append(pin)
		strut(pin,Vector3.FORWARD*0.122,Vector3.ZERO,0.049,BRASS,6)
		strut(pin,Vector3.FORWARD*0.069,Vector3.FORWARD*0.045,0.082,ALLOY,24)
		strut(pin,Vector3.FORWARD*0.034,Vector3.BACK*0.002,0.028,DARK,6)
		block(pin,Vector3(0.034,0,0.001),Vector3(0.018,0.012,0.003),WHITE)
		var socket_face := pivot(panel,Vector3(0.65,y,0.018))
		socket_face.rotation.x = PI/2.0
		fasteners(socket_face,10,0.018,0.089,0.018,STEEL)
		status.append(block(panel,Vector3(0.489,y,0.006),Vector3(0.048,0.026,0.011),HONEY,true))
	plate(panel,Vector3(0.107,0,-0.082),Vector3(0.856,0.834,0.148),CARBON,0.091)
	plate(panel,Vector3(0.113,0.015,-0.005),Vector3(0.782,0.723,0.041),CERAMIC,0.064)
	plate(panel,Vector3(0.117,0.154,0.022),Vector3(0.712,0.234,0.012),PAINT[job],0.022)
	stencil(panel,Vector3(0.117,0.157,0.03),MARKS[job],0.071,WHITE)
	for i in range(7):
		block(panel,Vector3(0.079,-0.058-0.032*i,0.021),Vector3(0.491,0.015,0.018),STEEL)
		lamps.append(block(panel,Vector3(-0.15+0.079*i,-0.012,0.025),Vector3(0.056,0.018,0.008),DARK))
	for j in range(2):
		var x := 0.394+j*0.052
		strut(panel,Vector3(x,-0.387,0.029),Vector3(x,0.378,0.029),0.016,BRASS if j==0 else STEEL,12)
	# The socket and the empty transport cradle use matching fittings.
	var keyed := pivot(panel,Yard.socket(kind)-at)
	keyed.basis = Basis(Yard.keyed(kind))
	receiver(keyed,Vector3.ZERO)
	cradle = pivot(self,Yard.CRADLE-at)
	receiver(cradle,Vector3.ZERO)
	for d: int in [-1,1]:
		strut(cradle,Vector3(0.18*d,0.125,-0.196),Vector3(0.34+0.18*d,0.228,-0.69),0.032,STEEL)
		strut(cradle,Vector3(0.18*d,-0.128,-0.196),Vector3(0.34+0.18*d,-0.228,-0.69),0.032,STEEL)
	instance_fittings(cradle)
	instance_fittings(panel,heads+status+lamps)
	unit = pivot(self,Vector3.ZERO)
	build_unit()
	line = Line.new()
	line.shade = HONEY
	add_child(line)


func receiver(parent: Node3D, at: Vector3) -> void:
	var plate_at := pivot(parent,at)
	plate(plate_at,Vector3(0,0,-0.204),Vector3(0.59,0.717,0.149),STEEL,0.041)
	plate(plate_at,Vector3(0,0,-0.121),Vector3(0.48,0.612,0.025),SHADOW,0.062)
	for d: int in [-1,1]:
		var y := d*0.157
		strut(plate_at,Vector3(0,y,-0.116),Vector3(0,y,-0.083),0.109,BRASS,24)
		strut(plate_at,Vector3(0,y,-0.095),Vector3(0,y,-0.081),0.083,CARBON,20)
		for x: float in [-0.219,0.219]:
			block(plate_at,Vector3(x,y*1.72,-0.061),Vector3(0.047,0.125,0.114),HONEY)
			strut(plate_at,Vector3(x,y*1.72,-0.062),Vector3(x,y*1.72,0.006),0.015,SILVER,6)


func build_unit() -> void:
	# Two clear glove-sized handholds stay with the removable unit.
	plate(unit,Vector3.ZERO,Vector3(0.389,0.548,0.173),STEEL,0.047)
	plate(unit,Vector3(0,0,0.083),Vector3(0.365,0.512,0.037),PAINT[job],0.027)
	for d: int in [-1,1]:
		var x := HANDLE_X*d
		strut(unit,Vector3(x,-0.154,HANDLE_Z),Vector3(x,0.154,HANDLE_Z),0.025,CARBON,18)
		for y: float in [-0.16,0.16]:
			strut(unit,Vector3(0.168*d,y,0.036),Vector3(x,y,HANDLE_Z),0.026,BRASS)
			strut(unit,Vector3(x,y-0.024,HANDLE_Z),Vector3(x,y+0.024,HANDLE_Z),0.031,HONEY)
			strut(unit,Vector3(0.127*d,y,-0.118),Vector3(0.127*d,y,0.118),0.021,ALLOY,6)
	match job:
		"loft":
			for i: int in [-1,1]:
				var y := 0.132*i
				strut(unit,Vector3(0,y,0.094),Vector3(0,y,0.141),0.082,INCONEL,20)
				strut(unit,Vector3(0,y,0.133),Vector3(0,y,0.148),0.065,WHITE,20)
				block(unit,Vector3(0,y,0.151),Vector3(0.007,0.086,0.006),CARBON).rotation.z = i*0.66
				strut(unit,Vector3(i*0.102,-0.162,0.124),Vector3(i*0.102,0.162,0.124),0.015,BRASS)
		"truss":
			for j: int in [-1,0,1]:
				var x := j*0.091
				block(unit,Vector3(x,0,0.106),Vector3(0.042,0.431,0.032),BRASS)
				for y: float in [-0.213,0.213]:
					strut(unit,Vector3(x,y,0.121),Vector3(x,y,0.15),0.021,ALLOY,6)
			for y: float in [-0.09,0.09]:
				block(unit,Vector3(0,y,0.125),Vector3(0.323,0.038,0.017),CERAMIC)
		"pier":
			strut(unit,Vector3(0,0,0.086),Vector3(0,0,0.172),0.146,ALLOY,28)
			strut(unit,Vector3(0,0,0.16),Vector3(0,0,0.195),0.112,STEEL,28)
			strut(unit,Vector3(0,0,0.174),Vector3(0,0,0.202),0.067,BRASS,8)
			for d in [-1,1]:
				strut(unit,Vector3(0,d*0.118,0.156),Vector3(0.064*d,d*0.238,0.156),0.032,INCONEL)
				strut(unit,Vector3(0.064*d,d*0.238,0.156),Vector3(0.064*d,d*0.238,0.078),0.031,STEEL)
	# All three modules share a keyed port for the handheld tester.
	strut(unit,TEST_PORT-Vector3.BACK*0.12,TEST_PORT,0.033,STEEL,16)
	strut(unit,TEST_PORT-Vector3.BACK*0.018,TEST_PORT,0.041,HONEY,8)
	strut(unit,TEST_PORT-Vector3.BACK*0.016,TEST_PORT+Vector3.BACK*0.002,0.027,DARK,12)
	for d: int in [-1,1]:
		var pin := TEST_PORT+Vector3(0.012*d,0,0)
		strut(unit,pin,pin+Vector3.BACK*0.007,0.005,BRASS,8)
	instance_fittings(unit)


static func extension(phase: float) -> float:
	return maxf(0.032,smoothstep(0.38,0.79,phase))


func update(f: Dictionary, installed: bool, phase: float, time: float) -> void:
	var active: bool = f.get("kind")==job
	visible = installed or active
	if not visible: return
	var receiving := extension(phase) if active else 1.0
	panel.visible = installed or phase>0.38
	# A folded bridge rotates around the collar. The service panel
	# pivots on the outer pair of bearings, keeping the fasteners round.
	var pivot_at := Vector3(0,-0.47,-0.08)
	var lever := Vector3(0,Yard.LEVEL.loft-0.47-FOOT,1.45-0.31)
	var support := Basis(Vector3.RIGHT,0.84*(1.0-receiving))
	var shift := support*lever-lever if job=="loft" else Vector3.ZERO
	panel.basis = Basis(Vector3.RIGHT,1.27*(1.0-receiving))
	panel.position = shift+pivot_at-panel.basis*pivot_at
	cradle.visible = active and f.stage!="deploy"
	line.visible = active and f.item in ["loose","reeling","carried"]
	var origin := Yard.frame(job)
	unit.position = (Yard.Walk.position(f.part) if active else Yard.socket(job))-origin
	unit.basis = Basis(Yard.Walk.attitude(f.part) if active else Yard.keyed(job))
	var test := 1.0 if installed or (active and (f.verified or "beam" in f or "install" in f)) else 0.0
	if active and f.checker: test = clampf((time-f.testing)/Yard.TEST_TIME,0.0,1.0)
	for i in range(lamps.size()):
		lamps[i].material_override = material(MINT,true) if test*7.0>=i+1 else material(DARK)
	for i in range(2):
		var secure: bool = not active or f.bolts>i
		status[i].material_override = material(MINT if secure else HONEY,true)
		var turn_amount := Yard.torque(f,time)/Yard.requested(f) if active and f.driver and f.bolts==i else 0.0
		heads[i].rotation.z = -TAU*turn_amount*2.0
		heads[i].position.z = 0.11-(0.026 if secure else 0.023*turn_amount)
	if line.visible: draw_line_to_unit()


func draw_line_to_unit() -> void:
	var start := cradle.position+Vector3(-0.25,0,-0.096)
	var end := unit.transform*Vector3(-0.162,-0.241,0)
	var points := PackedVector3Array()
	var arch := Vector3(-0.298,0,0.286)*minf(start.distance_to(end),1.0)
	for i in range(17):
		var t := i/16.0
		points.append(start.lerp(end,t)+arch*sin(t*PI))
	line.sweep(points,0.005,false)


func held_by(model: Node3D) -> void:
	var grip := Transform3D(Basis(Vector3.UP,PI),Yard.HOLD)
	unit.global_transform = model.global_transform*grip
	draw_line_to_unit()
