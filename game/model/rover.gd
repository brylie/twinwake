# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A contact patch at each wheel, one bicycle steering model. The host
## integrates at the flight step. All forces are N, not per-frame impulses.
const Ground := preload("res://game/model/lunar_ground.gd")
const Size := preload("res://game/model/dimensions.gd")
const Assembly := preload("res://game/model/assembly.gd")
const MAX_SPEED := 7.6
const BRAKE := 1280.0
const TORQUE := 75.0
const SPRING := 7600.0
const TRAVEL := 0.18
const LOCK := 0.59
const TIMEOUT := 0.31
const SEATED := Size.CREW_PAIR+2.0*Size.PACK_KG
const WHEELS := [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]


static func initial(load: String) -> Dictionary:
	return {"x":Ground.HOME.x,"z":Ground.HOME.y,"h":0.0,"vertical":0.0,"yaw":0.0,"roll":0.0,"pitch":0.0,
		"speed":0.0,"steer":0.0,"odometer":0.0,"spin":0.0,"spring":0.0,"force":0.0,"grade":0.0,
		"charge":1.0,"grounded":true,"remote":false,"cargo":load,"gas":0.0,"turn":0.0,"brake":true,"drive_ttl":0.0,
		"pan":0.0,"angle":0.0,"pan_ttl":0.0,"blocked":"","away":0}


static func position(r: Dictionary) -> Vector2:
	return Vector2(r.x,r.z)


static func aboard(r: Dictionary, seat: int) -> bool:
	return not r.remote and (int(r.away)&seat)==0


static func mass(r: Dictionary) -> float:
	var people := int(aboard(r,1))+int(aboard(r,2))
	return Size.ROVER_KG+SEATED*0.5*people+Assembly.CARGO_KG[r.cargo]


static func sag(r: Dictionary) -> float:
	return (mass(r)*Ground.G)/(4.0*SPRING)


static func decel(r: Dictionary) -> float:
	return minf(BRAKE/mass(r),0.88*Ground.G)


static func braking_distance(r: Dictionary) -> float:
	var a := decel(r)+signf(r.speed)*Ground.G*sin(r.grade)
	return r.speed*r.speed/(2.0*maxf(0.25,a))


static func interrupt(r: Dictionary) -> void:
	if r.is_empty(): return
	r.gas = 0.0
	r.turn = 0.0
	r.brake = true
	r.pan = 0.0
	r.drive_ttl = 0.0
	r.pan_ttl = 0.0


static func command(r: Dictionary, cmd: Dictionary) -> String:
	if cmd.op=="drive_rover":
		if not Assembly.number(cmd.get("gas"),-1,1) or not Assembly.number(cmd.get("turn"),-1,1) or not cmd.get("brake") is bool:
			return "Check throttle, steering and brake."
		r.gas = float(cmd.gas)
		r.turn = float(cmd.turn)
		r.brake = cmd.brake
		r.drive_ttl = TIMEOUT
	elif cmd.op=="pan":
		if not Assembly.number(cmd.get("value"),-1,1): return "Check mast control."
		r.pan = float(cmd.value)
		r.pan_ttl = TIMEOUT
	else:
		return "Unknown rover input."
	return ""


static func axle(r: Dictionary, wheel: Vector2) -> Vector2:
	var nose := Ground.forward(r.yaw)
	return position(r)+nose.orthogonal()*(-wheel.x*Size.TRACK*0.5)-nose*wheel.y*Size.WHEELBASE*0.5


static func contacts(ground: Ground, r: Dictionary) -> Vector4:
	var left := ground.elevation(axle(r,WHEELS[0]))
	var right := ground.elevation(axle(r,WHEELS[1]))
	var aft_l := ground.elevation(axle(r,WHEELS[2]))
	var aft_r := ground.elevation(axle(r,WHEELS[3]))
	var rise := 0.5*((left+right)-(aft_l+aft_r))
	var bank := 0.5*((right+aft_r)-(left+aft_l))
	# Diagonally opposite wheels share the residual articulation.
	return Vector4((left+right+aft_l+aft_r)*0.25,atan(rise/Size.WHEELBASE),atan(bank/Size.TRACK),
		(left+aft_r-right-aft_l)*0.25)


static func settle(r: Dictionary) -> void:
	# All four deploy positions must start in contact, even where the
	# landing field departs slightly from the tangent plane.
	var pose := contacts(Ground.new(),r)
	r.h = pose.x
	r.pitch = pose.y
	r.grade = pose.y
	r.roll = pose.z
	r.spring = sag(r)


static func obstruction(p: Vector2, obstacles: Array) -> String:
	if p.length()>Ground.LIMIT: return "Radio limit"
	if p.length()<4.25: return "Lark"
	for rock: Vector3 in Ground.ROCKS:
		if p.distance_squared_to(Vector2(rock.x,rock.z))<pow(rock.y+1.12,2): return "Boulder"
	for module: Vector3 in obstacles:
		if p.distance_squared_to(Vector2(module.x,module.z))<pow(module.y+1.12,2): return "Station"
	return ""


static func clears_person(p: Vector2, yaw: float, point: Vector2, margin: float=0.0) -> bool:
	var along := Ground.forward(yaw)
	var delta := point-p
	return absf(delta.dot(along))>1.91+margin or absf(delta.dot(along.orthogonal()))>1.51+margin


static func step(ground: Ground, r: Dictionary, obstacles: Array, dt: float, people: Dictionary={}) -> void:
	r.drive_ttl = maxf(0.0,r.drive_ttl-dt)
	r.pan_ttl = maxf(0.0,r.pan_ttl-dt)
	if r.drive_ttl<=0:
		r.gas = 0.0
		r.turn = 0.0
		r.brake = true
	if r.pan_ttl<=0: r.pan = 0.0
	# World-stabilised scanner can stay on target through a turn.
	r.angle = wrapf(r.angle+r.pan*dt*1.63,-PI,PI)
	r.steer = move_toward(r.steer,r.turn*LOCK,1.56*dt)
	var kg := mass(r)
	var g := Ground.G
	var prev_speed: float = r.speed
	var here := contacts(ground,r)
	r.grade = here.y
	var normal := g*cos(here.y)*cos(here.z)
	var old_yaw: float = r.yaw
	if r.grounded:
		var drive: float = 4.0*TORQUE*r.gas/Size.TYRE
		var max_v := (MAX_SPEED if r.gas>=0.0 else 4.2)*lerpf(0.35,1.0,smoothstep(0,0.12,r.charge))
		if r.speed*r.gas>0: drive *= 1.0-smoothstep(0.77*max_v,max_v,absf(r.speed))
		if r.brake: drive = 0.0
		var accel := clampf(drive/kg,-0.79*normal,0.79*normal)-g*sin(here.y)
		r.speed += accel*dt
		var drag := 0.045*normal
		if r.brake:
			drag = decel(r)
		elif absf(r.gas)<0.001:
			drag += 0.31
		r.speed = move_toward(r.speed,0.0,drag*dt)
		r.speed = clampf(r.speed,-maxf(4.5,max_v),MAX_SPEED+0.9)
		# Lateral tyre grip sets a lower bound on turning radius at speed.
		var curvature := tan(r.steer)/Size.WHEELBASE
		var bound := 0.92*normal/maxf(0.1,r.speed*r.speed)
		r.yaw = wrapf(r.yaw+r.speed*clampf(curvature,-bound,bound)*dt,-PI,PI)
		# Motor work in joules. A reserve circuit provides a crawl home.
		var work := absf(drive*r.speed)+absf(drive)*0.11
		r.charge = clampf(r.charge+(75.0-work)*dt/2400000.0,0.0,1.0)
	r.force = lerpf(r.force,(r.speed-prev_speed)/dt,1.0-exp(-8.0*dt))
	# Integrate the speed across the step so a constant brake agrees with
	# the v²/(2a) prediction even when a loaded rover needs a longer run.
	var ds: float = 0.5*(prev_speed+r.speed)*dt
	var next := position(r)+Ground.forward(r.yaw)*ds*cos(here.y)
	r.blocked = obstruction(next,obstacles)
	for walker: Dictionary in people.values():
		if not clears_person(next,r.yaw,Vector2(walker.x,walker.z)):
			r.blocked = "Astronaut"
			r.yaw = old_yaw
			break
	if r.blocked=="":
		r.x = next.x
		r.z = next.y
		r.odometer += absf(ds)
		r.spin = wrapf(r.spin+ds/Size.TYRE,-PI,PI)
	else:
		r.speed = 0.0
		r.force = 0.0
	var floor_pose := contacts(ground,r)
	# Follow the changing grade until gravity cannot keep up with a crest.
	# In free fall every load has the same acceleration.
	var y: float = r.h+r.vertical*dt-0.5*g*dt*dt
	r.vertical -= g*dt
	var compression := 0.0
	if y<=floor_pose.x+0.00015:
		var vertical: float = (floor_pose.x-here.x)/dt
		compression = clampf((vertical-r.vertical)*0.038,0,0.079)
		r.vertical = vertical
		r.h = floor_pose.x
		r.grounded = true
	else:
		r.h = y
		r.grounded = false
	var response := 1.0-exp(-14.0*dt)
	var target_sag := sag(r)+compression if r.grounded else 0.0
	r.spring = lerpf(r.spring,target_sag,response)
	r.roll = lerpf(r.roll,floor_pose.z+0.018*r.steer*r.speed,response)
	r.pitch = lerpf(r.pitch,floor_pose.y+0.011*r.force,response)
