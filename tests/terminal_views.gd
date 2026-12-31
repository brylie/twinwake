# SPDX-License-Identifier: Apache-2.0
extends "res://tests/waystation_views.gd"
## Follow station upgrades through real recoveries, test the map after
## each return, and load the next shared vehicle from the flight desk.
const Program := Pilot.Program


func select_control(id: String) -> void:
	click(id)
	await draw_frames(3)


func recover_to_map(id: String, p: Dictionary, expected: String) -> void:
	pilot.moments = {}
	pilot.fly(id,p)
	check(not pilot.failures,"safe recovery for "+id)
	if failures: return
	await observe("recovered",1,0.0,"",id+"-safe")
	key(KEY_P)
	await capture(id+"-receipt")
	check("review_tech" in game.view.regions,"Research available after "+id)
	click("review_tech" if id=="depot" else "flight_program")
	game.change_page()
	await draw_frames(4)
	if id=="depot":
		check(game.view.bench.page=="tech","Research after an orbital delivery")
		await capture("depot-tech")
		key(KEY_P)
		await draw_frames(3)
		check(game.view.bench.page=="","Back to mission planning")
	check(game.view.browsing,"returned to map")
	check(game.link.state.research==pilot.host.research and game.link.state.records==pilot.host.records,"A recovered shipment keeps the crew’s research and awards")
	if expected!="": check(game.view.lessons.selected==expected,"return to "+expected)
	await capture(id+"-map")


func exercise() -> void:
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
	pilot.resume_program()
	pilot.recording = true
	root.add_child(game)
	game.set_physics_process(false)
	check(game.link.host(0,"127.0.0.1",work),"Host")
	game.link.authority = pilot.host
	game.link.sync()
	game.change_page()
	await draw_frames(6)
	key(KEY_P)
	await draw_frames()
	await select_control("program:waystation")
	await capture("choose")
	await select_control("brief:depot")
	await select_control("logistics:depot")
	await select_control("ship:bay:add")
	await select_control("ship:item:truss")
	await select_control("ship:stack:pod")
	var plan: Dictionary = game.view.logistics.draft.plan.duplicate(true)
	check(plan.slots==[Cargo.slot("loft","store"),Cargo.slot("truss","store")],"two station components")
	await capture("orbital-kits")
	await select_control("ship:review")
	await capture("kit-review")
	await select_control("ship:dispatch")
	check(game.link.state.design.parts.size()==1 and game.link.state.pending_freight==plan,"Wait for the crew to build the carrier")
	pilot.assemble(Program.freighter(1,plan,"heavy"))
	game.link.sync()
	await draw_frames(3)
	check(Assembly.kit(game.link.state.design,"lander").manifest==plan,"Lark XL mounted")
	await recover_to_map("depot",plan,"pier")
	if failures: return
	await select_control("logistics:pier")
	await select_control("ship:bay:add")
	await select_control("ship:item:mixed")
	await select_control("ship:route:store")
	await select_control("ship:stack:keep")
	plan = game.view.logistics.draft.plan.duplicate(true)
	check(plan.slots==[Cargo.slot("pier","store"),Cargo.slot("mixed","store")],"pier plus provisions")
	await select_control("ship:review")
	await capture("pier-review")
	await recover_to_map("pier",plan,"ferry")
	if failures: return
	await select_control("logistics:stock")
	await capture("terminal")
	await select_control("program:waystation")
	await select_control("brief:courier")
	await select_control("need:annex")
	await capture("via-lab")
	await recover_to_map("annex",Cargo.plan("shell","bench"),"returns")
	if failures: return
	await select_control("program:waystation")
	await select_control("brief:courier")
	await select_control("logistics:courier")
	await capture("empty-freezer")
	check(game.view.logistics.draft.plan.cache,"prepare cases when there are none at the pier")
	await select_control("program:waystation")
	await select_control("brief:ferry")
	await select_control("logistics:ferry")
	await select_control("ship:back:1")
	await select_control("ship:cache")
	await capture("remote-collection")
	plan = game.view.logistics.draft.plan.duplicate(true)
	check(plan.slots[0]==Cargo.slot("mixed","fetch") and plan.cache,"deliver a pallet and refrigerate a case")
	await select_control("ship:review")
	await capture("cold-review")
	await select_control("ship:dispatch")
	await recover_to_map("ferry",plan,"courier")
	if failures: return
	await select_control("logistics:stock")
	await capture("cold-store")
	await select_control("program:waystation")
	await select_control("brief:courier")
	await select_control("prepare")
	check(game.link.state.design.parts.size()==1,"Courier begins with the chosen pod")
	# The map after a recorded delivery runs on the isolated replay host.
	var builder := Pilot.new()
	builder.host = game.link.authority
	builder.assemble()
	check(builder.failures==0,"Build the courier on the recovery map")
	game.link.sync()
	await capture("courier")
	check(game.link.state.assignment=="courier" and Assembly.kit(game.link.state.design,"lander").is_empty(),"light courier")
	await observe("locked",2,0.0,"transfer_cases")
	await observe("tunnel",1)
	key(KEY_R)
	await capture("locker",5)
	var room: Node3D = game.view.scene.operations.hub.terminal
	check(game.view.scene.view_mode=="lockers" and room.transferring,"zoomed into active pair")
	check(room.cold[0].visible and is_equal_approx(room.cold[0].scale.x,1.0/Flight.Payload.CASE_TIME),"sensor follows travel")
	await select_control("locker_bank")
	check(game.view.scene.locker_pair==1,"look across at the far cold store")
	await capture("other-pair",4)
	key(KEY_R)
	await draw_frames(3)
	check(game.view.scene.view_mode=="horizon","return to wide view")
	await observe("cold",1,0.0,"depart")
	await select_control("locker_lens")
	await capture("frozen",4)
	room = game.view.scene.operations.hub.terminal
	check(room.last_count==1 and room.cold[0].visible and not room.transferring,"one cold door marked")
	await recover_to_map("courier",{},"")
	if failures: return
	await select_control("program:waystation")
	await capture("operating")
	await observe("locked",2,0.0,"transfer_cases","pickup")
	await observe("tunnel",2,0.0,"","retrieving")
	await select_control("locker_lens")
	await capture("outbound",4)
	room = game.view.scene.operations.hub.terminal
	check(is_equal_approx(room.cold[0].scale.x,1.0-1.0/Flight.Payload.CASE_TIME),"sensor reverses for pickup")
	await observe("cold",1,0.0,"depart","loaded")
	room = game.view.scene.operations.hub.terminal
	check(room.last_count==0 and not room.cold[0].visible,"cold door clears after pickup")
	await stop_renderer()
	print(shots," terminal views: ",failures," failures")
	quit(int(failures>0))
