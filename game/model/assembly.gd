# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A central stack plus keyed mounts. The symmetric booster pair shares one
## reservation, one set of tank parameters and one separation command.

const Size := preload("res://game/model/dimensions.gd")
const Cargo := preload("res://game/model/cargo.gd")
const FORMAT := 4
const KINDS := ["nose", "command", "tank", "engine", "decoupler"]
const STANDARD := ["radial", "chute", "shield", "gravity", "light", "mapper"]
const MODULES := ["radio", "solar", "bay", "arm", "port", "cabin", "lander"]
const KITS := STANDARD + MODULES
const PAYLOADS := ["empty", "relay", "imager", "food", "medical", "platform"]
const LOAD_NAMES := {"empty":"Empty", "relay":"Kite relay", "imager":"Tern imager",
	"food":"Food crates", "medical":"Medical kits", "platform":"Waystation"}
const LOAD_MASS := {"empty":0.0, "relay":95.0, "imager":126.0, "food":210.0, "medical":142.0, "platform":318.0}
# Cargo in Lark is separate from the orbiter's bay. The rover stays at
# the landing field and carries one unfolded pallet on later missions.
const FREIGHT := ["empty","scout","grid","habitat","garden","mixed","water","food","cells"]
const MANIFEST := {"empty":"No freight","scout":"Trail rover","grid":"Array + ice drill",
	"habitat":"Habitat + air loop","garden":"Hydroponics","mixed":"Mixed supplies",
	"water":"Water tanks","food":"Rations","cells":"Battery packs","fuel":"Propellant",
	"shell":"Lab hull","bench":"Lab instruments","loft":"Orbital habitat","case":"Sample case","cases":"Two sample cases"}
const CARGO_KG := {"empty":0.0,"scout":Size.ROVER_KG,"grid":Cargo.KG.grid,"habitat":Cargo.KG.habitat,"garden":Cargo.KG.garden,
	"mixed":Cargo.KG.mixed,"water":Cargo.KG.water,"food":Cargo.KG.food,"cells":Cargo.KG.cells,"fuel":Cargo.KG.fuel,
	"shell":Cargo.KG.shell,"bench":Cargo.KG.bench,"loft":Cargo.KG.loft,"case":Cargo.CASE_KG,"cases":Cargo.CASE_KG*2}
const FINISHES := ["Porcelain", "Titanium", "Graphite", "Oxide"]
const PAINTABLE := ["nose", "command", "tank", "engine", "decoupler", "radial"]
const NAMES := {
	"nose": "Nose cone", "command": "Command pod", "tank": "Fuel tank",
	"engine": "Engine", "decoupler": "Decoupler", "radial": "Side boosters",
	"chute": "Parachutes", "shield": "Heat shield", "gravity": "Gravimeter", "light": "Light sensor",
	"mapper": "Surface radar", "radio":"Radio antenna", "solar":"Solar wings",
	"bay":"Cargo bay", "arm":"Cargo arm", "port":"Docking collar",
	"cabin":"Rescue seats", "lander":"Oru lander"
}
const FIXED := {
	# length (m), diameter (m), dry mass (kg)
	"nose": [Size.NOSE, Size.NOSE_RADIUS*2.0, 60.0],
	# Both flight seats travel even in solo play. The second seat is ballasted.
	"command": [Size.POD, Size.POD_RADIUS*2.0, 188.0+Size.CREW_PAIR],
	"engine": [1.15, 1.65, 200.0], "decoupler": [0.35, 1.8, 65.0]
}
const KIT_MASS := {"chute": 44.0, "shield": 72.0, "gravity": 12.0, "light": 9.0, "mapper": 18.0,
	"radio":14.0, "solar":46.0, "bay":92.0, "arm":55.0, "port":66.0, "cabin":114.0, "lander":1220.0}
const MIN_LENGTH := 1.0
const MAX_LENGTH := 5.8
const MIN_DIAMETER := 1.2
const MAX_DIAMETER := 3.0
const MAX_PARTS := 12
const DENSITY := 500.0
const THRUST := 220000.0
const EXHAUST := 1650.0


static func empty(first_id: int = 1) -> Dictionary:
	return {"version": FORMAT, "revision": 1, "next_id": first_id, "parts": [], "kits": [], "connections": []}


static func starter(boosters: bool = true, first_id: int = 1) -> Dictionary:
	var design := empty(first_id)
	for kind: String in ["nose", "command", "tank", "engine", "decoupler", "tank", "engine"]:
		insert(design, design.parts.size(), kind)
	design.parts[2].diameter = 2.2
	design.parts[5].length = 3.8
	design.parts[5].diameter = 2.4
	for kind: String in STANDARD:
		if kind != "radial" or boosters:
			attach(design, kind)
	design.revision = 1
	return design


static func insert(design: Dictionary, slot: int, kind: String) -> int:
	var id := int(design.next_id)
	var part := {"id": id, "kind": kind}
	if kind == "tank":
		part.merge({"length": 2.4, "diameter": 1.6})
	design.parts.insert(slot, part)
	design.next_id = id + 1
	reconnect(design)
	return id


static func kit(design: Dictionary, kind: String) -> Dictionary:
	for item: Dictionary in design.get("kits", []):
		if item.kind == kind:
			return item
	return {}


static func anchor(parts: Array, kind: String) -> int:
	var required := "command" if kind in ["chute", "shield", "cabin", "port"] else "tank"
	for i in range(parts.size()):
		var p: Dictionary = parts[parts.size() - 1 - i if kind == "radial" else i]
		if p.kind == required:
			return p.id
	return -1


static func attach(design: Dictionary, kind: String) -> int:
	if kind not in KITS or not kit(design, kind).is_empty() or anchor(design.parts, kind) < 0:
		return -1
	var id: int = design.next_id
	var item := {"id": id, "kind": kind}
	if kind == "radial":
		item.merge({"length": 3.2, "diameter": 1.2})
	elif kind in ["bay","lander"]:
		item.payload = "empty"
	design.kits.append(item)
	design.next_id += 1
	reconnect(design)
	return id


static func reconnect(design: Dictionary) -> void:
	design.connections = edges(design.parts, design.kits)
	design.revision += 1


static func edges(parts: Array, kits: Array = []) -> Array:
	var result := []
	for i in range(1, parts.size()):
		result.append({"bottom_of": parts[i - 1].id, "top_of": parts[i].id})
	for item: Dictionary in kits:
		var parent := anchor(parts, item.kind)
		if item.kind == "radial":
			for side: String in ["port", "starboard"]:
				result.append({"mount": parent, "part": item.id, "socket": side})
		else:
			result.append({"mount": parent, "part": item.id, "socket": item.kind})
	return result


static func index_of(design: Dictionary, id: int) -> int:
	for i in range(design.parts.size()):
		if design.parts[i].id == id:
			return i
	return -1


static func lookup(design: Dictionary, id: int) -> Dictionary:
	var i := index_of(design, id)
	if i >= 0:
		return design.parts[i]
	for item: Dictionary in design.kits:
		if item.id == id:
			return item
	return {}


static func length_m(part: Dictionary) -> float:
	return part.length if part.kind in ["tank", "radial"] else FIXED[part.kind][0]


static func width_m(part: Dictionary) -> float:
	return part.diameter if part.kind in ["tank", "radial"] else FIXED[part.kind][1]


static func fuel_kg(part: Dictionary) -> float:
	if part.kind not in ["tank", "radial"]:
		return 0.0
	var count := 2 if part.kind == "radial" else 1
	return count * DENSITY * PI * float(part.diameter) ** 2 * part.length / 4.0


static func dry_kg(part: Dictionary) -> float:
	if part.kind == "radial":
		# Two tanks, nose cones, engines and radial separators.
		return 2.0 * (40.0 + 60.0 + 200.0 + 65.0) + 0.1 * fuel_kg(part)
	if part.kind == "tank":
		return 40.0 + 0.1 * fuel_kg(part)
	if part.kind == "bay":
		return KIT_MASS.bay + LOAD_MASS[part.payload]
	if part.kind == "lander":
		return KIT_MASS.lander+CARGO_KG[part.get("payload","empty")]+Cargo.wet_extra(part.get("manifest",{}))
	if part.kind in KIT_MASS:
		return KIT_MASS[part.kind]
	return FIXED[part.kind][2]


static func geometry(design: Dictionary) -> Dictionary:
	var height := 0.0
	var width := 0.0
	var fuel := 0.0
	var dry := 0.0
	var ports := [0.0]
	for part: Dictionary in design.parts:
		height += length_m(part)
		width = maxf(width, width_m(part))
		ports.append(height)
		fuel += fuel_kg(part)
		dry += dry_kg(part)
	for item: Dictionary in design.get("kits", []):
		dry += dry_kg(item)
		fuel += fuel_kg(item)
	var radial := kit(design, "radial")
	var offset := 0.0 if radial.is_empty() else (width + float(radial.diameter)) * 0.5 + 0.22
	return {"height": height, "width": width, "ports": ports, "fuel": fuel, "dry": dry, "offset": offset}


static func stages(design: Dictionary) -> Array:
	# Return in firing order. The separator and shroud leave with the spent core.
	var result := []
	var stage := {"kind": "upper", "dry": 0.0, "fuel": 0.0, "diameter": 0.0, "part_count": 0, "engines": 1}
	for item: Dictionary in design.kits:
		if item.kind != "radial":
			stage.dry += dry_kg(item)
	for i in range(design.parts.size()):
		var part: Dictionary = design.parts[i]
		if part.kind == "decoupler":
			result.push_front(stage)
			stage = {"kind": "core", "dry": 0.0, "fuel": 0.0, "diameter": stage.diameter, "part_count": 0, "engines": 1}
		stage.dry += dry_kg(part)
		stage.fuel += fuel_kg(part)
		stage.diameter = maxf(stage.diameter, width_m(part))
		stage.part_count = i + 1
	result.push_front(stage)
	var pair := kit(design, "radial")
	if not pair.is_empty():
		var d := sqrt(stage.diameter ** 2 + 2.0 * pair.diameter ** 2)
		result.push_front({"kind": "radial", "dry": dry_kg(pair), "fuel": fuel_kg(pair),
			"diameter": d, "part_count": design.parts.size(), "engines": 2})
	return result


static func ideal_delta_v(design: Dictionary) -> float:
	var budget := 0.0
	var payload := 0.0
	var order := stages(design)
	order.reverse()
	for stage: Dictionary in order:
		var burnout: float = payload + stage.dry
		var loaded: float = burnout + stage.fuel
		if burnout > 0.0:
			budget += EXHAUST * log(loaded / burnout)
		payload = loaded
	return budget


static func number(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= low and value <= high


static func whole(value: Variant, low: int, high: int) -> bool:
	return number(value, low, high) and value == floorf(value)


static func dimensions_ok(length: Variant, diameter: Variant) -> bool:
	return (number(length, MIN_LENGTH, MAX_LENGTH)
		and number(diameter, MIN_DIAMETER, MAX_DIAMETER))


static func decode(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not whole(raw.get("version"), 1, FORMAT):
		return {}
	if not whole(raw.get("revision"), 1, 2147483647) or not whole(raw.get("next_id"), 1, 2147483647):
		return {}
	if not raw.get("parts") is Array or raw.parts.size() > MAX_PARTS:
		return {}
	if raw.version >= 2 and (not raw.get("kits") is Array or raw.kits.size() > KITS.size()):
		return {}
	var design := empty(int(raw.next_id))
	for group: String in ["parts", "kits"]:
		var kinds: Array = KINDS if group == "parts" else KITS
		if group == "kits" and raw.version == 1:
			break
		for entry: Variant in raw[group]:
			if not entry is Dictionary or not whole(entry.get("id"), 1, raw.next_id - 1):
				return {}
			if not lookup(design, entry.id).is_empty() or not entry.get("kind") in kinds:
				return {}
			var part := {"id": int(entry.id), "kind": str(entry.kind)}
			if part.kind == "bay":
				if not entry.get("payload") in PAYLOADS:
					return {}
				part.payload = entry.payload
			if part.kind == "lander":
				if not entry.get("payload","empty") in FREIGHT:
					return {}
				part.payload = entry.get("payload","empty")
				if "manifest" in entry:
					if raw.version<4 or part.payload!="empty" or not Cargo.valid(entry.manifest): return {}
					Cargo.set_plan(part,entry.manifest)
			if "finish" in entry:
				if not part.kind in PAINTABLE or not entry.finish in FINISHES:
					return {}
				part.finish = entry.finish
			if group == "kits" and (not kit(design, part.kind).is_empty() or anchor(design.parts, part.kind) < 0):
				return {}
			if part.kind in ["tank", "radial"]:
				if not dimensions_ok(entry.get("length"), entry.get("diameter")):
					return {}
				part.merge({"length": float(entry.length), "diameter": float(entry.diameter)})
			design[group].append(part)
	design.connections = edges(design.parts, design.kits)
	if not raw.get("connections") is Array or raw.connections.size() != design.connections.size():
		return {}
	for i in range(design.connections.size()):
		var edge: Variant = raw.connections[i]
		var expected: Dictionary = design.connections[i]
		if not edge is Dictionary:
			return {}
		for key: String in expected:
			if edge.get(key) != expected[key]:
				return {}
	if raw.version == 1:
		# Original stacks gain the integrated recovery pack without changing
		# their stage indices, original part IDs or remaining propellant.
		for kind: String in ["shield", "chute", "gravity", "light"]:
			attach(design, kind)
	design.revision = int(raw.revision)
	return design


static func check(design: Dictionary) -> String:
	var lark := kit(design,"lander")
	if "manifest" in lark:
		if lark.payload!="empty": return "Use the freight plan for both bays."
		var issue := Cargo.capacity_issue(lark.manifest)
		if issue!="": return issue
	if not kit(design,"arm").is_empty() and kit(design,"bay").is_empty():
		return "Fit a cargo bay for the folding arm."
	if not kit(design,"bay").is_empty() and not kit(design,"lander").is_empty():
		return "The lander uses the cargo bay mount. Fit only one."
	var kinds: Array = design.parts.map(func(p: Dictionary) -> String: return p.kind)
	if kinds.is_empty() or kinds.pop_front() != "nose":
		return "Fit a nose cone at the top."
	if kinds.is_empty() or kinds.pop_front() != "command":
		return "Fit one pod below the nose."
	for i in range(2):
		if kinds.is_empty() or kinds.front() != "tank":
			return "Add a tank before the engine."
		while not kinds.is_empty() and kinds.front() == "tank":
			kinds.pop_front()
		if kinds.is_empty() or kinds.pop_front() != "engine":
			return "Fit an engine below the tanks."
		if kinds.is_empty():
			var totals := geometry(design)
			var engines: int = stages(design)[0].engines
			if (totals.dry + totals.fuel) * 4.0 >= THRUST * engines:
				return "Too heavy for liftoff."
			return ""
		if i == 1 or kinds.pop_front() != "decoupler":
			return "Separate stages with one ring."
	return "Use one or two inline stages."
