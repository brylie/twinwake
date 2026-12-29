extends SceneTree
const Flight := preload("res://game/model/flight.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")

var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		failures += 1


func fast(f: Flight) -> void:
	check(f.vote(1, [1, 2], 200) == "" and f.rate == 1, "one vote waits")
	check(f.vote(2, [1, 2], 200) == "" and f.rate == 200, "warp with agreement")
	for i in range(6000):
		f.advance(1.0 / 60.0)
		if f.rate == 1:
			return
	check(false, "automatic slowdown")


func perform(f: Flight) -> bool:
	var reason := f.control({"op": "plan"})
	if reason != "":
		check(false, reason)
		return false
	var plan: Dictionary = f.s.plan.duplicate(true)
	print(plan.kind, ": ", plan.dv, " m/s at ", plan.start, " for ", plan.duration, " s. Predicted Pe ", plan.pe)
	check(f.control({"op": "arm"}) == "", "arm")
	f.advance(5.5)
	fast(f)
	check(absf(plan.start - f.s.time - Flight.GUARD) < Flight.STEP, "stop five seconds before burn")
	f.advance(5.1)
	check(f.s.mode == "burn" and f.rate == 1, "ignition")
	check(absf(f.events.back().time - plan.start) < 1e-6, "exact maneuver epoch")
	f.advance(plan.duration)
	check(f.s.throttle == 0.0 and f.s.mode == "manual", "engine cutoff")
	var predicted := Orbit.after(plan.departure, f.s.time - plan.departure.time)
	check(Orbit.norm(predicted.x - f.s.x, predicted.y - f.s.y, predicted.z - f.s.z) < 1, "prediction within 1 m")
	return true


func _initialize() -> void:
	var f := Flight.new(Assembly.starter())
	f.advance(10.0)
	check(f.s.time == 0.0 and f.s.throttle == 0.0 and f.events.is_empty(), "pad hold")
	check(f.control({"op": "ignite"}) == "", "ignite")
	f.advance(48.0)
	check(f.s.ascent == "coast" and f.s.stage == 1, "lateral separation before ascent coast")
	fast(f)
	check(absf(f.s.insert_at - f.s.time - Flight.GUARD) < Flight.STEP, "insertion guard")
	f.advance(30.0)
	check(Orbit.stable(f.s), "orbit after insertion")
	check(f.control({"op": "stage"}) == "", "separate")
	f.advance(2.5)
	if not perform(f):
		quit(1)
		return
	fast(f)
	check(f.s.body == Orbit.HOME, "stop before SOI")
	print("SOI guard ", f.s.time, " ", Orbit.boundary(f.s, "enter"))
	f.advance(6.0)
	check(f.s.body == Orbit.MOON and f.rate == 1, "encounter at 1x")
	print("Encounter ", Orbit.metrics(f.s))
	if not perform(f):
		quit(1)
		return
	check(Objectives.completed(f.events) == 4, "lunar mission completed")
	check(Orbit.stable(f.s), "orbit bounded by Oru SOI")
	print("Lunar orbit ", Orbit.metrics(f.s))
	if not perform(f):
		quit(1)
		return
	fast(f)
	f.advance(11.0)
	check(f.s.body == Orbit.HOME and f.s.recovery.phase == "inbound", "exit lunar frame")
	print("Return arc ", Orbit.metrics(f.s))
	check(f.control({"op": "release_pod"}) == "", "release capsule")
	f.advance(3.0)
	fast(f)
	check(absf(Orbit.next_event(f.s, 6.0).dt - Flight.GUARD) < Flight.STEP, "reentry guard")
	for i in range(80):
		f.advance(3.0)
		print("Recovery at %.1f m, %.1f m/s, %.1f kg ablator, %s" % [Orbit.metrics(f.s).alt, Orbit.speed(f.s), f.s.recovery.ablator, f.s.recovery.phase])
		if f.s.impacted or f.s.recovery.phase == "splash":
			break
	check(f.s.recovery.drogue > f.s.recovery.released and f.s.recovery.mains > f.s.recovery.drogue, "chute order")
	check(f.s.recovery.ablator > 0.0 and f.s.recovery.ablator < 36.0, "ablative cooling")
	check(f.s.recovery.phase == "splash" and not f.s.impacted, "soft splashdown")
	check(Objectives.completed(f.events) == 6 and f.s.recovery.speed <= 12.0, "mission recovered")
	print("Water contact ", f.s.recovery.speed, " m/s")
	print("Mission events ", f.events)
	print("Guided mission: ", failures, " failures")
	quit(1 if failures else 0)
