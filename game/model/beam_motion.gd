# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Rigid crossbeam in Waystation's dock frame. Coordinates and velocities
## describe its geometric centre. Angular velocity is in station axes.
const Walk := preload("res://game/model/spacewalk.gd")
const Size := Walk.Size
const KG := 84.0 # Part of the existing Power truss pallet.
const CREW := Size.CREW_KG+Size.SUIT_KG+Size.PACK_KG
const SPAN := 3.84
const ARM := 1.48
const PORT := Size.HATCH+Size.LARK_FORE
const RACK := Vector3(0,PORT+0.15,3.04)
const BANK := 0.16
const GOAL := Vector3(0,PORT+4.98,2.06)
const SPEED := 1.65
const RATE := 0.68
const ACCEL := 1.45
const BRAKE := 2.45
const DAMPING := 7.0
const PULL := 0.52
const FRONT := GOAL.z-0.09


static func banked() -> Quaternion:
	return Quaternion(Vector3.BACK,BANK)


static func offset(i: int) -> Vector3:
	return Vector3.RIGHT*(-ARM if i==0 else ARM)


static func target(i: int) -> Vector3:
	return GOAL+offset(i)


static func point(body: Dictionary, i: int) -> Vector3:
	return Walk.position(body)+Walk.attitude(body)*offset(i)


static func velocity(body: Dictionary, i: int) -> Vector3:
	return Walk.velocity(body)+Walk.angular(body).cross(Walk.attitude(body)*offset(i))


static func write(body: Dictionary, p: Vector3, q: Quaternion, v: Vector3=Vector3.ZERO, w: Vector3=Vector3.ZERO) -> void:
	body.x = p.x
	body.y = p.y
	body.z = p.z
	body.vx = v.x
	body.vy = v.y
	body.vz = v.z
	body.wx = w.x
	body.wy = w.y
	body.wz = w.z
	Walk.set_attitude(body,q)


static func consume(control: Dictionary, who: String, dt: float) -> Vector3:
	if who not in control: return Vector3.ZERO
	var input: Dictionary = control[who]
	var thrust: Vector3 = input.axis*minf(1.0,input.ttl/dt)
	input.ttl -= dt
	if input.ttl<=0.0: control.erase(who)
	return thrust


static func thrust(b: Dictionary, eva: Walk, i: int, dt: float) -> Vector3:
	var who := str(i+1)
	var axis := consume(eva.inputs,who,dt)
	if b.phase!="flight": return Vector3.ZERO
	return axis*ACCEL


static func runout(speed: float) -> float:
	# Matched braking uses full jets down to the crossover speed, then
	# decays exponentially. Integrate both parts of the stopping distance.
	var fraction := 2.0*CREW/(KG+2.0*CREW)
	var cutoff := BRAKE/DAMPING
	var v := absf(speed)
	var fast := maxf(v*v-cutoff*cutoff,0.0)/(2.0*BRAKE)
	return (fast+minf(v,cutoff)/DAMPING)/fraction


static func level(q: Quaternion, w: Vector3) -> Vector3:
	# Two pilots can command the rotational jets to null the rack bank.
	# This controller never changes the translation command.
	var error := q.inverse()
	if error.w<0: error = -error
	var wanted := Vector3(error.x,error.y,error.z)*6.8
	return ((wanted.limit_length(0.42)-w)*5.5).limit_length(0.92)


static func spin_step(q: Quaternion, delta: Vector3) -> Quaternion:
	if delta.length_squared()<1e-14: return q
	return (Quaternion(delta.normalized(),delta.length())*q).normalized()


static func fly(b: Dictionary, eva: Walk, paired: bool, dt: float) -> void:
	var body: Dictionary = b.body
	var p := Walk.position(body)
	var q := Walk.attitude(body)
	var w := Walk.angular(body)
	var v := Walk.velocity(body)
	var solo: bool = not paired and b.ends[0].held
	var pilots := 0
	var brakes := 0
	var levels := 0
	var mass := KG
	var centre := Vector3.ZERO
	var force := Vector3.ZERO
	var moment := Vector3.ZERO
	var jets := Vector3.ZERO
	var left := Vector3.ZERO
	for i in 2:
		# In solo, the missing end has a powered tag line with matching
		# ballast. In co-op there is never thrust from an empty glove.
		var remote := i==1 and solo
		if not remote and not b.ends[i].held: continue
		var owner := 0 if remote else i
		var who := str(owner+1)
		var end: Dictionary = b.ends[owner]
		var suit: Dictionary = eva.suits[who]
		var a := left if remote else thrust(b,eva,i,dt)
		if end.brake:
			brakes += 1
			a = -velocity(body,i).limit_length(BRAKE/DAMPING)*DAMPING
		if i==0: left = a
		if end.level: levels += 1
		var r := offset(i)
		centre += r*CREW
		mass += CREW
		pilots += 1
		force += a*CREW
		moment += (q*r).cross(a*CREW)
		if not remote:
			suit.ax = a.x
			suit.ay = a.y
			suit.az = a.z
			jets += Walk.attitude(suit)*consume(eva.torques,who,dt)

	# Treat each astronaut as a point load at the handgrip. If someone
	# releases, the centre of mass shifts. Integrate there, then transform
	# back to the geometric centre for the renderer and both players.
	centre /= mass
	var inertia := KG*SPAN*SPAN/12.0+pilots*CREW*ARM*ARM
	var pivot: int = b.pin
	if pivot>=0:
		# Parallel axis theorem about the first catch. Only forces with
		# leverage about this socket can swing the remaining end.
		inertia += mass*(ARM*ARM-2.0*centre.dot(offset(pivot)))
		centre = offset(pivot)
	else:
		inertia -= mass*centre.length_squared()
	var arm := q*centre
	var alpha := (moment-arm.cross(force))/inertia+jets*0.56
	var trim := Vector3.ZERO
	if pilots==1 and brakes==1 and pivot<0:
		# A lone braked handle would leave the loose end spinning about
		# the astronaut. Fire that suit's attitude jets against the moment.
		trim = (-alpha-w*5.5).limit_length(0.97)
	elif levels==2:
		trim = level(q,w)
	elif brakes==pilots and pilots>0:
		# Handle forces brake swing. Pack couples also arrest axial spin.
		var axis := q*Vector3.RIGHT
		trim = -axis*clampf(6.0*w.dot(axis),-1.5,1.5)
	elif pivot>=0 and pilots==0:
		alpha -= w*3.0
	alpha += trim
	for i in 2:
		if not b.ends[i].held: continue
		var suit: Dictionary = eva.suits[str(i+1)]
		var applied := Walk.attitude(suit).inverse()*(trim+jets*0.56)
		var pulse := applied.limit_length()
		suit.jet_x = pulse.x
		suit.jet_y = pulse.y
		suit.jet_z = pulse.z
	var omega := (w+alpha*dt).limit_length(RATE)
	var turn := spin_step(q,(w+omega)*(dt*0.5))
	var next_arm := turn*centre
	var base := p+arm
	var drift := v+w.cross(arm)
	var next := (drift+force*(dt/mass)).limit_length(SPEED)
	if pivot>=0:
		base = base.move_toward(target(pivot),PULL*dt)
		next = Vector3.ZERO
	else:
		base += (drift+next)*(dt*0.5)
	p = base-next_arm
	v = next-omega.cross(next_arm)

	# Forward bump stops keep the long ends clear of the service frame.
	# A pinned beam cannot translate through a catch to resolve contact.
	var edge := absf((turn*Vector3.RIGHT).z)*SPAN*0.5
	if p.z-edge<FRONT:
		if pivot>=0:
			turn = q
			p = base-arm
			v = Vector3.ZERO
			omega = Vector3.ZERO
		else:
			p.z = FRONT+edge
			v.z = maxf(0.0,v.z)
			if absf((turn*Vector3.RIGHT).z)>absf((q*Vector3.RIGHT).z):
				omega.y = 0.0
	# The equipment line has a limited working envelope around the pallet.
	if pivot<0:
		var safe := p.clamp(Vector3(-3.8,PORT-1.5,FRONT),Vector3(3.8,GOAL.y+2.5,6.8))
		for k in 3:
			if p[k]!=safe[k]: v[k] = 0.0
		p = safe
	write(body,p,turn,v,omega)
