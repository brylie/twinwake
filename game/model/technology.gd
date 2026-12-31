# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Research is a graph of capabilities. Only the funding and standard-issue
## rules below read mission records. No research can open or close a mission.
const Assembly := preload("res://game/model/assembly.gd")

const START := 1
const PER_MILESTONE := 2
const LIGHT_LOAD := 150.0
const BULLSEYE := 2000.0
const TOLERANCE := 350.0
const CHALLENGES := {
	"light":{"flight":"hop", "name":"Light launch", "goal":"Carry at most 150 kg of fuel."},
	"precision":{"flight":"hop", "name":"Precision cutoff", "goal":"Cut by hand and peak at 1,650–2,350 m."},
	"pair":{"flight":"edge", "name":"Tank train", "goal":"Fly two or more inline tanks."},
	"survey":{"flight":"arc", "name":"High science", "goal":"Record gravity above 6.5 km with N."}
}
const BRANCHES := {
	"Propulsion":["ibis","osprey","heron","petrel"],
	"Staging":["decoupler","pipit","radial","crossfeed"],
	"Tank tooling":["stretch","wide","heavy_tank","composite"],
	"Instruments":["sensors","power","mapper","swath"]
}
const NODES := {
	"ibis":{"name":"Ibis", "cost":1, "needs":[], "icon":"engine", "perk":"Efficient liquid engine",
		"detail":"The lightest engine saves propellant. Try it on a small hopper or upper stage. A full tank can make it too heavy to lift."},
	"osprey":{"name":"Osprey", "cost":2, "needs":["ibis"], "icon":"engine", "perk":"Four-bell cluster",
		"detail":"Lift a loaded stack without side boosters. Four bells push hard but use fuel fast. Leave the lighter motor on top."},
	"heron":{"name":"Heron", "cost":3, "needs":["osprey"], "icon":"engine", "perk":"Heavy lift engine",
		"detail":"Carry a wide core and a loaded upper stage. Throttle down on light flights to ease drag in the lower atmosphere."},
	"decoupler":{"name":"Stage ring", "cost":1, "needs":[], "icon":"decoupler", "perk":"Inline staging",
		"detail":"Add a lower stage in the test range. Drop empty tanks with Space and light the next engine with Z. The ring costs 65 kg."},
	"pipit":{"name":"Pipit", "cost":1, "needs":["decoupler"], "icon":"radial", "perk":"Paired solid motors",
		"detail":"Choose the burn time by changing the length of the pair. After release the motors burn to empty. Drop them before lighting the core."},
	"radial":{"name":"Liquid pair", "cost":2, "needs":["pipit"], "icon":"radial", "perk":"Throttleable boosters",
		"detail":"Choose a liquid engine, diameter and fuel load for both sides. Cut thrust early to shed the pair or keep them burning for altitude."},
	"stretch":{"name":"Long tanks", "cost":1, "needs":[], "icon":"tank", "perk":"Longer cylinders", "size":Vector2(3.0,1.8),
		"detail":"Carry more fuel above one engine. Start with a partial load and check lift. Empty tank walls still add mass."},
	"wide":{"name":"Wide tanks", "cost":2, "needs":["stretch"], "icon":"tank", "perk":"Larger diameter", "size":Vector2(4.0,2.0),
		"detail":"A wider cylinder carries more fuel per metre of height. Compare a short, wide tank with a long, narrow one on the same engine."},
	"heavy_tank":{"name":"Heavy tanks", "cost":3, "needs":["wide"], "icon":"tank", "perk":"Freighter capacity", "size":Vector2(Assembly.MAX_LENGTH,Assembly.MAX_DIAMETER),
		"detail":"Build a heavy carrier with the largest tanks in the yard. Compare stages in the test range before committing to a full load."},
	"sensors":{"name":"Science kit", "cost":1, "needs":[], "icon":"gravity", "perk":"Gravity and light",
		"detail":"Fit sensors in Equipment. Press N to compare readings during the climb. Coast above 500 m to log a sample. Both sensors add 21 kg."},
	"power":{"name":"Power & radio", "cost":1, "needs":["sensors"], "icon":"solar", "perk":"Solar wings and antenna",
		"detail":"Fit wings and a radio in Modules. Power the spacecraft and establish a link in space. Include their mass in your lift estimate."},
	"mapper":{"name":"Surface radar", "cost":2, "needs":["power"], "icon":"mapper", "perk":"Orbital mapping",
		"detail":"Fit radar in Equipment and survey Ardin from orbit. Change your course to reveal more terrain. Both seats share one chart."},
	"petrel":{"name":"Petrel", "cost":6, "needs":["heron"], "icon":"engine", "perk":"Long-burn liquid engine",
		"detail":"Fit this engine below the upper tank to stretch your transfer budget. It is heavier and delivers less thrust than a Heron. Inline mounts only."},
	"crossfeed":{"name":"Crossfeed", "cost":5, "needs":["radial"], "icon":"radial", "perk":"Parallel liquid ignition",
		"detail":"On liquid boosters, switch on Crossfeed. The side tanks supply the core too. Lift rises and the pair runs dry sooner. Relight the full core after staging."},
	"composite":{"name":"Composite", "cost":5, "needs":["heavy_tank"], "icon":"tank", "perk":"Lightweight tank shell",
		"detail":"Switch individual tanks to composite walls. The liner costs 10% of fuel space, but there is less metal to accelerate. Try it on an upper stage."},
	"swath":{"name":"Wide radar", "cost":4, "needs":["mapper"], "icon":"mapper", "perk":"Extended sensor array",
		"detail":"Select a fitted surface radar and switch on Wide radar. Survey more terrain in one pass. The extended antenna adds 24 kg to the upper stage."}
}
# Core equipment becomes standard in time for each required vehicle. A crew
# that invested early can use the points elsewhere when this happens.
const STANDARD := {
	"hop":["shield"], "edge":["decoupler","stretch"], "arc":["heron","wide"],
	"orbit":["radial","sensors","power","mapper","bay"], "relay":["arm","port"],
	"station":["cabin"], "oru":["lander"], "land":["trail"], "platform":["heavy_tank"]
}
const KIT_NODES := {"gravity":"sensors","light":"sensors","radio":"power","solar":"power"}


static func achieved(id: String, records: Dictionary) -> bool:
	var hop: Dictionary = records.get("hop",{})
	match id:
		"light": return hop.get("leanest",INF) <= LIGHT_LOAD
		"precision": return hop.get("closest",INF) <= TOLERANCE
		"pair": return records.get("edge",{}).get("tanks",0) >= 2
		"survey": return records.get("arc",{}).get("survey",false)
	return false


static func bonuses(records: Dictionary) -> int:
	var count := 0
	for id: String in CHALLENGES:
		if achieved(id,records): count += 1
	return count


static func standard(id: String, records: Dictionary) -> bool:
	for milestone: String in STANDARD:
		if milestone in records and id in STANDARD[milestone]: return true
	return false


static func available(id: String, records: Dictionary, research: Array) -> bool:
	return id in research or standard(id,records)


static func allowed(kind: String, records: Dictionary, research: Array) -> bool:
	if kind in ["nose","command","tank","engine","chute","swift","kestrel"]: return true
	return available(KIT_NODES.get(kind,kind),records,research)


static func limits(records: Dictionary, research: Array) -> Vector2:
	if available("heavy_tank",records,research): return NODES.heavy_tank.size
	if "orbit" in records: return Vector2(5.0,2.6)
	if available("wide",records,research): return NODES.wide.size
	if available("stretch",records,research): return NODES.stretch.size
	return Vector2(2.4,1.6) if "hop" in records else Vector2(1.8,1.5)


static func fits(length: float, diameter: float, limit: Vector2) -> bool:
	# Slots are dimensioned to tenths of a metre. Vector2 stores single
	# precision, so a valid 1.8 m part can be just above limit.y.
	return length<=limit.x+0.00001 and diameter<=limit.y+0.00001


static func spent(records: Dictionary, research: Array) -> int:
	var total := 0
	for id: String in research:
		if not standard(id,records): total += NODES[id].cost
	return total


static func balance(records: Dictionary, research: Array) -> int:
	return START+PER_MILESTONE*records.size()+bonuses(records)-spent(records,research)


static func issue(id: String, records: Dictionary, research: Array) -> String:
	if id not in NODES: return "Unknown technology."
	if available(id,records,research): return "Already available."
	var node: Dictionary = NODES[id]
	for need: String in node.needs:
		if not available(need,records,research): return "Research "+NODES[need].name+" first."
	var missing: int = node.cost-balance(records,research)
	if missing>0: return "Earn %d more RP." % missing
	return ""


static func valid(research: Variant, records: Dictionary) -> bool:
	if not research is Array or research.size()>NODES.size(): return false
	var acquired := []
	for id: Variant in research:
		if not id is String or id not in NODES or id in acquired: return false
		# A historical purchase can now be standard. Keep its place in
		# the ledger so old commands cannot reuse a revision number.
		for need: String in NODES[id].needs:
			if not available(need,records,acquired): return false
		acquired.append(id)
	return balance(records,acquired)>=0
