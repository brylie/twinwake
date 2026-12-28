# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Controlled entry trajectories exercise pilot interlocks and failure modes
## in addition to the complete mission with the default recovery computer.
const Flight := preload("res://game/model/flight.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Recovery := preload("res://game/model/recovery.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ",label)
		failures += 1


func inbound(omit: String = "") -> Flight:
	var design := Assembly.starter(false)
	if omit != "":
		design.kits.erase(Assembly.kit(design,omit))
		Assembly.reconnect(design)
	var f := Flight.new(design,false)
	f.control({"op":"ignite"})
	f.manual()
	f.separate()
	f.s.merge({"time":1500.0, "x":Orbit.R + 6630.0, "vx":-162.0, "vy":748.0, "panel":"loose"}, true)
	f.s.recovery.phase = "inbound"
	f.control({"op":"retrograde"})
	return f


func _initialize() -> void:
	var manual := inbound()
	check(manual.control({"op":"deploy"}) != "", "no chutes on the attached service stage")
	check(manual.control({"op":"release_pod"}) == "", "release equipment")
	check(manual.control({"op":"release_pod"}) != "", "release only once")
	check(manual.control({"op":"deploy"}) != "", "refuse unsafe drogue")
	check(manual.control({"op":"auto_chutes", "enabled":1}) != "", "require boolean")
	check(manual.control({"op":"auto_chutes", "enabled":false}) == "", "manual mode")
	check(manual.spacewalk(1,{"op":"eva"}) != "", "no crew exit during entry")
	check(manual.control({"op":"throttle","value":1.0}) != "", "no engine on capsule")
	check(manual.vote(1,[1],50) != "", "cannot accelerate through separation")
	var initial := Recovery.mass(manual.s)
	for i in range(1200):
		manual.advance(0.25)
		if Recovery.can_deploy(manual.s):
			var drogue: bool = manual.s.recovery.drogue < 0
			check(manual.control({"op":"deploy"}) == "", "pilot deploys a safe canopy")
			if drogue:
				check(manual.control({"op":"deploy"}) != "", "wait for mains envelope")
			else:
				check(manual.control({"op":"deploy"}) != "", "no duplicate mains")
		if manual.s.impacted or manual.s.recovery.phase == "splash":
			break
	check(manual.s.recovery.mains > manual.s.recovery.drogue and manual.s.recovery.drogue > 1500,"drogue then mains")
	check(manual.s.recovery.phase == "splash" and not manual.s.impacted,"manual chute recovery")
	check(manual.s.recovery.ablator > 0 and manual.s.recovery.ablator < Recovery.ABLATOR,"partial ablation")
	check(absf(initial - Recovery.mass(manual.s) - (Recovery.ABLATOR-manual.s.recovery.ablator)) < 0.00001,"ablator removed from capsule mass")
	for kind: String in ["shield","chute"]:
		var unsafe := inbound(kind)
		unsafe.advance(180.0)
		check(unsafe.s.impacted and unsafe.s.recovery.phase != "splash", "unsafe without " + kind)
		check(unsafe.events.back().id == ("heat" if kind == "shield" else "impact"), "separate cause of failure " + kind)
	var late := inbound()
	late.advance(2.0)
	check(Recovery.capsule(late.s), "automatic release at entry")
	late.control({"op":"auto_chutes","enabled":false})
	late.advance(120.0)
	check(late.s.impacted and late.s.recovery.drogue < 0.0,"manual setting respected")
	print("Capsule and parachutes: ",failures," failures")
	quit(1 if failures else 0)
