# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Persistent stock and flight-local shipping. The host can discard an
## entire sortie without reverting any campaign object or stored pallet.
const Assembly := preload("res://game/model/assembly.gd")
const Cargo := Assembly.Cargo
const Objectives := preload("res://game/model/objectives.gd")
const Orbit := preload("res://game/model/orbit.gd")
const TITLES := {"heavy":"Heavy lift","depot":"Orbital harbour","fuel":"Fuel reserve","annex":"Field laboratory","returns":"Bring science home",
	"truss":"Power truss","pier":"Ferry pier","ferry":"Surface ferry","courier":"Sample courier"}
const SYSTEM := {"loft":"depot","truss":"truss","pier":"pier"}


static func initial() -> Dictionary:
	return {"depot":false,"rack":[],"parts":[],"fuel":0.0,"reserve":false,"cases":0,"returned":0,
		"flights":0,"pallets":0,"heavy":false,"elapsed":0.0,"last":[],
		"truss":false,"pier":false,"cold":0,"relayed":0,"ferries":0}


static func upgrade_station(d: Dictionary) -> void:
	# Pre-construction saves already contain the pressure shell, cargo
	# boom and four berths. No new EVA project is awarded by an upgrade.
	d.merge({"truss":false,"pier":false,"cold":0})


static func station_ok(d: Dictionary) -> bool:
	if not d.get("depot") is bool or not d.get("truss") is bool or not d.get("pier") is bool: return false
	if not Assembly.whole(d.get("cold"),0,Cargo.COLD): return false
	return (not d.truss or d.depot) and (not d.pier or d.truss) and (not d.cold or d.pier)


static func normalize(data: Dictionary) -> void:
	for k: String in ["cases","returned","flights","pallets","cold","relayed","ferries"]: data[k] = int(data[k])


static func qualified(data: Dictionary, id: String) -> bool:
	match id:
		"heavy": return data.heavy
		"depot": return data.depot
		"fuel": return data.reserve
		"annex": return data.parts.size()==2
		"returns": return data.returned>=2
		"truss","pier": return data[id]
		"ferry": return data.ferries>0
		"courier": return data.relayed>0
	return false


static func progress(data: Dictionary, id: String) -> String:
	match id:
		"heavy": return "Launch two loaded racks from Ardin" if not data.heavy else "Twin racks qualified"
		"depot": return "%d / %d pallets in orbit" % [data.rack.size(),Cargo.RACK] if data.depot else "Install the orbital habitat"
		"fuel": return "%.0f kg stored   ·   %.0f kg goal" % [data.fuel,Cargo.GOAL]
		"annex": return "%d / 2 lab components on site" % data.parts.size()
		"returns": return "%.0f kg home   ·   64 kg goal" % (data.returned*Cargo.CASE_KG)
		"truss": return "Both wings online" if data.truss else "Connect the power bus"
		"pier": return "%d / %d cold lockers used" % [data.cold,Cargo.COLD] if data.pier else "Fit the cooling loop"
		"ferry": return "%d surface runs from Waystation" % data.ferries
		"courier": return "%d cases via Waystation" % data.relayed
	return ""


static func parts_ok(parts: Variant) -> bool:
	if not parts is Array or parts.size()>2: return false
	for k: Variant in parts:
		if k not in Cargo.ANNEX or parts.count(k)>1: return false
	return true


static func stock_ok(rack: Variant) -> bool:
	if not rack is Array or rack.size()>Cargo.RACK: return false
	for k: Variant in rack:
		if k not in Cargo.KINDS or k in Cargo.HARDWARE: return false
		if k in Cargo.BASE+Cargo.ANNEX and rack.count(k)>1: return false
	return true


static func serviceable(epoch: Dictionary) -> bool:
	if epoch.is_empty(): return false
	var m := Orbit.metrics(epoch)
	# Leave room for the docking offset at both ends of Lark's
	# 5–26 km separation range and for a return to the equatorial lane.
	return m.pe>=5000.0 and m.ap<=25000.0 and m.e<=0.03 and m.inclination<=0.12


static func valid(o: Dictionary, records: Dictionary) -> bool:
	var data: Variant = o.get("freight")
	if not data is Dictionary or data.size()!=initial().size(): return false
	for k: String in ["depot","heavy","reserve"]:
		if not data.get(k) is bool: return false
	if not station_ok(data): return false
	for k: String in ["flights","pallets","returned","cases","relayed","ferries"]:
		if not Assembly.whole(data.get(k),0,2147483647): return false
	if data.flights>o.revision or data.pallets>data.flights*2 or data.returned>data.flights*2 or data.cases>Cargo.CASES: return false
	if not Assembly.number(data.get("elapsed"),0,1e15) or not Assembly.number(data.get("fuel"),0,Cargo.CAPACITY): return false
	if not parts_ok(data.get("parts")) or not stock_ok(data.get("rack")): return false
	if not data.get("last") is Array or data.last.size()>5: return false
	for label: Variant in data.last:
		if not label is String or label.length()>96: return false
	if not data.depot and not data.rack.is_empty(): return false
	if data.depot and not serviceable(o.platform): return false
	if data.pallets<data.rack.size()+data.parts.size()+int(data.depot)+int(data.truss)+int(data.pier): return false
	if data.ferries>data.flights or data.relayed>data.returned: return false
	if (data.ferries or data.relayed) and not data.pier: return false
	if data.ferries and o.site<0: return false
	if data.flights==0 and (data.heavy or data.depot or data.reserve or data.fuel>0 or not data.parts.is_empty() or not data.last.is_empty()): return false
	if data.heavy and (data.pallets<2 or o.site<0): return false
	if data.reserve and not o.grid: return false
	if not o.crew and not data.parts.is_empty(): return false
	if not o.grid and data.fuel>0: return false
	if data.fuel>=Cargo.GOAL and not data.reserve: return false
	if (data.cases or data.returned or data.cold) and data.parts.size()!=2: return false
	if data.flights>0 and o.platform.is_empty(): return false
	for k: String in data.rack:
		if k in data.parts or (k in Cargo.BASE and o[k]): return false
	for key: String in Cargo.PROJECTS:
		if qualified(data,key)!=(key in records): return false
	return true


static func proposal(o: Dictionary, id: String) -> Dictionary:
	var data: Dictionary = o.freight
	var p := Cargo.plan("mixed")
	match id:
		"truss","pier":
			if not data[id]:
				p.slots[0] = Cargo.slot(id,"store")
			elif id=="truss" and not data.pier:
				p.slots[0] = Cargo.slot("pier","store")
			else:
				return proposal(o,"ferry")
		"depot","ferry":
			# A return visit should make use of the cargo left in orbit.
			for stored: String in data.rack:
				var pickup := Cargo.plan(stored)
				pickup.slots[0].route = "fetch"
				if issue(o,pickup)=="": return pickup
			var supply := "grid" if not o.grid else ("habitat" if not o.habitat else ("mixed" if o.crew else "fuel"))
			p.slots[0] = Cargo.slot(supply if data.depot else "loft","store")
		"heavy":
			# A fetched load helps the base but does not demonstrate
			# lifting two pallets. Offer two actual pad loads.
			for pair: Array in [["grid","habitat"],["grid","fuel"],["habitat","fuel"],
					["shell","bench"],["garden","mixed"],["fuel","fuel"],["mixed","food"]]:
				var option := Cargo.plan(pair[0],pair[1])
				if issue(o,option)=="": return option
			p = Cargo.plan("fuel" if data.depot else "loft","food")
			for item: Dictionary in p.slots: item.route = "store"
			if o.platform.is_empty(): p = Cargo.plan("grid","habitat")
		"annex":
			if data.parts.is_empty(): p = Cargo.plan("shell","bench")
			elif data.parts.size()==1: p = Cargo.plan("shell" if "bench" in data.parts else "bench")
		"courier":
			p = Cargo.plan("empty","",1)
			p.cache = true
		"returns":
			var count := 2 if data.cases>=2 and data.heavy else 1
			p = Cargo.plan("mixed","empty" if count==2 else "",count)
		"fuel": p = Cargo.plan("fuel")
		"grid","habitat","garden": p = Cargo.plan(id)
	var spare: Array = data.rack.duplicate()
	for line: Dictionary in p.slots:
		if line.route=="direct" and line.kind in spare:
			line.route = "fetch"
			spare.erase(line.kind)
	return p


# Project checks run in loading order. A heavy flight can establish the
# array and commission the habitat in sequence on a single landing.
static func issue(o: Dictionary, p: Dictionary) -> String:
	var warning := Cargo.capacity_issue(p)
	if warning!="": return warning
	if o.platform.is_empty(): return "Deploy the Waystation core first."
	if (not Cargo.transfers(p).is_empty() or p.get("cache",false)) and not serviceable(o.platform):
		return "Refly Waystation core to place the relay in a circular orbit near 15 km."
	if Cargo.wide(p) and o.site<0: return "Survey a site in First tracks to qualify Lark XL."
	if Cargo.landing(p) and o.site<0: return "Land Trail and mark a site in First tracks."
	var d: Dictionary = o.freight
	if p.back>0 and (not o.crew or d.parts.size()!=2): return "Commission the field lab before collecting samples."
	if p.back>d.cases: return "Run a research shift to prepare more sample cases."
	if p.back>1 and not d.heavy: return "Qualify with two pallets before returning two cases."
	var fitted := {"depot":d.depot,"truss":d.truss,"pier":d.pier}
	var rack: Array = d.rack.duplicate()
	var parts: Array = d.parts.duplicate()
	var tank: float = d.fuel
	var on_site := {}
	var deposited := []
	for k: String in Cargo.BASE: on_site[k] = o[k]
	for line: Dictionary in p.slots:
		var k: String = line.kind
		if k=="empty": continue
		if k in Cargo.HARDWARE:
			if fitted[SYSTEM[k]]: return Cargo.NAMES[k]+" is already fitted."
			if k=="truss" and not fitted.depot: return "Install the orbital habitat before the power truss."
			if k=="pier" and not fitted.truss: return "Install the power truss before the ferry pier."
			fitted[SYSTEM[k]] = true
			continue
		if line.route!="direct" and not fitted.depot: return "Take the orbital habitat to Waystation first."
		if line.route=="fetch":
			if rack.count(k)<=deposited.count(k): return "No "+Cargo.NAMES[k]+" in Waystation storage."
			rack.erase(k)
		if k in Cargo.BASE+Cargo.ANNEX:
			if k in parts or on_site.get(k,false): return Cargo.NAMES[k]+" is already on site."
			if k in rack: return "Collect "+Cargo.NAMES[k]+" from orbit instead."
		if line.route=="store":
			if rack.size()>=Cargo.RACK: return "Waystation is full. Collect a pallet first."
			rack.append(k)
			deposited.append(k)
			continue
		if k=="habitat" and not on_site.grid: return "Deliver the array first or put it on rack A."
		if k in Cargo.BASE: on_site[k] = true
		if k in Cargo.ANNEX: parts.append(k)
		if k in Cargo.ANNEX+Cargo.STORES+["garden"] and not o.crew: return "Complete First residents before delivering this load."
		if k=="fuel":
			if not on_site.grid: return "Power the pumps first. Take the array on rack A."
			tank += Cargo.CAN_KG
			if tank>Cargo.CAPACITY: return "The surface tank holds 360 kg. Use some fuel first."
	if p.get("cache",false):
		if not fitted.pier: return "Build the ferry pier before storing samples in orbit."
		if d.cold+p.back>Cargo.COLD: return "Waystation cold lockers full. Fly Sample courier first."
	if p.top_up and tank<=0.0: return "Bring a canister or fill the surface tank first."
	return ""


static func begin(p: Dictionary, o: Dictionary) -> Dictionary:
	var d: Dictionary = o.freight
	var queue := Cargo.ground(p)
	if queue.is_empty() and p.back>0: queue.append("empty")
	return {"queue":queue,"done":[],"back":int(p.back),"loaded":false,"top_up":p.top_up,"taken":0.0,
		"parts":d.parts.duplicate(),"fuel":d.fuel,"rack":d.rack.duplicate(),"depot":d.depot,
		"truss":d.truss,"pier":d.pier,"cold":d.cold,"cached":false}


static func project(e: Dictionary) -> String:
	if e.cargo in Cargo.BASE: return e.cargo
	if e.cargo in Cargo.ANNEX and e.trip.parts.size()==1: return "annex"
	return ""


static func exchange(s: Dictionary, events: Array) -> void:
	var o: Dictionary = s.ops
	var t: Dictionary = s.expedition.trip
	var line: Dictionary = Cargo.transfers(o.manifest)[o.exchanged]
	var title: String = Cargo.NAMES[line.kind]
	if line.kind in Cargo.HARDWARE:
		t[SYSTEM[line.kind]] = true
		title += " online at Waystation"
	elif line.route=="store":
		t.rack.append(line.kind)
		title += " secured aboard Waystation"
	else:
		t.rack.erase(line.kind)
		title += " transferred from Waystation to Lark"
	o.exchanged += 1
	var all: bool = o.exchanged==Cargo.transfers(o.manifest).size()
	Objectives.record(events,s,"exchange" if all else "pallet",title)


static func expected_cargo(e: Dictionary) -> float:
	var t: Dictionary = e.trip
	if e.phase=="packed": return Cargo.mass(t.queue)
	if e.phase=="done": return t.back*Cargo.CASE_KG
	# The rover carries one load while an unused pallet stays on Lark.
	return Cargo.KG[t.queue[1]] if t.queue.size()==2 and t.done.size()+(0 if e.phase=="return" else 1)<2 else 0.0


static func valid_trip(e: Dictionary, s: Dictionary) -> bool:
	var t: Variant = e.get("trip")
	var p: Variant = s.ops.get("manifest")
	if not Cargo.valid(p) or Cargo.capacity_issue(p)!="" or not t is Dictionary: return false
	if e.get("phase") not in ["packed","haul","build","commission","collect","return","done"]: return false
	if not e.get("cargo") is String or not e.get("project") is String: return false
	if not parts_ok(t.get("parts")) or not stock_ok(t.get("rack")) or not station_ok(t): return false
	if not t.get("cached") is bool: return false
	if t.cached and (not p.get("cache",false) or t.cold<p.back or e.phase!="done" or s.ops.cases!=0 or not s.ops.lander_gone or not s.lander.is_empty()): return false
	var pending := Cargo.transfers(p)
	var pier_planned: bool = t.pier
	for i in range(pending.size()):
		var k: String = pending[i].kind
		if k=="pier": pier_planned = true
		if k in Cargo.HARDWARE and t[SYSTEM[k]]!=(i<s.ops.exchanged): return false
	if p.get("cache",false) and (not pier_planned or (not t.cached and t.cold+p.back>Cargo.COLD)): return false
	if not t.get("loaded") is bool or t.get("back")!=p.back or t.get("top_up")!=p.top_up: return false
	if not t.depot and not t.rack.is_empty(): return false
	if not Assembly.number(t.get("taken"),0,Cargo.CAN_KG) or not Assembly.number(t.get("fuel"),0,Cargo.CAPACITY): return false
	var queue := Cargo.ground(p)
	if queue.is_empty() and p.back>0: queue.append("empty")
	if t.get("queue")!=queue or not t.get("done") is Array or t.done.size()>queue.size(): return false
	if t.done!=queue.slice(0,t.done.size()): return false
	if e.phase=="packed" and not t.done.is_empty(): return false
	if e.phase=="packed" and s.ops.lander_gone and (queue.is_empty() or s.ops.exchanged!=Cargo.transfers(p).size()): return false
	if e.phase!="packed" and (queue.is_empty() or s.ops.exchanged!=Cargo.transfers(p).size()): return false
	if e.phase in ["haul","build","commission"] and t.done.size()>=queue.size(): return false
	if e.phase in ["return","done","collect"] and t.done.is_empty(): return false
	if e.phase in ["done","collect"] and t.done!=queue: return false
	if e.phase=="collect" and p.back<=0: return false
	if t.loaded!=(p.back>0 and t.done==queue and e.phase in ["return","done"]): return false
	if t.taken>0 and (e.phase!="done" or not p.top_up): return false
	if queue.is_empty(): return e.phase=="packed" and e.cargo=="empty" and e.project==""
	var index: int = t.done.size()-(1 if e.phase in ["collect","return","done"] else 0)
	if e.cargo!=queue[index]: return false
	var kind: String = e.cargo if e.cargo in Cargo.BASE else ""
	if e.cargo in Cargo.ANNEX:
		var complete: bool = e.phase in ["collect","return","done"]
		if complete!=(e.cargo in t.parts): return false
		if t.parts.size()==(2 if complete else 1): kind = "annex"
	return e.project==kind
