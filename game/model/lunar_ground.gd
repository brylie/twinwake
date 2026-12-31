# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Shared terrain for the renderer, tyres and station feet. Coordinates are
## metres east (+X) and south (+Z) of Lark. Zero heading points north.
const Atlas := preload("res://game/model/lunar_atlas.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Size := preload("res://game/model/dimensions.gd")
const G := Orbit.LUNAR_MU/(Orbit.LUNAR_R*Orbit.LUNAR_R)
const NEAR_RIM := Vector4(0.42,-21.0,5.6,0.42)
const HOME := Vector2(0,-6)
const RADIO_RANGE := 97.0
# Sanity bound for deserialised coordinates, never a movement constraint.
const MAX_COORDINATE := 1000000.0
const CORNER_CACHE := 16384
# Previous saves refer to the original range by index. Keep it intact
# for crews who have already built there and for developer fixtures.
const SITES := [
	{"name":"Sunrise Shelf","ore":72,"rock":"Amber breccia","at":Vector2(0,-38),"sun":93,"ice":18,"height":2.4,"tilt":26.0,"depth":1.68,
		"note":"Long days power lamps. Bring extra water."},
	{"name":"Frost Hollow","ore":42,"rock":"Frosted glass","at":Vector2(-43,-54),"sun":54,"ice":91,"height":-1.6,"tilt":63.0,"depth":0.65,
		"note":"Ice is plentiful. Charge batteries before a crop."},
	{"name":"Copper Ridge","ore":65,"rock":"Iron basalt","at":Vector2(43,-55),"sun":74,"ice":57,"height":1.0,"tilt":44.0,"depth":1.11,
		"note":"A steady mix of light and buried ice."}
]
# Surveyed hazards near the landing site. The same boulders appear on
# the field chart, in the terrain mesh and in collision checks.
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
const BEACON := PROBE+Vector2(0,0.74)
const BEACON_RADIUS := 0.38
const PAD_ROCK := Vector2(-6.0,-6.5)
const OUTCROP_RADIUS := 0.91
const OUTCROP_HEIGHT := 0.22
var relief := FastNoiseLite.new()
var highlands := FastNoiseLite.new()
var craters := PackedVector4Array()
var corners := {}


# Only cache immutable derived geography. Two sessions in the same process
# may be exploring different worlds. Neither writes to the other's field.
static var fields := {}
var context := {}
var stations := SITES
var boulders := ROCKS
var landform := 1.0
var tint := 0.0
var grade := Vector2.ZERO


static func generate(region: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = Atlas.code(region)
	var latitude := rad_to_deg(asin(absi(Atlas.sector(region.point).z)/240.0))
	var polar := smoothstep(44.0,90.0,latitude)
	var shelter := rng.randf_range(-10,10)
	var metallic := rng.randf_range(-19,19)
	var origin := rng.randf_range(-0.3,0.3)
	var profiles := [0,1,2]
	for n in [2,1]:
		var j := rng.randi_range(0,n)
		var temp: int = profiles[j]
		profiles[j] = profiles[n]
		profiles[n] = temp
	var sites := []
	for i in 3:
		# Three traversable benches fan out from the lander. Their order,
		# separation, aspect and composition vary from landing to landing.
		var a: float = origin+[0.0,-1.0,1.0][i]+rng.randf_range(-0.09,0.09)
		var d := rng.randf_range(42.0,59.0) if i==0 else rng.randf_range(56.0,81.0)
		var profile: int = profiles[i]
		var sun := clampi(roundi([88.0,58.0,75.0][profile]-polar*13+shelter+rng.randf_range(-7,7)),38,97)
		var ice := clampi(roundi([22.0,78.0,47.0][profile]+polar*15-shelter+rng.randf_range(-11,11)),9,98)
		var ore := clampi(roundi([49.0,37.0,81.0][profile]+metallic+rng.randf_range(-13,13)),14,96)
		var kind: String = Atlas.ROCK[rng.randi_range(0,Atlas.ROCK.size()-1)] if ore<76 else "Ilmenite"
		var note := "Metal-rich soil shortens the collection run." if ore>70 else "Plan for longer runs to collect enough concentrate."
		if sun<=60: note = "Low light slows the press. Pack spare cells."
		elif ice<35: note = "Shallow ice is scarce. Bring extra water."
		sites.append({"at":(forward(a)*d).round(),"sun":sun,"ice":ice,"ore":ore,"rock":kind,
			"height":rng.randf_range(-2.2,2.4),"tilt":roundf(clampf(88.0-sun*0.69+polar*12,12,79)),
			"depth":snappedf(1.95-ice*0.015,0.01),"note":note})
	var rocks := []
	for n in 64:
		if rocks.size()>=17: break
		var p := forward(rng.randf_range(-PI,PI))*rng.randf_range(15.0,105.0)
		var clear := true
		for station: Dictionary in sites:
			if p.distance_to(station.at)<22.0: clear = false
			if Geometry2D.get_closest_point_to_segment(p,HOME,station.at+Vector2(0,17)).distance_to(p)<7.0: clear = false
			# Keep both the direct haul lanes and inter-site traverses open.
			for other in [HOME,sites[0].at,sites[1].at,sites[2].at]:
				if other!=station.at and Geometry2D.get_closest_point_to_segment(p,other,station.at).distance_to(p)<7.0: clear = false
		if clear: rocks.append(Vector3(p.x,rng.randf_range(0.74,2.54),p.y))
	return {"sites":sites,"rocks":rocks,"landform":rng.randf_range(0.68,1.21),"tint":metallic*0.004}


static func field(e: Dictionary) -> Dictionary:
	var r: Dictionary = e.region
	var key := Vector3i(r.seed,r.point.lat,r.point.lon)
	if not key in fields:
		if fields.size()>=16: fields.erase(fields.keys().front())
		fields[key] = generate(r)
	return fields[key]


static func sites_for(e: Dictionary) -> Array:
	return field(e).sites if "region" in e else SITES


static func rocks_for(e: Dictionary) -> Array:
	return field(e).rocks if "region" in e else ROCKS


static func site(index: int, e: Dictionary) -> Dictionary:
	return sites_for(e)[index]


static func title(index: int, e: Dictionary) -> String:
	if index<0: return "Lark"
	if not Atlas.charted(e,index): return "Signal "+str(index+1)
	return Atlas.name_for(e.region,index) if "region" in e else SITES[index].name


func _init(region: Dictionary={}) -> void:
	var rng := RandomNumberGenerator.new()
	var generated := not region.is_empty()
	if generated:
		context = {"region":region}
		var details := field(context)
		stations = details.sites
		boulders = details.rocks
		landform = details.landform
		tint = details.tint
		grade = Atlas.gradient(region)
	rng.seed = Atlas.code(region) if generated else 40671
	relief.seed = rng.randi_range(1,2147483646) if generated else 867
	relief.frequency = 1.0
	relief.fractal_octaves = 4
	highlands.seed = rng.randi_range(1,2147483646) if generated else 7117
	highlands.noise_type = FastNoiseLite.TYPE_PERLIN
	highlands.fractal_type = FastNoiseLite.FRACTAL_NONE
	highlands.frequency = 0.004
	if not generated: craters.append(NEAR_RIM)
	var orientation := rng.randf_range(-PI,PI) if generated else 0.0
	for i in range(32):
		var a := i*2.39+orientation
		var distance := pow(1.158,i)*5.6
		var radius := distance*rng.randf_range(0.13,0.42)
		craters.append(Vector4(sin(a)*distance,cos(a)*distance,radius,rng.randf_range(0.22,0.47)))


func uplands(here: Vector2, variation: float) -> Vector2:
	# A broad, driveable rise under each field of smaller eroded craters.
	# Cell centres are jittered, with room for a rim before every seam.
	var cell := (here/96.0).floor()
	var v := relief.get_noise_2d(cell.x+0.31,cell.y+0.67)
	var u := relief.get_noise_2d(cell.x-3.49,cell.y+7.13)
	var centre := (cell+Vector2(0.5+0.17*u,0.5+0.17*v))*96.0
	var radius := clampf(15.0+14.0*(u-v),5.0,22.0)
	var d := here.distance_to(centre)/radius+0.055*variation
	var rim := 1.0-smoothstep(0.0,0.43,absf(d-1.0))
	var hollow := 1.0-smoothstep(0.16,1.0,d)
	var massif := highlands.get_noise_2dv(here*0.8)
	var spine := highlands.get_noise_2d(here.y*1.72+301,here.x*1.72-112)
	var ridge := maxf(0.0,0.54-absf(spine+0.07*variation))
	var height := massif*28.0+ridge*ridge*8.6+highlands.get_noise_2dv(here*3.1)*1.24
	var basalt := smoothstep(-0.49,0.39,massif+0.55*ridge)
	return Vector2(height+radius*(0.024*rim-0.074*hollow),0.13*rim-0.09*hollow+0.20*basalt-0.11)


func sample_at(x: float, z: float) -> Vector2:
	var here := Vector2(x,z)
	var r := here.length()
	var broad := relief.get_noise_2d(x*0.024,z*0.024)
	# Pre-atlas saves could travel as far as the radio perimeter. Preserve
	# all their tyre and mesh samples, including the surrounding corners.
	# Beyond that area, ease into the new, driveable highlands.
	var legacy := 1.0-smoothstep(RADIO_RANGE+3.0,RADIO_RANGE+45.0,r) if context.is_empty() else 0.0
	var ridges := smoothstep(78.0,185.0,r)
	var old_ridges := smoothstep(77.0,243.0,r)
	var surface := relief.get_noise_2d(x*0.13,z*0.13)*0.245+relief.get_noise_2d(x*0.48,z*0.48)*0.055
	var material := 0.756+tint+broad*0.19
	var base := smoothstep(1.0,27.0,r)*broad
	var original := surface
	if legacy>0.0:
		var mountain := relief.get_noise_2d(x*0.0067,z*0.0067)
		original += old_ridges*(maxf(0,mountain+0.31)*30.0+broad*7.0)
		original += base*1.71
	if legacy<1.0:
		surface *= 1.0-0.70*ridges
		surface += base*lerpf(1.71,0.36,ridges)
		if ridges>0.0:
			var hills := uplands(here,broad)
			surface += hills.x*ridges*landform
			material += hills.y*ridges*(1.0-legacy)
	surface = lerpf(surface,original,legacy)
	for c: Vector4 in craters:
		var dx := (x-c.x)/c.z
		var dz := (z-c.y)/c.z
		var squared := dx*dx+dz*dz
		if squared>2.65: continue
		var p := sqrt(squared)+0.085*broad
		var rim := 1.0-smoothstep(0.0,0.37,absf(p-1.0))
		var inside := 1.0-smoothstep(0.33,1.0,p)
		var shallow := minf(2.7,c.z*0.27)
		var strength := lerpf(shallow,minf(4.0,c.z*0.085),ridges)
		if legacy>0.0:
			var old_strength := c.z*c.w if c==NEAR_RIM else lerpf(shallow,c.z*c.w,old_ridges)
			strength = lerpf(strength,old_strength,legacy)
		surface += (0.32*rim-0.64*inside)*strength
		material += rim*0.136-inside*0.14
	# Use a local vertical for the expedition. Distant curvature is drawn
	# around each viewer, avoiding a permanent downhill grade from Lark.
	surface = lerpf(grade.dot(here),surface-minf(1.0,r*r/(2.0*Orbit.LUNAR_R)),smoothstep(5.25,10.25,r))
	for site: Dictionary in stations:
		var blend := 1.0-smoothstep(14.5,30.0,here.distance_to(site.at))
		surface = lerpf(surface,site.height,blend)
		material += (site.ice-45.0)*blend*0.002
		if not context.is_empty(): material -= (site.ore-50.0)*blend*0.0018
	return Vector2(surface,clampf(material,0.42,1.0))


func resources(p: Vector2) -> Vector2:
	# Blend the three survey readings by distance. Each measurement holds
	# at its own beacon and changes gradually along a traverse. X = the
	# mineral index, Y = available light, both in percent.
	if context.is_empty(): return Vector2(50,75)
	var weights := 0.0
	var total := Vector2.ZERO
	for station: Dictionary in stations:
		var d := p.distance_squared_to(station.at)
		if d<0.0001: return Vector2(station.ore,station.sun)
		var w := 1.0/d
		weights += w
		total += Vector2(station.ore,station.sun)*w
	return total/weights


func concentrate(p: Vector2) -> float:
	if context.is_empty(): return 1.0
	var yield_ratio := 0.6+0.008*resources(p).x
	return clampf(yield_ratio+0.18*relief.get_noise_2dv(p*0.055),0.60,1.43)


func corner(p: Vector2i) -> float:
	if not corners.has(p):
		if corners.size()>=CORNER_CACHE: corners.clear()
		corners[p] = sample_at(p.x,p.y).x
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


static func outcrop(index: int, e: Dictionary={}) -> Vector2:
	return site_at(index,e)+PROBE if index<SITES.size() else PAD_ROCK


func tyre_height(p: Vector2) -> float:
	# A tyre can roll over the exposed strata. The footprint blends the
	# edge of each low crown into the soil over a tyre's half-width.
	var floor_y := elevation(p)
	var reach := OUTCROP_RADIUS+Size.TYRE_WIDTH*0.5
	for i in SITES.size()+1:
		var d2 := p.distance_squared_to(stations[i].at+PROBE if i<stations.size() else PAD_ROCK)
		if d2<reach*reach:
			return floor_y+OUTCROP_HEIGHT*(1.0-smoothstep(0.0,reach,sqrt(d2)))
	return floor_y


static func bearing(v: Vector2) -> float:
	return atan2(v.x,-v.y)


static func forward(heading: float) -> Vector2:
	return Vector2(sin(heading),-cos(heading))


static func site_at(index: int, e: Dictionary={}) -> Vector2:
	return sites_for(e)[index].at if index>=0 and index<SITES.size() else HOME
