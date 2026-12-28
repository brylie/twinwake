# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Continuous swept-volume checks. Coordinates here are in metres in
## the same frame used by the bay, its door axes and the two grippers.
const Arm := preload("res://game/model/manipulator.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Flight := preload("res://game/model/flight.gd")
const Robot := preload("res://game/world/cargo_arm.gd")
const Payload := preload("res://game/model/payload.gd")
const Rendezvous := preload("res://game/model/rendezvous.gd")
const Program := preload("res://game/model/program.gd")
var failures := 0
var samples := 0
var worst := 0.0


func check(ok: bool, why: String) -> void:
	if not ok:
		if failures<8: printerr("FAIL: ",why)
		failures += 1


func _initialize() -> void:
	var model := Robot.new()
	model.build()
	for target: Vector3 in [Arm.ROOT,Vector3.UP*100,Vector3.DOWN*133,Arm.ROOT+Vector3.BACK*14]:
		var limited := Arm.solve(target)
		check(limited.clipped,"reject overextension at "+str(target))
		check(limited.angle>=Arm.FOLD-0.00001 and limited.angle<=Arm.OPEN+0.00001,"elbow at physical bearing stop")
		check(absf(limited.pin.y-limited.wrist.y)<0.00001 and absf(limited.pin.z-limited.wrist.z)<0.00001,"grasp point stops with wrist")
	for job: String in ["unload","grapple","release_sat","grappled"]:
		for tick in range(681):
			var t := tick/680.0
			var offset := Vector2(sin(t*TAU)*0.18,cos(t*TAU)*0.18) if job=="grappled" else Vector2.ZERO
			var p := Arm.placement(t,job,offset)
			samples += 1
			model.pose(p)
			check(not p.clipped and p.angle>=Arm.FOLD-0.00001 and p.angle<=Arm.OPEN+0.00001,"bay swing within bearing stops")
			check(p.root.y>=Arm.ROOT.y-0.00001 and p.root.y<=Arm.ROOT.y+Arm.RAIL+0.00001 and model.carriage.position.is_equal_approx(p.root),"short rail limits")
			for i in range(2):
				var frame := model.links[i].transform
				var tip := frame*(Vector3.UP*Arm.LENGTH)
				var target: Vector3 = p.elbow if i==0 else p.wrist
				var miss := tip.distance_to(target)
				worst = maxf(worst,miss)
				check(absf(frame.basis.determinant()-1.0)<1e-5 and miss<0.00001,"Rigid link "+str(i))
				for j in range(21):
					var joint := frame.origin.lerp(tip,j/20.0)
					# Link envelope with clearance for the bearing caps.
					var pad := 0.113 if j in [0,20] else 0.07
					check(absf(joint.x)+pad<Arm.HALF_WIDTH-0.032,"Hits a side door")
					if joint.z-pad<Arm.DEPTH:
						check(joint.z-pad>0.195 and absf(joint.y)+pad<Arm.HALF_HEIGHT-0.041,"Hits the floor or end wall")
			check(absf(model.slide.position.x)<=Arm.REACH+0.0001,"Over-extended spindle")
			var grasp := model.wrist.position+model.slide.position+Vector3.RIGHT*0.169
			if job=="unload":
				var centre: Vector3 = p.cargo
				if centre.z-0.27<Arm.DEPTH:
					check(absf(centre.y)+0.635<Arm.HALF_HEIGHT-0.041,"Pallet hits forward door frame")
				if t>=0.12 and t<=0.51:
					check(grasp.distance_to(centre+Arm.SUPPLY_PIN)<0.0001 and p.grip>0.999,"Lost the pallet")
			elif p.grip>0.999:
				check(grasp.distance_to(p.kite+Arm.KITE_PIN)<0.0001,"Kite jumped between the jaws")
			if job=="release_sat":
				var back := Arm.placement(1-t,"grapple")
				check(back.wrist.distance_to(p.wrist)<0.0001 and back.kite.distance_to(p.kite)<0.0001,"Release path")
	model.free()
	for length: float in [1.0,2.4,5.0]:
		for diameter: float in [1.2,1.6,2.6]:
			berth(length,diameter)
	print(samples," arm poses, 9 hulls, maximum joint error ",snappedf(worst*1000000.0,0.001)," µm: ",failures," failures")
	quit(1 if failures else 0)


func berth(length: float, diameter: float) -> void:
	var d := Program.blueprint("service",1)
	Assembly.attach(d,"arm")
	d.parts[2].length = length
	d.parts[2].diameter = diameter
	var f := Flight.new(d)
	var s := f.s
	s.stage = f.stages.size()-1
	s.ops.target = "kite"
	s.ops.state = "capture"
	s.merge(Rendezvous.target("kite",2.0),true)
	Rendezvous.follow(s,f.stages,[],1.0/60,f.arrival_offset(),diameter*0.5)
	var sat := Rendezvous.target("kite",s.time)
	var a := atan2(s.y,s.x)
	var tangent: float = -(sat.x-s.x)*sin(a)+(sat.y-s.y)*cos(a)
	var offset := Arm.pickup_offset()
	var pin := Vector3(0,tangent,sat.z-s.z)
	var where := Vector3(0,f.ports[4]/2.0-f.eva.panel_at+offset.y,diameter/2.0+offset.z)
	check(pin.distance_to(where)<0.001,"Pickup continuity for a resized stack")
