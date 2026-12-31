# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A contact patch at each wheel, one bicycle steering model. The host
## integrates at the flight step. All forces are N, not per-frame impulses.
const Ground := preload("res://game/model/lunar_ground.gd")
const Size := preload("res://game/model/dimensions.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Soil := preload("res://game/model/regolith.gd")
const Kit := Assembly.TrailKit
const MAX_SPEED := 7.6
const BRAKE := 1280.0
const TORQUE := 75.0
const SPRING := 7600.0
const TRAVEL := 0.18
const LOCK := 0.59
const TIMEOUT := 0.31
const CLEARANCE := Size.ROVER_WIDTH*0.5+0.08
const LARK_LIMIT := 4.25
const SKIN := 0.005
const SUIT_SIDE := 1.51
const SUIT_END := 1.91
const SEATED := Size.CREW_PAIR+2.0*Size.PACK_KG
const WHEELS := [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]


static func initial(load: String, kit: Dictionary={}) -> Dictionary:
	var r := {"x":Ground.HOME.x,"z":Ground.HOME.y,"h":0.0,"vertical":0.0,"yaw":0.0,"roll":0.0,"pitch":0.0,
		"speed":0.0,"steer":0.0,"odometer":0.0,"spin":0.0,"spring":0.0,"force":0.0,"grade":0.0,
		"charge":1.0,"grounded":true,"remote":false,"cargo":load,"gas":0.0,"turn":0.0,"brake":true,"drive_ttl":0.0,
		"pan":0.0,"angle":0.0,"pan_ttl":0.0,"blocked":"","away":0,
		"hopper":0.0,"scoop":false,"depth":0.0,"unload":0.0,"stopped_cut":0}
	if not kit.is_empty(): r.rover_kit = kit.duplicate()
	return r


static func position(r: Dictionary) -> Vector2:
	return Vector2(r.x,r.z)


static func aboard(r: Dictionary, seat: int) -> bool:
	return not r.remote and (int(r.away)&seat)==0


static func mass(r: Dictionary) -> float:
	var people := int(aboard(r,1))+int(aboard(r,2))
	return Assembly.freight_kg("scout",r)+SEATED*0.5*people+Assembly.CARGO_KG[r.cargo]+r.hopper


static func sag(r: Dictionary) -> float:
	return (mass(r)*Ground.G)/(4.0*SPRING)


static func decel(r: Dictionary) -> float:
	return minf(BRAKE/mass(r),0.88*Ground.G*Kit.part(r,"wheels").grip)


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
	r.scoop = false
	r.stopped_cut = 0


static func command(r: Dictionary, cmd: Dictionary) -> String:
	if cmd.op=="drive_rover":
		if not Assembly.number(cmd.get("gas"),-1,1) or not Assembly.number(cmd.get("turn"),-1,1) or not cmd.get("brake") is bool:
			return "Check throttle, steering and brake."
		if r.unload>0: return ""
		if r.stopped_cut!=0 and r.stopped_cut*cmd.gas>0: return ""
		r.stopped_cut = 0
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
	var left := ground.tyre_height(axle(r,WHEELS[0]))
	var right := ground.tyre_height(axle(r,WHEELS[1]))
	var aft_l := ground.tyre_height(axle(r,WHEELS[2]))
	var aft_r := ground.tyre_height(axle(r,WHEELS[3]))
	var rise := 0.5*((left+right)-(aft_l+aft_r))
	var bank := 0.5*((right+aft_r)-(left+aft_l))
	# Diagonally opposite wheels share the residual articulation.
	return Vector4((left+right+aft_l+aft_r)*0.25,atan(rise/Size.WHEELBASE),atan(bank/Size.TRACK),
		(left+aft_r-right-aft_l)*0.25)


static func settle(r: Dictionary, e: Dictionary={}) -> void:
	# All four deploy positions must start in contact, even where the
	# landing field departs slightly from the tangent plane.
	var pose := contacts(Ground.new(e.get("region",{})),r)
	r.h = pose.x
	r.pitch = pose.y
	r.grade = pose.y
	r.roll = pose.z
	r.spring = sag(r)


static func obstruction(p: Vector2, obstacles: Array, rocks: Array=Ground.ROCKS) -> String:
	if p.length()<LARK_LIMIT: return "Lark"
	for rock: Vector3 in rocks:
		if p.distance_squared_to(Vector2(rock.x,rock.z))<pow(rock.y+CLEARANCE,2): return "Boulder"
	for module: Vector3 in obstacles:
		if p.distance_squared_to(Vector2(module.x,module.z))<pow(module.y+CLEARANCE,2): return "Station"
	return ""


static func nearer(hit: Dictionary, delta: Vector2, axis: Vector2, radius: float, label: String) -> void:
	# First intersection along the actual direction of travel. Ignore
	# objects behind us so backing out is always possible.
	var along := delta.dot(axis)
	if along<=0.0 or along>hit.gap+radius: return
	var across := delta.cross(axis)
	var chord := radius*radius-across*across
	if chord<=0.0: return
	var gap := maxf(0.0,along-sqrt(chord))
	if gap>=hit.gap: return
	hit.gap = gap
	hit.label = label
	hit.normal = (axis*gap-delta).normalized()
	hit.glance = label=="Boulder" and absf(across)>radius*0.78


static func path(p: Vector2, axis: Vector2, obstacles: Array, people: Dictionary={}, rocks: Array=Ground.ROCKS) -> Dictionary:
	var hit := {"gap":INF,"label":"","glance":false,"normal":Vector2.ZERO}
	nearer(hit,-p,axis,LARK_LIMIT,"Lark")
	for stone: Vector3 in rocks:
		nearer(hit,Vector2(stone.x,stone.z)-p,axis,stone.y+CLEARANCE,"Boulder")
	for piece: Vector3 in obstacles:
		nearer(hit,Vector2(piece.x,piece.z)-p,axis,piece.y+CLEARANCE,"Station")
	for walker: Dictionary in people.values():
		var delta := Vector2(walker.x,walker.z)-p
		var ahead := delta.dot(axis)
		if ahead<=0 or absf(delta.cross(axis))>SUIT_SIDE or ahead-SUIT_END>=hit.gap: continue
		hit.gap = maxf(0.0,ahead-SUIT_END)
		hit.label = "Astronaut"
		hit.glance = false
	return hit


static func limit_speed(r: Dictionary, hit: Dictionary, prev: float, dt: float) -> void:
	if not r.grounded or hit.glance or hit.label=="": return
	# Ease into solid obstacles over the loaded rover's stopping distance.
	# A turn that clears the obstacle releases the brake immediately.
	var a := decel(r)
	var remaining := maxf(0.0,hit.gap-SKIN)
	var cap := maxf(0.0,sqrt(2.0*a*remaining+a*a*dt*dt)-a*dt)
	if absf(r.speed)<=cap: return
	# Turning towards a close obstacle can suddenly shorten the available
	# distance. Spread the extra braking across the remaining approach.
	var required := prev*prev/(2.0*maxf(0.0001,remaining))
	var eased := maxf(0.0,absf(prev)-maxf(a,required)*dt)
	r.speed = signf(r.speed)*minf(absf(r.speed),maxf(cap,eased))


static func clears_person(p: Vector2, yaw: float, point: Vector2, margin: float=0.0) -> bool:
	var along := Ground.forward(yaw)
	var delta := point-p
	return absf(delta.dot(along))>SUIT_END+margin or absf(delta.dot(along.orthogonal()))>SUIT_SIDE+margin


static func step(ground: Ground, r: Dictionary, obstacles: Array, dt: float, people: Dictionary={}) -> void:
	r.drive_ttl = maxf(0.0,r.drive_ttl-dt)
	r.pan_ttl = maxf(0.0,r.pan_ttl-dt)
	if r.drive_ttl<=0:
		r.gas = 0.0
		r.turn = 0.0
		r.brake = true
	if r.pan_ttl<=0: r.pan = 0.0
	r.depth = move_toward(r.depth,1.0 if r.scoop else 0.0,dt/Soil.SLEW)
	# World-stabilised scanner can stay on target through a turn.
	r.angle = wrapf(r.angle+r.pan*dt*1.63,-PI,PI)
	r.steer = move_toward(r.steer,r.turn*LOCK,1.56*dt)
	var kg := mass(r)
	var g := Ground.G
	var prev_speed: float = r.speed
	var here := contacts(ground,r)
	var contact: bool = r.grounded
	if contact: r.grade = here.y
	var normal := g*cos(here.y)*cos(here.z)
	var old_yaw: float = r.yaw
	if r.grounded:
		var motors := Kit.part(r,"drive")
		var wheels := Kit.part(r,"wheels")
		var drive: float = 4.0*motors.torque*r.gas/Size.TYRE
		var max_v: float = (motors.speed if r.gas>=0.0 else 4.2)*lerpf(0.35,1.0,smoothstep(0,0.12,r.charge))
		if r.scoop: max_v = minf(max_v,Soil.CRAWL)
		if r.speed*r.gas>0: drive *= 1.0-smoothstep(0.77*max_v,max_v,absf(r.speed))
		if r.brake: drive = 0.0
		var traction: float = 0.79*normal*wheels.grip
		var accel := clampf(drive/kg,-traction,traction)-g*sin(here.y)
		r.speed += accel*dt
		var drag: float = 0.045*normal*wheels.drag
		if r.brake:
			drag = decel(r)
		elif absf(r.gas)<0.001:
			drag += 0.31
		r.speed = move_toward(r.speed,0.0,drag*dt)
		r.speed = clampf(r.speed,-maxf(4.5,max_v),minf(9.0,motors.speed+0.9))
		# Lateral tyre grip sets a lower bound on turning radius at speed.
		var curvature := tan(r.steer)/Size.WHEELBASE
		var bound: float = 0.92*normal*wheels.grip/maxf(0.1,r.speed*r.speed)
		r.yaw = wrapf(r.yaw+r.speed*clampf(curvature,-bound,bound)*dt,-PI,PI)
		# Motor work in joules. A reserve circuit provides a crawl home.
		var work := absf(drive*r.speed)+absf(drive)*0.11
		if r.scoop: work += (115.0+absf(r.speed)*380.0)*Kit.part(r,"drums").power
		var solar_watts := ground.resources(position(r)).y
		r.charge = clampf(r.charge+(solar_watts-work)*dt/Kit.part(r,"battery").joules,0.0,1.0)
	var p := position(r)
	var direction := signf(prev_speed+r.speed)
	var axis := Ground.forward(r.yaw)*direction
	var hit := path(p,axis,obstacles,people,ground.boulders) if direction!=0.0 else {}
	if not hit.is_empty(): limit_speed(r,hit,prev_speed,dt)
	# Integrate the speed across the step so a constant brake agrees with
	# the v²/(2a) prediction even when a loaded rover needs a longer run.
	var ds: float = 0.5*(prev_speed+r.speed)*dt
	var advance := absf(ds)*cos(r.grade)
	var next := p+axis*advance
	if not hit.is_empty() and hit.glance and hit.gap<=advance:
		# A tyre brushing the flank of a boulder keeps moving along it.
		# Only the part of this step after contact is deflected.
		var tangent := axis.slide(hit.normal)
		next = p+axis*hit.gap+tangent*(advance-hit.gap)+hit.normal*SKIN
		ds = direction*p.distance_to(next)/cos(r.grade)
		r.speed = move_toward(r.speed,0.0,Ground.G*dt)
	r.blocked = obstruction(next,obstacles,ground.boulders)
	if not hit.is_empty() and not hit.glance and hit.gap<=SKIN+0.0001:
		r.blocked = hit.label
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
		r.force = lerpf(r.force,(r.speed-prev_speed)/dt,1.0-exp(-8.0*dt))
	else:
		r.speed = 0.0
		r.force = 0.0
	var floor_pose := contacts(ground,r)
	suspension(r,here,floor_pose,kg,dt)


static func wheel_heights(p: Vector4) -> Vector4:
	# Invert the mean, two slopes and diagonal twist measured by contacts.
	var a := tan(p.y)*Size.WHEELBASE*0.5
	var b := tan(p.z)*Size.TRACK*0.5
	return Vector4(p.x+a-b+p.w,p.x+a+b-p.w,p.x-a-b-p.w,p.x-a+b+p.w)


static func droop(pitch: float, roll: float) -> Vector4:
	# The suspension uprights travel vertically, with the same deck
	# rotation and fixed axle locations as Trail.update.
	var rise := sin(pitch)*Size.WHEELBASE*0.5
	var bank := sin(roll)*cos(pitch)*Size.TRACK*0.5
	return Vector4(rise-bank,rise+bank,-rise-bank,-rise+bank)


static func suspension(r: Dictionary, here: Vector4, ahead: Vector4, kg: float, dt: float) -> void:
	# h is the reference height used by the wheels and camera. Integrate
	# the sprung deck at h - spring. A wheel can push up, never pull down.
	# Without contact the four dampers exert no force or steering torque.
	var height: float = r.h-(r.spring if r.grounded else 0.0)
	var speed: float = r.vertical
	var pitch: float = r.pitch
	var roll: float = r.roll
	var dp: float = r.get("pitch_rate",0.0)
	var dr: float = r.get("roll_rate",0.0)
	var from := wheel_heights(here)
	var to := wheel_heights(ahead)
	var road_rate := (to-from)/dt
	var damping := 1.26*sqrt(0.25*kg*SPRING)
	var count := maxi(1,ceili(120.0*dt-0.00001))
	var h := dt/count
	for j in count:
		var datum := from.lerp(to,float(j)/count)-droop(pitch,roll)
		var total := 0.0
		var nose := 0.0
		var side := 0.0
		for i in 4:
			var travel := datum[i]-height
			if travel<=0.0: continue
			var x: float = WHEELS[i].x*Size.TRACK*0.5
			var z: float = -WHEELS[i].y*Size.WHEELBASE*0.5
			var rate := road_rate[i]-speed-dp*z-dr*x
			var force := maxf(0.0,SPRING*travel+damping*rate)
			total += force
			nose += force*z
			side += force*x
		var accel := total/kg-Ground.G
		height += (speed+0.5*accel*h)*h
		speed += accel*h
		if total>0:
			nose += 0.28*kg*r.force
			side += 0.31*kg*r.steer*r.speed
		dp = clampf(dp+nose*h/(kg*0.89),-1.6,1.6)
		dr = clampf(dr+side*h/(kg*0.76),-1.6,1.6)
		pitch = clampf(pitch+dp*h,-0.75,0.75)
		roll = clampf(roll+dr*h,-0.72,0.72)
		# A hard bump stop supports the deck on the highest corner even
		# when diagonal wheels are extended. Never bury a tyre in a lip.
		var high := from.lerp(to,float(j+1)/count)-droop(pitch,roll)
		var top := high[high.max_axis_index()]-TRAVEL
		if height<top:
			height = top
			speed = maxf(0.0,speed)
	var contact := to-droop(pitch,roll)
	var compression := 0.0
	for i in 4:
		compression += clampf(contact[i]-height,0.0,TRAVEL)*0.25
	r.grounded = compression>0.00001
	r.spring = compression
	r.h = height+compression
	r.vertical = speed
	r.pitch = pitch
	r.roll = roll
	r.pitch_rate = dp
	r.roll_rate = dr
