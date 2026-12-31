# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## One line per physical berth on Lark, in loading order. A pallet that
## starts at Waystation costs no launch mass. A pallet left there never
## contributes to descent mass. The return cases use the emptied berths.
const ROUTES := ["direct","store","fetch"]
const ROUTE_NAMES := ["Ardin → site","Ardin → orbit","Orbit → site"]
const HARDWARE := ["loft","truss","pier"]
const KINDS := ["grid","habitat","garden","mixed","water","food","cells","fuel","shell","bench"]+HARDWARE
const BASE := ["grid","habitat","garden"]
const ANNEX := ["shell","bench"]
const STORES := ["mixed","water","food","cells"]
const FREIGHT := ["heavy","depot","fuel","annex","returns"]
const TERMINAL := ["truss","pier","ferry","courier"]
const PROJECTS := FREIGHT+TERMINAL
const DISPATCH := BASE+["sustain"]+FREIGHT+["truss","pier","ferry"]
const KG := {"empty":0.0,"grid":202.0,"habitat":285.0,"garden":168.0,"mixed":108.0,
	"water":142.0,"food":92.0,"cells":133.0,"fuel":156.0,"shell":252.0,"bench":184.0,
	"loft":298.0,"truss":188.0,"pier":236.0}
const NAMES := {"empty":"Empty","grid":"Array + ice drill","habitat":"Habitat","garden":"Greenhouse",
	"mixed":"Mixed supplies","water":"Water tanks","food":"Rations","cells":"Batteries",
	"fuel":"Propellant","shell":"Lab hull","bench":"Lab instruments","loft":"Orbital habitat",
	"truss":"Power truss","pier":"Ferry pier"}
const COLD := 4
const CASE_KG := 32.0
const CAN_KG := 120.0
const CAPACITY := 360.0
const GOAL := 240.0
const RACK := 4
const CASES := 6
# The second rack includes a wet descent tank. The carrier accelerates
# both the structure and propellant, Lark consumes the latter on Oru.
const XL_DRY := 142.0
const XL_FUEL := 280.0
const XL_MASS := XL_DRY+XL_FUEL
const MAX_LOAD := 540.0
const TRANSFER := 15.6


static func slot(kind: String, route: String="direct") -> Dictionary:
	return {"kind":kind,"route":route}


static func plan(first: String, second: String="", back: int=0) -> Dictionary:
	var lines := [slot(first)]
	if second!="": lines.append(slot(second))
	return {"slots":lines,"back":back,"top_up":false}


static func valid(p: Variant) -> bool:
	if not p is Dictionary or p.size()!=3+int("cache" in p) or not p.get("slots") is Array or p.slots.size() not in [1,2]: return false
	if not p.get("cache",false) is bool: return false
	if not p.get("top_up") is bool or not (p.get("back") is int or p.get("back") is float): return false
	if not is_finite(p.back) or p.back!=floorf(p.back) or p.back<0 or p.back>p.slots.size(): return false
	for line: Variant in p.slots:
		if not line is Dictionary or line.size()!=2 or line.get("kind") not in KG or line.get("route") not in ROUTES: return false
		if line.kind=="empty" and line.route!="direct": return false
	return true


static func wide(p: Dictionary) -> bool:
	return p.get("slots",[]).size()==2


static func ground(p: Dictionary) -> Array:
	var result := []
	for line: Dictionary in p.get("slots",[]):
		if line.route!="store" and line.kind!="empty": result.append(line.kind)
	return result


static func landing(p: Dictionary) -> bool:
	return p.get("back",0)>0 or not ground(p).is_empty()


static func transfers(p: Dictionary) -> Array:
	var orders := []
	for line: Dictionary in p.get("slots",[]):
		if line.route!="direct": orders.append(line)
	return orders


static func transfer_bay(p: Dictionary, exchanged: int) -> int:
	for i in range(p.slots.size()):
		if p.slots[i].route=="direct": continue
		if exchanged==0: return i
		exchanged -= 1
	return -1


static func aboard(s: Dictionary) -> Array:
	# Physical slots stay in place when only rack B goes down to the
	# surface. Exclude loads in motion on Trail or in the station gripper.
	var o: Dictionary = s.ops
	var p: Dictionary = o.manifest
	var result := loaded(p,o.exchanged)
	if o.operation=="transfer_pallet" or "fit" in o:
		result[transfer_bay(p,o.exchanged)] = "empty"
	var e: Dictionary = s.expedition
	if e.phase=="packed": return result
	if e.phase=="done":
		for i in range(result.size()): result[i] = "case" if i<p.back else "empty"
		return result
	var count: int = e.trip.done.size()+(0 if e.phase in ["return","collect"] else 1)
	for i in range(result.size()):
		if count>0 and result[i]!="empty":
			result[i] = "empty"
			count -= 1
	return result


static func loaded(p: Dictionary, exchanged: int=0) -> Array:
	var result := []
	for line: Dictionary in p.get("slots",[]):
		var present: bool = line.route=="direct" or (line.route=="store")==(exchanged<=0)
		result.append(line.kind if present else "empty")
		if line.route!="direct": exchanged -= 1
	return result


static func mass(items: Array) -> float:
	var kg := 0.0
	for kind: String in items: kg += KG[kind]
	return kg


static func wet_extra(p: Dictionary, exchanged: int=0) -> float:
	return (XL_MASS if wide(p) else 0.0)+mass(loaded(p,exchanged))


static func case_name(count: int) -> String:
	return ["empty","case","cases"][count]


static func load_name(p: Dictionary) -> String:
	var titles := PackedStringArray()
	for line: Dictionary in p.slots:
		if line.kind!="empty": titles.append(NAMES[line.kind])
	if titles.is_empty(): return "Return empty crates" if p.back==0 else "Collect samples"
	return "  +  ".join(titles)


static func capacity_issue(p: Dictionary) -> String:
	if not valid(p): return "Choose one or two valid pallet routes."
	if p.slots[0].kind=="empty" and (p.back==0 or (wide(p) and p.slots[1].kind!="empty")):
		return "Choose the first pallet or request a sample return."
	for i in range(transfers(p).size()+1):
		var kg := mass(loaded(p,i))
		if kg>MAX_LOAD: return "Lark limit 540 kg. Remove %.0f kg or split the loads." % (kg-MAX_LOAD)
	for line: Dictionary in p.slots:
		if line.kind in HARDWARE and line.route!="store": return "Send the "+NAMES[line.kind].to_lower()+" to Waystation."
	if p.get("cache",false) and p.back==0: return "Select at least one sample case for Waystation."
	if p.top_up and not landing(p): return "There is no landing on this route."
	return ""


static func set_plan(kit: Dictionary, p: Dictionary) -> void:
	kit.erase("rover_kit")
	kit.payload = "empty"
	kit.manifest = p.duplicate(true)
	kit.manifest.back = int(p.back)
