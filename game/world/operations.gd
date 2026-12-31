# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Visitors and separated modules share the pilot's near-field frame.
## Subtract double-precision coordinates before converting to Vector3.
const Asset := preload("res://game/world/orbiting_asset.gd")
const Waystation := preload("res://game/world/waystation.gd")
const Lark := preload("res://game/world/lunar_module.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Lander := preload("res://game/model/lander.gd")
const Rendezvous := preload("res://game/model/rendezvous.gd")
const Payload := preload("res://game/model/payload.gd")
const Rig := preload("res://game/world/rig.gd")
const Terrain := preload("res://game/world/moon_surface.gd")
const Trail := preload("res://game/world/trail.gd")
const Tracks := preload("res://game/world/wheel_tracks.gd")
const Expedition := preload("res://game/model/expedition.gd")
const Camp := preload("res://game/world/research_site.gd")
const SurfaceSuit := preload("res://game/world/surface_suit.gd")
var ground_crew := {}
var camp: Camp
var rover: Trail
var tracks: Tracks
const RANGE := 1800.0
var platform: Asset
var hub: Waystation
var station: Asset
var visitor: Asset
var satellite: Asset
var module: Lark
var site: Terrain
var local := Basis.IDENTITY
var gap := Vector3.ZERO
var sat_offset := Vector3.ZERO


func relative(s: Dictionary, other: Dictionary) -> Vector3:
	return local*Vector3(other.x-s.x,other.y-s.y,other.z-s.z)


func spawn(kind: String) -> Asset:
	var asset := Asset.new()
	add_child(asset)
	asset.build(kind)
	return asset


func update_ship(s: Dictionary, craft: Rig, frame: Basis, seconds: float, pilot: int, seat: String="") -> void:
	local = frame.transposed()
	craft.position = Vector3.ZERO
	craft.visible = true
	if module: module.visible = false
	if site: site.visible = false
	if station: station.visible = false
	if visitor: visitor.visible = false
	if satellite: satellite.visible = false
	if platform: platform.visible = false
	if hub: hub.visible = false
	gap = Vector3.ZERO
	sat_offset = Vector3.ZERO
	if not s.lander.is_empty():
		lunar(s,craft,seconds,pilot,seat)
		return
	var o: Dictionary = s.ops
	if s.body==Orbit.MOON and not o.get("spent",{}).is_empty():
		var epoch := Orbit.after(o.spent,s.time-o.spent.time)
		var offset := relative(s,epoch)
		if offset.length()<RANGE:
			show_lark(s,craft)
			var track := (local*Vector3(epoch.vx,epoch.vy,epoch.vz)).normalized()
			var z := track.cross(Vector3.UP).normalized()
			module.transform = Transform3D(Basis(track.cross(z),track,z),offset)
			module.coast()
	if not o.deployed.is_empty() and o.deployed.body==s.body:
		release(s,craft,o)
	if s.body!=Orbit.HOME:
		var epoch: Dictionary = s.get("expedition",{}).get("platform",{})
		if not epoch.is_empty() and o.deployed.get("body")!=Orbit.MOON:
			var offset := relative(s,Orbit.after(epoch,s.time-epoch.time))
			if offset.length()<RANGE:
				if "trip" in s.expedition or s.expedition.get("stock",{}).get("depot",false):
					if not hub:
						hub = Waystation.new()
						add_child(hub)
						hub.construct()
					var a := Rendezvous.Lunar.point(s,s.time,0,0,0,0,-Rendezvous.PORT_SIDE)
					var radial := (local*Rendezvous.Lunar.position(a)).normalized()
					var normal := radial.cross(local*Rendezvous.Lunar.velocity(a)).normalized()
					var axis := Basis(-radial,normal.cross(radial),-normal)
					hub.transform = Transform3D(axis,relative(s,a))
					hub.visible = true
					if o.target=="waystation":
						gap = hub.position
						if o.state!="" and not Rendezvous.Attitude.turning(s): craft.basis = axis
					hub.present(s,craft.lander)
					return
				if not platform: platform = spawn("platform")
				platform.position = offset
				platform.extend(1.0)
				platform.visible = true
		return
	var harbor := relative(s,Rendezvous.harbor_port(s.time))
	if harbor.length()<RANGE:
		if not station: station = spawn("harbor")
		station.visible = true
		station.transform = Transform3D(Basis(Vector3.BACK,-PI/2),harbor)
		station.collar.update(s)
		if craft.equipment and craft.equipment.rail:
			craft.equipment.align_rail(station.global_transform)
		if o.target=="harbor": gap = harbor
	if o.target=="kite":
		gap = relative(s,Rendezvous.target("kite",s.time))
		if gap.length()<RANGE and o.state!="grappled" and o.operation not in ["grapple","release_sat"]:
			if not visitor: visitor = spawn("relay")
			visitor.visible = true
			visitor.transform = Transform3D(Basis(Vector3.BACK,-PI/2)*Basis(Vector3.UP,PI),gap)
			visitor.extend(smoothstep(1.0,6.0,o.gap))
			visitor.cable(s.work,s.panel=="fixed" and s.work.kind=="kite")
			visitor.status_lamp.visible = true
			visitor.status_lamp.material_override = visitor.material(Asset.MINT if s.panel=="fixed" else Asset.HONEY,true)


func release(s: Dictionary, craft: Rig, o: Dictionary) -> void:
	sat_offset = relative(s,Payload.satellite(s))
	if sat_offset.length()>RANGE: return
	if not satellite or satellite.type!=o.cargo:
		if satellite: satellite.free()
		satellite = spawn(o.cargo)
	var age: float = maxf(s.time-o.deployed.time,0.0)
	var cradle := craft.equipment.stored if craft.equipment else Vector3.FORWARD*1.3
	var point := craft.basis*(cradle+Vector3.FORWARD*age*0.64)
	var drift := smoothstep(0.0,3.8,age)
	satellite.position = point.lerp(sat_offset,drift)
	var motion := local*Vector3(s.vx,s.vy,s.vz)
	var normal := motion.cross(Vector3.UP).normalized()
	var nadir := Basis(Vector3.UP.cross(normal),Vector3.UP,normal)
	satellite.basis = (craft.basis*Basis(Vector3.UP,PI)).slerp(nadir*Basis(Vector3.UP,PI),drift)
	satellite.visible = true
	satellite.extend(smoothstep(0.75,3.9,age))


func show_lark(s: Dictionary, craft: Rig) -> void:
	if not module:
		module = Lark.new()
		add_child(module)
		module.port_glass = craft.port_glass
		module.build(s.ops.freight,s.ops.get("manifest",{}))
	module.visible = true


func lunar(s: Dictionary, craft: Rig, seconds: float, pilot: int, seat: String) -> void:
	show_lark(s,craft)
	module.position = Vector3.ZERO
	module.basis = craft.basis
	var jets: Dictionary = s.lander.get("release",{}).get("jets",{})
	var force := Vector3.ZERO
	if not jets.is_empty():
		force = module.basis.transposed()*local*Vector3(jets.x,jets.y,jets.z)
	module.motion(s,seconds,force)
	var e: Dictionary = s.get("expedition",{})
	var altitude := maxf(0,Orbit.distance(s)-Orbit.LUNAR_R)
	# At this point the direct descent has cancelled transverse drift.
	# Preload the same surface the feet and wheels will sample at contact.
	if altitude<1200.0 or not "seed" in s.get("oru",{}):
		var region := Lander.Atlas.surface(s)
		if region.is_empty(): region = e.get("region",{})
		# A direct descent can cross a field boundary after preloading.
		# All surface props are children of the terrain they were built for.
		if site and not Lander.Atlas.same_field(site.ground.context.get("region",{}),region):
			site.queue_free()
			site = null
			camp = null
			rover = null
			tracks = null
			ground_crew.clear()
		if not site:
			site = Terrain.new(region)
			add_child(site)
	var focus := Vector2.ZERO
	if Expedition.active(s) and not e.rover.is_empty():
		focus = Expedition.Rover.position(e.rover)
		if seat in e.walkers and e.phase!="commission":
			focus = Expedition.Walk.position(e.walkers[seat])
	if site: site.update(s,local,altitude,focus)
	if site and altitude<14.0:
		# Ease the legs onto the plane sampled by the tyres and suit boots.
		# Lift the pivot so all four feet, rather than one pair, touch.
		var grade := site.ground.grade*(1.0-smoothstep(0.0,14.0,altitude))
		var up := Vector3(-grade.x,1.0,-grade.y).normalized()
		module.basis = Basis(Quaternion(Vector3.UP,up))*module.basis
		module.position.y = Lark.FEET*(1.0/up.y-1.0)
	if site and site.visible and not e.is_empty() and (s.lander.phase!="descent" or "region" in e and e.job!="scout"):
		if not camp:
			camp = Camp.new()
			site.add_child(camp)
			camp.build(site.ground,site.basalt,site.stone())
		camp.update(e,s.time)
		var aboard := Expedition.active(s)
		if not e.rover.is_empty() or not Expedition.scouting(e):
			if not rover:
				rover = Trail.new()
				site.add_child(rover)
				rover.build("empty" if Expedition.scouting(e) else e.cargo,true,e.get("rover_kit",Expedition.Rover.Kit.STOCK))
				tracks = Tracks.new()
				site.add_child(tracks)
			var r: Dictionary = e.rover if not e.rover.is_empty() else Expedition.Rover.initial("empty",e.get("rover_kit",{}))
			var mining: bool = Expedition.Soil.equipped(e) or ("rover_kit" in e and r.cargo=="empty")
			rover.update(site.ground,r,aboard,e.working>=0,pilot,mining,s.time)
			if camp.press and camp.press.visible and rover.collector:
				camp.press.transfer(rover.collector.outlet,r)
			var receiving := Vector3.ZERO
			if Expedition.Soil.equipped(e) and r.hopper>0 and not r.scoop:
				var centre := Expedition.Ground.site_at(e.site,e)
				receiving = Vector3(centre.x,centre.y,Expedition.Soil.DROP)
			site.terrain.set_shader_parameter("receiving",receiving)
			tracks.update(site.ground,r,s.time)
			for id: String in ["1","2"]:
				if not aboard or id not in e.walkers:
					if id in ground_crew:
						ground_crew[id].visible = false
						ground_crew[id].initialized = false
					continue
				if id not in ground_crew:
					var suit := SurfaceSuit.new()
					site.add_child(suit)
					suit.build_surface(id=="1")
					ground_crew[id] = suit
				ground_crew[id].visible = true
				ground_crew[id].update_surface(site.ground,e.walkers[id],e,s.time)
			site.terrain.set_shader_parameter("vehicle",Vector3(r.x,r.z,r.h-site.ground.elevation(Expedition.Rover.position(r))))
	var l: Dictionary = s.lander
	var parked := Lander.orbiter(s,s.time)
	gap = relative(s,parked)
	craft.visible = gap.length()<RANGE
	if not craft.visible: return
	var aim := Lander.tangent(l.get("original",l.normal),parked)
	var prograde := (local*Vector3(aim.x,aim.y,aim.z)).normalized()
	if l.phase=="descent":
		# Each vehicle has its own local horizon. Preserve the inertial
		# docking axis as the two origins part, then let Lark slew.
		var release := Basis(Vector3.UP,l.depart_heading)*Basis(Vector3.BACK,l.depart_pitch-PI*0.5)
		craft.basis = (local*Orbit.horizon(l.parked)*release).orthonormalized()
		if "release" in l:
			module.basis = craft.basis.slerp(module.basis,smoothstep(0.0,1.8,s.time-l.parked.time))
	else:
		# Present the orbiter's forward port to the approaching lander.
		var z := prograde.cross(Vector3.UP).normalized()
		craft.basis = Basis((-prograde).cross(z),-prograde,z)
	craft.position = gap
