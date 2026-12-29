# SPDX-License-Identifier: Apache-2.0
extends "res://tests/views.gd"
## Real mouse / keyboard inputs, local throwaway campaign and native renderer.
const Program := Flight.Program
const Lessons := preload("res://game/ui/mission_panel.gd")


func check_spacing() -> void:
	# Measure the real font and word breaks, including a two-stop return flight.
	var p := Assembly.Cargo.plan("grid","fuel",2)
	p.slots[1].route = "fetch"
	var longest := Program.steps({"ops":{"manifest":p}})
	check(longest.size()==16,"Multistop checklist")
	for id: String in Program.FLIGHTS:
		var spec: Dictionary = Program.FLIGHTS[id]
		var steps: Array = longest if id in ["heavy","depot","fuel","annex","returns"] else spec.steps
		var top := 98.0+steps.size()*Lessons.row_pitch(steps.size())
		var footer := Lessons.checklist_footer(steps.size())
		var crew_lines: int = game.view.wrap_lines(spec.crew,359,14).size()
		var reasons := [spec.why]
		for step: String in steps: reasons.append(Program.STEPS[step][1])
		for reason: String in reasons:
			var rows: int = game.view.wrap_lines(reason,359,15).size()
			var bottom := top+47+19*rows+7+18*(crew_lines-1)
			check(bottom<=footer-14,id+" checklist fits: "+reason)
		var award_lines: int = game.view.wrap_lines(spec.award,359,15).size()
		check(top+47+19*(award_lines-1)<=footer-70,id+" award clears metrics")
		check(99+footer+53<699,id+" checklist clears clock")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Temp view directory")
	root.add_child(game)
	game.set_physics_process(false)
	await capture("invite")
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.link.show_program = true
	game.change_page()
	await capture("missions")
	click("brief:land")
	await capture("prerequisites")
	check("prepare" not in game.view.regions,"locked landing")
	click("need:station")
	await capture("harbor-brief")
	click("brief:hop")
	await draw_frames()
	click("prepare")
	await capture("trainer")
	click("kit:chute")
	await capture("fitted")
	click("launch")
	f = game.link.authority.flight
	game.change_page()
	await capture("training-pad",6)
	key(KEY_P)
	await capture("checklist")
	check_spacing()
	click("predict")
	await draw_frames()
	click("answer:0")
	await capture("prediction")
	click("close")
	await draw_frames()
	click("guide:ignite")
	advance(22.0)
	await capture("still-climbing")
	advance(24)
	await capture("falling")
	click("guide:release_pod")
	advance(0.7)
	await draw_frames()
	click("guide:deploy")
	advance(3)
	await capture("small-canopy")
	for i in range(120):
		if Flight.Recovery.can_deploy(f.s): break
		advance(0.5)
	await draw_frames()
	click("guide:deploy")
	advance(200)
	await capture("first-splash")
	click("guide:debrief")
	await capture("debrief")
	check("hop" in game.link.authority.records,"earned first flight")
	click("flight_program")
	game.change_page()
	await capture("next-flight")
	click("prepare")
	await capture("edge-kit")
	click("kit:shield")
	await capture("need-fuel")
	click("part:"+str(game.link.state.design.parts[2].id))
	await draw_frames()
	for i in range(6):
		click("plus:length")
		await draw_frames(1)
	await capture("longer-tank")
	check("launch" in game.view.regions,"upgraded budget")
	click("program")
	await draw_frames()
	click("free_flight")
	await draw_frames()
	click("modules")
	await capture("modules")
	click("kit:bay")
	await draw_frames()
	click("cargo:relay")
	await capture("load-kite")
	check(Assembly.kit(game.link.state.design,"bay").payload=="relay","satellite loaded")
	print(shots," flight program views: ",failures," failures")
	quit(1 if failures else 0)
