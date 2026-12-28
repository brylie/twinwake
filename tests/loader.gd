# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Sample the two real Lark attachment points against every destination
## berth. All distances are in the frame of the locked station collar.
const Station := preload("res://game/world/waystation.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const Arm := Station.Loader
const Size := Lark.Size
const STEPS := int(Station.Cargo.TRANSFER*120)
var failures := 0
var samples := 0
var miss := 0.0
var closest := INF
var cargo_clearance := INF
var maximum := 0.0
var sweep := 0.0


func check(ok: bool, why: String) -> void:
	if not ok:
		if failures<8: printerr("FAIL: ",why)
		failures += 1


func clearance(p: Vector3, radius: float, loft: bool) -> float:
	var r := Vector2(p.x,p.z).length()-radius
	if p.y< -2.13: return r-Size.DECK*0.904
	if p.y< -0.164: return r-Size.LARK_RADIUS
	if p.y<0.515: return r-0.55
	return r-(0.42 if loft else 1.31)


func path(arm: Arm, source: Transform3D, destination: Transform3D, loft: bool) -> void:
	var previous := Vector3.ZERO
	var shoulder := Arm.SHOULDER
	var last_upper := Quaternion.IDENTITY
	var last_lower := Quaternion.IDENTITY
	var low := INF
	var rapid := 0.0
	var cargo_gap := INF
	for i in range(STEPS+1):
		var phase := i/float(STEPS)
		var pose := Arm.pallet_pose(source,destination,phase,false,loft)
		if not loft:
			var reverse := Arm.pallet_pose(source,destination,1.0-phase,true,false)
			check(reverse.is_equal_approx(pose),"same pickup path")
		if i==0: check(source.is_equal_approx(pose),"pallet begins seated on Lark")
		if i==STEPS: check(destination.is_equal_approx(pose),"pallet ends aligned with station")
		arm.handle(pose,phase)
		samples += 1
		var elbow := arm.elbow.position
		var hand := arm.wrist.position
		var upper := arm.shoulder.basis.get_rotation_quaternion()
		var lower := arm.elbow.basis.get_rotation_quaternion()
		if i>0:
			rapid = maxf(rapid,elbow.distance_to(previous))
			check(shoulder.distance_to(arm.shoulder.position)*120<3.96,"finite rail speed")
			check(maxf(upper.angle_to(last_upper),lower.angle_to(last_lower))*120<3.51,"finite bearing speed")
		shoulder = arm.shoulder.position
		last_upper = upper
		last_lower = lower
		check(arm.current.angle>=Arm.FOLD-0.00001 and arm.current.angle<=Arm.OPEN+0.00001 and not arm.current.clipped,"reachable path between stops")
		check(shoulder.y>=Arm.SHOULDER.y-Arm.LOWER-0.0001 and shoulder.y<=Arm.SHOULDER.y+(0.0 if loft else Arm.UPPER)+0.0001,"mounted carriage remains on available rail")
		check(arm.carriage.position.is_equal_approx(shoulder),"base follows rail carriage")
		previous = elbow
		if i in [0,STEPS]: check(hand.distance_to(Arm.REST)<1e-5,"folded after each job")
		if phase>=Arm.TAKE and phase<=Arm.PUT:
			check(hand.distance_to(pose.origin+pose.basis.z*Arm.GRIP)<1e-5,"grasp stays on the pallet")
		for j in range(2):
			var link := arm.links[j].transform
			var tip := link*(Vector3.UP*Arm.LENGTH)
			var error := tip.distance_to(elbow if j==0 else hand)
			miss = maxf(miss,error)
			check(absf(link.basis.determinant()-1.0)<1e-5 and error<0.00001,"both beam lengths fixed")
			for k in range(25):
				var point := link.origin.lerp(tip,k/24.0)
				var gap := clearance(point,0.158 if k in [0,24] else 0.073,loft)
				low = minf(low,gap)
		maximum = maxf(maximum,hand.distance_to(Arm.SHOULDER))
		for x: int in [-1,0,1]:
			for y: int in [-1,0,1]:
				for z: int in [-1,0,1]:
					var point := pose*(Size.PALLET*Vector3(x,y,z)*0.5)
					cargo_gap = minf(cargo_gap,clearance(point,0,loft))
	sweep = maxf(sweep,rapid)
	closest = minf(closest,low)
	cargo_clearance = minf(cargo_clearance,cargo_gap)
	check(rapid<0.043,"no elbow flip")
	check(low>0.0,"links outside both hulls")
	check(cargo_gap>0.02,"pallet clears both hulls by at least 2 cm")


func _initialize() -> void:
	var station := Station.new()
	station.construct()
	for p: Vector3 in [Arm.SHOULDER,Arm.SHOULDER-Vector3.UP*321.0,Vector3(152,46,87),Vector3.FORWARD*17]:
		var limited := Arm.solve(p)
		check(limited.clipped,"arbitrary request reaches a stop")
		check(limited.angle>=Arm.FOLD-0.00001 and limited.angle<=Arm.OPEN+0.00001,"angle between hard stops")
		check(absf(limited.elbow.distance_to(limited.root)-Arm.LENGTH)<1e-5 and absf(limited.wrist.distance_to(limited.elbow)-Arm.LENGTH)<1e-5,"overreach preserves both links")
	station.stocking(1.0,[])
	var craft := Lark.new()
	craft.build("empty",Station.Cargo.plan("grid","habitat"))
	for rack: Node3D in craft.berths:
		var from := Transform3D(Basis.IDENTITY,Vector3.DOWN*Size.PORT)*rack.transform
		path(station.loader,from,Station.LOFT,true)
		for kind: String in ["truss","pier"]:
			path(station.loader,from,Station.mount(kind),false)
		for slot: Node3D in station.storage:
			path(station.loader,from,station.barrel.transform*slot.transform,false)
	craft.free()
	station.free()
	print(samples," station arm poses, reach %.3f m, arm gap %.3f m, cargo gap %.3f m, elbow step %.3f m, tip error %.3f µm: " % [maximum,closest,cargo_clearance,sweep,miss*1e6],failures," failures")
	quit(int(failures>0))
