# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Check both worn and mounted tools against actual spacecraft geometry.
## Include the independent extremes of both gimbal and arm controls.
const Crew := preload("res://tests/crew.gd")
const Flight := Crew.Flight
const Suit := Crew.Suit
const Work := Suit.Work
const Walk := Suit.Walk
const Assembly := Suit.Assembly
const Rig := preload("res://game/world/rig.gd")
const DT := 1.0/60.0
var failures := 0
var samples := 0
var worst := 0.0
var clearance := 1.0
var flex := 0.0
var focus_error := 0.0


func check(ok: bool, why: String) -> void:
	if not ok:
		if failures<8: printerr("FAIL: ",why)
		failures += 1


func _initialize() -> void:
	exercise.call_deferred()


func exercise() -> void:
	var model := Suit.new()
	root.add_child(model)
	model.build_suit(false)
	for width: float in [1.2,1.6,2.6]:
		var d := Assembly.starter(false)
		d.parts[2].diameter = width
		for kit: String in ["solar","bay","arm"]: Assembly.attach(d,kit)
		var hull := Rig.new()
		root.add_child(hull)
		hull.build(d,4,false)
		for job: String in ["wing","panel","kite","desk"]:
			probe(Flight.new(d),hull,model,job)
		hull.free()
	model.free()
	print(samples," handling poses, min sleeve gap ",snappedf(clearance*1000,0.01)," mm, max grip error ",
		snappedf(worst*1000,0.001)," mm, max wrist angle ",snappedf(flex,0.1),"°, max gaze error ",
		snappedf(focus_error,0.1),"°: ",failures," failures")
	quit(1 if failures else 0)


func probe(f: Flight, hull: Rig, model: Suit, job: String) -> void:
	var desk := job=="desk"
	var place := "desk" if desk else "site"
	var who := "1" if desk else "2"
	var w: Dictionary = f.s.work
	w.kind = "wing" if desk else job
	w.begun = true
	w.surveyed = true
	w.fitted = true
	w.reserve = true
	f.s.time = 7.0
	f.s.panel = "inspected"
	f.s.ops.power = job!="panel"
	f.s.ops.wing_at = 0.0
	if job=="kite": f.s.ops.state = "grappled"
	var walk := f.eva
	walk.exit_pod(int(who),hull.height,f.stages[-1].diameter,job=="kite")
	var body: Dictionary = walk.suits[who]
	walk.commit(body,walk.spot(w,place,who),Vector3.ZERO)
	Walk.set_attitude(body,Walk.work_attitude(w,place,who))
	body.merge(walk.telemetry(w,who,true),true)
	check(body.ready,"Reachable work position")
	var extremes := [-1,1] if job in ["kite","desk"] else [0]
	var hand := model.gloves[1 if desk else 0]
	for step in range(41):
		var t := step/40.0
		for a: int in extremes:
			for b: int in extremes:
				match job:
					"kite":
						w.position = a
						w.lift = b
						var p := Work.LOOSE.lerp(Work.CLIP,2*t) if t<0.5 else Work.CLIP.lerp(Work.JACK,t*2-1)
						w.plug_x = p.x
						w.plug_y = p.y
						w.routed = t>=0.5
						w.fastened = step==40
					"desk":
						w.drive_x = a*cos(t*PI/2)
						w.drive_y = b*sin(t*PI/2)
					_:
						w.stroke = t
						w.position = Work.goal(w).x
				hull.animate_systems(f.s,step*0.26)
				var target := hull.work_point(body,w)
				model.initialized = false
				model.pose(body,hull.height,step*0.26,target,Vector3.ZERO,true,-1,DT,w)
				var handle: Vector3 = target if desk else model.gear.to_global(model.gear.grip)
				var gap := Crew.clearance(model)
				var angle := rad_to_deg(hand.basis.y.angle_to(Vector3.UP))
				var miss := handle.distance_to(hand.to_global(Suit.Glove.HANDLE))
				var gaze := model.helmet.global_basis.z
				var focus := rad_to_deg(gaze.angle_to(target-model.helmet.global_position))
				focus_error = maxf(focus_error,focus)
				check(focus<36,"Visor faces the work "+str([job,focus]))
				samples += 1
				clearance = minf(clearance,gap)
				flex = maxf(flex,angle)
				worst = maxf(worst,miss)
				check(gap>0.005 and angle<61.0 and miss<0.002,job+" wrist "+str([gap,angle,miss]))
				if not desk: check(model.gear.global_position.distance_to(target)<0.001,job+" seated at socket")
	if not desk: withdraw(hull,model,body,w,walk)


func withdraw(hull: Rig, model: Suit, body: Dictionary, w: Dictionary, walk: Walk) -> void:
	w.fastened = true
	Work.interrupt(w,"site")
	# Switching solo stations changes the target immediately. The old
	# socket must release smoothly and the tool has to stay with its owner.
	body.merge(walk.telemetry(w,"2",false),true)
	var last := model.gear.global_position
	for j in range(66):
		var prior := model.helmet.quaternion
		model.pose(body,hull.height,10.4+j*DT,hull.work_point(body,w),Vector3.ZERO,true,-1,DT,w)
		check(prior.angle_to(model.helmet.quaternion)<=2.71*DT,"Helmet jumped while stowing "+w.kind)
		var at := model.gear.global_position
		check(at.distance_to(last)<0.15 and at.distance_to(model.position)<1.02,"Tool jumped on withdrawal "+str(w.kind))
		check(Crew.clearance(model)>0.0,"Chest clearance on withdrawal "+str(w.kind))
		if model.carrying>=Suit.TAKE:
			var hand := model.gloves[0]
			var wrist := rad_to_deg(hand.basis.y.angle_to(Vector3.UP))
			var handle := model.gear.to_global(model.gear.grip)
			check(hand.to_global(Suit.Glove.HANDLE).distance_to(handle)<0.002,"Grip on withdrawal")
			check(wrist<66.0,"Wrist on withdrawal "+str([w.kind,j,wrist]))
		last = at
	var belt := model.gear.transform*model.gear.grip
	check(model.carrying==0.0 and belt.distance_to(Suit.BELT)<0.002,"Returned to belt")
