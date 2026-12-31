# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Carrier parts run from nose to engines. An optional independent lunar
## stage couples to the top of the nose. Its engines never fire in the
## carrier burn sequence. Keyed equipment stays with its host part.

const Size := preload("res://game/model/dimensions.gd")
const Cargo := preload("res://game/model/cargo.gd")
const TrailKit := preload("res://game/model/rover_kit.gd")
const FORMAT := 7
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
	"cabin":"Rescue seats", "lander":"Lark stage"
}
const FIXED := {
	# length (m), diameter (m), dry mass (kg)
	"nose": [Size.NOSE, Size.NOSE_RADIUS*2.0, 60.0],
	# Both flight seats travel even in solo play. The second seat is ballasted.
	"command": [Size.POD, Size.POD_RADIUS*2.0, 188.0+Size.CREW_PAIR],
	"engine": [1.15, 1.65, 200.0], "decoupler": [0.35, 1.8, 65.0]
}
const KIT_MASS := {"chute": 44.0, "shield": 72.0, "gravity": 12.0, "light": 9.0, "mapper": 18.0,
	"radio":14.0, "solar":46.0, "bay":92.0, "arm":55.0, "port":66.0, "cabin":114.0}
const LARK_DRY := 445.0
const LARK_FUEL := 775.0
const FAIRING_KG := 68.0
const MIN_LENGTH := 1.0
const MAX_LENGTH := 5.8
const MIN_DIAMETER := 1.2
const MAX_DIAMETER := 3.0
const MAX_PARTS := 12
const DENSITY := 500.0
# Version 1–6 engines and the heavy carrier use the original Heron.
const THRUST := 220000.0
const EXHAUST := 1650.0
const MOTORS := {
	"swift":{"name":"Swift", "thrust":12000.0, "exhaust":1350.0, "mass":86.0, "bells":1},
	"kestrel":{"name":"Kestrel", "thrust":28000.0, "exhaust":1000.0, "mass":146.0, "bells":2},
	"ibis":{"name":"Ibis", "thrust":8000.0, "exhaust":2090.0, "mass":75.0, "bells":1},
	"osprey":{"name":"Osprey", "thrust":73000.0, "exhaust":1480.0, "mass":185.0, "bells":4},
	"heron":{"name":"Heron", "thrust":THRUST, "exhaust":EXHAUST, "mass":200.0, "bells":1},
	"petrel":{"name":"Petrel", "thrust":52000.0, "exhaust":2550.0, "mass":245.0, "bells":1},
	"pipit":{"name":"Pipit", "thrust":14500.0, "exhaust":870.0, "mass":53.0, "bells":1},
}
const SOLID_KG_PER_M := 120.0
const OPTIONS := {"radial":"crossfeed","tank":"composite","mapper":"swath"}
const MANIFOLD_KG := 60.0
const ARRAY_KG := 24.0
# Same sockets and envelope. Lighter shells give up some streamlining.
const NOSES := {
	"dome":{"name":"Dome","mass":26.0,"cd":0.49},
	"ogive":{"name":"Ogive","mass":FIXED.nose[2],"cd":0.32},
	"point":{"name":"Point","mass":86.0,"cd":0.19}
}


static func freight_kg(load: String, holder: Dictionary) -> float:
	if load=="scout" and "rover_kit" in holder: return TrailKit.mass(holder.rover_kit)
	return CARGO_KG[load]


static func empty(first_id: int = 1) -> Dictionary:
	return {"version": FORMAT, "revision": 1, "next_id": first_id, "parts": [], "kits": [], "connections": []}


static func pod(first_id: int = 1) -> Dictionary:
	var design := empty(first_id)
	insert(design, 0, "command")
	design.revision = 1
	return design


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
	if kind == "lander":
		return design.get("lander", {})
	for item: Dictionary in design.get("kits", []):
		if item.kind == kind:
			return item
	return {}


static func fittings(design: Dictionary) -> Array:
	return design.kits + [design.lander] if "lander" in design else design.kits


static func anchor(parts: Array, kind: String) -> int:
	var required := "command" if kind in ["chute", "shield", "cabin", "port"] else "tank"
	if kind == "lander":
		required = "nose"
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
	if kind == "lander":
		design.lander = item
	else:
		design.kits.append(item)
	design.next_id += 1
	reconnect(design)
	return id


static func reconnect(design: Dictionary) -> void:
	design.connections = edges(design.parts, design.kits, kit(design,"lander"))
	design.revision += 1


static func edges(parts: Array, kits: Array = [], lark: Dictionary = {}) -> Array:
	var result := []
	if not lark.is_empty():
		result.append({"bottom_of": lark.id, "top_of": anchor(parts,"lander")})
	for i in range(1, parts.size()):
		result.append({"bottom_of": parts[i - 1].id, "top_of": parts[i].id})
	for item: Dictionary in kits:
		# Only legacy blueprints (v2–4) have a lander in this array.
		var parent := anchor(parts, "tank" if item.kind == "lander" else item.kind)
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
	for item: Dictionary in fittings(design):
		if item.id == id:
			return item
	return {}


static func length_m(part: Dictionary) -> float:
	if part.kind == "lander": return Size.LARK_AFT+Size.PORT
	return part.length if part.kind in ["tank", "radial"] else FIXED[part.kind][0]


static func width_m(part: Dictionary) -> float:
	if part.kind == "lander":
		return 2.0*(Size.FREIGHT_RADIUS if "manifest" in part or part.payload!="empty" else Size.FAIRING_RADIUS)
	return part.diameter if part.kind in ["tank", "radial"] else FIXED[part.kind][1]


static func capacity_kg(part: Dictionary) -> float:
	if solid(part):
		return 2.0 * SOLID_KG_PER_M * part.length
	if part.kind == "lander":
		return LARK_FUEL + (Cargo.XL_FUEL if Cargo.wide(part.get("manifest",{})) else 0.0)
	if part.kind not in ["tank", "radial"]:
		return 0.0
	var count := 2 if part.kind == "radial" else 1
	var usable := 0.9 if part.get("option")=="composite" else 1.0
	return count * usable * DENSITY * PI * float(part.diameter) ** 2 * part.length / 4.0


static func fuel_kg(part: Dictionary) -> float:
	return capacity_kg(part) * (part.get("fill",100) / 100.0)


static func motor(part: Dictionary) -> Dictionary:
	return MOTORS[part.get("motor","heron")]


static func nose_shape(part: Dictionary) -> Dictionary:
	return NOSES[part.get("profile","ogive")]


static func nose_radius(profile: String, t: float) -> float:
	# Normalized radius from tip to shoulder, also used by the shelf drawing.
	match profile:
		"dome": return sqrt(1.0-pow(1.0-t,2.4))
		"point": return t*(1.16-0.16*t)
	return sqrt(1.0-pow(1.0-t,1.52))*(0.66+0.34*smoothstep(0.0,1.0,t))


static func solid(part: Dictionary) -> bool:
	return part.get("motor","")=="pipit"


static func fits_motor(kind: String, model: Variant) -> bool:
	if not model is String or model not in MOTORS: return false
	return (kind=="radial" and model!="petrel") or (kind=="engine" and model!="pipit")


static func fit_motor(p: Dictionary, model: String) -> void:
	p.motor = model
	if solid(p):
		p.diameter = MIN_DIAMETER
		p.erase("fill")
		p.erase("option")


static func dry_kg(part: Dictionary) -> float:
	if part.kind=="nose":
		return nose_shape(part).mass
	if part.kind == "engine":
		return motor(part).mass
	if part.kind == "radial":
		# Two tanks, nose cones, engines and radial separators.
		var pump := MANIFOLD_KG if part.get("option")=="crossfeed" else 0.0
		return pump + 2.0 * (40.0 + 60.0 + motor(part).mass + 65.0) + 0.1 * capacity_kg(part)
	if part.kind == "tank":
		if part.get("option")=="composite": return 40.0+0.055*capacity_kg(part)
		return 40.0 + 0.1 * capacity_kg(part)
	if part.kind=="mapper" and part.get("option")=="swath": return KIT_MASS.mapper+ARRAY_KG
	if part.kind == "bay":
		return KIT_MASS.bay + LOAD_MASS[part.payload]
	if part.kind == "lander":
		var manifest: Dictionary = part.get("manifest",{})
		return LARK_DRY + (Cargo.XL_DRY if Cargo.wide(manifest) else 0.0) + freight_kg(part.payload,part) + Cargo.mass(Cargo.loaded(manifest))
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
	var span := width if radial.is_empty() else 2.0*offset + float(radial.diameter)
	# Booster spacing, engine positions and EVA anchors are carrier-relative.
	# The fairing sets the launch envelope, independent of the tank diameter.
	var fore := 0.0
	var reserve := 0.0
	if "lander" in design:
		fore = Size.FAIRING_TIP
		span = maxf(span,width_m(design.lander))
		reserve = fuel_kg(design.lander)
		dry += dry_kg(design.lander) + FAIRING_KG
	return {"height": height + fore, "carrier": height, "fore": fore, "width": width, "span": span,
		"ports": ports, "fuel": fuel + reserve, "reserve": reserve, "dry": dry, "offset": offset}


static func stages(design: Dictionary) -> Array:
	# Carrier burn order. The carrier cannot spend the lunar stage's fuel.
	var result := []
	var stage := {"kind": "upper", "dry": 0.0, "fuel": 0.0, "diameter": 0.0, "part_count": 0, "engines": 1}
	if "lander" in design:
		stage.dry += dry_kg(design.lander) + fuel_kg(design.lander) + FAIRING_KG
	for item: Dictionary in design.kits:
		if item.kind != "radial":
			stage.dry += dry_kg(item)
	for i in range(design.parts.size()):
		var part: Dictionary = design.parts[i]
		if part.kind == "decoupler":
			result.push_front(stage)
			stage = {"kind": "core", "dry": 0.0, "fuel": 0.0, "diameter": stage.diameter, "part_count": 0, "engines": 1}
		if part.kind == "engine":
			stage.motor = part.get("motor","heron")
		stage.dry += dry_kg(part)
		stage.fuel += fuel_kg(part)
		stage.diameter = maxf(stage.diameter, width_m(part))
		stage.part_count = i + 1
	result.push_front(stage)
	var pair := kit(design, "radial")
	if not pair.is_empty():
		var d := sqrt(stage.diameter ** 2 + 2.0 * pair.diameter ** 2)
		result.push_front({"kind": "radial", "dry": dry_kg(pair), "fuel": fuel_kg(pair), "motor":pair.get("motor","heron"),
			"diameter": d, "part_count": design.parts.size(), "engines": 2})
	if "lander" in design:
		for unit: Dictionary in result:
			var extra: float = 2.0*pair.diameter**2 if unit.kind=="radial" else 0.0
			unit.shrouded = sqrt(width_m(design.lander)**2+extra)
	# Work from the nose down. A live upper stage is payload for every
	# stage underneath it. Incomplete workshop stacks have no thrust.
	var payload := 0.0
	var drag: float = NOSES.ogive.cd
	if not design.parts.is_empty() and design.parts[0].kind=="nose":
		drag = nose_shape(design.parts[0]).cd
	for i in range(result.size()-1,-1,-1):
		var unit: Dictionary = result[i]
		# Side boosters keep their own standard noses. The variable
		# profile affects only the carrier's share of frontal area.
		var fraction := 1.0
		if unit.kind=="radial":
			fraction = 1.0-2.0*(pair.diameter/unit.diameter)**2
		unit.cd = lerpf(NOSES.ogive.cd,drag,fraction)
		var burnout: float = payload + unit.dry
		payload = burnout + unit.fuel
		unit.wet = payload
		unit.thrust = motor(unit).thrust * unit.engines if "motor" in unit else 0.0
		unit.exhaust = motor(unit).exhaust
		unit.flow = unit.thrust / unit.exhaust
		if unit.kind=="radial" and pair.get("option")=="crossfeed" and "motor" in result[i+1]:
			# Both side tanks feed all three motors. The core stays full
			# until separation, so only this stage has a mixed exhaust speed.
			var core: Dictionary = result[i+1]
			unit.crossfeed = true
			unit.engines += 1
			unit.thrust += core.thrust
			unit.flow += core.flow
			unit.exhaust = unit.thrust/unit.flow
		unit.twr = unit.thrust / (4.0 * payload) if payload > 0 else 0.0
		unit.dv = unit.exhaust * log(payload / burnout) if burnout > 0 and unit.thrust > 0 else 0.0
	return result


static func ideal_delta_v(design: Dictionary) -> float:
	var budget := 0.0
	for stage: Dictionary in stages(design):
		budget += stage.dv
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
	if "lander" in raw and raw.version < 5:
		return {}
	var design := empty(int(raw.next_id))
	var original_kits := []
	for group: String in ["parts", "kits", "lander"]:
		var kinds: Array = KINDS if group == "parts" else KITS
		if group == "kits" and raw.version == 1:
			break
		if group == "lander" and not "lander" in raw:
			break
		var entries: Array = [raw.lander] if group=="lander" else raw[group]
		for entry: Variant in entries:
			if not entry is Dictionary or not whole(entry.get("id"), 1, raw.next_id - 1):
				return {}
			if not lookup(design, entry.id).is_empty() or not entry.get("kind") in kinds:
				return {}
			var part := {"id": int(entry.id), "kind": str(entry.kind)}
			if "rover_kit" in entry:
				if raw.version<7 or part.kind!="lander" or entry.get("payload")!="scout" or not TrailKit.valid(entry.rover_kit,false): return {}
				part.rover_kit = entry.rover_kit.duplicate()
			if "profile" in entry:
				if raw.version<7 or part.kind!="nose" or not entry.profile is String or entry.profile not in NOSES: return {}
				part.profile = entry.profile
			if "motor" in entry:
				if raw.version<7 or not fits_motor(part.kind,entry.motor):
					return {}
				part.motor = entry.motor
			if "option" in entry:
				if raw.version<7 or part.kind not in OPTIONS or solid(part) or entry.option!=OPTIONS[part.kind]: return {}
				part.option = entry.option
			if "fill" in entry:
				if raw.version<7 or part.kind not in ["tank","radial"] or not valid_fill(entry.fill):
					return {}
				part.fill = int(entry.fill)
			if raw.version>=5 and (group=="lander")!=(part.kind=="lander"):
				return {}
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
			var mount: String = "tank" if part.kind=="lander" and raw.version<5 else part.kind
			if group != "parts" and (not kit(design, part.kind).is_empty() or anchor(design.parts, mount) < 0):
				return {}
			if part.kind in ["tank", "radial"]:
				if not dimensions_ok(entry.get("length"), entry.get("diameter")):
					return {}
				part.merge({"length": float(entry.length), "diameter": float(entry.diameter)})
				if solid(part) and ("fill" in part or part.diameter!=MIN_DIAMETER): return {}
			if group=="kits": original_kits.append(part)
			if part.kind=="lander":
				design.lander = part
			else:
				design[group].append(part)
	reconnect(design)
	# Check the archived graph before upgrading the old side attachment.
	var expected_edges: Array = edges(design.parts,original_kits) if raw.version<5 else design.connections
	if not raw.get("connections") is Array or raw.connections.size() != expected_edges.size():
		return {}
	for i in range(expected_edges.size()):
		var edge: Variant = raw.connections[i]
		var expected: Dictionary = expected_edges[i]
		if not edge is Dictionary or edge.size()!=expected.size():
			return {}
		for key: String in expected:
			if edge.get(key) != expected[key]:
				return {}
	if raw.version<5 and "lander" in design and anchor(design.parts,"lander")<0:
		# An unfinished v4 stack could consist of a tank and Lark alone.
		# Preserve its part IDs and load, adding the new axial adapter.
		if design.parts.size()>=MAX_PARTS or design.next_id>=2147483647: return {}
		insert(design,0,"nose")
	if raw.version == 1:
		# Original stacks gain the integrated recovery pack without changing
		# their stage indices, original part IDs or remaining propellant.
		for kind: String in ["shield", "chute", "gravity", "light"]:
			attach(design, kind)
	design.revision = int(raw.revision)
	return design


static func valid_fill(fill: Variant) -> bool:
	return whole(fill,5,100) and int(fill)%5==0


static func check(design: Dictionary, for_launch: bool=true) -> String:
	var lark := kit(design,"lander")
	if "rover_kit" in lark:
		if lark.payload!="scout": return "Only Trail can carry rover parts."
		var assembly := TrailKit.issue(lark.rover_kit)
		if assembly!="": return assembly
	if "manifest" in lark:
		if lark.payload!="empty": return "Use the freight plan for both Lark racks."
		var issue := Cargo.capacity_issue(lark.manifest)
		if issue!="": return issue
	if not kit(design,"arm").is_empty() and kit(design,"bay").is_empty():
		return "Fit a cargo bay for the folding arm."
	if for_launch and not lark.is_empty() and kit(design,"port").is_empty():
		return "Fit a docking collar to join Lark to the pod."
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
			if for_launch and stages(design)[0].twr <= 1.0:
				return "Thrust must exceed weight. Unload fuel or fit a stronger first engine."
			return ""
		if i == 1 or kinds.pop_front() != "decoupler":
			return "Separate stages with one ring."
	return "Use one or two inline stages."
