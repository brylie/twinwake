# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/hardware.gd"
## Folded power and cooling hardware. Each blanket leaf stays rigid
## while its neighbours hinge out along the truss, end to end.
const Crossbeam := preload("res://game/world/crossbeam.gd")
const Frame := preload("res://game/world/service_frame.gd")
const Yard := Frame.Yard
const STRIDE := 1.161
var wings: Array[Node3D] = []
var roots: Array[Node3D] = []
var modules: Array[Node3D] = []
var vanes: Array[Node3D] = []
var cold: Array[MeshInstance3D] = []
var frames := {}
var bridge := Crossbeam.new()
var braces: Node3D
var feed := {}
var screws := {}
var signals := {}
var last_count := -1
var transferring := false


func build() -> void:
	add_child(bridge)
	bridge.build()
	bridge.visible = false
	for d: int in [-1,1]:
		build_array(d)
		build_pier(d)
	for type: String in Yard.Install.PARTS: feed_rails(type)
	for kind: String in Yard.Cargo.HARDWARE:
		var frame := Frame.new()
		add_child(frame)
		frame.build(kind)
		frames[kind] = frame
	# A folded girder runs around the core from the arm's shoe on the
	# underside to the mounting frame above the future pressure shell.
	braces = pivot(self,Vector3.ZERO)
	for d in [-1,1]:
		var a := Vector3(0.23*d,0.42,0.31)
		var b := Vector3(1.13*d,0.9,1.176)
		var c := Vector3(0.76*d,Yard.LEVEL.loft-0.47,1.45)
		strut(braces,a,b,0.062,ALLOY)
		strut(braces,b,c,0.065,STEEL)
		strut(braces,a,c,0.029,HONEY)
		strut(braces,b,Vector3(0.44*d,1.12,-0.97),0.042,INCONEL)
		hinge(braces,b,0.108)
	instance_fittings(braces)


func feed_rails(kind: String) -> void:
	var rails := pivot(self)
	feed[kind] = rails
	screws[kind] = []
	signals[kind] = []
	for i in 2:
		var d := -1.0 if i==0 else 1.0
		for j in Yard.Install.PARTS[kind].size():
			var socket := Yard.Install.point(kind,i,j)-Vector3.UP*Yard.PORT
			var mount := pivot(rails,socket)
			var root := Vector3(-d*0.435,0,-0.716)
			strut(mount,root,Vector3.FORWARD*0.083,0.056,STEEL)
			strut(mount,root+Vector3.UP*0.18,Vector3.FORWARD*0.164,0.033,ALLOY)
			if j:
				var previous := Yard.Install.point(kind,i,j-1)-Vector3.UP*Yard.PORT
				strut(rails,previous+Vector3.FORWARD*0.14,socket+Vector3.FORWARD*0.14,0.038,ALLOY)
			strut(mount,Vector3.FORWARD*0.184,Vector3.FORWARD*0.078,0.138,INCONEL,24)
			strut(mount,Vector3.FORWARD*0.078,Vector3.FORWARD*0.036,0.12,BRASS,24)
			var head := pivot(mount)
			screws[kind].append(head)
			strut(head,Vector3.FORWARD*0.067,Vector3.ZERO,0.068,ALLOY,6)
			strut(head,Vector3.FORWARD*0.01,Vector3.BACK*0.004,0.039,SHADOW,6)
			block(head,Vector3(0,0.051,0),Vector3(0.01,0.028,0.004),WHITE)
			signals[kind].append(block(mount,Vector3(d*0.106,0,-0.039),Vector3(0.019,0.063,0.012),HONEY,true))
	instance_fittings(rails,screws[kind]+signals[kind])


func drive_feeds(f: Dictionary, time: float, progress: float) -> void:
	for kind: String in feed:
		var rails: Node3D = feed[kind]
		rails.visible = kind==f.get("kind") and "install" in f and progress<0.44
		if not rails.visible: continue
		var height := Yard.Install.frame(f,time)
		var retire := smoothstep(0,0.44,progress)
		rails.position.z = -0.5*retire
		for i in 2:
			var end: Dictionary = f.install.ends[i]
			for j in Yard.Install.count(f):
				var n := i*Yard.Install.count(f)+j
				var head: Node3D = screws[kind][n]
				var seated: bool = end.step>j
				var rate := Yard.Install.load_at(f,i,time)/Yard.Install.torque(f,i) if end.step==j else 0.0
				head.position.z = -0.023 if seated else -0.023*rate
				head.rotation.z = -TAU*(2.0*rate+Yard.Install.progress(f,i,time)*6)
				signals[kind][n].material_override = material(MINT if seated else (HONEY if j==end.step and height>=1 else DARK),true)


func build_array(d: int) -> void:
	var root := pivot(self,Vector3(d*1.34,3.733,0))
	roots.append(root)
	for y in [-0.102,0.102]:
		strut(root,Vector3(0,y,-0.076),Vector3(d*1.351,y,-0.076),0.031,STEEL)
	for j in range(7):
		var y := (1 if j%2 else -1)*0.102
		strut(root,Vector3(d*j*0.192,y,-0.076),Vector3(d*(j+1)*0.192,-y,-0.076),0.017,ALLOY)
	strut(root,Vector3.ZERO,Vector3(d*1.36,0,0),0.066,ALLOY)
	hinge(root,Vector3(1.34*d,0,0),0.116)
	instance_fittings(root)
	for j in range(3):
		var leaf := pivot(self,Vector3.ZERO)
		wings.append(leaf)
		var x := d*STRIDE*0.5
		strut(leaf,Vector3.ZERO,Vector3(d*STRIDE,0,0),0.065,BRASS)
		for y: int in [-1,1]:
			array_leaf(leaf,Vector3(x,y*0.935,0),1.125,1.72,0.056)
			strut(leaf,Vector3(x+d*0.536,y*0.084,-0.064),Vector3(x+d*0.536,y*1.786,-0.064),0.017,STEEL)
			strut(leaf,Vector3(x,y*1.782,0),Vector3(x,y*1.815,0),0.031,ALLOY)
		strut(leaf,Vector3(x-d*0.52,0.044,0.063),Vector3(x+d*0.52,-0.078,0.063),0.038,STEEL)
		if j<2:
			var z := 0.103 if j==0 else -0.103
			for y in [-1.34,0.0,1.34]:
				var pin := Vector3(d*STRIDE,y,z)
				strut(leaf,pin-Vector3.UP*0.061,pin+Vector3.UP*0.061,0.034,STEEL)
				strut(leaf,pin,Vector3(d*(STRIDE-0.072),y,0),0.024,BRASS)
				strut(leaf,Vector3(0,y,-z),Vector3(d*0.074,y,0),0.023,ALLOY)
		if j==2: light_capsule(leaf,Vector3(d*STRIDE,0,0),0.076,MINT)
		instance_fittings(leaf)


func build_pier(d: int) -> void:
	var pod := pivot(self,Vector3.ZERO)
	modules.append(pod)
	# Inboard pressure tunnel and clear outboard port with guide lamps.
	var collar := pivot(pod,Vector3(d*0.882,0,0))
	collar.rotation.z = -d*PI/2
	port(collar,Vector3.ZERO)
	ring(collar,-0.19,0.186,0.444,STEEL)
	for j in range(8):
		var a := j*TAU/8
		light_capsule(collar,Vector3(0.427*sin(a),-0.056,0.427*cos(a)),0.029,MINT if j%2==0 else HONEY)
	var duct := pivot(pod,Vector3.ZERO)
	duct.rotation.z = PI*0.5
	ring(duct,0,1.43,0.399,CERAMIC)
	for x in [-0.61,0.62]:
		belt(duct,x,0.129,0.413,ALLOY)
		belt(duct,x+0.096,0.046,0.408,CARBON)
	plate(pod,Vector3(0,0,0.235),Vector3(1.265,0.852,0.478),STEEL,0.105)
	for i in range(2):
		var door := pivot(pod,Vector3((i-0.5)*0.61,0,0.494))
		plate(door,Vector3.ZERO,Vector3(0.593,0.754,0.063),CARBON,0.054)
		plate(door,Vector3(0,0,0.018),Vector3(0.576,0.737,0.04),CERAMIC,0.052)
		plate(door,Vector3(0,0.047,0.043),Vector3(0.472,0.55,0.021),Color("2a575e"),0.027)
		stencil(door,Vector3(0,0.104,0.057),"COLD",0.048,WHITE)
		stencil(door,Vector3(0,-0.009,0.057),"0"+str(cold.size()+1),0.112,WHITE)
		for x in [-0.258,0.258]:
			for y in [-0.295,0.3]:
				strut(door,Vector3(x,y,0.038),Vector3(x,y,0.043),0.013,STEEL)
				block(door,Vector3(x,y,0.044),Vector3(0.014,0.003,0.002),DARK)
		for h in [-0.122,0.14]:
			var lock := Vector3((i-0.5)*0.557,h,0.045)
			block(door,lock,Vector3(0.049,0.102,0.023),STEEL)
			strut(door,lock-Vector3.UP*0.042,lock+Vector3.UP*0.042,0.02,ALLOY)
		for j in range(10):
			var x := (j-4.5)*0.031
			block(door,Vector3(x,-0.153,0.055),Vector3(0.02,0.038,0.006),SHADOW)
		block(door,Vector3(0,0.213,0.057),Vector3(0.367,0.063,0.014),SHADOW)
		var lamp := block(door,Vector3(0,0.213,0.066),Vector3(0.345,0.048,0.014),DARK)
		cold.append(lamp)
		strut(door,Vector3(-0.15,-0.271,0.08),Vector3(0.15,-0.271,0.08),0.019,BRASS)
		for x in [-0.123,0.123]:
			var band := Vector3(x,-0.271,0.08)
			strut(door,band-Vector3.RIGHT*0.012,band+Vector3.RIGHT*0.012,0.02,CARBON)
		for x in [-0.157,0.157]:
			strut(door,Vector3(x,-0.271,0.031),Vector3(x,-0.271,0.08),0.022,ALLOY)
	var vane := pivot(pod,Vector3(0,-0.432,0.092))
	vanes.append(vane)
	# Exposed white radiator fins below the freighter approach axis.
	for i in range(2):
		var y := -0.317-i*0.593
		plate(vane,Vector3(0,y,0),Vector3(1.176,0.547,0.064),CERAMIC,0.03)
		for j in range(5):
			block(vane,Vector3(0,y-0.21+j*0.104,0.033),Vector3(1.083,0.014,0.01),ALLOY)
	for x in [-0.514,0.514]:
		strut(vane,Vector3(x,0.026,0),Vector3(x,-1.207,0),0.032,STEEL)
		hinge(vane,Vector3(x,0.012,0),0.071)
	light_capsule(vane,Vector3(d*0.549,-1.214,0),0.036,HONEY)
	instance_fittings(vane)
	instance_fittings(pod,[vane]+cold)


func unfold(power: float, pier: float, f: Dictionary={}, time: float=0.0) -> void:
	for i in range(2):
		var side := 1 if i else -1
		var fold := smoothstep(0.0,0.44,power)
		roots[i].visible = power>0.001
		roots[i].rotation.z = side*1.05*(1.0-fold)
		var point := roots[i].transform*(Vector3.RIGHT*side*1.36)
		# Translate the entire folded stack on the moving bearing. Keep
		# it clear of the collar until the root is swung out and pinned.
		for j in 3: wings[i*3+j].visible = roots[i].visible
		concertina(wings,i*3,point,side,STRIDE,0.103,smoothstep(0.37,1.0,power))
		var opened := Yard.Install.progress(f,i,time) if "install" in f and f.kind=="pier" else pier
		modules[i].visible = opened>0.001
		modules[i].position = Vector3(side*lerpf(0.734,1.919,smoothstep(0,0.50,opened)),1.124,0.164)
		vanes[i].rotation.x = lerpf(1.575,0.17,smoothstep(0.50,1,opened))


func lockers(count: int, change: int=0, fraction: float=0.0) -> void:
	if last_count==count and change==0 and not transferring: return
	# Cases slide through a sealed tunnel. The amber gauge shows motion,
	# the steady mint bar confirms a case in its refrigerated berth.
	transferring = change!=0
	last_count = count
	for i in range(cold.size()):
		var lamp := cold[i]
		var moving := i>=mini(count,count+change) and i<maxi(count,count+change)
		var amount := clampf(count+change*fraction-i,0.0,1.0)
		lamp.visible = amount>0.001
		lamp.scale.x = maxf(0.001,amount)
		lamp.position.x = (amount-1.0)*0.1725
		lamp.material_override = material(HONEY if moving else MINT,true)


func show_stock(t: Dictionary, f: Dictionary={}, phase: float=0.0, progress: float=0.0, time: float=0.0) -> void:
	var kind: String = f.get("kind","")
	var power := 1.0 if t.get("truss",false) else (progress if kind=="truss" else 0.0)
	var pier := 1.0 if t.get("pier",false) else (progress if kind=="pier" else 0.0)
	bridge.present(f,t.get("truss",false),time)
	unfold(power,pier,f,time)
	drive_feeds(f,time,progress)
	braces.visible = kind=="loft" and phase>0.38 and progress<0.7
	if braces.visible:
		var extension := Frame.extension(phase)
		var pin := Vector3(0,Frame.FOOT,0.31)
		braces.basis = Basis(Vector3.RIGHT,0.84*(1.0-extension))
		braces.position = pin-braces.basis*pin
	for k: String in frames:
		frames[k].update(f,t.get("depot" if k=="loft" else k,false),phase,time)
