extends SceneTree
const Orbit := preload("res://game/model/orbit.gd")

var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		failures += 1


func near(a: float, b: float, tolerance: float, label: String) -> void:
	check(absf(a - b) <= tolerance, label + ": " + str(a) + " vs " + str(b))


func _initialize() -> void:
	for body: String in [Orbit.HOME, Orbit.MOON]:
		var radius := Orbit.radius(body) + 12000.0
		var speed := sqrt(Orbit.mu(body) / radius)
		var s := {"z": 0.0, "vz": 0.0, "x": radius, "y": 0.0, "vx": 0.0, "vy": speed, "time": 0.0, "body": body}
		var period: float = Orbit.metrics(s).period
		var quarter := Orbit.after(s, period / 4.0)
		near(quarter.x, 0.0, 0.000001, "quarter orbit x")
		near(quarter.y, radius, 0.000001, "quarter orbit y")
		check(Orbit.stable(s), "clear, bound orbit")
		var running := s
		for i in range(10000):
			running = Orbit.after(running, period / 100.0)
		near(running.x, radius, 0.00001, "100 orbits x")
		near(running.y, 0.0, 0.001, "100 orbits y")
		near(Orbit.metrics(running).speed, speed, 0.000001, "no energy drift")
		for factor: float in [0.94, 1.19, sqrt(2.0), 1.9, 3.2]:
			s.vy = factor * speed
			var other := Orbit.after(s, 2000.0)
			var original := Orbit.after(other, -2000.0)
			for k: String in ["x", "y", "z", "vx", "vy", "vz"]:
				near(original[k], s[k], 0.0001, body + " reverse " + k)
		check(not Orbit.stable(s), "escape isn't orbit")
	var s := {"z": 0.0, "vz": 0.0, "x": 180000.0, "y": 432000.0, "vx": -87.0, "vy": 112.0,
		"time": 2431.0, "body": Orbit.HOME}
	s.z = 16000.0
	s.vz = -12.0
	s.pitch = 0.32
	s.heading = -0.54
	var initial := s.duplicate()
	Orbit.switch_frame(s)
	var moon := Orbit.moon_at(s.time)
	for k: String in ["x", "y", "z", "vx", "vy", "vz"]:
		near(s[k], initial[k] - moon[k], 1e-8, "body-relative " + k)
	Orbit.switch_frame(s)
	for k: String in ["x", "y", "z", "vx", "vy", "vz"]:
		near(s[k], initial[k], 1e-8, "frame round trip " + k)
	near(s.heading, initial.heading, 1e-10, "heading after frame change")
	near(s.pitch, initial.pitch, 1e-10, "pitch after frame change")
	var polar := {"x": 112000.0, "y": 0.0, "z": 0.0, "vx": 0.0, "vy": 0.0,
		"vz": sqrt(Orbit.MU / 112000.0), "body": Orbit.HOME, "time": 0.0}
	var quarter := Orbit.after(polar, Orbit.metrics(polar).period / 4.0)
	near(quarter.z, 112000.0, 1e-6, "polar orbit")
	near(Orbit.metrics(quarter).inclination, PI / 2.0, 1e-8, "polar inclination")
	var falling := {"z": 0.0, "vz": 0.0, "x": Orbit.R + Orbit.AIR + 200, "y": 0.0, "vx": -100.0,
		"vy": 50.0, "time": 0.0, "body": Orbit.HOME}
	var event := Orbit.next_event(falling, 8.0)
	check(event.kind == "air" and event.dt < 2.0, "air entry")
	near(Orbit.metrics(Orbit.after(falling, event.dt)).alt, Orbit.AIR, 0.000001, "air boundary")
	check_conics()
	print("Orbital mechanics: ", failures, " failures")
	quit(1 if failures else 0)


func check_conics() -> void:
	# Propagate forward and back across the elliptic/parabolic boundary.
	var r := 112000.0
	for e: float in [0.0, 0.5, 0.8, 0.96, 0.989, 0.99999, 1.0, 1.00001, 1.2, 4.0, 22.0]:
		var speed := sqrt(Orbit.MU * (1.0 + e) / r)
		var s := {"x": r, "y": 0.0, "z": 0.0, "vx": 0.0, "vy": speed * 0.6,
			"vz": speed * 0.8, "body": Orbit.HOME, "time": 0.0}
		for seconds: float in [0.001, 3.25, 300.0, 2900.0, 4800.0, 25000.0]:
			var p := Orbit.after(s, seconds)
			var reverse := Orbit.after(p, -seconds)
			var error := Orbit.norm(s.x - reverse.x, s.y - reverse.y, s.z - reverse.z)
			check(error < 0.01, "conic e=%.6f after %.3f s error %.6f m" % [e, seconds, error])
			near(Orbit.metrics(p).pe, 12000.0, 0.0005, "invariant periapsis")
