# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A host-owned program ledger. One research shift represents four days
## for two people. Time only passes on an explicit shift or a supply run.
## A missed launch, closing the game or watching a sunset costs no stock.
const Ground := preload("res://game/model/lunar_ground.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Fieldwork := preload("res://game/model/fieldwork.gd")
const Soil := Fieldwork.Soil
const Plan := Fieldwork.Plan
const Logistics := preload("res://game/model/logistics.gd")
const Cargo := Assembly.Cargo
const SURFACE := ["scout","grid","habitat","crew","garden","sustain"]
const JOBS := SURFACE+["platform"]+Cargo.PROJECTS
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
		"layout":Plan.default_layout(),"cores":[],"sensors":[],"freight":Logistics.initial(),"regolith":Soil.initial(),
		"stock":{"food":0.0,"water":0.0,"air":0.0,"power":0.0},"last":""}


static func platform_valid(p: Variant) -> bool:
	if not p is Dictionary or p.get("body")!=Orbit.MOON or not Assembly.number(p.get("time"),0,1e12):
		return false
	for k: String in ["x","y","z","vx","vy","vz"]:
		if not Assembly.number(p.get(k),-1e7,1e7): return false
	return Orbit.distance(p)>Orbit.LUNAR_R and Orbit.stable(p)


static func at_launch(o: Dictionary) -> Dictionary:
	if o.platform.is_empty(): return {}
	var p: Dictionary = o.platform
	# Time within each flight starts over at ignition. Propagate the
	# deployment epoch through prior flights and field shifts only once.
	var epoch := Orbit.after(p,maxf(0.0,o.freight.elapsed-p.time))
	epoch.time = 0.0
	return epoch


static func valid_samples(samples: Variant) -> bool:
	if not samples is Array or samples.size()>Ground.SITES.size(): return false
	for i: Variant in samples:
		if not Assembly.whole(i,0,Ground.SITES.size()-1) or samples.count(i)!=1: return false
	return true


static func normalize(o: Dictionary) -> void:
	Logistics.normalize(o.freight)
	for k: String in ["days","site","runs","revision"]: o[k] = int(o[k])
	for k: String in ["cores","sensors","samples"]:
		for i in range(o[k].size()): o[k][i] = int(o[k][i])


static func valid(o: Variant, records: Dictionary) -> bool:
	if not o is Dictionary or not Assembly.whole(o.get("site"),-1,Ground.SITES.size()-1): return false
	if "region" in o and (o.site<0 or not Ground.Atlas.valid_region(o.region)): return false
	if "rover_kit" in o and (o.site<0 or not Assembly.TrailKit.valid(o.rover_kit)): return false
	if Plan.issue(o.get("layout"))!="" or not Fieldwork.valid_science(o): return false
	if not valid_samples(o.get("samples")) or (o.site>=0)!=("scout" in records): return false
	if o.site>=0 and (o.site not in o.samples or o.samples.size()<2): return false
	if o.site<0 and not o.samples.is_empty(): return false
	if not o.get("platform") is Dictionary or o.platform.is_empty()==("platform" in records): return false
	if not o.platform.is_empty() and not platform_valid(o.platform): return false
	for part: String in ["grid","habitat","crew","garden"]:
		if not o.get(part) is bool or o[part]!=(part in records): return false
	if not Soil.valid_stock(o.get("regolith"),Plan.installed(o)) or (o.site<0 and o.regolith.kg>0): return false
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
	return Logistics.valid(o,records)


static func production(site: Dictionary, crop: String) -> Dictionary:
	# Reuse the life-support model in the survey report, before there
	# are residents or tanks. The field estimate ignores storage limits.
	var result := {"crop":crop,"next":{},"short":""}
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
	return result


static func forecast(o: Dictionary, crop: String="") -> Dictionary:
	if crop=="": crop = o.crop
	var result := {"crop":crop,"change":{},"next":{},"short":"","harvest":0.0,"ice":0.0,"sun":0.0}
	if not o.crew:
		result.short = "The research crew has not arrived."
		return result
	if crop not in CROPS or (crop!="idle" and not o.garden):
		result.short = "Install the greenhouse first."
		return result
	result = production(Ground.site(int(o.site),o),crop)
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
	o.freight.elapsed += DAYS*86400.0
	if o.freight.parts.size()==2:
		o.freight.cases = mini(o.freight.cases+1,Cargo.CASES)
		o.last += "   ·   %d cases ready" % o.freight.cases
	o.revision += 1
	return ""


static func receive(o: Dictionary, pack: Dictionary, excess: Dictionary={}) -> void:
	for k: String in RESOURCES:
		var available: float = o.stock[k]+pack.get(k,0.0)
		if available>CAPACITY[k]+0.00001: excess[k] = excess.get(k,0.0)+available-CAPACITY[k]
		o.stock[k] = minf(CAPACITY[k],available)


static func complete(o: Dictionary, s: Dictionary) -> bool:
	# A checkpoint carries the revision it departed with. Never reapply
	# an already delivered pallet, even on a separate restore of that save.
	var e: Dictionary = s.expedition
	if e.is_empty() or e.base!=o.revision or e.job not in JOBS or "log_only" in e: return false
	if e.job=="scout" and o.site>=0 and not Ground.Atlas.same_field(e.get("region",{}),o.get("region",{})):
		# A marker on a later reconnaissance flight leaves the original
		# beacon, infrastructure, sensors and inventory where they were.
		if e.phase!="done": return false
		o.metres += e.rover.odometer
		o.revision += 1
		o.freight.elapsed += s.time if not o.platform.is_empty() else 0.0
		o.last = "Additional survey logged. The outpost beacon is unchanged."
		return true
	if not Ground.Atlas.same_field(e.get("region",{}),o.get("region",{})) and o.site>=0 and e.job in SURFACE: return false
	if "trip" in e: return recover(o,s)
	if e.job=="courier":
		var count: int = mini(2,o.freight.cold)
		if count<=0 or s.ops.get("collect")!=count or s.ops.get("cases")!=count: return false
		if not o.freight.pier or e.stock.cold!=o.freight.cold-count: return false
		o.freight.cold -= count
		o.freight.relayed += count
		o.freight.returned += count
		o.freight.flights += 1
		o.last = "%.0f kg of research flown home from Waystation" % (count*Cargo.CASE_KG)
		o.freight.last = [o.last]
	elif e.job=="platform":
		if not s.ops.signal or s.ops.cargo!="platform" or not platform_valid(s.ops.deployed): return false
		# Older programs could place a relay outside Lark's descent
		# corridor. Reflying Waystation core can put it back in reach.
		if o.platform.is_empty() or (not Logistics.serviceable(o.platform) and Logistics.serviceable(s.ops.deployed)):
			o.platform = s.ops.deployed.duplicate(true)
			o.freight.elapsed = 0.0
	elif e.phase!="done":
		return false
	else:
		o.metres += e.rover.odometer
		o.layout = e.layout.duplicate(true)
		o.cores = e.cores.duplicate()
		o.sensors = e.sensors.duplicate()
		if "regolith" in e: o.regolith = e.regolith.duplicate(true)
		match e.job:
			"scout":
				# A second shipment to this beacon can replace the field rover.
				if "rover_kit" in e: o.rover_kit = e.rover_kit.duplicate()
				else: o.erase("rover_kit")
				if o.site<0:
					o.site = e.chosen
					if "region" in e: o.region = e.region.duplicate(true)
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
	if not o.platform.is_empty(): o.freight.elapsed += s.get("time",0.0)
	o.revision += 1
	return true


static func milestones(o: Dictionary) -> Array:
	var result := []
	for key: String in Cargo.BASE:
		if o[key]: result.append(key)
	if o.runs>0: result.append("sustain")
	for key: String in Cargo.PROJECTS:
		if Logistics.qualified(o.freight,key): result.append(key)
	return result


static func recover(o: Dictionary, s: Dictionary) -> bool:
	# Evaluate the itinerary against the launch revision again. Only the
	# host can commit this copy and only after the actual return.
	var e: Dictionary = s.expedition
	var p: Dictionary = s.ops.manifest
	if Logistics.issue(o,p)!="" or not Logistics.valid_trip(e,s): return false
	var t: Dictionary = e.trip
	var data: Dictionary = o.freight
	var landing := Cargo.landing(p)
	if (e.phase!="done" if landing else e.phase!="packed") or s.ops.exchanged!=Cargo.transfers(p).size(): return false
	if t.cached!=p.get("cache",false) or s.ops.cases!=(0 if t.cached else p.back): return false
	if t.taken>t.fuel: return false
	for k: String in Cargo.ground(p):
		if k in Cargo.BASE and k not in e.modules: return false
	if t.parts.size()==2 and "annex" not in e.modules: return false
	if landing:
		if not Ground.Atlas.same_field(e.get("region",{}),o.get("region",{})): return false
		o.metres += e.rover.odometer
		o.layout = e.layout.duplicate(true)
		o.cores = e.cores.duplicate()
		o.sensors = e.sensors.duplicate()
		if "regolith" in e: o.regolith = e.regolith.duplicate(true)
	settle(o,p,t.taken,s.time)
	# Compare the proposed receipt with hardware actually moved in flight.
	# Session discards this whole candidate on any disagreement.
	for k: String in ["rack","depot","truss","pier","cold","parts"]:
		if data[k]!=t[k]: return false
	return is_equal_approx(data.fuel+t.taken,t.fuel)


static func preview(o: Dictionary, p: Dictionary) -> Dictionary:
	# The real pump also stops when Lark is full. Show the largest draw
	# possible, so the estimate never promises excess surface fuel.
	if Logistics.issue(o,p)!="": return {}
	var next := o.duplicate(true)
	var available: float = o.freight.fuel+Cargo.ground(p).count("fuel")*Cargo.CAN_KG
	var draw := minf(available,Cargo.CAN_KG) if p.top_up else 0.0
	var report := settle(next,p,draw,0.0)
	# Plan for the minimum new cut. The real receipt uses the measured
	# surplus the crew chose to bring back, including partial loads.
	var pads := 0
	for kit: String in Cargo.ground(p):
		if kit in Cargo.BASE:
			pads += 1
			next.regolith.pads.append(kit)
	report.soil_kg = pads*Soil.PAD
	report.block_kg = pads*2*Soil.BLOCKS*Soil.BLOCK_KG
	report.collect = maxf(0.0,report.soil_kg-o.regolith.kg)
	report.loads = ceili(report.collect/Soil.HOPPER)
	next.regolith.kg = maxf(0.0,o.regolith.kg-report.soil_kg)
	var previous := milestones(o)
	report.awards = milestones(next).filter(func(id: String) -> bool: return id not in previous)
	report.after = next
	report.before = o
	return report


# One receipt calculation drives both the planning desk and recovery.
# Call only on a private candidate after validating the itinerary.
static func settle(o: Dictionary, p: Dictionary, taken: float, elapsed: float) -> Dictionary:
	var data: Dictionary = o.freight
	var excess := {}
	var log := []
	var ferry := false
	for line: Dictionary in Cargo.transfers(p):
		if line.kind in Cargo.HARDWARE:
			data[Logistics.SYSTEM[line.kind]] = true
			log.append(Cargo.NAMES[line.kind]+" fitted")
		elif line.route=="store":
			data.rack.append(line.kind)
			log.append(Cargo.NAMES[line.kind]+" stored in orbit")
		else:
			data.rack.erase(line.kind)
			ferry = true
	if ferry and data.pier: data.ferries += 1
	var supplied := false
	for k: String in Cargo.ground(p):
		match k:
			"grid":
				receive(o,{"power":62.0,"water":26.0},excess)
				o.grid = true
			"habitat":
				receive(o,{"food":10.0,"water":20.0,"air":12.0},excess)
				o.habitat = true
			"garden":
				o.garden = true
				o.crop = "greens"
			"fuel":
				data.fuel += Cargo.CAN_KG
				if data.fuel>=Cargo.GOAL: data.reserve = true
			"shell","bench":
				data.parts.append(k)
				if data.parts.size()==2:
					data.cases += 1
			_:
				receive(o,SUPPLIES[k],excess)
				supplied = true
		log.append(Cargo.NAMES[k]+" at site")
	data.fuel -= taken
	if taken>0: log.append("%.0f kg pumped to Lark" % taken)
	if p.back>0:
		data.cases -= int(p.back)
		if p.get("cache",false):
			data.cold += int(p.back)
			log.append("%.0f kg waiting at Waystation" % (p.back*Cargo.CASE_KG))
		else:
			data.returned += int(p.back)
			log.append("%.0f kg science returned" % (p.back*Cargo.CASE_KG))
	# Count a stored pallet at liftoff only. Its later retrieval moves
	# the same material from orbit without a second launch from Ardin.
	var lifted := Cargo.loaded(p)
	data.pallets += lifted.size()-lifted.count("empty")
	data.flights += 1
	data.elapsed += elapsed
	if "empty" not in lifted and Cargo.wide(p): data.heavy = true
	data.last = log
	o.revision += 1
	o.last = "Freight   ·   "+"   ·   ".join(log)
	var issue := ""
	if supplied:
		o.runs += 1
		issue = shift(o,o.crop)
		if issue!="": o.last = "Supplies received. Shift paused. "+issue
	return {"excess":excess,"pumped":taken,"paused":issue}


# Game-scale conversion recipes. A round trip through both loses
# resources. Splitting water becomes available after sample analysis.
static func convert(o: Dictionary, recipe: String) -> String:
	var data: Dictionary = o.freight
	if not o.grid: return "Install the power and ice plant first."
	match recipe:
		"cell":
			if data.fuel<10: return "Bring at least 10 kg of propellant."
			if o.stock.power>CAPACITY.power-9: return "Leave 9 kWh of battery space."
			data.fuel -= 10.0
			receive(o,{"power":9.0,"water":8.0})
			o.last = "Fuel cell   ·   10 kg used   ·   +9 kWh and up to 8 L of water"
		"split":
			if data.returned<2: return "Return two sample cases to qualify the electrolyser."
			if o.stock.water<10 or o.stock.power<18: return "Reserve 10 L and 18 kWh to split water."
			if data.fuel>Cargo.CAPACITY-9: return "Leave 9 kg of space in the propellant tank."
			o.stock.water -= 10.0
			o.stock.power -= 18.0
			data.fuel += 9.0
			if data.fuel>=Cargo.GOAL: data.reserve = true
			o.last = "Electrolysis   ·   10 L and 18 kWh used   ·   +9 kg of propellant"
		_: return "Choose a plant operation."
	o.revision += 1
	return ""


static func rehearsal(p: Dictionary) -> Dictionary:
	# A separate Free flight with a beacon, a relay and only the
	# infrastructure needed to try the selected loads. No career credit.
	var o := initial()
	o.site = 0
	o.samples = [0,2]
	var r := Orbit.LUNAR_R+15000.0
	o.platform = {"time":0.0,"body":Orbit.MOON,"x":r,"y":0.0,"z":0.0,"vx":0.0,"vy":sqrt(Orbit.LUNAR_MU/r),"vz":0.0}
	var kinds := []
	for line: Dictionary in p.slots:
		kinds.append(line.kind)
		if line.route=="fetch": o.freight.rack.append(line.kind)
	o.freight.depot = "loft" not in kinds
	o.freight.truss = o.freight.depot and "truss" not in kinds
	o.freight.pier = o.freight.truss and "pier" not in kinds
	o.grid = "grid" not in kinds
	o.habitat = o.grid and "habitat" not in kinds
	o.crew = o.habitat
	if o.grid: receive(o,{"power":62.0,"water":26.0})
	if o.crew: receive(o,SUPPLIES.mixed)
	o.freight.heavy = true
	if p.top_up and "fuel" not in kinds: o.freight.fuel = Cargo.CAN_KG
	if p.back>0:
		o.freight.parts = ["shell","bench"]
		o.freight.cases = int(p.back)
	return o
