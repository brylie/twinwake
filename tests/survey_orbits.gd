# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Fly each survey route through the command boundary. No fabricated vessel states.
const Session := preload("res://game/model/session.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const Archive := preload("res://game/model/archive.gd")
const Link := preload("res://game/net/link.gd")
var count := 0
var failures := 0
var h: Session


func check(success: bool, note: String) -> void:
	count += 1
	if not success:
		printerr("FAIL ",note)
		failures += 1


func act(cmd: Dictionary, seat: int = 1) -> bool:
	var error := h.command(seat, cmd)
	check(error == "", str(cmd) + " " + error)
	return error.is_empty()


func warp(seconds: float) -> void:
	act({"op":"warp","rate":200}, 2)
	act({"op":"warp","rate":200})
	h.advance(seconds / 200.0)
	act({"op":"warp","rate":1}, 2)


func survey(course: int) -> void:
	act({"op":"launch","guided":true,"revision":h.design.revision})
	var f := h.flight
	check(h.command(2, {"op":"course","value":30}) != "", "only pilot sets route")
	for bad: Variant in [null, 90.01, 31, -90, 180, "30", []]:
		check(h.command(1, {"op":"course","value":bad}) != "", "reject invalid course")
	act({"op":"course","value":course})
	check(Link.valid_snapshot(h.snapshot()), "valid course")
	act({"op":"ignite"})
	check(h.command(1, {"op":"course","value":30}) != "", "cannot redirect after ignition")
	h.advance(140.0)
	check(Orbit.stable(f.s), "stable insertion " + str(course))
	var a := Orbit.metrics(f.s)
	check(absf(rad_to_deg(a.inclination) - absi(course)) < 0.1, "inclination reached")
	act({"op":"stage"})
	h.advance(3.0)
	var fuel: Array = f.s.fuel.duplicate()
	for aim: int in [0,1,-1]:
		act({"op":"beam","value":aim}, 2)
		warp(a.period + 6.0)
	check(f.s.fuel == fuel, "survey never spends fuel")
	print("Path %d° reached %.4f°, %.4f%% covered" % [course,rad_to_deg(a.inclination), h.survey.coverage*100.0])
	if course != 0:
		if not act({"op":"plan"}):
			return
		var p: Dictionary = f.s.plan
		check(p.kind == "align" and p.dv > 275 and p.duration > 0, "paid plane change")
		check(Archive.valid_plan(p, f.s), "alignment save valid")
		act({"op":"save"})
		var readback := h.archive.restore(Archive.COAST)
		check(not readback.is_empty() and readback.flight.s.course == course and readback.flight.s.plan.kind == "align", "restore plane change")
		act({"op":"arm"})
		h.advance(5.5)
		warp(p.start - f.s.time)
		check(absf(p.start - f.s.time - 5.0) < 0.04, "warp guard")
		h.advance(5.1 + p.duration)
		var b := Orbit.metrics(f.s)
		print("Alignment %.2f m/s → %.5f°, e %.6f, reserve %.2f m/s" % [p.dv,rad_to_deg(b.inclination),b.e,Vehicle.delta_v(f.s,f.stages)])
		check(Orbit.stable(f.s) and b.inclination < 0.01 and b.e < 0.01, "equatorial after finite burn")
		check(f.s.fuel.back() < fuel.back() and f.s.plan.is_empty(), "spent alignment fuel")
		h.advance(2.5)
	if act({"op":"plan"}):
		check(f.s.plan.kind == "transfer" and f.s.plan.pe > Orbit.LUNAR_CLEAR, "Oru still accessible")


func _initialize() -> void:
	var work := OS.get_temp_dir().path_join("twinwake-orbits-%d" % OS.get_process_id())
	h = Session.new(work)
	h.join()
	for course: int in Vehicle.COURSES:
		survey(course)
		act({"op":"hangar"})
		h = Session.new(work)
		h.join()
	check(h.survey.coverage > 0.99999999, "all cells covered")
	for byte: int in h.survey.mask:
		if byte != 255:
			check(false, "gap in survey")
			break
	act({"op":"launch","guided":false,"revision":h.design.revision})
	check(h.command(2,{"op":"course","value":90})!="","only the pilot sets a manual sandbox heading")
	act({"op":"course","value":90})
	act({"op":"ignite"})
	h.advance(Vehicle.HOLD+8.0)
	var s := h.flight.s
	check(s.course==90 and not s.guided and s.mode=="manual","selecting an azimuth never enables ascent assist")
	check(absf(s.heading-Vehicle.ascent_heading(s))<0.01 and absf(s.pitch-PI/2.0)<0.001,"roll north but wait for the pilot to pitch over")
	check(h.command(1,{"op":"course","value":0})!="" and s.course==90,"manual course is fixed at release")
	print(count, " survey orbit checks: ", failures, " failures")
	quit(1 if failures else 0)
