# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## The pod has a small two-axis drive stick. All hand tools belong to a
## suit. The same geometry is carried, brought into contact and put away.
const Work := preload("res://game/model/maintenance.gd")
const GRIP := Vector3(Work.RADIUS,0,0.182)
const PLIERS := Vector3(0.118,0,0.149)
var lever: Node3D
var status: MeshInstance3D
var kind := ""
var grip := GRIP
var spindle: Node3D


func board() -> void:
	# Handrails, recessed gimbal and a short spring-loaded T handle.
	plate(self,Vector3(0,0,-0.146),Vector3(0.285,0.234,0.234),STEEL,0.04)
	plate(self,Vector3.ZERO,Vector3(0.266,0.224,0.068),ALLOY,0.051)
	plate(self,Vector3(0,0,0.036),Vector3(0.237,0.197,0.019),CARBON,0.044)
	strut(self,Vector3.ZERO,Vector3(0,0,0.056),0.081,INCONEL,32)
	strut(self,Vector3(0,0,0.045),Vector3(0,0,0.058),0.071,SHADOW,32)
	for d: float in [-1,1]:
		var handrail := 0.159*d
		for y: float in [-0.111,0.111]:
			strut(self,Vector3(handrail,y,-0.131),Vector3(handrail,y,0.045),0.014,STEEL)
		strut(self,Vector3(handrail,-0.114,0.045),Vector3(handrail,0.114,0.045),0.012,BRASS)
	lever = pivot(self,Vector3(0,0,0.048))
	for j in range(4):
		strut(lever,Vector3(0,0,0.003+j*0.009),Vector3(0,0,0.01+j*0.009),0.059-j*0.009,INCONEL,20)
	strut(lever,Vector3(0,0,0.032),Vector3(0,0,0.088),0.019,ALLOY)
	strut(lever,Vector3(0,-0.083,0.091),Vector3(0,0.083,0.091),0.027,BRASS,16)
	strut(lever,Vector3(0,-0.071,0.091),Vector3(0,0.071,0.091),0.028,CARBON,16)
	status = block(self,Vector3(0.096,0,0.05),Vector3(0.013,0.05,0.011),MINT,true)
	instance_fittings(self,[lever,status])


func update(w: Dictionary) -> void:
	lever.rotation = Vector3(-w.drive_y*0.44,w.drive_x*0.44,0)
	status.material_override = material(HONEY if w.reserve else MINT,true)


func tool(job: String) -> void:
	kind = job
	if job=="kite":
		grip = PLIERS
		pliers()
	elif job=="driver":
		grip = Vector3(0.132,0,0.216)
		driver()
	elif job=="probe":
		grip = Vector3(0.073,0,0.143)
		probe()
	else:
		crank()
	instance_fittings(self,[spindle] if spindle else [])


func probe() -> void:
	# Spring sleeve, twin contacts, rubber handle and a small readout
	# on the end facing the operator. The whole tool leaves with them.
	strut(self,Vector3.ZERO,Vector3.BACK*0.033,0.046,ALLOY,8)
	strut(self,Vector3.BACK*0.03,Vector3.BACK*0.071,0.028,STEEL,16)
	strut(self,Vector3.BACK*0.057,Vector3.BACK*0.081,0.039,HONEY,24)
	plate(self,Vector3(0.035,0,0.079),Vector3(0.144,0.079,0.037),CERAMIC,0.012)
	strut(self,Vector3(0.073,0,0.089),Vector3(0.073,0,0.22),0.03,CARBON,16)
	strut(self,Vector3(0.073,0,0.207),Vector3(0.073,0,0.232),0.036,STEEL,16)
	plate(self,Vector3(0.073,0,0.243),Vector3(0.104,0.088,0.048),OXIDE,0.011)
	plate(self,Vector3(0.073,0,0.27),Vector3(0.089,0.066,0.009),DARK,0.006)
	for i in range(5):
		var height := 0.009+0.006*i
		block(self,Vector3(0.045+i*0.014,-0.019+height*0.5,0.276),Vector3(0.009,height,0.002),MINT,true)


func driver() -> void:
	# A rigid reaction handle keeps the wrist still. Only the hex bit,
	# witness mark and impact collar rotate against the captive bolt.
	spindle = pivot(self,Vector3.ZERO)
	strut(spindle,Vector3(0,0,-0.032),Vector3(0,0,0.025),0.055,ALLOY,6)
	strut(spindle,Vector3(0,0,0.023),Vector3(0,0,0.081),0.031,STEEL,16)
	block(spindle,Vector3(0,0.033,0.053),Vector3(0.015,0.006,0.046),HONEY)
	instance_fittings(spindle)
	strut(self,Vector3(0,0,0.078),Vector3(0,0,0.216),0.057,OXIDE,24)
	for z: float in [0.085,0.132,0.144,0.206]:
		strut(self,Vector3(0,0,z),Vector3(0,0,z+0.009),0.06,STEEL,24)
	plate(self,Vector3(0.056,0,0.145),Vector3(0.211,0.067,0.044),HONEY,0.011)
	strut(self,Vector3(grip.x,0,0.156),Vector3(grip.x,0,0.297),0.032,CARBON,18)
	for z: float in [0.163,0.286]:
		strut(self,Vector3(grip.x,0,z),Vector3(grip.x,0,z+0.012),0.038,STEEL,18)
	plate(self,Vector3(0,0,0.234),Vector3(0.113,0.096,0.051),ALLOY,0.014)
	plate(self,Vector3(0,0,0.262),Vector3(0.089,0.06,0.008),DARK,0.008)
	for i in range(3): block(self,Vector3((i-1)*0.023,0,0.268),Vector3(0.016,0.024,0.003),MINT,true)


func crank() -> void:
	# Thin hex drive, offset arm and revolving rubber grip.
	strut(self,Vector3(0,0,-0.018),Vector3(0,0,0.022),0.039,STEEL,6)
	strut(self,Vector3(0,0,0.011),Vector3(0,0,0.099),0.022,ALLOY,16)
	strut(self,Vector3(0,0,0.079),Vector3(0,0,0.113),0.042,OXIDE,24)
	strut(self,Vector3(0,0,0.109),Vector3(0,0,0.126),0.028,SILVER,16)
	strut(self,Vector3(0,0,0.119),Vector3(0,0,0.13),0.015,INCONEL,6)
	plate(self,Vector3(0.095,0,0.098),Vector3(0.214,0.041,0.024),HONEY,0.011)
	plate(self,Vector3(0.098,0,0.111),Vector3(0.113,0.015,0.003),OXIDE,0.005)
	strut(self,Vector3(grip.x,0,0.08),Vector3(grip.x,0,0.255),0.021,SILVER,16)
	strut(self,Vector3(grip.x,0,0.121),Vector3(grip.x,0,0.246),0.03,CARBON,16)
	for i in range(7):
		var z := 0.128+i*0.018
		strut(self,Vector3(grip.x,0,z),Vector3(grip.x,0,z+0.006),0.031,INCONEL,16)
	strut(self,Vector3(grip.x,0,0.247),Vector3(grip.x,0,0.261),0.032,HONEY,16)


func pliers() -> void:
	for d: int in [-1,1]:
		var tip := Vector3(0,d*0.031,0.00)
		var pin := Vector3(0.061,0.0,0.057)
		var heel := Vector3(grip.x,d*0.016,0.082)
		strut(self,tip,pin,0.012,ALLOY,10)
		block(self,tip,Vector3(0.028,0.016,0.031),STEEL)
		strut(self,pin,heel,0.014,STEEL,12)
		strut(self,heel,Vector3(grip.x,d*0.017,0.228),0.015,OXIDE,16)
		strut(self,heel,Vector3(grip.x,d*0.016,0.098),0.016,HONEY,16)
		strut(self,Vector3(grip.x,d*0.017,0.222),Vector3(grip.x,d*0.017,0.233),0.016,HONEY,16)
	strut(self,Vector3(0.061,0,0.042),Vector3(0.061,0,0.076),0.026,INCONEL,16)
	strut(self,Vector3(0.061,0,0.076),Vector3(0.061,0,0.079),0.014,SILVER,6)
