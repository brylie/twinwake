# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Transient, host-tracked free bodies. They never supply forces or fuel to
## the live vehicle. Positions stay in double precision until camera subtraction.
const Vehicle := preload("res://game/model/vehicle.gd")
const Assembly := Vehicle.Assembly
const Orbit := Vehicle.Orbit
const Recovery := Vehicle.Recovery
# Beyond the corners of the flight camera's 2.5 km far plane.
const RANGE := 6000.0
const SPRAY_SECONDS := 3.0
var pieces := {}
var ports: Array
var pair: Dictionary
var offset: float


func _init(design: Dictionary, geometry: Dictionary) -> void:
	ports = geometry.ports
	pair = Assembly.kit(design,"radial")
	offset = geometry.offset


func release(s: Dictionary, stages: Array, pod: bool) -> void:
	var stage: Dictionary = stages[s.stage]
	var kg: float = stage.dry + s.fuel[s.stage]
	var length: float = ports[stage.part_count]
	if stage.kind=="radial":
		var centre: float = (pair.length+1.15+1.08-length)*0.5
		for side in [-1,1]:
			add(s,"left" if side<0 else "right",Vector3(side*offset,centre,0),
				Vector3(side*2.3,-2.1,0),kg*0.5,pair.diameter)
		if not pod: return
	if pod:
		# A short test can end with both side boosters still fitted.
		kg = Vehicle.mass(s,stages) - Recovery.mass(s) - (kg if stage.kind=="radial" else 0.0)
		if "lander" in s.ops.kits and not s.ops.lander_gone:
			var fore := Vehicle.Payload.lander_mass(s.ops,s.ops.get("exchanged",0))
			add(s,"fore",Vector3.UP*(ports[1]+Assembly.Size.POD)*0.5,Vector3(0,3.45,-0.36),fore,3.5)
			kg -= fore
		length = length - ports[2] + Assembly.Size.POD
	var diameter: float = stages[s.stage+1].diameter if stage.kind=="radial" else stage.diameter
	add(s,"service" if pod else "core",Vector3.DOWN*length*0.5,Vector3(0,-2.8,0.24),kg,diameter)


func add(s: Dictionary, kind: String, origin: Vector3, kick: Vector3, kg: float, diameter: float) -> void:
	var frame := Orbit.horizon(s)*Basis(Vector3.UP,s.heading)*Basis(Vector3.BACK,s.pitch-PI*0.5)
	var p := frame*origin
	var v := frame*kick
	var name := str(s.stage)+kind
	pieces[name] = {"kind":kind,"stage":s.stage,"body":s.body,"released":s.time,"at":s.time,
		"x":s.x+p.x,"y":s.y+p.y,"z":s.z+p.z,"vx":s.vx+v.x,"vy":s.vy+v.y,"vz":s.vz+v.z,
		"pitch":s.pitch,"heading":s.heading,"impact":-1.0,
		"area_mass":0.76*PI*diameter*diameter/(4.0*maxf(kg,50.0))}


func advance(s: Dictionary, seconds: float) -> void:
	var stopped: bool = s.impacted or s.recovery.phase=="splash"
	for key: String in pieces.keys():
		var p: Dictionary = pieces[key]
		if p.body!=s.body or s.time<p.released:
			pieces.erase(key)
			continue
		# Each piece follows the host's flight clock through warp. Once
		# the ship stops, its last tick may cover only part of a step.
		var now: float = maxf(s.time,p.at+seconds) if stopped else s.time
		while p.at<now and p.impact<0.0:
			# Vacuum coasts can run at warp. Shorter steps resolve air drag.
			var r := Orbit.distance(p)
			var alt := r - Orbit.radius(p.body)
			var dt := minf(now-p.at,0.1 if alt<Orbit.AIR else 1.0)
			var g := -Orbit.mu(p.body)/(r*r*r)
			var drag := 0.0
			if p.body==Orbit.HOME:
				drag = 0.5*Recovery.density(alt)*Orbit.speed(p)*p.area_mass
			for axis: String in ["x","y","z"]:
				var v: float = p["v"+axis]
				var dv: float = (g*p[axis]-drag*v)*dt/(1.0+0.5*dt*drag)
				p[axis] += (v+0.5*dv)*dt
				p["v"+axis] = v+dv
			p.at += dt
			var height := Orbit.distance(p)-Orbit.radius(p.body)
			if height <= 0.0:
				# Interpolate to the waterline even on a large step.
				var lag := dt*clampf(-height/maxf(0.00001,alt-height),0.0,1.0)
				for axis: String in ["x","y","z"]:
					p[axis] -= lag*p["v"+axis]
				p.impact = p.at-lag
			if Orbit.norm(p.x-s.x,p.y-s.y,p.z-s.z)>RANGE:
				pieces.erase(key)
				break
		p.at = now
		if p.impact>=0 and p.at-p.impact>=SPRAY_SECONDS:
			pieces.erase(key)


static func valid(data: Variant, stages: Array, design: Dictionary, s: Dictionary) -> bool:
	if not data is Dictionary or data.size()>stages.size()+2: return false
	if not s.get("recovery") is Dictionary or not s.get("impacted") is bool: return false
	var latest: float = 1e12 if s.impacted or s.recovery.get("phase")=="splash" else s.time+0.00001
	for key: Variant in data:
		var p: Variant = data[key]
		if not p is Dictionary or not Assembly.whole(p.get("stage"),0,stages.size()-1): return false
		var stage := int(p.stage)
		if p.get("kind") not in ["fore","core","left","right","service"] or key!=str(stage)+p.kind: return false
		if p.kind in ["left","right"] and stages[stage].kind!="radial": return false
		if p.kind=="core" and (stage+1>=stages.size() or stages[stage].kind!="core"): return false
		if p.kind=="fore" and "lander" not in design: return false
		if p.get("body")!=s.body or not Assembly.number(p.get("released"),0,s.time): return false
		if not Assembly.number(p.get("at"),p.released,latest): return false
		if not Assembly.number(p.get("area_mass"),0.0,1.0): return false
		if p.get("impact")!=-1.0:
			if not Assembly.number(p.get("impact"),p.released,p.at) or p.at-p.impact>=SPRAY_SECONDS: return false
		for field: String in ["x","y","z","vx","vy","vz","pitch","heading"]:
			if not Assembly.number(p.get(field),-1e9,1e9): return false
	return true
