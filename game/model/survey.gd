# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Body-fixed radar coverage on Ardin. Only the host acquires cells and
## edits candidate sites. The bitmap is independent of the current checkpoint.
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const COLS := 240
const ROWS := 120
const BYTES := COLS * ROWS / 8
const CELL := TAU / COLS
const MAX_PINS := 6
const PRECISION := 15  # 0.1 degree pin positions within 1.5 degree cells.
const WIDTH := COLS * PRECISION
const HEIGHT := ROWS * PRECISION
const RANGE := 45000.0
const FORMAT := 1
static var invalid_symbol := RegEx.create_from_string("[^A-Za-z0-9+/]")

var mask := PackedByteArray()
var pins := []
var coverage := 0.0
var revision := 0
var packed := ""
var last_scan := -INF


func _init() -> void:
	mask.resize(BYTES)
	packed = Marshalls.raw_to_base64(mask)


static func position(s: Dictionary) -> Vector2:
	return Vector2(atan2(s.y, s.x), atan2(s.z, Orbit.norm(s.x, s.y)))


static func cell(point: Vector2) -> int:
	var x := posmod(floori((point.x + PI) / CELL), COLS)
	var y := clampi(floori((PI * 0.5 - point.y) / CELL), 0, ROWS - 1)
	return x + y * COLS


static func pin_id(point: Vector2) -> int:
	var x := posmod(floori((point.x + PI) / TAU * WIDTH), WIDTH)
	var y := clampi(floori((0.5 - point.y / PI) * HEIGHT), 0, HEIGHT - 1)
	return x + y * WIDTH


static func location(id: int) -> Vector2:
	return Vector2(((id % WIDTH + 0.5) / WIDTH - 0.5) * TAU, (0.5 - (floorf(float(id) / WIDTH) + 0.5) / HEIGHT) * PI)


static func known(bits: PackedByteArray, index: int) -> bool:
	return (bits[index >> 3] & (1 << (index & 7))) != 0


static func available(s: Dictionary) -> bool:
	return s.body == Orbit.HOME and s.mode == "manual" and not s.impacted and s.recovery.phase == "stowed" and Orbit.distance(s) <= Orbit.R + RANGE and Orbit.stable(s)


static func footprint(s: Dictionary, wide: bool=false) -> Vector3:
	# Return longitude, latitude and angular radius. The footprint grows with
	# altitude, staying inside the horizon even on a side-looking pass.
	var horizon := acos(clampf(Orbit.R / Orbit.distance(s), 0.0, 1.0))
	var radius := minf(0.165, horizon * 0.30)
	# Steer across the track on the sphere. Geographic north would aim
	# along a polar orbit and leave gaps, particularly near the poles.
	var offset: float = s.beam * 1.82 * radius
	var down := Vector3(s.x, s.y, s.z).normalized()
	var left := down.cross(Vector3(s.vx, s.vy, s.vz)).normalized()
	var center := down * cos(offset) + left * sin(offset)
	return Vector3(atan2(center.y, center.x), atan2(center.z, Orbit.norm(center.x, center.y)), radius*(1.5 if wide else 1.0))


static func area(row: int) -> float:
	# Exact fraction of a sphere in one cell. Polar rows are much smaller.
	return (cos(row * CELL) - cos((row + 1) * CELL)) * 0.5 / COLS


func scan(s: Dictionary, wide: bool=false) -> void:
	if s.time - last_scan < 0.95 or not available(s):
		return
	last_scan = s.time
	var spot := footprint(s,wide)
	var first := maxi(0, floori((PI * 0.5 - spot.y - spot.z) / CELL))
	var last := mini(ROWS - 1, floori((PI * 0.5 - spot.y + spot.z) / CELL))
	var changed := false
	for row in range(first, last + 1):
		# Intersect the spherical footprint with the parallel through each
		# row's centre. Wrap the column, including scans across ±180°.
		var lat := PI * 0.5 - (row + 0.5) * CELL
		var limit := (cos(spot.z) - sin(lat) * sin(spot.y)) / maxf(1.0e-9, cos(lat) * cos(spot.y))
		if limit > 1.0:
			continue
		var span := acos(maxf(-1.0, limit))
		var left := ceili((spot.x + PI - span) / CELL - 0.5)
		var right := floori((spot.x + PI + span) / CELL - 0.5)
		var fraction := area(row)
		for col in range(left, right + 1):
			var index := row * COLS + posmod(col, COLS)
			if not known(mask, index):
				changed = true
				mask[index >> 3] |= 1 << (index & 7)
				coverage += fraction
	if changed:
		packed = ""
		revision += 1


func edit_pin(seat: int, id: Variant, add: bool) -> String:
	if not Assembly.whole(id, 0, WIDTH * HEIGHT - 1) or not known(mask, cell(location(int(id)))):
		return "Scan this area before marking a site."
	for pin: Dictionary in pins:
		if pin.id == id:
			if add:
				return "This site is already marked."
			pins.erase(pin)
			revision += 1
			return ""
	if not add:
		return "That site is no longer marked."
	if pins.size() >= MAX_PINS:
		return "Remove one of the six sites before adding another."
	pins.append({"id": int(id), "seat": seat})
	revision += 1
	return ""


func snapshot() -> Dictionary:
	if packed.is_empty():
		packed = Marshalls.raw_to_base64(mask)
	return {"format": FORMAT, "mask": packed, "pins": pins.duplicate(true), "coverage": minf(1.0, coverage)}


static func decode(raw: Variant) -> PackedByteArray:
	var empty := PackedByteArray()
	if not raw is Dictionary or raw.get("format") != FORMAT or not raw.get("mask") is String:
		return empty
	if raw.mask.length() != 4 * BYTES / 3 or not Assembly.number(raw.get("coverage"), 0.0, 1.0):
		return empty
	if not raw.get("pins") is Array or raw.pins.size() > MAX_PINS:
		return empty
	if invalid_symbol.search(raw.mask) != null:
		return empty
	var bits := Marshalls.base64_to_raw(raw.mask)
	if bits.size() != BYTES:
		return empty
	var seen := {}
	for pin: Variant in raw.pins:
		if not pin is Dictionary or not Assembly.whole(pin.get("seat"), 1, 2):
			return empty
		if not Assembly.whole(pin.get("id"), 0, WIDTH * HEIGHT - 1):
			return empty
		if seen.has(int(pin.id)) or not known(bits, cell(location(int(pin.id)))):
			return empty
		seen[int(pin.id)] = true
	return bits


func restore(raw: Dictionary) -> bool:
	var bits := decode(raw)
	if bits.is_empty():
		return false
	var total := 0.0
	for row in range(ROWS):
		var fraction := area(row)
		for col in range(COLS):
			if known(bits, row * COLS + col):
				total += fraction
	if absf(total - raw.coverage) > 0.0000001:
		return false
	mask = bits
	packed = raw.mask
	coverage = total
	pins.clear()
	for pin: Dictionary in raw.pins:
		pins.append({"id": int(pin.id), "seat": int(pin.seat)})
	last_scan = -INF
	return true
