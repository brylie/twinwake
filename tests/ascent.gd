extends SceneTree
const Flight := preload("res://game/model/flight.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Vehicle := preload("res://game/model/vehicle.gd")

var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		failures += 1


func _initialize() -> void:
	for length: float in [3.8, 2.0, 5.0]:
		var design := Assembly.starter(false)
		design.parts[5].length = length
		var f := Flight.new(design)
		var initial := Vehicle.mass(f.s, f.stages)
		f.control({"op":"ignite"})
		f.advance(1.0)
		check(Orbit.speed(f.s) == 0 and f.s.mode == "spool", "hold down during engine start")
		check(f.control({"op":"stage"}) != "" and f.vote(1,[1],10) != "", "clamps lock staging and warp")
		check(f.control({"op":"cut"}) == "" and f.s.mode == "pad", "abort start")
		f.advance(5.0)
		var before := Vehicle.mass(f.s, f.stages)
		check(f.s.time == 1.0 or is_equal_approx(f.s.time,1.0), "aborted start freezes clock")
		check(before < initial and f.s.throttle == 0.0, "starting costs fuel")
		f.control({"op":"ignite"})
		f.advance(Vehicle.HOLD)
		var cost: float = Vehicle.FLOW * Vehicle.HOLD * 0.5 * (Vehicle.IDLE + f.s.release_power)
		check(absf(before - Vehicle.mass(f.s, f.stages) - cost) < 1e-6, "spool mass flow")
		check(f.s.mode == "ascent" and Orbit.speed(f.s) == 0.0, "release after pressure check")
		f.advance(1.0)
		check(Orbit.speed(f.s) > 1 and Orbit.speed(f.s) < 4, "gentle liftoff")
		f.advance(Vehicle.RAMP)
		before = Vehicle.mass(f.s, f.stages)
		f.advance(1.0)
		check(absf(before - Vehicle.mass(f.s, f.stages) - Vehicle.FLOW) < 1e-6, "full mass flow")
		for i in range(240):
			f.advance(1.0)
			if f.s.mode != "ascent":
				break
		print("Ascent ", length, " m: t=", f.s.time, " fuel=", f.s.fuel, " orbit=", Orbit.metrics(f.s))
		check(Orbit.stable(f.s), "orbit on guidance")
		if f.s.stage == 0:
			check(f.control({"op": "stage"}) == "", "stage")
		check(f.s.stage == 1 and f.s.fuel[0] == 0, "old stage discarded")
		check(f.control({"op": "stage"}) != "", "no ghost stages")
	var raw := Flight.new(Assembly.starter(), false)
	raw.control({"op": "ignite"})
	raw.advance(Vehicle.HOLD + Vehicle.RAMP)
	raw.control({"op": "aim", "pitch": 0.0, "heading": PI / 2})
	raw.advance(2.5)
	check(raw.s.vz > 10, "out-of-plane control")
	raw.control({"op": "cut"})
	raw.advance(130.0)
	check(raw.s.impacted and absf(Orbit.distance(raw.s) - Orbit.R) < 1e-6, "impact at surface")
	print("Ascent: ", failures, " failures")
	quit(1 if failures else 0)
