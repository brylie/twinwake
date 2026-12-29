extends SceneTree
## Exercise the same pilot command path with several plausible family edits.
const Assembly := preload("res://game/model/assembly.gd")
const Flight := preload("res://game/model/flight.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")

var failures := 0
var count := 0


func _initialize() -> void:
	for shape: Array in [[2.4, 1.6, 3.8, 2.0], [1.0, 1.2, 1.0, 1.2],
			[5.0, 2.6, 5.0, 2.6], [3.0, 2.4, 3.1, 1.9],
			[1.8, 1.4, 4.0, 2.3], [3.4, 2.2, 2.2, 1.5], [2.4, 1.6, 0.0, 0.0]]:
		exercise(shape)
	for pair: Array in [[1.0,1.2], [4.1,1.6], [5.0,2.6]]:
		exercise([2.4,1.6,3.8,2.0,pair[0],pair[1]])
	exercise([2.4,1.6,0.0,0.0,3.2,1.2])
	print(count, " resized rocket flights: ", failures, " failures")
	quit(1 if failures else 0)


func execute_plan(f: Flight) -> String:
	for op: String in ["plan", "arm"]:
		var reason := f.control({"op": op})
		if reason != "":
			return reason
	var duration: float = f.s.plan.duration
	f.advance(5.5)
	var coast: float = f.s.plan.start - f.s.time
	var vote := f.vote(1, [1], 200)
	if vote != "":
		return vote
	f.advance(coast / 200.0 + duration + 6.0)
	return ""


func exercise(shape: Array) -> void:
	var design := Assembly.starter(shape.size() > 4)
	if shape.size() > 4:
		var pair := Assembly.kit(design, "radial")
		pair.length = shape[4]
		pair.diameter = shape[5]
	design.parts[2].length = shape[0]
	design.parts[2].diameter = shape[1]
	if shape[2] == 0:
		design.parts.resize(4)
		Assembly.reconnect(design)
	else:
		design.parts[5].length = shape[2]
		design.parts[5].diameter = shape[3]
	var f := Flight.new(design)
	count += 1
	var diameter: float = Assembly.geometry(design).width
	if shape.size() > 4:
		diameter = sqrt(diameter**2 + 2.0*shape[5]**2)
	if not is_equal_approx(f.stages[0].diameter,diameter):
		printerr("FAIL frontal diameter ", shape)
		failures += 1
		return
	f.control({"op": "ignite"})
	f.advance(210)
	if not Orbit.stable(f.s):
		printerr("FAIL parking orbit ", shape, " ", Orbit.metrics(f.s))
		failures += 1
		return
	while f.s.stage + 1 < f.stages.size():
		f.control({"op": "stage"})
		f.advance(3)
	var reason := execute_plan(f)
	if reason == "":
		f.vote(1, [1], 200)
		f.advance(14)
		reason = execute_plan(f)
	if reason != "" or Objectives.completed(f.events) != 4 or not Orbit.stable(f.s):
		printerr("FAIL mission ", shape, " ", reason, " ", Orbit.metrics(f.s))
		failures += 1
		return
	var reserve := Flight.Vehicle.delta_v(f.s, f.stages)
	if reserve > 100.0:
		reason = execute_plan(f)
		if reason == "":
			f.vote(1, [1], 200)
			f.advance(14)
			f.vote(1, [1], 200)
			f.advance(160)
		if reason != "" or f.s.recovery.phase != "splash" or Objectives.completed(f.events) != 6:
			printerr("FAIL recovery ", shape, " ", reason, " ", f.s.recovery, " ", f.s.body)
			failures += 1
			return
	print("OK ", shape, " lunar reserve ", roundi(reserve), " m/s, ", f.s.recovery.phase)
