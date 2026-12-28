# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Harbor's origin is the centre of its visiting port, local +Y in the
## direction of motion. Satellites have a body-centred origin.
const Lead := preload("res://game/world/umbilical.gd")
const Work := preload("res://game/model/maintenance.gd")
const Dock := preload("res://game/world/harbor_collar.gd")
var collar: Dock
var lead: Lead
var plug: Node3D
var last_lead := Vector3.INF
var clipped := false
var wings: Array[Node3D] = []
var folds: Array[Node3D] = []
var status_lamp: MeshInstance3D
var label: Label3D
var dish: Node3D
var type := ""


func build(kind: String) -> void:
	type = kind
	if kind=="harbor":
		harbor()
	elif kind=="platform":
		waystation()
	else:
		satellite(kind=="imager")
	instance_fittings(self,wings+folds+[status_lamp,dish,plug])


func waystation() -> void:
	# Two three-leaf solar blankets fold against the 0.47 m avionics drum.
	# Each leaf has a fixed length and its own hinge.
	var drum := turn(self,[0,0.453,0.186,0.44,0.235,0.346,0.235,-0.335,0.203,-0.413,0,-0.428],BRASS,0,12)
	insulate(drum)
	for d: float in [-1,1]:
		belt(self,d*0.305,0.067,0.245,ALLOY)
		belt(self,d*0.238,0.029,0.244,CARBON)
		strut(self,Vector3(0.167*d,-0.24,0),Vector3(0.537*d,-0.24,0),0.041,STEEL)
		var hinge := pivot(self,Vector3(d*0.537,-0.24,0))
		wings.append(hinge)
		for j in range(3):
			if j:
				hinge = pivot(hinge,Vector3(d*0.746,0,0))
				folds.append(hinge)
			array_leaf(hinge,Vector3(d*0.373,0,0),0.713,0.483,0.018)
			if j<2:
				var p := Vector3(d*0.746,0,0.024 if j==0 else -0.024)
				strut(hinge,p-Vector3.UP*0.22,p+Vector3.UP*0.22,0.012,BRASS)
				for k in [-1,1]:
					strut(hinge,p+Vector3.UP*k*0.209,Vector3(d*0.702,k*0.209,0),0.009,ALLOY)
			strut(hinge,Vector3(0,-0.247,0),Vector3(0,0.247,0),0.012,INCONEL)
		var panel := pivot(self,Vector3.ZERO,0 if d>0 else PI)
		plate(panel,Vector3(0,0,0.228),Vector3(0.352,0.402,0.058),CERAMIC,0.025)
		stencil(panel,Vector3(0,0.08,0.259),"WAY / 1",0.057,CARBON)
		for j in range(5): block(panel,Vector3(0,-0.011-j*0.027,0.26),Vector3(0.242,0.012,0.01),STEEL)
		strut(self,Vector3(d*0.116,0.395,0),Vector3(d*0.21,0.733,0),0.009,ALLOY)
		light_capsule(self,Vector3(d*0.21,0.733,0),0.016,HONEY)
	ring(self,0.528,0.197,0.077,DARK)
	belt(self,0.615,0.048,0.108,ALLOY)
	dish = receive_dish(self,Vector3(0,-0.49,0),0.498,PI)
	status_lamp = block(self,Vector3(0,0.424,0.188),Vector3(0.154,0.025,0.043),MINT,true)
	extend(0.0)


func satellite(camera: bool) -> void:
	var core := plate(self,Vector3.ZERO,Vector3(0.52,0.583,0.409),BRASS,0.031,0.96)
	insulate(core)
	for d: float in [-1,1]:
		block(self,Vector3(0,d*0.282,0),Vector3(0.556,0.036,0.421),SILVER)
		plate(self,Vector3(0,0,d*0.210),Vector3(0.432,0.404,0.035),CERAMIC,0.021)
		strut(self,Vector3(0.254*d,-0.287,0.197),Vector3(0.254*d,0.287,0.197),0.015,STEEL)
		strut(self,Vector3(0.254*d,0,0),Vector3(0.661*d,0,0),0.067,STEEL)
		var node := pivot(self,Vector3(d*0.661,0,0))
		wings.append(node)
		array_leaf(node,Vector3(d*0.341,0,0),0.674,0.555,0.019)
		block(node,Vector3(d*0.34,0,0),Vector3(0.013,0.565,0.031),STEEL)
		for y: float in [-0.196,0.196]:
			strut(self,Vector3(d*0.219,y,-0.22),Vector3(d*0.219,y,-0.274),0.02,HONEY)
		var mast := pivot(self,Vector3(0.173*d,0.297,0))
		mast.rotation.z = -d*0.45
		ring(mast,0.195,0.39,0.008,SILVER)
		ring(mast,0.379,0.073,0.011,DARK)
		var mark := stencil(self,Vector3(0,0.083 if camera else 0.145,0.231*d),"TERN" if camera else "KITE",0.071,SHADOW)
		mark.rotation.y = PI if d<0 else 0.0
		for i in range(5):
			block(self,Vector3(-0.027 if camera else -0.104,-0.019-i*0.029,d*0.232),Vector3(0.246 if camera else 0.13,0.013,0.012),CARBON)
	if camera:
		var lens := pivot(self,Vector3(0,-0.313,0))
		turn(lens,[0.113,0.034, 0.158,-0.02, 0.15,-0.184, 0.184,-0.236, 0.164,-0.237,
			0.115,-0.166,0.125,-0.045],CARBON,0,36)
		belt(lens,-0.071,0.019,0.159,BRASS)
		ring(lens,-0.191,0.012,0.132,Color("22435f"))
		ring(lens,-0.2,0.009,0.104,Color("0c2841"))
	else:
		dish = receive_dish(self,Vector3(0,-0.361,0),0.462,2.38)
		grapple_bar(self,preload("res://game/model/manipulator.gd").KITE_PIN,0.235)
		coax()
	status_lamp = block(self,Vector3(0.156,0.052,0.235),Vector3(0.023,0.069,0.021),MINT,true)
	extend(0.0)


func coax() -> void:
	var center := Vector3(Work.JACK.x,Work.JACK.y,0.230)
	strut(self,center,center+Vector3.BACK*0.023,0.047,STEEL,24)
	strut(self,center,center+Vector3.BACK*0.029,0.039,BRASS,16)
	strut(self,center,center+Vector3.BACK*0.030,0.03,SHADOW)
	strut(self,center,center+Vector3.BACK*0.032,0.007,HONEY)
	for d: int in [-1,1]:
		var clip := Vector3(Work.CLIP.x+d*0.026,Work.CLIP.y,0.254)
		plate(self,clip,Vector3(0.018,0.039,0.049),STEEL,0.006)
		plate(self,clip+Vector3(-0.004*d,0,0.026),Vector3(0.022,0.035,0.012),ALLOY,0.006)
	plug = pivot(self)
	strut(plug,Vector3(0,0,-0.044),Vector3.ZERO,0.022,BRASS,16)
	strut(plug,Vector3(0,0,-0.02),Vector3(0,0,0.011),0.032,INCONEL,12)
	strut(plug,Vector3.ZERO,Vector3(0,0,0.021),0.028,HONEY,16)
	strut(plug,Vector3(0,0,0.013),Vector3(0,0,0.027),0.017,STEEL,12)
	lead = Lead.new()
	add_child(lead)
	lead.shade = Color("e7a842")
	cable({},true)


func cable(w: Dictionary, seated: bool) -> void:
	if not lead: return
	var routed: bool = seated or w.routed
	var at := Vector3(Work.JACK.x,Work.JACK.y,0.287) if seated else Work.connector(w)
	if at==last_lead and clipped==routed: return
	plug.position = at
	last_lead = at
	clipped = routed
	var exit := Vector3(0,-0.33,0.169)
	var guide := Vector3(Work.CLIP.x,Work.CLIP.y,0.258)
	var path := PackedVector3Array()
	for i in range(23):
		var t := i/22.0
		var first := Vector3(0.136,-0.351,0.269)
		if not routed:
			path.append(exit.bezier_interpolate(first,Vector3(0.044,-0.216,0.445),at,t))
		elif i<13:
			path.append(exit.bezier_interpolate(first,Vector3(0.149,-0.19,0.258),guide,i/13.0))
		else:
			path.append(guide.bezier_interpolate(Vector3(0.116,0.051,0.26),at+Vector3(0.076,0,0.018),at,(i-13)/9.0))
	lead.sweep(path,0.012,false)


func extend(value: float) -> void:
	for i in range(wings.size()):
		var d := -1.0 if i==0 else 1.0
		if type=="platform":
			wings[i].rotation.z = d*lerpf(PI/2,0.0,smoothstep(0.0,0.46,value))
			for j in range(2):
				var angle := d*(2*j-1)*PI*(1.0-smoothstep(0.32+0.12*j,0.88+0.12*j,value))
				var axis := Vector3.BACK*(0.024 if j==0 else -0.024)
				var pose := Basis(Vector3.UP,angle)
				folds[2*i+j].transform = Transform3D(pose,Vector3.RIGHT*d*0.746+axis-pose*axis)
		else:
			wings[i].rotation.z = d*lerpf(1.514,0.0,value)


func section(n: Node3D, y: float, length: float, radius: float, stripe: Color, windows: bool) -> void:
	var low := y-length*0.5
	var hi := y+length*0.5
	var r := radius
	turn(n,[0,hi, r*0.67,hi, r*0.85,hi-0.09, r*0.98,hi-0.23, r,hi-0.35,
		r,low+0.35, r*0.98,low+0.23, r*0.85,low+0.09, r*0.67,low, 0,low],CERAMIC,1)
	for d: float in [-1,1]:
		belt(n,y+d*(length*0.5-0.389),0.104,r+0.021,ALLOY)
		belt(n,y+d*(length*0.5-0.519),0.111,r+0.017,stripe)
		fasteners(n,32,y+d*(length*0.5-0.39),r+0.02,0.031,STEEL,true)
	for j in range(8):
		var face := pivot(n,Vector3(0,y,0),j*PI*0.25)
		if windows:
			strut(face,Vector3(0,0,r-0.065),Vector3(0,0,r+0.074),0.314,BRASS,28)
			strut(face,Vector3(0,0,r),Vector3(0,0,r+0.115),0.271,STEEL,28)
			strut(face,Vector3(0,0,r+0.09),Vector3(0,0,r+0.123),0.219,Color("0f3349"),28)
			strut(face,Vector3(-0.091,0.122,r+0.125),Vector3(0.09,0.122,r+0.125),0.012,GLASS)
		else:
			if j in [0,4]: continue
			plate(face,Vector3(0,0,r+0.033),Vector3(0.395,length-1.365,0.087),SILVER,0.036)
			for k in range(4):
				block(face,Vector3(0,(k-1.5)*0.07,r+0.081),Vector3(0.236,0.029,0.018),STEEL)
		var rail := pivot(face,Vector3.ZERO,PI/8.0)
		var a := length*0.5-0.43
		strut(rail,Vector3(0,-a,r+0.102),Vector3(0,a,r+0.102),0.021,BRASS)
		for d: float in [-1,1]:
			strut(rail,Vector3(0,a*d,r-0.02),Vector3(0,a*d,r+0.116),0.024,STEEL)


func harbor() -> void:
	collar = Dock.new()
	add_child(collar)
	collar.build()
	ring(self,0.45,0.63,0.38,STEEL)
	for j in range(7):
		belt(self,0.188+0.074*j,0.038,0.451,ALLOY)
	turn(self,[0.87,1.1,0.869,0.947,0.698,0.733,0.421,0.58],CARBON,1)
	for i in range(6):
		var p := pivot(self,Vector3.ZERO,i*TAU/6)
		light_capsule(p,Vector3(0,0.704,0.687),0.047,MINT if i<3 else ORANGE)
		strut(p,Vector3(0,0.72,0.684),Vector3(0,1.177,1.12),0.043,ALLOY)
	section(self,2.35,3.04,1.086,OXIDE,true)
	section(self,5.51,3.5,1.35,STEEL,false)
	section(self,9.33,4.28,1.13,BRASS,false)
	section(self,12.58,2.29,0.953,ALLOY,true)
	for d: float in [-1,1]:
		var nameplate := pivot(self,Vector3(0,5.48,1.367*d),0 if d>0 else PI)
		nameplate.rotation.z = d*PI/2
		plate(nameplate,Vector3.ZERO,Vector3(2.06,0.732,0.064),DARK,0.068)
		stencil(nameplate,Vector3(0,0.055,0.035),"HARBOR",0.287,CERAMIC)
		block(nameplate,Vector3(0,-0.205,0.035),Vector3(1.67,0.036,0.014),MINT,true)
		var lab := pivot(self,Vector3(d*1.14,5.35,0))
		lab.rotation.z = -d*PI/2.0
		section(lab,1.576,3.35,0.82,OXIDE,false)
		port(lab,Vector3(0,3.37,0))
		var lab_tag := pivot(lab,Vector3(0,1.67,0.862))
		lab_tag.rotation.z = PI if d>0 else 0
		plate(lab_tag,Vector3.ZERO,Vector3(1.12,0.385,0.061),STEEL,0.051)
		stencil(lab_tag,Vector3(0,0.019,0.034),"LAB  /  A" if d<0 else "LAB  /  B",0.141,CERAMIC)
		var truss := pivot(self,Vector3(0,9.43,0))
		truss.rotation.y = -0.22
		for j in [-1,1]:
			for k in [-1,1]:
				strut(truss,Vector3(1.05*d,j*0.23,k*0.23),Vector3(13.71*d,j*0.23,k*0.23),0.055,STEEL,8)
		for i in range(16):
			var x := 1.13+i*0.78
			var h := 0.23 if i%2 else -0.23
			for z: float in [-0.23,0.23]:
				strut(truss,Vector3(x*d,h,z),Vector3((x+0.78)*d,-h,z),0.039,ALLOY,8)
			strut(truss,Vector3(x*d,-h,0.23),Vector3((x+0.78)*d,h,-0.23),0.036,BRASS,8)
		for j in range(3):
			var mount := pivot(truss,Vector3(d*(6.65+j*3.18),0,0))
			mount.rotation.x = d*0.21
			strut(mount,Vector3(0,-0.5,0),Vector3(0,0.5,0),0.173,SILVER)
			for side: float in [-1,1]:
				strut(mount,Vector3.ZERO,Vector3(0,side*5.844,0),0.06,BRASS)
				for k in range(2):
					array_leaf(mount,Vector3(0,side*(1.84+k*2.7),0),2.824,2.59,0.065)
				light_capsule(mount,Vector3(0,side*5.88,0),0.077,MINT if d>0 else ORANGE)
		for i in range(5):
			var fin := pivot(self,Vector3(0.931*d,4.66+i*0.353,-1.37))
			fin.rotation.x = -0.19
			block(fin,Vector3(0,0,-0.62),Vector3(0.66,0.059,1.51),ALLOY)
		strut(self,Vector3(0,11.02,0),Vector3(2.28*d,11.205,1.22),0.094,ALLOY)
		receive_dish(self,Vector3(2.28*d,11.205,1.22),1.743,0.93)
	strut(self,Vector3(0,13.512,0),Vector3(0,16.425,0),0.091,CARBON)
	receive_dish(self,Vector3(0,14.092,0),1.651,0.0)
	light_capsule(self,Vector3(0,16.413,0),0.09,ORANGE)
