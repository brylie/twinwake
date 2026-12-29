extends SceneTree
## Check the planner at different phases, parking altitudes and propellant loads.
const Planner := preload("res://game/model/planner.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Flight := preload("res://game/model/flight.gd")

var failures := 0
var count := 0


func _initialize() -> void:
	for altitude: float in [8300.0, 12000.0, 17500.0, 22000.0, 24900.0]:
		for epoch: float in [0.0, 999.0, 38100.0, 750000.0]:
			for length: float in [1.0, 2.4, 5.0]:
				check_window(altitude, epoch, length)
	print(count, " transfer windows: ", failures, " failures")
	quit(1 if failures else 0)


func check_window(alt: float, epoch: float, length: float) -> void:
	count += 1
	var d := Assembly.starter(false)
	d.parts[2].length = length
	var f := Flight.new(d, false)
	f.control({"op": "ignite"})
	f.manual()
	f.separate()
	f.s.time = epoch
	f.s.x = Orbit.R + alt
	f.s.vy = sqrt(Orbit.MU / f.s.x)
	var plan := Planner.plan(f.s, f.stages)
	if "error" in plan or plan.start < epoch + 10 or plan.pe < Orbit.LUNAR_CLEAR:
		printerr("FAIL at ", [alt, epoch, length], ": ", plan.get("error", plan))
		failures += 1
		return
	var arrival := Planner.predict_entry(plan.departure, 3800.0)
	f.s.merge(arrival, true)
	f.s.fuel[f.s.stage] -= plan.duration * Flight.Vehicle.FLOW
	var capture := Planner.plan(f.s, f.stages)
	if "error" in capture or not Orbit.stable(capture.departure):
		printerr("FAIL capture ", [alt, epoch, length], ": ", capture.get("error", capture))
		failures += 1
