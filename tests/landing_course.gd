# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## A targeted landing must physically reach the pin, leave the orbiter on
## its own path and be able to meet it again. Include both singularities.
const Flight := preload("res://game/model/flight.gd")
const Orbit := Flight.Orbit
const Lander := Flight.Lander
const Course := Lander.Course
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


static func orbit(inclination: float=0.0, altitude: float=15000.0, eccentricity: float=0.0) -> Flight:
	var design := Flight.Program.blueprint("land",1)
	Flight.Assembly.attach(design,"lander")
	var f := Flight.new(design)
	position(f,inclination,altitude,eccentricity)
	return f


static func position(f: Flight, inclination: float=0.0, altitude: float=15000.0, eccentricity: float=0.0) -> void:
	var s := f.s
	s.stage = f.stages.size()-1
	s.body = Orbit.MOON
	s.time = 1500.0
	s.mode = "manual"
	s.ascent = "complete"
	s.x = Orbit.LUNAR_R+altitude
	var speed := sqrt((1.0+eccentricity)*Orbit.LUNAR_MU/s.x)
	s.vy = speed*cos(inclination)
	s.vz = speed*sin(inclination)
	s.ops.fairing_at = 43.0
	s.ops.wing_at = 60.0
	s.ops.power = true
	s.ops.link = true


func coast(f: Flight) -> void:
	var l: Dictionary = f.s.lander
	var start: float = l.fuel
	var before: String = l.phase
	var wait: float = l.date-f.s.time
	check(Lander.valid(l,f.s) and wait>=0.0 and wait<=2200.0,"valid "+before+" coast")
	if wait>9.0 and f.restriction()=="":
		check(f.vote(1,[1],200)=="","accelerate to the node")
		f.advance((wait-4.9)/200)
		check(f.rate==1 and absf(l.date-f.s.time-5)<0.02,"warp guard at "+before)
	f.advance(maxf(0,l.date-f.s.time)+0.01)
	check(l.phase!=before and Lander.valid(l,f.s),"burn at "+before)
	if before in ["plane_out","plane_home"]: check(l.fuel<start,"inclination change consumes fuel")


func fly(lat: float, lon: float, tilt: float=0.0, alt: float=15000.0, ecc: float=0.0) -> void:
	var f := orbit(deg_to_rad(tilt),alt,ecc)
	var s := f.s
	var point := Course.fix(lat,lon)
	s.oru.seed = 73371
	check(f.control({"op":"aim_landing","latitude":lat,"longitude":lon})=="" and s.oru.target==point,"choose "+str(point))
	check(f.control({"op":"detach"})=="","release")
	var l: Dictionary = s.lander
	if l.is_empty(): return
	check(f.control({"op":"clear_landing"})!="","cannot retarget after separation")
	var parked: Dictionary = l.parked.duplicate(true)
	check(f.control({"op":"gear"})=="","gear")
	f.advance(9.1)
	if l.phase=="plane_out": coast(f)
	check(l.phase=="brake_point","line up for descent")
	if l.phase=="brake_point": coast(f)
	for i in 600:
		if l.phase!="descent" or s.impacted: break
		f.advance(1.0)
	var miss := Orbit.distance(Course.cross(Course.direction(point),s))
	print(Course.coordinates(point)," · ",l.phase," · miss ",miss," m · fuel ",l.fuel," kg")
	check(not s.impacted and l.phase=="surface" and l.touch<1.0 and miss<0.08 and Course.dot(Course.direction(point),s)>0,"land on the correct hemisphere")
	if s.impacted or l.phase!="surface":
		print(f.events[-1], Orbit.metrics(s), " touch ", l.touch)
		return
	check(parked==l.parked and Lander.valid(l,s),"untouched orbiter and valid surface")
	check(Course.same(s.oru.landed,point),"actual contact is logged at the requested fix")
	check(f.control({"op":"sample_rock"})=="","secure the core")
	f.advance(3.0)
	check(f.control({"op":"ascend"})=="","launch")
	for i in 260:
		if l.phase!="ascending" or s.impacted: break
		f.advance(1.0)
	if l.phase=="plane_home": coast(f)
	check(l.phase=="parking" and Orbit.stable(s) and Course.dot(Lander.orbital_normal(s),Lander.orbital_normal(parked))>0.999999999,"return to orbital plane")
	check(f.control({"op":"plot_join"})=="","compute rendezvous")
	if l.phase!="window": return
	for phase in ["window","transfer"]:
		if l.phase!=phase: break
		# Propagate to each real event at once. The normal warp guard was
		# exercised at the departure, braking and plane-change nodes above.
		f.drift(l.date-s.time+0.001)
	check(not s.impacted and l.phase=="berth" and absf(l.gap-Lander.hold_distance(l))<0.5,"arrive behind the return collar")


func off_target() -> void:
	var f := orbit()
	var s := f.s
	s.oru.seed = 73371
	check(f.control({"op":"aim_landing","latitude":42.0,"longitude":65.0})=="","set an inclined descent")
	check(f.control({"op":"detach"})=="" and f.control({"op":"gear"})=="","depart and lower legs")
	f.advance(9.1)
	var l: Dictionary = s.lander
	if l.phase=="plane_out": coast(f)
	if l.phase=="brake_point": coast(f)
	check(l.phase=="descent" and "original" in l,"rotated landing plane")
	# Touch down half a metre along the track, outside the pin tolerance.
	var up := Course.direction(s.oru.target)
	var offset := Course.cross(l.normal,up)
	for axis: String in Course.AXES:
		s[axis] = up[axis]*(Orbit.LUNAR_R+0.001)+0.5*offset[axis]
		s["v"+axis] = -0.5*up[axis]
	f.advance(0.1)
	check(l.phase=="surface" and s.oru.target.is_empty() and Course.same(s.oru.landed,Course.at(s)),"credit actual touchdown after a miss")
	check(Lander.valid(l,s) and Lander.Atlas.valid_nav(s),"missed pin leaves valid landing data")
	if not Lander.valid(l,s): return
	check(f.control({"op":"sample_rock"})=="","collect at actual landing")
	f.advance(3.0)
	check(f.control({"op":"ascend"})=="","ascend after a miss")
	for i in 260:
		if l.phase!="ascending" or s.impacted: break
		f.advance(1.0)
	check(l.phase=="plane_home" and Lander.valid(l,s),"find a return node without a pin")
	if l.phase=="plane_home": coast(f)
	check(l.phase=="parking" and Course.dot(Lander.orbital_normal(s),Lander.orbital_normal(l.parked))>0.999999999,"rejoin the parked plane after a miss")


func _initialize() -> void:
	var f := orbit()
	for point in [[-91,0],[90.1,120],[0,181],[NAN,0],[0,null],["north","west"]]:
		check(f.control({"op":"aim_landing","latitude":point[0],"longitude":point[1]})!="" and f.s.oru.target.is_empty(),"reject malformed fix")
	check(Course.fix(0,180)==Course.fix(0,-180) and Course.fix(90,169)==Course.fix(90,-81),"one identity at date line and poles")
	fly(0.0,180.0)
	fly(90.0,0.0)
	fly(-90.0,0.0,0.0,6000.0)
	fly(-35.42,179.91,31.0,21000.0,0.016)
	fly(62.1,-110.9,93.0,13000.0,-0.01)
	fly(89.999,0.001,0.0,25400.0)
	off_target()
	print(checks," landing course checks: ",failures," failures")
	quit(int(failures>0))
