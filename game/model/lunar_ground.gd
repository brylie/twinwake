# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Shared terrain for the renderer, tyres and station feet. Coordinates are
## metres east (+X) and south (+Z) of Lark. Zero heading points north.
const Orbit := preload("res://game/model/orbit.gd")
const G := Orbit.LUNAR_MU/(Orbit.LUNAR_R*Orbit.LUNAR_R)
const NEAR_RIM := Vector4(0.42,-21.0,5.6,0.42)
const HOME := Vector2(0,-6)
const LIMIT := 97.0
const SITES := [
	{"name":"Sunrise Shelf","at":Vector2(0,-38),"sun":93,"ice":18,"height":2.4,"tilt":26.0,"depth":1.68,
		"note":"Long days power lamps. Bring extra water."},
	{"name":"Frost Hollow","at":Vector2(-43,-54),"sun":54,"ice":91,"height":-1.6,"tilt":63.0,"depth":0.65,
		"note":"Ice is plentiful. Charge batteries before a crop."},
	{"name":"Copper Ridge","at":Vector2(43,-55),"sun":74,"ice":57,"height":1.0,"tilt":44.0,"depth":1.11,
		"note":"A steady mix of light and buried ice."}
]
# Surface-gravity fields are small enough to use a local tangent plane.
# Outside the driving area the mesh stretches out to the curved horizon.
const ROCKS := [Vector3(-15,1.3,-17),Vector3(24,1.6,-21),Vector3(22,0.9,-39),
	Vector3(-10,1.2,-64), Vector3(-29,2.1,-31),Vector3(-64,2.2,-9),Vector3(55,1.8,8),
	Vector3(13,1.4,22),Vector3(-32,2.1,20),Vector3(-15,2.7,51),Vector3(41,1.7,-77)]
const SUN_BANK := Vector2(-6.0,-2.0)
const HAB := Vector2(5.8,-2.5)
const HAB_ANGLE := -0.657
const STAIRS := HAB+Vector2(sin(HAB_ANGLE),cos(HAB_ANGLE))*3.08
const STORES := Vector2(6.0,3.0)
const FARM := Vector2(3.0,-7.2)
const PROBE := Vector2(0,-4.5)
var relief := FastNoiseLite.new()
var craters := PackedVector4Array()
var corners := {}


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40671
	relief.seed = 867
	relief.frequency = 1.0
	relief.fractal_octaves = 4
	# A small, eroded rim on the drive from Lark to Sunrise Shelf.
	# The same triangles support boots, tyres and all visible terrain.
	craters.append(NEAR_RIM)
	for i in range(32):
		var a := i*2.39
		var distance := pow(1.158,i)*5.6
		var radius := distance*rng.randf_range(0.13,0.42)
		craters.append(Vector4(sin(a)*distance,cos(a)*distance,radius,rng.randf_range(0.22,0.47)))


func sample_at(x: float, z: float) -> Vector2:
	var here := Vector2(x,z)
	var r := here.length()
	var mountain := relief.get_noise_2d(x*0.0067,z*0.0067)
	var broad := relief.get_noise_2d(x*0.024,z*0.024)
	var ridges := smoothstep(77.0,243.0,r)
	var surface := relief.get_noise_2d(x*0.13,z*0.13)*0.245+relief.get_noise_2d(x*0.48,z*0.48)*0.055
	var material := 0.756+broad*0.19
	surface += ridges*(maxf(0,mountain+0.31)*30.0+broad*7.0)
	surface += smoothstep(1.0,27.0,r)*broad*1.71
	for c: Vector4 in craters:
		var dx := (x-c.x)/c.z
		var dz := (z-c.y)/c.z
		var squared := dx*dx+dz*dz
		if squared>2.65: continue
		var p := sqrt(squared)+0.085*broad
		var rim := 1.0-smoothstep(0.0,0.37,absf(p-1.0))
		var inside := 1.0-smoothstep(0.33,1.0,p)
		var strength := c.z*c.w if c==NEAR_RIM else lerpf(minf(2.7,c.z*0.27),c.z*c.w,ridges)
		surface += (0.32*rim-0.64*inside)*strength
		material += rim*0.136-inside*0.14
	surface = (surface-r*r/(2.0*Orbit.LUNAR_R))*smoothstep(5.25,10.25,r)
	for site: Dictionary in SITES:
		var blend := 1.0-smoothstep(14.5,30.0,here.distance_to(site.at))
		surface = lerpf(surface,site.height,blend)
		material += (site.ice-45.0)*blend*0.002
	return Vector2(surface,clampf(material,0.42,1.0))


func corner(p: Vector2i) -> float:
	if not corners.has(p): corners[p] = sample_at(p.x,p.y).x
	return corners[p]


func elevation(p: Vector2) -> float:
	# Barycentric interpolation over the *same diagonal* as MoonSurface.
	var a := Vector2i(p.floor())
	var uv := p-Vector2(a)
	var step := 1
	if uv.x+uv.y>1.0:
		a += Vector2i.ONE
		uv = Vector2.ONE-uv
		step = -1
	var y := corner(a)
	return y+(corner(a+Vector2i(step,0))-y)*uv.x+(corner(a+Vector2i(0,step))-y)*uv.y


func point(p: Vector2, height: float=0.0) -> Vector3:
	return Vector3(p.x,elevation(p)+height,p.y)


static func bearing(v: Vector2) -> float:
	return atan2(v.x,-v.y)


static func forward(heading: float) -> Vector2:
	return Vector2(sin(heading),-cos(heading))


static func site_at(index: int) -> Vector2:
	return SITES[index].at if index>=0 and index<SITES.size() else HOME
