# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A host-owned program ledger. One research shift represents four days
## for two people. Time only passes on an explicit shift or a supply run.
## A missed launch, closing the game or watching a sunset costs no stock.
const Ground := preload("res://game/model/lunar_ground.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Fieldwork := preload("res://game/model/fieldwork.gd")
const Plan := Fieldwork.Plan
const SURFACE := ["scout","grid","habitat","crew","garden","sustain"]
const JOBS := SURFACE+["platform"]
const FREIGHT := {"scout":"scout","grid":"grid","habitat":"habitat","crew":"mixed","garden":"garden","sustain":"mixed"}
const DAYS := 4
const RESOURCES := ["food","water","air","power"]
const LABELS := {"food":"Food","water":"Water","air":"Oxygen","power":"Battery"}
const UNITS := {"food":"kg","water":"L","air":"kg","power":"kWh"}
const CAPACITY := {"food":84.0,"water":160.0,"air":24.0,"power":100.0}
# Rations, water, oxygen make-up, stored electric energy. Pallet mass
# includes pressure vessels, battery housings and handling fixtures.
const SUPPLIES := {
	"mixed":{"food":20.0,"water":24.0,"air":4.0,"power":9.0},
	"water":{"food":8.0,"water":96.0,"air":3.0,"power":4.0},
	"food":{"food":54.0,"water":9.0,"air":4.0,"power":3.0},
	"cells":{"food":9.0,"water":8.0,"air":1.0,"power":21.0}
}
# Net harvest, water lost to growing and light/pump energy per day.
const CROPS := {
	"idle":{"name":"Rest beds","yield_kg":0.0,"water":0.0,"power":0.0},
	"greens":{"name":"Leaf greens","yield_kg":0.82,"water":0.55,"power":1.45},
	"beans":{"name":"Dwarf beans","yield_kg":1.34,"water":1.08,"power":4.1},
}


static func initial() -> Dictionary:
	return {"revision":0,"site":-1,"samples":[],"platform":{},"grid":false,"habitat":false,"crew":false,
		"garden":false,"crop":"idle","days":0,"runs":0,"metres":0.0,"harvest":0.0,
		"layout":Plan.default_layout(),"cores":[],"sensors":[],
		"stock":{"food":0.0,"water":0.0,"air":0.0,"power":0.0},"last":""}


static func platform_valid(p: Variant) -> bool:
	if not p is Dictionary or p.get("body")!=Orbit.MOON or not Assembly.number(p.get("time"),0,1e12):
		return false
	for k: String in ["x","y","z","vx","vy","vz"]:
		if not Assembly.number(p.get(k),-1e7,1e7): return false
	return Orbit.distance(p)>Orbit.LUNAR_R and Orbit.stable(p)


static func valid_samples(samples: Variant) -> bool:
	if not samples is Array or samples.size()>Ground.SITES.size(): return false
	for i: Variant in samples:
		if not Assembly.whole(i,0,Ground.SITES.size()-1) or samples.count(i)!=1: return false
	return true


static func normalize(o: Dictionary) -> void:
	for k: String in ["days","site","runs","revision"]: o[k] = int(o[k])
	for k: String in ["cores","sensors","samples"]:
		for i in range(o[k].size()): o[k][i] = int(o[k][i])


static func valid(o: Variant, records: Dictionary) -> bool:
	if not o is Dictionary or not Assembly.whole(o.get("site"),-1,Ground.SITES.size()-1): return false
	if Plan.issue(o.get("layout"))!="" or not Fieldwork.valid_science(o): return false
	if not valid_samples(o.get("samples")) or (o.site>=0)!=("scout" in records): return false
	if o.site>=0 and (o.site not in o.samples or o.samples.size()<2): return false
	if o.site<0 and not o.samples.is_empty(): return false
	if not o.get("platform") is Dictionary or o.platform.is_empty()==("platform" in records): return false
	if not o.platform.is_empty() and not platform_valid(o.platform): return false
	for part: String in ["grid","habitat","crew","garden"]:
		if not o.get(part) is bool or o[part]!=(part in records): return false
	for field: String in ["revision","days","runs"]:
		if not Assembly.whole(o.get(field),0,2147483647): return false
	if int(o.days)%DAYS!=0 or (o.runs>0)!=("sustain" in records): return false
	if not o.crew and (o.days or o.runs): return false
	if o.days>DAYS*o.revision or o.runs>o.revision: return false
	if o.grid and (o.site<0 or o.platform.is_empty()): return false
	if (o.habitat and not o.grid) or (o.crew and not o.habitat) or (o.garden and not o.crew): return false
	if not Assembly.number(o.get("metres"),0,1e12) or not Assembly.number(o.get("harvest"),0,1e12): return false
	if o.harvest>o.days*CROPS.beans.yield_kg+0.0001: return false
	if not o.get("crop") in CROPS or (not o.garden and (o.crop!="idle" or o.harvest>0)): return false
	if not o.get("stock") is Dictionary or not o.get("last") is String or o.last.length()>180: return false
	for k: String in RESOURCES:
		if not Assembly.number(o.stock.get(k),0.0,CAPACITY[k]): return false
		if not o.grid and o.stock[k]!=0: return false
	return true


static func forecast(o: Dictionary, crop: String="") -> Dictionary:
	if crop=="": crop = o.crop
	var result := {"crop":crop,"change":{},"next":{},"short":"","harvest":0.0,"ice":0.0,"sun":0.0}
	if not o.crew:
		result.short = "The research crew has not arrived."
		return result
	if crop not in CROPS or (crop!="idle" and not o.garden):
		result.short = "Install the greenhouse first."
		return result
	var site: Dictionary = Ground.SITES[int(o.site)]
	var bed: Dictionary = CROPS[crop]
	# Daily model for two. Reclaim 65% of 6 L and scrub 75% of 1.6 kg
	# oxygen demand. Electrolysis supplies most of the remaining oxygen.
	result.sun = 23.0*site.sun/100.0
	result.ice = 6.4*site.ice/100.0
	result.harvest = DAYS*bed.yield_kg
	result.change = {
		"food":result.harvest-1.6*DAYS,
		"water":(result.ice-6.0*0.35-0.42-bed.water)*DAYS,
		"air":(0.36-1.6*0.25)*DAYS,
		"power":(result.sun-12.5-bed.power)*DAYS,
	}
	for k: String in RESOURCES:
		var after: float = o.stock[k]+result.change[k]
		# Food grows during the shift. Keep enough to eat until harvest.
		var reserve: float = result.harvest if k=="food" else 0.0
		if after<reserve-0.00001 and result.short=="":
			result.short = "Bring %.1f %s more %s." % [ceilf((reserve-after)*10-0.00001)/10.0,UNITS[k],LABELS[k].to_lower()]
		result.next[k] = clampf(after,0.0,CAPACITY[k])
	return result


static func endurance(o: Dictionary, crop: String, freight: String="") -> Dictionary:
	# Count complete shifts at this crop, including the first after delivery.
	# Each shift needs food on hand until its harvest. Saturating stores
	# before computing endurance prevents promising credit for a full tank.
	var report := forecast(o,crop)
	var result := {"days":0,"limit":"","full":false}
	if report.change.is_empty(): return result
	var available := 2147483647
	var pack: Dictionary = SUPPLIES.get(freight,{})
	for k: String in RESOURCES:
		var before: float = o.stock[k]+pack.get(k,0.0)
		if before>CAPACITY[k]+0.00001: result.full = true
		var cost: float = -report.change[k]
		if cost<=0: continue
		var stock := minf(CAPACITY[k],before)
		if k=="food": stock -= report.harvest
		var count := maxi(0,floori((stock+0.00001)/cost))
		if count<available:
			available = count
			result.limit = k
	result.days = available*DAYS
	return result


static func shift(o: Dictionary, crop: String) -> String:
	var report := forecast(o,crop)
	if report.short!="": return report.short
	o.stock = report.next
	o.days += DAYS
	o.crop = crop
	o.harvest += report.harvest
	o.last = "Day %d   ·   %s   ·   %.1f kg harvested" % [o.days,CROPS[crop].name,report.harvest]
	o.revision += 1
	return ""


static func receive(o: Dictionary, pack: Dictionary) -> void:
	for k: String in RESOURCES:
		o.stock[k] = minf(CAPACITY[k],o.stock[k]+pack.get(k,0.0))


static func complete(o: Dictionary, s: Dictionary) -> bool:
	# A checkpoint carries the revision it departed with. Never reapply
	# an already delivered pallet, even on a separate restore of that save.
	var e: Dictionary = s.expedition
	if e.is_empty() or e.base!=o.revision or e.job not in JOBS: return false
	if e.job!="platform" and e.phase!="done": return false
	if e.job=="platform":
		if not s.ops.signal or s.ops.cargo!="platform" or not platform_valid(s.ops.deployed): return false
		if o.platform.is_empty(): o.platform = s.ops.deployed.duplicate(true)
	else:
		o.metres += e.rover.odometer
		o.layout = e.layout.duplicate(true)
		o.cores = e.cores.duplicate()
		o.sensors = e.sensors.duplicate()
		match e.job:
			"scout":
				if o.site<0:
					o.site = e.chosen
					o.samples = e.samples.duplicate()
				else:
					for sample: int in e.samples:
						if sample not in o.samples: o.samples.append(sample)
			"grid":
				if not o.grid: receive(o,{"power":62.0,"water":26.0})
				o.grid = true
			"habitat":
				if not o.habitat: receive(o,{"food":10.0,"water":20.0,"air":12.0})
				o.habitat = true
			"crew":
				if not o.crew: receive(o,SUPPLIES.mixed)
				o.crew = true
			"garden":
				if not o.garden: o.crop = "greens"
				o.garden = true
			"sustain":
				receive(o,SUPPLIES[e.cargo])
				o.runs += 1
				var issue := shift(o,o.crop)
				if issue!="": o.last = "Supplies received. Shift paused. "+issue
	o.revision += 1
	return true
