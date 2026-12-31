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


func drag_chart(button: MouseButton, delta: Vector2) -> void:
	var at := Vector2(557,366)
	var down := InputEventMouseButton.new()
	down.position = at
	down.button_index = button
	down.pressed = true
	root.push_input(down,true)
	var motion := InputEventMouseMotion.new()
	motion.relative = delta
	motion.position = at+delta
	root.push_input(motion,true)
	var up := InputEventMouseButton.new()
	up.position = motion.position
	up.button_index = button
	root.push_input(up,true)


func inspect_arc() -> void:
	var saved := f.s.duplicate(true)
	key(KEY_M)
	await capture("altitude-profile",6)
	var chart = game.view.chart
	var curve = chart.trace
	check(chart.profile and curve.history.size()>30,"Opening the chart mid-flight includes the earlier climb")
	check(curve.peak.y>2000 and curve.peak.x>curve.current.x and curve.forecast[-1].y==0,"Peak and ballistic descent to the ocean")
	var at := Vector2(405,338)
	var reading: Vector2 = (at-curve.zero)/curve.scale_px
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = at
	pinch.factor = 1.65
	root.push_input(pinch,true)
	await draw_frames()
	check(chart.zoom>1.5 and (curve.zero+reading*curve.scale_px).distance_to(at)<0.2,"Pinch keeps time and altitude under the pointer")
	var before: Vector2 = chart.pan
	var scroll := InputEventPanGesture.new()
	scroll.position = at
	scroll.delta = Vector2(1,-2)
	root.push_input(scroll,true)
	check(chart.pan!=before,"Two-finger pan")
	key(KEY_C)
	await draw_frames()
	check(chart.zoom==1 and chart.pan==Vector2.ZERO,"Refit the graph")
	key(KEY_H)
	await draw_frames()
	var delta := Vector2(52,-38)
	drag_chart(MOUSE_BUTTON_LEFT,delta)
	check(not chart.profile and chart.pan==delta and chart.frame==Basis.IDENTITY,"Left drag translates the entire orbital view")
	key(KEY_F)
	await capture("local-horizon")
	var ship: Vector2 = chart.project(f.s.x,f.s.y,f.s.z)
	check(chart.following and chart.zoom>10 and ship.distance_to(chart.center())<0.1,"Follow resolves altitude at local scale")
	var frame: Basis = chart.frame
	drag_chart(MOUSE_BUTTON_RIGHT,Vector2(70,53))
	await draw_frames()
	check(chart.frame!=frame and chart.project(f.s.x,f.s.y,f.s.z).distance_to(ship)<0.1,"Turn around the ship in follow mode")
	key(KEY_C)
	key(KEY_T)
	await draw_frames()
	check(chart.system and not chart.following and chart.zoom==1,"Star system opens at full extent")
	key(KEY_T)
	await draw_frames()
	check(not chart.system and not chart.profile,"System toggle returns to the orbit")
	key(KEY_M)
	await draw_frames()
	check(f.s==saved and not game.view.mapping,"No input to the live ship from any map camera")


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
	check(game.link.state.design.parts.size()==1 and game.link.state.design.parts[0].kind=="command","A single starting pod")
	click("build:nose")
	await capture("nose-placement")
	click("socket:0")
	await draw_frames()
	click("release")
	await draw_frames()
	click("build:tank")
	await draw_frames()
	click("socket:2")
	await capture("first-tank")
	click("release")
	await draw_frames()
	click("fit_motor:swift")
	await draw_frames()
	click("release")
	await capture("need-parachutes")
	check("build:chute" in game.view.regions and "launch" not in game.view.regions,"Assembly checklist stays open until fitted")
	click("build:chute")
	await capture("fitted")
	click("guidance")
	await draw_frames()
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
	await inspect_arc()
	advance(24)
	await capture("falling")
	click("guide:release_pod")
	advance(0.7)
	await draw_frames()
	click("guide:deploy")
	advance(3)
	await capture("small-canopy")
	advance(1.2)
	await draw_frames()
	var released = game.view.scene.debris
	var near: float = released.position.length()
	advance(0.25)
	await draw_frames()
	check(is_instance_valid(released) and released.position.length()>near and released.visible,"Same mesh keeps falling through the old five-second cutoff")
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
	var flown: Dictionary = game.link.state.design.duplicate(true)
	click("keep_rocket")
	await capture("edge-kit")
	check(game.link.state.assignment=="edge" and game.link.state.design==flown, "Adapt the previous launch vehicle without changing its dimensions")
	click("build:shield")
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
	click("program")
	await draw_frames()
	click("return_program")
	await capture("resume-build")
	check(game.link.state.assignment=="edge" and "launch" in game.view.regions and Assembly.kit(game.link.state.design,"bay").is_empty(),"Return to the crew's own unfinished Edge of space design")
	click("program")
	await draw_frames()
	click("free_flight")
	await draw_frames()
	check(Assembly.kit(game.link.state.design,"bay").payload=="relay","Free flight keeps its own draft")
	print(shots," flight program views: ",failures," failures")
	quit(1 if failures else 0)
