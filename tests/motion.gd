# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Measure travel, air time, boot planting and tyre contact in the same
## metres and seconds used for both network seats and the renderer.
const Hiker := preload("res://tests/hiker.gd")
const Rover := Hiker.Rover
const Walk := Hiker.Walk
const Ground := Hiker.Ground
const Suit := preload("res://game/world/surface_suit.gd")
const Trail := preload("res://game/world/trail.gd")
const Tracks := preload("res://game/world/wheel_tracks.gd")
const Patch := preload("res://game/world/lunar_patch.gd")
const DT := 1.0/60
var checks := 0
var failures := 0
var terrain := Ground.new()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		if failures<8: printerr("FAIL ",message)
		failures += 1


func astronaut() -> Dictionary:
	var r := Rover.initial("empty")
	r.z = -38
	Rover.settle(r)
	var e := {"working":-1,"walkers":{},"rover":r,"project":"garden","build":Hiker.Tools.fresh()}
	check(Walk.exit_rover(terrain,e,"1",[])=="","leave Trail on the graded site")
	return e


func lope(fast: bool, bundle: bool, shuffle: bool) -> float:
	var e := astronaut()
	var w: Dictionary = e.walkers["1"]
	if bundle: w.bundle = 0
	var model := Suit.new()
	root.add_child(model)
	model.build_surface(true)
	var start := Walk.position(w)
	var apex := 0.0
	var takeoff := 0.0
	var flight := 0.0
	var slip := 0.0
	var airborne := false
	var landing := 0
	var both_clear := 0.0
	for i in 200:
		var t := i*DT
		var a := 0.39 if shuffle else 1.0
		Walk.input(w,Hiker.stride(Vector2.UP*a,fast))
		var then: float = w.h
		var speed: float = w.vertical
		Walk.step(terrain,e,"1",[],DT)
		model.update_surface(terrain,w,e,t)
		var gap: float = w.h-terrain.elevation(Walk.position(w))
		apex = maxf(apex,gap)
		if not w.grounded:
			if not airborne: takeoff = t
			else:
				check(absf(w.h-then-speed*DT+Ground.G*DT*DT/2)<0.00001,"constant acceleration in a bound")
			var low := INF
			for i_foot in 2:
				var p: Vector3 = model.boots[i_foot].to_global(Vector3.DOWN*model.Size.SOLE)
				low = minf(low,p.y-terrain.elevation(Vector2(p.x,p.z)))
			both_clear = maxf(both_clear,low)
		elif airborne:
			flight = maxf(flight,t-takeoff)
			landing += 1
			check(w.touches==landing,"one alternating touchdown per arc")
		elif w.stance>0.04 and landing>0 and not shuffle:
			var foot: Vector3 = model.boots[int(w.touches)%2].to_global(Vector3.DOWN*model.Size.SOLE)
			slip = maxf(slip,Vector2(foot.x-w.foot_x,foot.z-w.foot_z).length())
		airborne = not w.grounded
	var distance := Walk.position(w).distance_to(start)
	if shuffle:
		check(landing==0 and apex<0.003 and distance>2.0,"precision steps stay grounded")
	else:
		var kick := Walk.LEAP if fast and not bundle else Walk.LOPE
		check(absf(apex-kick*kick/(2*Ground.G))<0.014,"rise follows the actual world gravity")
		check(absf(flight-2*kick/Ground.G)<0.03 and landing>=2,"long free-flight phase")
		check(slip<0.044,"support boot remains planted "+str(slip))
		check(both_clear>apex-0.01 and model.footprints>=landing and model.grains>0,"visible boot clearance, prints and dust")
	print("Suit fast=",fast," loaded=",bundle," trim=",shuffle,"   %.2f m  %.3f s aloft  %.3f m rise  %.3f m foot error" % [distance,flight,apex,slip])
	model.free()
	return distance


func inertia() -> void:
	var e := astronaut()
	var w: Dictionary = e.walkers["1"]
	for i in 30:
		Walk.input(w,Hiker.stride(Vector2.UP))
		Walk.step(terrain,e,"1",[],DT)
	check(not w.grounded and Walk.input(w,{"op":"hop"})!="","one push per flight")
	var before := Vector2(w.vx,w.vz)
	Walk.input(w,Hiker.stride(Vector2.RIGHT))
	Walk.step(terrain,e,"1",[],DT)
	check(before==Vector2(w.vx,w.vz),"boots cannot turn an airborne suit")
	e = astronaut()
	w = e.walkers["1"]
	Walk.input(w,{"op":"hop"})
	var y: float = w.h
	var rise := 0.0
	for i in 110:
		Walk.step(terrain,e,"1",[],DT)
		rise = maxf(rise,w.h-y)
	check(w.touches==1 and w.grounded and absf(rise-Walk.HOP*Walk.HOP/(2*Ground.G))<0.002,"deliberate hop follows Oru gravity")


func crater(cargo: String, hz: int) -> void:
	var dt := 1.0/hz
	var r := Rover.initial(cargo)
	Rover.settle(r)
	var model := Trail.new()
	root.add_child(model)
	model.build(cargo,false)
	var high := 0.0
	var launch := 0.0
	var longest := 0.0
	var age := 0.0
	var four_clear := 0.0
	var impact := -1.0
	var compression := 0.0
	for i in 7*hz:
		var air: bool = not r.grounded
		var was: float = r.vertical
		var speed: float = r.speed
		var heading: float = r.yaw
		Rover.command(r,{"op":"drive_rover","gas":1.0,"turn":0,"brake":false})
		if air:
			var probe := r.duplicate()
			Rover.command(probe,{"op":"drive_rover","gas":-1.0,"turn":1,"brake":true})
			Rover.step(terrain,probe,[],dt)
			check(probe.speed==speed and probe.yaw==heading,"no drive, brakes or steering in free fall")
		Rover.step(terrain,r,[],dt)
		model.update(terrain,r,false,false)
		if air:
			if not r.grounded: check(absf(r.vertical-was+Ground.G*dt)<0.00001,"cargo independent vertical acceleration")
		if r.grounded:
			if age>0.30 and impact<0.0: impact = i*dt
			age = 0.0
		else:
			if age==0: launch = r.h
			age += dt
			high = maxf(high,r.h-launch)
			longest = maxf(longest,age)
			var low := INF
			for j in 4:
				var wheel: Vector3 = model.uprights[j].global_position
				low = minf(low,wheel.y-model.Size.TYRE-terrain.elevation(Vector2(wheel.x,wheel.z)))
			four_clear = maxf(four_clear,low)
			check(low> -0.0001,"no wheel below the crater lip in flight")
		if impact>=0 and i*dt-impact<0.5: compression = maxf(compression,r.spring)
		check(r.spring>=0.0 and r.spring<=Rover.TRAVEL,"suspension travel limited")
	print("Trail ",cargo," ",hz," Hz   %.3f s aloft  %.3f m rise  %.3f m under all tyres  %.3f m compression" % [longest,high,four_clear,compression])
	if cargo=="empty":
		check(high>0.10 and longest>0.40 and four_clear>0.12,"all four tyres leave the ground at the approach crater")
		check(impact>0.0 and compression>Rover.sag(r),"land onto loaded springs")
	model.free()


func furrows() -> void:
	# The same rover motion can arrive once per draw or be shown several
	# times between network snapshots. Each step is shorter than one cut.
	var once := Tracks.new()
	var repeated := Tracks.new()
	var r := Rover.initial("empty")
	r.scoop = true
	r.depth = 1.0
	for tick in range(11):
		r.z += 0.08
		r.odometer += 0.08
		r.h = terrain.elevation(Rover.position(r))
		r.hopper += 0.08*Rover.Soil.KG_PER_M
		once.update(terrain,r,tick*0.1)
		for draw in range(3): repeated.update(terrain,r,tick*0.1)
	check(once.furrows>0 and once.furrows==repeated.furrows,"Repeated snapshots preserve short cuts")
	check(once.loose>0 and is_equal_approx(once.loose,repeated.loose),"Preserve distance to the next furrow")
	once.free()
	repeated.free()
	for reason in ["lift","air","jump","gap","rewind","tow"]:
		var track := Tracks.new()
		track.update(terrain,r,0.9)
		var sample := r.duplicate()
		sample.z += 0.08
		sample.odometer += 0.08
		sample.hopper += 0.08*Rover.Soil.KG_PER_M
		track.update(terrain,sample,1.0)
		check(track.loose>0.0,"Start a partial furrow before "+reason)
		if reason=="lift": sample.depth = 0.0
		if reason=="air": sample.grounded = false
		if reason=="jump":
			sample.z += 3.0
			sample.odometer += 3.0
			sample.hopper += 1.0
		if reason=="tow": sample.odometer = 0.0
		var time := 2.0 if reason=="gap" else (0.0 if reason=="rewind" else 1.1)
		track.update(terrain,sample,time)
		check(track.loose==0.0 and track.furrows==0,"Reset the partial cut on "+reason)
		track.free()


func moving_terrain() -> void:
	var patch := Patch.new()
	var field := Ground.new()
	patch.follow(field,Vector2.ZERO,true)
	check(patch.mesh!=null and patch.rows==Patch.WIDTH,"Terrain ready at deployment")
	var original := patch.mesh
	var moved := Vector2(32,-32)
	patch.follow(field,moved,true)
	check(patch.mesh==original and patch.rows>0 and patch.rows<Patch.WIDTH,"Keep a complete mesh while sampling")
	for i in 50: patch.follow(field,moved,true)
	check(patch.mesh!=original and patch.centre==Vector2i(moved),"Swap the entire terrain without a blank frame")
	for p: Vector2 in [moved,Vector2(-1071.25,411.25),Vector2(350.0,-3128.3),Vector2.ZERO]:
		patch.follow(field,p,true)
		var delta := Vector2i(p.floor())-patch.centre
		check(absi(delta.x)<Patch.FINE and absi(delta.y)<Patch.FINE,"Local crew gets metre grid after a jump")
		var i := (Patch.STEPS+delta.y)*Patch.WIDTH+Patch.STEPS+delta.x
		var a := patch.heights[i]
		var b := patch.heights[i+1]
		var c := patch.heights[i+Patch.WIDTH]
		check(a.distance_to(field.point(p.floor()))<0.00002,"Shared terrain corner "+str(p))
		var inside := p.floor()+Vector2(0.32,0.48)
		check(absf(a.y*0.2+b.y*0.32+c.y*0.48-field.elevation(inside))<0.00002,"Rendered triangle under the axle "+str(p))
		check(is_equal_approx(patch.normals[i].length(),1) and patch.normals[i].y>0,"Upright smooth normal")
	patch.free()


func exercise() -> void:
	moving_terrain()
	furrows()
	var normal := lope(false,false,false)
	var fast := lope(true,false,false)
	var loaded := lope(true,true,false)
	lope(false,false,true)
	check(loaded<normal and normal<fast,"load and longer push affect range")
	inertia()
	for hz in [30,60,120]: crater("empty",hz)
	crater("habitat",60)
	print(checks," low-gravity motion checks: ",failures," failures")
	quit(int(failures>0))


func _initialize() -> void:
	exercise.call_deferred()
