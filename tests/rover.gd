# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Rover := preload("res://game/model/rover.gd")
const Ground := Rover.Ground
const Expedition := preload("res://game/model/expedition.gd")
const Assembly := Rover.Assembly
var ground := Ground.new()
var checks := 0
var failures := 0


class Level extends Ground:
	func elevation(_p: Vector2) -> float:
		return 0.0


func route_checks() -> void:
	var plain := Level.new()
	for load: String in ["empty","habitat"]:
		var r := Rover.initial(load)
		r.speed = 6.0
		var forecast := Rover.braking_distance(r)
		for i in range(310):
			Rover.step(plain,r,[],1.0/60)
			if r.speed==0: break
		print("Stop from 6 m/s at %.0f kg   predicted %.3f m   driven %.3f m" % [Rover.mass(r),forecast,r.odometer])
		check(r.speed==0 and absf(r.odometer-forecast)<0.001,"Level stop within one millimetre")
	var e := Expedition.training_field("habitat")
	e.rover = Rover.initial("habitat")
	var section := Expedition.profile(ground,e,2)
	check(section.heights.size()>=2.0*section.metres,"Profile spacing")
	check(absf(section.heights[-1]-Ground.SITES[2].height)<0.001,"Graded site at end of profile")
	check(section.first<0 and section.reason=="","Direct route to Copper Ridge")
	var rock: Vector3 = Ground.ROCKS[1]
	var centre := Vector2(rock.x,rock.z)
	var approach := centre+(centre-Ground.site_at(2)).normalized()*10.0
	e.rover.x = approach.x
	e.rover.z = approach.y
	section = Expedition.profile(ground,e,2)
	check(section.reason=="Boulder" and section.first>0,"Warn about crossing rocks")
	var contact: float = section.metres*section.first/(section.heights.size()-1)
	check(contact>7.0 and contact<7.8,"Report the clearance limit before the obstacle")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",message)


func move(r: Dictionary, steps: int, gas: float, turn: float=0, brake: bool=false) -> void:
	for i in range(steps):
		if i%6==0:
			Rover.command(r,{"op":"drive_rover","gas":gas,"turn":turn,"brake":brake})
		Rover.step(ground,r,[],1.0/60.0)


func _initialize() -> void:
	route_checks()
	var light := Rover.initial("empty")
	var heavy := Rover.initial("habitat")
	var wheels := Rover.contacts(ground,light)
	check(absf(wheels.x)<0.05 and absf(wheels.y)<0.08,"Ramp level")
	check(Rover.axle(light,Vector2(1,-1)).x>0,"Right wheel is on the right")
	check(is_equal_approx(Rover.mass(heavy)-Rover.mass(light),Assembly.CARGO_KG.habitat),"Pallet counted once")
	check(Ground.G>3.0 and Ground.G<3.1,"Uses Oru surface gravity")
	for r: Dictionary in [light,heavy]:
		move(r,60,1)
		print("kg ",Rover.mass(r)," g ",Ground.G," m/s ",r.speed," spring m ",r.spring)
	check(light.speed>heavy.speed+0.4,"More inertia under the same torque")
	check(light.spring<heavy.spring,"Springs compress under cargo")
	for r: Dictionary in [light,heavy]:
		r.speed = 3.0
		r.grade = 0.0
	check(Rover.braking_distance(heavy)>Rover.braking_distance(light),"Fixed brakes need more room")
	for r: Dictionary in [light,heavy]:
		r.h = 3.0
		r.speed = 0.0
		r.vertical = 0.0
		r.grounded = false
		move(r,30,1,1)
		check(absf(r.h-(3.0-0.125*Ground.G))<0.0001,"Gravity independent of load")
		check(r.yaw==0 and r.speed==0,"Wheels cannot steer in flight")
		move(r,95,0,0,true)
		check(r.grounded and absf(r.vertical)<0.05,"Settles after landing")
	var r := Rover.initial("empty")
	move(r,90,1,1)
	check(r.yaw>0 and r.x>0,"Turn right")
	for i in range(180): Rover.step(ground,r,[],1.0/60.0)
	check(r.speed==0 and r.brake and r.gas==0,"Lost packets invoke parking brake")
	check(Rover.command(r,{"op":"pan","value":NAN})!="","Reject NaN")
	check(Rover.command(r,{"op":"drive_rover","turn":1,"gas":2,"brake":true})!="","Reject overdrive")
	check(Rover.command(r,{"op":"drive_rover","turn":-1,"gas":1,"brake":1})!="","Reject malformed brakes")
	r = Rover.initial("empty")
	move(r,150,-1)
	check(r.z<-4.24 and r.blocked=="Lark","Protected footpads")
	move(r,180,1)
	check(r.blocked=="" and r.z<-7,"Can back away")
	move(r,1800,1)
	check(r.odometer>87.0 and absf(r.z)<=Ground.LIMIT and r.blocked=="Radio limit","Radio boundary")
	check(r.charge<1 and r.charge>0.8,"Motor consumes battery in joules")
	for site: Dictionary in Ground.SITES:
		for p: Vector2 in [Vector2.ZERO,Ground.PROBE,Ground.HAB,Ground.FARM,Ground.SUN_BANK]:
			check(absf(ground.elevation(site.at+p)-site.height)<0.001,"Graded work area")
	for i in range(100):
		var p := Ground.forward(i*2.39)*(0.77*i)
		var lower := Vector2(p.floor())
		for q: Vector2 in [Vector2.ZERO,Vector2(0.5,0.5),Vector2(0.5,0),Vector2(1,0.5)]:
			var a := lower+q.floor()
			var b := lower+q.ceil()
			if q==Vector2(0.5,0.5):
				a = lower+Vector2.RIGHT
				b = lower+Vector2.DOWN
			var h := 0.5*(ground.sample_at(a.x,a.y).x+ground.sample_at(b.x,b.y).x)
			check(absf(ground.elevation(lower+q)-h)<1e-5,"Terrain triangle shared")
	print(checks," rover checks: ",failures," failures")
	quit(int(failures>0))
