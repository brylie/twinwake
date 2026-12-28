# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Session := preload("res://game/model/session.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Survey := preload("res://game/model/survey.gd")
const Archive := preload("res://game/model/archive.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Link := preload("res://game/net/link.gd")
const Channel := preload("res://game/net/channel.gd")
var failures := 0
var count := 0


func check(result: bool, message: String) -> void:
	count += 1
	if not result:
		failures += 1
		printerr("FAIL: ", message)


func check_design() -> void:
	var h := Session.new()
	h.join()
	var radar := Assembly.kit(h.design, "mapper")
	var dry: float = Assembly.geometry(h.design).dry
	check(Assembly.anchor(h.design.parts, "mapper") == 3, "radar rides on service tank")
	check(h.command(1, {"op":"finish_part","id":3,"finish":"Graphite"}) != "", "reserve before finishing")
	h.command(2, {"op":"reserve","id":3})
	check(h.command(1, {"op":"finish_part","id":3,"finish":"Oxide"}) != "", "respect other seat")
	check(h.command(2, {"op":"finish_part","id":3,"finish":"Oxide"}) == "", "guest chooses finish")
	check(h.command(2, {"op":"finish_part","id":3,"finish":"bad"}) != "", "reject unknown finish")
	check(Assembly.decode(h.design).parts[2].finish == "Oxide", "finish survives round trip")
	h.command(2, {"op":"reserve","id":radar.id})
	check(h.command(2, {"op":"delete","id":radar.id}) == "", "removable mapper")
	check(is_equal_approx(dry - Assembly.geometry(h.design).dry, 18.0), "physical radar mass")
	var old := h.design.duplicate(true)
	old.version = 2
	old.parts[2].erase("finish")
	check(Assembly.kit(Assembly.decode(old), "mapper").is_empty(), "preserve v2 mass")
	h.command(1, {"op":"launch","guided":true,"revision":h.design.revision})
	h.command(1, {"op":"ignite"})
	h.advance(150.0)
	check(Orbit.stable(h.flight.s) and h.survey.coverage == 0.0, "no scan with no mapper")
	check(h.command(2, {"op":"beam","value":-1}) != "", "no ghost beam")


func check_world() -> void:
	var chart := Survey.new()
	var base := {"body":"Ardin","time":0.0,"beam":0,"x":-112000.0,"y":0.0,"z":0.0,"vx":0.0,"vy":597.6,"vz":0.0,
		"mode":"manual","impacted":false,"recovery":{"phase":"stowed"}}
	chart.scan(base)
	for lon: float in [179.5, -179.5]:
		check(Survey.known(chart.mask, Survey.cell(Vector2(deg_to_rad(lon),0))), "cross date line")
	var fraction := chart.coverage
	check(absf(fraction - 0.005) < 0.001, "spherical footprint")
	base.merge({"time":1.0, "x":0.0, "z":112000.0}, true)
	chart.scan(base)
	check(absf(chart.coverage - 2.0 * fraction) < 0.001, "equal area at pole")
	for column in range(Survey.COLS):
		check(Survey.known(chart.mask, column), "polar cap covered")
	var before := chart.mask.duplicate()
	base.z = -112000.0
	for kind: String in ["burn","impact","away","far","capsule"]:
		var test := base.duplicate(true)
		test.time += 2.0
		match kind:
			"burn": test.throttle = 0.3
			"impact": test.impacted = true
			"away": test.body = Orbit.MOON
			"far": test.z = -151000.0
			"capsule": test.recovery.phase = "capsule"
		chart.scan(test)
		check(before == chart.mask, "no scan during " + kind)
	var bad := chart.snapshot()
	bad.pins.append({"id":Survey.pin_id(Vector2.ZERO), "seat":1})
	check(Survey.decode(bad).is_empty(), "reject pin on hidden tile")
	bad = chart.snapshot()
	bad.coverage = 1.0
	check(not chart.restore(bad) and before == chart.mask, "reject dishonest coverage")
	bad.mask = "short"
	check(Survey.decode(bad).is_empty(), "reject malformed mask")
	bad.mask = "?".repeat(Survey.BYTES * 4 / 3)
	check(Survey.decode(bad).is_empty(), "reject invalid symbols before decoding")


func check_coast() -> void:
	var work := OS.get_temp_dir().path_join("twinwake-radar-%d" % OS.get_process_id())
	var h := Session.new(work)
	h.join()
	h.command(1, {"op":"launch","guided":true,"revision":1})
	check(h.command(2, {"op":"beam","value":1}) != "", "pad interlock")
	h.command(1, {"op":"ignite"})
	h.advance(65.0)
	check(h.survey.coverage == 0.0, "no map from ascent")
	h.advance(75.0)
	h.command(1, {"op":"stage"})
	h.advance(3.0)
	var s := h.flight.s
	check(h.survey.coverage > 0.0 and s.panel == "loose", "independent instrument")
	check(h.command(1, {"op":"save"}) == "", "checkpoint before mapping")
	var initial := h.survey.coverage
	var here := Survey.position(s)
	var site := Survey.pin_id(here)
	check(h.command(2, {"op":"pin","id":site}) == "", "guest places site")
	check(h.command(1, {"op":"pin","id":site}) != "", "no duplicate pin")
	check(h.command(2, {"op":"pin","id":Survey.pin_id(here + Vector2(PI/2.0,0))}) != "", "unexplored site")
	check(h.command(1, {"op":"beam","value":1.5}) != "", "no arbitrary beam")
	var fuel: Array = s.fuel.duplicate()
	for aim: int in [0,1,-1]:
		check(h.command(2, {"op":"beam","value":aim}) == "", "guest steers radar")
		check(h.command(1, {"op":"warp","rate":200}) == "" and h.flight.rate == 1, "both vote")
		check(h.command(2, {"op":"warp","rate":200}) == "", "survey while coasting")
		h.advance((Orbit.metrics(h.flight.s).period + 5.0) / 200.0)
		h.command(2, {"op":"warp","rate":1})
		var lat := Survey.footprint(h.flight.s).y
		for i in range(360):
			var pos := Vector2(deg_to_rad(i), lat)
			check(Survey.known(h.survey.mask, Survey.cell(pos)), "no gaps at 200x")
	check(h.survey.coverage > 0.34 and h.survey.coverage < 0.42, "overlap counted once")
	check(s.fuel == fuel, "scanning preserves delta-v")
	var snap := h.snapshot()
	check(Link.valid_snapshot(snap) and JSON.stringify(snap).length() < Channel.LIMIT/2, "bounded snapshot")
	snap.survey.pins[0].seat = 99
	check(not Link.valid_snapshot(snap) and h.survey.pins[0].seat == 2, "reject invalid markers and isolate host")
	h.command(1, {"op":"hangar"})
	var other := Session.new(work)
	check(other.survey.mask == h.survey.mask and other.survey.pins == h.survey.pins, "new host process restores map")
	check(other.command(1, {"op":"resume"}) == "" and other.survey.coverage > initial, "checkpoint does not undo mapping")
	check(other.command(1, {"op":"unpin","id":site}) == "" and Session.new(work).survey.pins.is_empty(), "persist removal")
	var old := h.archive.read(Archive.COAST)
	old.design.kits.erase(Assembly.kit(old.design,"mapper"))
	Assembly.reconnect(old.design)
	old.design.revision = old.vessel.revision
	old.format = 2
	old.design.version = 2
	old.vessel.erase("beam")
	old.vessel.erase("course")
	h.archive.write(Archive.COAST, old)
	var restored := h.archive.restore(Archive.COAST)
	check(not restored.is_empty() and not restored.flight.radar and restored.flight.s.beam == 0 and restored.flight.s.course == 0, "v2 coast loads without retrofit")


func _initialize() -> void:
	check_design()
	check_world()
	check_coast()
	print(count, " shared surface mapping checks: ", failures, " failures")
	quit(1 if failures else 0)
