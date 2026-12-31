# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Only visits and measurements belong in the log. Everything else can
## be regenerated from a host's world seed and a body-fixed coordinate.
const Course := preload("res://game/model/landing_course.gd")
const Assembly := Course.Assembly
const MAX_SEED := 2147483646
const WIRE_WINDOW := 96
const PREFIX := ["Al","Ar","Bel","Cas","Cor","Da","El","Fen","Hal","Iri","Kel","Lin","Mar","Na","Niv","Oro","Pel","Ren","Sa","Tal","Ula","Val","Wen","Yar"]
const STEM := ["an","ar","er","ia","ion","is","on","or","os","une","us","ei","era","ara","en","eth","al","ir","ea","io","a","isle"]
const BASIN := ["Basin","Reach","Sea","Plain","Valley","Rise","Range","Crater","Highlands","Mare","Fields","Heights"]
const TERRACE := ["Ridge","Hollow","Shelf","Spur","Bench","Rim","Drift","Saddle","Ledge","Knoll","Gully","Bluff"]
const ROCK := ["Basalt","Anorthosite","Breccia","Ilmenite","Olivine","Pyroxene"]


static func fresh() -> Dictionary:
	return {"seed":randi_range(1,MAX_SEED),"places":[]}


static func region(seed_value: int, point: Dictionary) -> Dictionary:
	return {"seed":seed_value,"point":point.duplicate()}


static func same_field(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty(): return a.is_empty() and b.is_empty()
	return a.seed==b.seed and sector(a.point)==sector(b.point)


static func sector(point: Dictionary) -> Vector3i:
	# A landing fix is precise to a fraction of a metre, but two adjacent
	# sets of footprints belong to the same landscape. Group fixes on the
	# sphere (~58 m) so the poles and date line have no special seam.
	var p := Course.direction(point)
	return Vector3i(roundi(240*p.x),roundi(240*p.y),roundi(240*p.z))


static func valid_region(r: Variant) -> bool:
	return r is Dictionary and r.size()==2 and Assembly.whole(r.get("seed"),1,MAX_SEED) and Course.valid(r.get("point"))


static func valid(chart: Variant, wire: bool=false) -> bool:
	if not chart is Dictionary or not Assembly.whole(chart.get("seed"),1,MAX_SEED) or not chart.get("places") is Array: return false
	if chart.places.size()>(WIRE_WINDOW if wire else 10000): return false
	var seen := {}
	for entry: Variant in chart.places:
		if not entry is Dictionary or entry.size()!=2 or not Course.valid(entry.get("point")) or not Assembly.whole(entry.get("mask"),0,7): return false
		var cell := sector(entry.point)
		if cell in seen: return false
		seen[cell] = true
	return true


static func snapshot(chart: Dictionary) -> Dictionary:
	if chart.places.size()<=WIRE_WINDOW: return chart
	# Bound the repeated flight snapshot. The full log remains in the save.
	return {"seed":chart.seed,"places":chart.places.slice(-WIRE_WINDOW)}


static func entry_at(chart: Dictionary, point: Dictionary) -> Dictionary:
	if point.is_empty(): return {}
	var cell := sector(point)
	for i in range(chart.places.size()-1,-1,-1):
		if sector(chart.places[i].point)==cell: return chart.places[i]
	return {}


static func visit(chart: Dictionary, point: Dictionary, samples: Array) -> bool:
	var mask := 0
	for i: int in samples: mask |= 1<<i
	var entry := entry_at(chart,point)
	if not entry.is_empty():
		# Revisits belong in the recent window even if the observations
		# have not changed. Retain the original pin and cumulative assays.
		var recent: bool = is_same(chart.places.back(),entry)
		if recent and (int(entry.mask)|mask)==int(entry.mask): return false
		entry.mask = int(entry.mask)|mask
		if not recent:
			chart.places.erase(entry)
			chart.places.append(entry)
		return true
	if chart.places.size()>=10000: chart.places.pop_front()
	chart.places.append({"point":point.duplicate(),"mask":mask})
	return true


static func code(r: Dictionary) -> int:
	# Positive integer arithmetic is portable across Godot and JSON loads.
	var v := int(r.seed)
	var cell := sector(r.point)
	for n: int in [cell.x+240,cell.y+240,cell.z+240]:
		v = ((v^n)*1664525+1013904223)&0x7fffffff
		v ^= v>>13
	return maxi(1,v)


static func slope(r: Dictionary) -> float:
	# At all sites the feet can settle. A higher slope needs a slower
	# powered approach, which also leaves less propellant for the climb.
	return 8.0*float((code(r)>>9)&1023)/1023.0


static func gradient(r: Dictionary) -> Vector2:
	var aspect := (code(r)&511)*TAU/512.0
	return Vector2.from_angle(aspect)*tan(deg_to_rad(slope(r)))


static func name_for(r: Dictionary, site: int=-1) -> String:
	# Call only after contact or assay. Coordinate-based naming is
	# independent of the order the two players reach the outcrops.
	var n := code(r)
	var first: String = PREFIX[(n+site*7+PREFIX.size())%PREFIX.size()]
	var stem: String = STEM[((n>>8)+site*3+STEM.size())%STEM.size()]
	var terms := BASIN if site<0 else TERRACE
	return first+stem+" "+terms[((n>>16)+site*5+terms.size())%terms.size()]


static func surface(s: Dictionary) -> Dictionary:
	var nav: Dictionary = s.get("oru",{})
	if not "seed" in nav: return {}
	var point: Dictionary = nav.get("landed",nav.target)
	if point.is_empty(): point = Course.at(s)
	return region(nav.seed,point)


static func charted(e: Dictionary, i: int) -> bool:
	if i<0: return true
	return i in e.get("samples",[]) or i==e.get("site",-1) or i==e.get("chosen",-1) or (int(e.get("mapped",0))&(1<<i))!=0


static func valid_nav(s: Dictionary) -> bool:
	if not "oru" in s: return true
	var nav: Variant = s.oru
	if not nav is Dictionary or not nav.get("target") is Dictionary: return false
	for key: Variant in nav:
		if key not in ["target","seed","landed"]: return false
	if not nav.target.is_empty() and not Course.valid(nav.target): return false
	if "seed" in nav and not Assembly.whole(nav.seed,1,MAX_SEED): return false
	if not s.get("ops") is Dictionary or not s.ops.get("kits") is Array or "lander" not in s.ops.kits: return false
	if not s.get("lander") is Dictionary: return false
	var phase: String = s.lander.get("phase","") if s.lander.get("phase","") is String else ""
	if "landed" in nav:
		if not Course.valid(nav.landed) or not "seed" in nav or not s.ops.get("lander_gone",false): return false
		if phase in Course.OUTBOUND+["descent"]: return false
		if not nav.target.is_empty() and not Course.same(nav.landed,nav.target): return false
	elif "seed" in nav and phase!="" and phase not in Course.OUTBOUND+["descent"]:
		return false
	return true
