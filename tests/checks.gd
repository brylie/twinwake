extends SceneTree
const Assembly := preload("res://game/model/assembly.gd")
const Flight := preload("res://game/model/flight.gd")
const Session := preload("res://game/model/session.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Vehicle := preload("res://game/model/vehicle.gd")

var failures := 0
var count := 0


func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		printerr("FAIL: ", label)
		failures += 1


func near(a: float, b: float, tolerance: float, label: String) -> void:
	check(absf(a - b) <= tolerance, label + ": " + str(a) + " vs " + str(b))


func _initialize() -> void:
	dimensions()
	equipment()
	rebuild()
	commands()
	rotations()
	observations()
	time()
	spacewalk()
	suit_reach()
	missed_window()
	boundaries()
	print(count, " assembly, authority, EVA and clock checks: ", failures, " failures")
	quit(1 if failures else 0)


func dimensions() -> void:
	var d := Assembly.starter(false)
	var tank: Dictionary = d.parts[2]
	var before := Assembly.geometry(d)
	tank.length = 4.0
	tank.diameter = 2.0
	near(Assembly.fuel_kg(tank), 2000 * PI, 1e-8, "volume × density")
	near(Assembly.dry_kg(tank), 40 + 200 * PI, 1e-8, "dry tank")
	var after := Assembly.geometry(d)
	near(after.ports[2], before.ports[2], 1e-10, "unchanged upper port")
	near(after.ports[3] - before.ports[3], 1.6, 1e-10, "lower port follows length")
	near(after.height - before.height, 1.6, 1e-10, "stack follows length")
	tank.diameter = 1.2
	near(Assembly.fuel_kg(tank), 720 * PI, 1e-8, "diameter squared")
	var f := Flight.new(d)
	var mass := Vehicle.mass(f.s, f.stages)
	var first_stage := Vehicle.delta_v(f.s, f.stages)
	var totals := Assembly.geometry(d)
	near(mass, totals.dry + totals.fuel, 1e-7, "wet mass matches stage budgets")
	f.separate()
	near(Assembly.ideal_delta_v(d), first_stage + Vehicle.delta_v(f.s, f.stages), 1e-8, "ideal staged budget")
	near(mass - Vehicle.mass(f.s, f.stages), f.stages[0].dry + f.stages[0].fuel, 1e-7, "stage drops dry mass and fuel")
	var encoded := JSON.stringify(d, "", false, true)
	check("mesh" not in encoded and "connections" in encoded, "save parameters and edges only")
	check(Assembly.decode(JSON.parse_string(encoded)) == d, "round trip")
	var invalid := d.duplicate(true)
	invalid.connections[0].top_of = 7
	check(Assembly.decode(invalid).is_empty(), "invalid edge")
	invalid = d.duplicate(true)
	invalid.parts[3].id = 3
	check(Assembly.decode(invalid).is_empty(), "duplicate ID")
	invalid = d.duplicate(true)
	invalid.parts[2].length = INF
	check(Assembly.decode(invalid).is_empty(), "nonfinite dimensions")
	invalid = d.duplicate(true)
	invalid.version += 1
	check(Assembly.decode(invalid).is_empty(), "future design version")
	for v: Variant in [null, [], {}, 0, "rocket", {"version": 1, "revision": 0}]:
		check(Assembly.decode(v).is_empty(), "malformed design")
	var stages := Assembly.stages(d)
	var engine := d.parts[stages[1].part_count - 1] as Dictionary
	check(engine.kind == "engine" and stages[0].part_count == d.parts.size(), "stage visibility")


func commands() -> void:
	var host := Session.new()
	check(host.command(2, {"op": "reserve", "id": 3}) != "", "unknown crew")
	host.join()
	var original := host.design.duplicate(true)
	check(host.command(1, {"op": "reserve", "id": 3}) == "", "take lock")
	for cmd: Dictionary in [
		{}, {"op": []}, {"op": "resize"}, {"op": "resize", "id": 3, "length": 6, "diameter": 1.5},
		{"op": "resize", "id": 3, "length": NAN, "diameter": 1.5},
		{"op": "resize", "id": 3, "length": "2.0", "diameter": 1.5},
		{"op": "insert", "revision": 2, "kind": "tank", "slot": 2},
		{"op": "insert", "revision": 1, "kind": "jet", "slot": 2},
		{"op": "insert", "revision": 1, "kind": "engine", "slot": 1.25},
		{"op": "delete", "id": 1}, {"op": "reserve", "id": -1},
		{"op": "launch", "revision": 1, "guided": "yes"},
		{"op": "launch", "revision": 0, "guided": true}]:
		check(host.command(1, cmd) != "", "bad edit " + str(cmd))
	for cmd: Dictionary in [{"op": "delete", "id": 3}, {"op": "pass"},
			{"op": "resize", "id": 3, "length": 2, "diameter": 2},
			{"op": "insert", "revision": 1, "kind": "engine", "slot": 3},
			{"op": "launch", "revision": 1, "guided": true}, {"op": "resume"}]:
		check(host.command(2, cmd) != "", "unauthorized edit " + str(cmd))
	check(host.design == original, "invalid commands are atomic")
	host.command(1, {"op": "delete", "id": 3})
	check(host.command(1, {"op": "launch", "revision": 2, "guided": true}) != "", "reject missing tank")
	host.command(1, {"op": "insert", "kind": "tank", "slot": 2, "revision": 2})
	check(host.design.parts[2].id == original.next_id and host.design.parts[3].id == 4, "stable IDs")
	host.command(1, {"op": "pass"})
	host.command(2, {"op": "launch", "revision": 3, "guided": false})
	check(host.locks.is_empty() and host.phase == "flight", "launch clears reservations")
	host.advance(12.5)
	check(host.flight.s.time == 0.0 and host.flight.s.mode == "pad", "pad does not burn automatically")
	check(host.command(1, {"op":"ignite"}) != "" and host.command(2, {"op":"stage"}) != "", "pad interlocks")
	check(host.command(2, {"op":"ignite"}) == "" and host.command(2, {"op":"ignite"}) != "", "one ignition by pilot")
	var vessel := host.flight.s.duplicate(true)
	for cmd: Dictionary in [{"op": "launch"}, {"op": "throttle", "value": -1},
			{"op": "throttle", "value": 1.2}, {"op": "throttle", "value": INF},
			{"op": "warp", "rate": "200"}, {"op": "warp", "rate": 100000},
			{"op": "aim", "pitch": 2}, {"op": "aim", "pitch": PI + 1, "heading": 0},
			{"op": "aim", "pitch": 0, "heading": NAN}, {"op": "eva"}, {"op": "repair"}]:
		check(host.command(2, cmd) != "", "invalid flight command " + str(cmd))
	check(host.command(1, {"op": "stage"}) != "", "pilot is exclusive")
	check(host.flight.s == vessel, "invalid controls leave state untouched")
	host.leave()
	check(host.pilot == 1 and host.flight.s.throttle == 0, "pilot disconnect cuts manual thrust")


func parking() -> Session:
	var h := Session.new()
	h.join()
	h.command(1, {"op": "launch", "revision": 1, "guided": true})
	h.command(1, {"op": "ignite"})
	h.advance(137)
	return h


func time() -> void:
	var h := parking()
	var f := h.flight
	check(f.vote(1, h.crew, 10) == "" and f.rate == 1, "first vote pending")
	check(f.vote(1, h.crew, 10) == "" and f.rate == 1, "no double vote")
	check(f.vote(2, h.crew, 200) == "" and f.rate == 1 and f.votes.size() == 1, "replace rate proposal")
	check(f.vote(1, h.crew, 200) == "" and f.rate == 200, "unanimous agreement")
	var fuel: Array = f.s.fuel.duplicate()
	var predicted := Orbit.after(f.s, 1000)
	h.advance(5.0)
	near(f.s.x, predicted.x, 0.0001, "exact accelerated coast")
	near(f.s.time, predicted.time, 1e-7, "one clock")
	check(f.s.fuel == fuel, "no warp fuel")
	check(f.vote(2, h.crew, 1) == "" and f.rate == 1 and f.votes.is_empty(), "guest can stop")
	f.vote(1, h.crew, 50)
	h.command(1, {"op": "stage"})
	check(f.votes.is_empty() and f.vote(2, h.crew, 200) != "", "stage cooldown")
	h.advance(2.1)
	f.vote(1, h.crew, 50)
	f.vote(2, h.crew, 50)
	h.command(1, {"op": "throttle", "value": 0.1})
	check(f.rate == 1 and f.vote(1, h.crew, 200) != "", "powered warp interlock")
	h.command(1, {"op": "cut"})
	f.vote(1, h.crew, 50)
	f.vote(2, h.crew, 50)
	h.leave()
	check(f.rate == 1 and f.votes.is_empty(), "disconnect cancels warp")
	f.vote(1, h.crew, 10)
	check(f.rate == 10, "solo agreement")
	h.join()
	check(f.rate == 1 and f.votes.is_empty(), "reconnect cancels warp")


func spacewalk() -> void:
	var h := parking()
	var f := h.flight
	f.vote(2, h.crew, 10)
	for id in [1, 2]:
		check(h.command(id, {"op": "eva"}) == "", "EVA available")
		check(h.command(id, {"op": "repair"}) != "", "no repair from hatch")
	check(f.eva.suits.size() == 2 and f.votes.is_empty(), "two crew outside")
	for cmd: Dictionary in [{"op": "throttle", "value": 1.0}, {"op": "stage"}, {"op": "warp", "rate": 10},
			{"op": "move", "x": -8888, "y": 1, "z": 1}, {"op": "plan"}, {"op": "save"}]:
		check(h.command(1, cmd) != "", "spacewalk interlock")
	var suit: Dictionary = f.eva.suits["2"]
	var old: float = suit.x
	var hatch_z: float = suit.z
	h.command(2, {"op": "move", "x": 1, "y": 0, "z": 0})
	h.advance(0.5)
	near(suit.vx, 1.85 * 0.24, 1e-5, "pack stops thrust after input expires")
	var drift: float = suit.x
	h.advance(1.0)
	near(suit.x - drift, suit.vx, 1e-5, "free inertial drift")
	near(suit.z, hatch_z, 1e-5, "no forced angular path")
	h.command(2, {"op": "brake"})
	h.advance(1.0)
	check(suit.vx == 0.0 and suit.x > old, "brake stabilizes suit")
	h.command(2, {"op": "approach"})
	h.command(1, {"op": "approach"})
	h.advance(5.0)
	var w: Dictionary = f.s.work
	check(h.command(1,{"op":"reserve_power"})=="","operator connects reserve")
	check(h.command(2,{"op":"inspect"})=="","technician traces the feed")
	var tools := preload("res://tests/tools.gd")
	check(tools.align(h,1),"Follow the physical alignment mark")
	check(h.command(1,{"op":"brace"})=="","operator braces")
	check(h.command(2,{"op":"fit_tool"})=="","technician seats the crank")
	check(tools.use(h,1,2),"operator and technician keep the load in bounds")
	check(h.command(2,{"op":"remove_tool"})=="" and w.packed,"portable tool stowed")
	check(h.command(1,{"op":"restore_power"})=="" and f.s.panel=="fixed","operator tests")
	check(f.s.science.has(Orbit.HOME) and h.command(2, {"op": "sample"}) == "", "guest science")
	near(f.s.science.Ardin.gravity, Orbit.MU / Orbit.distance(f.s) ** 2, 1e-8, "measured gravity")
	h.leave()
	check(f.eva.suits.size() == 1 and "1" in f.eva.suits, "no orphan suits")
	h.command(1, {"op": "board"})
	check(f.restriction() != "" and f.eva.suits["1"].mode == "board", "pilot waits until hatch reached")
	h.advance(5.0)
	check(f.restriction() == "", "flight unlocked")


func suit_reach() -> void:
	for tank: float in [1.2, 1.6, 2.6]:
		for booster: float in [1.2, 2.6]:
			var design := Assembly.starter(false)
			design.parts[2].diameter = tank
			design.parts[5].diameter = booster
			var f := Flight.new(design)
			var eva := f.eva
			for seat in [1, 2]:
				eva.exit_pod(seat, f.ports.back(), f.stages[0].diameter)
				var who := str(seat)
				var suit: Dictionary = eva.suits[who]
				suit.z = -3.0
				suit.y = Flight.Spacewalk.HATCH - eva.panel_at
				near(eva.distance(who), sqrt(suit.x ** 2 + (3.0 + tank / 2.0 + 0.1) ** 2), 1e-5, "range across hull")
				check(not eva.near_panel(seat), "panel inaccessible from opposite side")
				eva.move(seat, {"op": "approach"})
			for i in range(720):
				eva.advance(Flight.STEP)
			for seat in [1, 2]:
				check(not eva.suits[str(seat)].auto and eva.near_panel(seat), "reach resized tank from back")


func boundaries() -> void:
	for kind: String in ["air", "exit", "impact"]:
		var f := Flight.new(Assembly.starter(), false)
		f.control({"op":"ignite"})
		f.manual()
		var outbound := kind == "exit"
		f.s.body = Orbit.HOME if kind == "air" else Orbit.MOON
		f.s.throttle = 0.0
		f.s.x = Orbit.R + Orbit.AIR + 2000.0 if kind == "air" else Orbit.SOI - 1800.0 if outbound else Orbit.LUNAR_R + 2000.0
		f.s.vx = 160.0 if outbound else -160.0
		check(f.vote(1, [1], 200) == "", "allow approach " + kind)
		for i in range(60):
			f.advance(Flight.STEP)
			if f.rate == 1:
				break
		check(f.rate == 1 and not f.s.impacted, "slow before " + kind)
		var event := Orbit.next_event(f.s, 6.0)
		check(event.kind == kind and absf(event.dt - Flight.GUARD) < Flight.STEP, "guard boundary " + kind)
		var epoch: float = f.s.time + event.dt
		f.advance(5.05)
		if kind == "air":
			check(Orbit.metrics(f.s).alt < Orbit.AIR and f.vote(1, [1], 50) != "", "no air warp")
			check(f.events.back().id == "entry", "atmospheric entry event")
		elif kind == "exit":
			check(f.s.body == Orbit.HOME, "escaped to Ardin frame")
		else:
			check(f.s.impacted and absf(Orbit.distance(f.s) - Orbit.LUNAR_R) < 1e-6, "lunar impact")
		near(f.events.back().time, epoch, 1e-6, "exact " + kind + " epoch")


func missed_window() -> void:
	var h := parking()
	var f := h.flight
	f.control({"op": "stage"})
	h.advance(2.5)
	check(f.control({"op": "plan"}) == "", "plan without arming")
	var fuel: Array = f.s.fuel.duplicate()
	var predicted := Orbit.after(f.s, f.s.plan.start - f.s.time)
	f.vote(1, h.crew, 200)
	f.vote(2, h.crew, 200)
	h.advance(8)
	check(f.s.plan.is_empty() and f.rate == 1, "preview expires unarmed")
	check(fuel == f.s.fuel and Orbit.stable(f.s), "no surprise burn")
	check(f.s.time >= predicted.time and f.s.time < predicted.time + 4, "normal time at unarmed window")
	check(f.control({"op": "plan"}) == "" and f.s.plan.start - f.s.time > 1000, "plan next window")
	check(f.control({"op": "arm"}) == "", "arm second window")
	f.vote(1, h.crew, 200)
	f.vote(2, h.crew, 200)
	f.control({"op": "cancel"})
	check(f.s.plan.is_empty() and f.rate == 1 and f.s.throttle == 0, "disarm while coasting")


func rebuild() -> void:
	var host := Session.new()
	host.join()
	check(host.command(2, {"op": "empty"}) != "", "only host can empty hangar")
	host.command(2, {"op": "reserve", "id": 3})
	check(host.command(1, {"op": "empty"}) != "", "reserve protects against empty")
	host.command(2, {"op": "release"})
	check(host.command(1, {"op": "empty"}) == "" and host.design.parts.is_empty(), "start empty")
	var old_id: int = host.design.next_id
	var kinds := ["nose", "command", "tank", "engine", "decoupler", "tank", "engine"]
	for i in range(kinds.size()):
		var player := i % 2 + 1
		var issue := host.command(player, {"op": "insert", "kind": kinds[i], "slot": i, "revision": host.design.revision})
		check(issue == "", "crew snap " + kinds[i])
		host.command(player, {"op": "release"})
	check(host.design.parts[0].id == old_id and host.design.connections.size() == 6, "rebuild unique ids and edges")
	check(Assembly.check(host.design) == "", "crew-built stack ready")
	var highest: int = host.design.parts.back().id
	host.command(1, {"op": "starter"})
	check(host.design.parts[0].id > highest and Assembly.check(host.design) == "", "starter fresh ids")
	check(host.command(2, {"op": "assist", "enabled": false}) != "", "assist needs pilot")
	host.command(1, {"op": "assist", "enabled": false})
	check(not host.snapshot().guided, "assist visible to both")


func equipment() -> void:
	var h := Session.new()
	h.join()
	var pair := Assembly.kit(h.design, "radial")
	var total := Assembly.geometry(h.design)
	var f := Flight.new(h.design, false)
	near(Vehicle.mass(f.s, f.stages), total.fuel + total.dry, 1e-6, "wet mass with both boosters and equipment")
	check(Assembly.decode(JSON.parse_string(JSON.stringify(h.design, "", false, true))) == h.design, "mounted part edges survive save")
	check(h.command(2, {"op": "reserve", "id": pair.id}) == "", "shared side mount lock")
	check(h.command(1, {"op": "delete", "id": pair.id}) != "", "other player cannot remove side boosters")
	check(h.command(2, {"op": "resize", "id": pair.id, "length": 2.0, "diameter": 1.4}) == "", "resize pair")
	near(Assembly.fuel_kg(pair), 2 * 500.0 * PI * 0.7 ** 2 * 2.0, 1e-6, "paired capacity")
	check(h.command(2, {"op": "delete", "id": pair.id}) == "" and Assembly.stages(h.design).size() == 2, "remove pair")
	check(h.command(1, {"op": "attach", "kind": "radial", "revision": 3}) == "", "reinstall radial kit")
	check(h.command(1, {"op": "attach", "kind": "radial", "revision": 4}) != "", "prevent duplicate")
	f.control({"op":"ignite"})
	f.advance(Vehicle.HOLD + Vehicle.RAMP)
	var loaded := Vehicle.mass(f.s, f.stages)
	f.advance(1.0)
	near(loaded - Vehicle.mass(f.s, f.stages), 2.0 * Vehicle.FLOW, 0.0001, "two engines burn")
	for expected: String in ["core", "upper"]:
		check(f.control({"op":"stage"}) == "", "manual separation")
		check(f.stages[f.s.stage].kind == expected and f.s.throttle == 0.0, "new stage ready")


func rotations() -> void:
	var h := parking()
	var f := h.flight
	var angle: float = f.s.heading
	check(f.control({"op": "retrograde"}) == "" and f.s.heading == angle, "no instant reversal")
	f.advance(0.4)
	check(absf(f.s.heading) > 0.04 and absf(f.s.heading) < 0.25, "angular acceleration")
	check(f.vote(1, h.crew, 10) != "" and f.control({"op": "ignite"}) != "", "turning interlocks")
	f.advance(5.0)
	check(absf(f.s.heading) > 3.14 and not Flight.Attitude.turning(f.s), "retrograde stabilization")
	f.control({"op": "prograde"})
	f.advance(5.0)
	check(absf(f.s.heading) < 0.001 and absf(f.s.rcs.heading_rate) < 0.001, "prograde stabilization")


func observations() -> void:
	var h := parking()
	var f := h.flight
	check(h.command(2, {"op":"observe", "kind":"unknown"}) != "", "validate observation target")
	for kind: String in ["storm", "lightning", "aurora", "reefs", "sunrise"]:
		check(h.command(2, {"op":"observe", "kind":kind}) == "", "guest chooses " + kind)
		if f.watch.is_empty():
			return
		var before := f.s.duplicate(true)
		var predicted: float = f.watch.time
		check(h.snapshot().watch == f.watch and f.rate == 1, "shared watch at normal speed")
		check(h.command(1, {"op":"observe", "kind":kind}) != "", "existing target protected")
		check(f.vote(1, h.crew, 200) == "" and f.rate == 1, "watch with pending vote")
		check(f.vote(2, h.crew, 200) == "" and f.rate == 200, "watch requires both players")
		h.advance((predicted - f.s.time - Flight.GUARD) / 200.0 + 0.01)
		near(f.s.time,predicted - Flight.GUARD + 0.01,0.0001,"early clock guard")
		check(f.rate == 1 and f.vote(1,h.crew,200) != "", "observation at normal time")
		h.advance(predicted-f.s.time)
		var coast := Orbit.after(before,predicted-before.time)
		near(f.s.x,coast.x,0.0001,"no teleport")
		check(f.s.fuel == before.fuel, "watch never burns fuel")
		if kind == "sunrise":
			near(Flight.Solar.star(f.s).visible,0.5,0.0001,"solar disk half visible")
			check(Flight.Solar.star(Orbit.after(f.s,1.0)).visible > 0.5,"rising rather than setting")
		elif kind == "lightning":
			near(Flight.Skywatch.pulse(f.watch.sector, f.s.time), 0.079, 0.0001, "over a storm during a flash")
			var axis := Flight.Skywatch.storm(f.watch.sector, f.s.time)
			var sun := Flight.Solar.star(f.s)
			check(axis.dot(Vector3(sun.x,sun.y,sun.z)) < -0.18, "storm on the dark side")
		elif kind in Flight.Skywatch.SIGHTS:
			near(angle_difference(Flight.Skywatch.SIGHTS[kind],Orbit.metrics(f.s).angle),0.0,0.00001,"aligned with " + kind)
			check((Flight.Solar.star(f.s).visible > 0.0) == (kind == "reefs"), "suitable lighting for " + kind)
		else:
			near(angle_difference(Flight.Skywatch.longitude(f.watch.sector,f.s.time),Orbit.metrics(f.s).angle),0.0,0.00001,"aligned with the storm")
		h.advance(12.1)
		check(f.watch.is_empty() and f.restriction() == "", "watch ends")
	h.command(1, {"op":"observe", "kind":"storm"})
	check(h.command(2, {"op":"observe", "kind":"cancel"}) == "" and f.watch.is_empty(),"either seat ends the watch")
