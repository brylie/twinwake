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


func gravity_turn() -> void:
	var cargo := Assembly.Cargo.plan("grid","habitat")
	for kind: String in ["starter","polar","heavy"]:
		var design := Vehicle.Program.freighter(1,cargo,"heavy") if kind=="heavy" else Assembly.starter()
		var f := Flight.new(design)
		if kind=="polar": check(f.control({"op":"course","value":90})=="","Select north")
		f.control({"op":"ignite"})
		var peak := 0.0
		var accel := 0.0
		var roll := 0.0
		var high := -1.0
		var low := -1.0
		var reverse := 0.0
		for i in 160*60:
			var last: float = f.s.pitch
			var rate: float = f.s.rcs.pitch_rate
			f.advance(Vehicle.STEP)
			if f.s.mode=="manual": break
			var pitch := rad_to_deg(f.s.pitch)
			peak = maxf(peak,absf(rad_to_deg(f.s.pitch-last))/Vehicle.STEP)
			accel = maxf(accel,absf(rad_to_deg(f.s.rcs.pitch_rate-rate))/Vehicle.STEP)
			roll = maxf(roll,absf(rad_to_deg(f.s.rcs.heading_rate)))
			if high<0 and pitch<80: high = f.s.time
			if low<0 and pitch<25: low = f.s.time
			if f.s.ascent=="turn" and kind=="starter":
				reverse += maxf(0.0,rad_to_deg(f.s.pitch-last))
		print(kind," pitch 80° to 25° in %.2f s, peak %.2f°/s, acceleration %.2f°/s²" % [low-high,peak,accel])
		check(high>Vehicle.HOLD+5 and low-high>7.5,"Clear the tower, then turn progressively")
		check(peak<7.21 and accel<4.01 and roll<20.01,"Bound steering through separation and cutoff")
		check(reverse<0.5,"Starter does not swing back up through the turn")
		check(f.s.mode=="manual" and Orbit.stable(f.s),"Stable insertion for "+kind)
		if kind=="polar": check(absf(Orbit.metrics(f.s).inclination-PI/2)<0.001,"Keep the polar launch plane")


func trim_turn() -> void:
	var f := Flight.new(Vehicle.Program.blueprint("arc", 1), false, "arc")
	f.control({"op":"ignite"})
	for i in 200:
		f.advance(0.1)
		if Orbit.metrics(f.s).alt>240.0: break
	check(f.control({"op":"tip"})=="","Begin a manual turn")
	f.advance(1.0)
	var aim: float = f.s.rcs.pitch
	var angle: float = f.s.pitch
	check(f.control({"op":"throttle","value":0.83})=="","Trim thrust during the turn")
	f.advance(2.0)
	check(f.s.rcs.mode=="ascent" and f.s.rcs.pitch==aim and f.s.pitch<angle-0.1,"Keep pitching smoothly at reduced thrust")
	f.control({"op":"cut"})
	check(f.s.rcs.mode=="hold" and f.s.throttle==0.0,"Explicit cutoff stops the pitch command")


func staged_turn() -> void:
	var design := Vehicle.Program.blueprint("arc",1)
	Assembly.attach(design,"radial")
	var pair := Assembly.kit(design,"radial")
	Assembly.fit_motor(pair,"pipit")
	pair.length = 1.4
	var seconds := 21.0
	var plan := Flight.TestRange.rehearse(design,"arc",seconds,250)
	check(plan.get("turned",false) and plan.splits.size()==1,"rehearse a turn during booster flight")
	if "error" in plan: return
	var f := Flight.new(design,false,"arc")
	check(f.control({"op":"ignite"})=="","light pair for manual arc")
	f.advance(Vehicle.HOLD)
	for tick in roundi(seconds/Vehicle.STEP):
		if not f.s.training.turn and Orbit.metrics(f.s).alt>=250.0:
			check(f.control({"op":"tip"})=="","turn at the range cue")
		if f.s.stage==0 and f.s.fuel[0]==0.0:
			check(f.s.training.turn and f.s.rcs.mode=="hold","burnout arrests the unfinished turn")
			check(f.control({"op":"stage"})=="" and f.control({"op":"throttle","value":1.0})=="","light the next stage")
		f.advance(Vehicle.STEP)
	var peak := Flight.TestRange.coast_peak(f.s,f.stages)
	print("Staged turn · actual %.2f m · range %.2f m" % [peak,plan.peak])
	check(f.s.stage==1 and absf(peak-plan.peak)<maxf(10.0,peak*0.01),"rehearsed arc follows the manual staging attitude")


func _initialize() -> void:
	gravity_turn()
	trim_turn()
	staged_turn()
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
