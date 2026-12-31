# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A folded Trail is a frame and five replaceable assemblies. Keep the
## saved design to socket → part identifiers. Derive performance locally.
## An absent kit means a complete original 226 kg vehicle in older saves.
const FRAME_KG := 90.0
const SLOTS := ["drive","wheels","battery","scanner","drums"]
const NAMES := {"drive":"Drive units","wheels":"Wheels","battery":"Battery","scanner":"Survey mast","drums":"Collector"}
const CHOICES := {
	"drive":["standard","hauler","sprint"],"wheels":["mesh","cleats"],
	"battery":["compact","reserve"],"scanner":["stereo","range"],"drums":["bucket","sieve"]
}
const STOCK := {"drive":"standard","wheels":"mesh","battery":"compact","scanner":"stereo","drums":"bucket"}
const PARTS := {
	"standard":{"name":"Traverse","kg":36.0,"torque":75.0,"speed":7.6,"info":"75 N·m per wheel. A balanced drive for mixed terrain."},
	"hauler":{"name":"Hauler","kg":46.0,"torque":101.0,"speed":5.8,"info":"101 N·m. Pull a loaded rack uphill at a lower top speed."},
	"sprint":{"name":"Scout","kg":29.0,"torque":57.0,"speed":8.6,"info":"57 N·m. Light and quick on flats, slower to accelerate with cargo."},
	"mesh":{"name":"Wire mesh","kg":36.0,"grip":1.0,"drag":1.0,"info":"Low rolling resistance. Take fast corners more gently on loose ground."},
	"cleats":{"name":"Deep cleats","kg":44.0,"grip":1.22,"drag":1.34,"info":"22% more grip on loose ground. More rolling drag."},
	"compact":{"name":"Compact","kg":36.0,"joules":2400000.0,"info":"2.4 MJ for short surveys. The lighter pack saves launch fuel."},
	"reserve":{"name":"Long range","kg":52.0,"joules":4200000.0,"info":"4.2 MJ for longer traverses. A full recharge takes longer in dim regions."},
	"stereo":{"name":"Stereo","kg":10.0,"reach":8.0,"info":"Survey from 8 m. The smaller camera keeps landing mass down."},
	"range":{"name":"Telephoto","kg":16.0,"reach":12.0,"info":"Measure from 12 m away. Approach the outcrop to place a beacon."},
	"bucket":{"name":"Twin drums","kg":18.0,"yield_ratio":1.0,"power":1.0,"info":"18 kg/m in average soil. Lower power draw during construction."},
	"sieve":{"name":"Rotary sieve","kg":28.0,"yield_ratio":1.26,"power":1.48,"info":"Recover 26% more per metre. The extra separator draws 48% more power."}
}


static func valid(kit: Variant, complete: bool=true) -> bool:
	if not kit is Dictionary or kit.size()>SLOTS.size(): return false
	for slot: Variant in kit:
		if not slot is String or slot not in SLOTS or not kit[slot] is String or kit[slot] not in CHOICES[slot]: return false
	return not complete or kit.size()==SLOTS.size()


static func mass(kit: Dictionary) -> float:
	var kg := FRAME_KG
	for slot: String in kit: kg += PARTS[kit[slot]].kg
	return kg


static func issue(kit: Dictionary) -> String:
	if not valid(kit,false): return "Check the parts on Trail."
	for slot: String in SLOTS:
		if slot not in kit: return "Build Trail on Lark. Fit the "+NAMES[slot].to_lower()+"."
	return ""


static func fit(lander: Dictionary, slot: Variant, part: Variant) -> String:
	if lander.get("kind")!="lander" or lander.get("payload")!="scout": return "Load Trail on Lark first."
	if not slot is String or not part is String: return "Choose a Trail part."
	if slot=="frame" and part=="":
		lander.rover_kit = {}
		return ""
	if slot not in SLOTS or (part!="" and part not in CHOICES[slot]): return "That part does not fit this socket."
	if "rover_kit" not in lander: lander.rover_kit = STOCK.duplicate()
	if part=="": lander.rover_kit.erase(slot)
	else: lander.rover_kit[slot] = part
	return ""


static func part(vehicle: Dictionary, slot: String) -> Dictionary:
	return PARTS[vehicle.get("rover_kit",STOCK)[slot]]
