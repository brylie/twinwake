# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Driver := preload("res://tests/driver.gd")
const Hiker := Driver.Hiker
const Session := Hiker.Session
const Rover := Hiker.Rover
const Walk := Hiker.Walk
const Ground := Hiker.Ground
const Tools := Hiker.Tools
const Plan := Tools.Plan
const Link := preload("res://game/net/link.gd")
var checks := 0
var failures := 0


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",msg)


func valid(host: Session, msg: String) -> void:
	var wire: Dictionary = JSON.parse_string(JSON.stringify(host.snapshot()))
	check(Link.valid_snapshot(wire),msg+" can travel over TCP")


func start(exercise: String="practice", site: int=0) -> Session:
	var host := Session.new()
	host.join()
	check(host.command(1,{"op":"rover_lab","exercise":exercise,"site":site})=="","Open field")
	host.advance(0.5)
	valid(host,exercise)
	return host


func independent() -> void:
	var host := start()
	var e: Dictionary = host.flight.s.expedition
	var r: Dictionary = e.rover
	var gas := {"op":"drive_rover","gas":1,"turn":0,"brake":false}
	check(host.command(1,{"op":"step_out","seat":2})=="" and "1" in e.walkers,"Only my own suit")
	var w: Dictionary = e.walkers["1"]
	check(Walk.position(w).x<0 and Rover.mass(r)==361 and r.away==1,"Orange suit leaves left seat and releases 135 kg")
	check(host.command(1,gas)!="" and host.command(2,gas)=="","A passenger can drive while the pilot walks")
	check(host.command(1,{"op":"step_out"})!="","No duplicate suit")
	check(host.command(2,{"op":"tow"})!="","No towing past a moonwalker")
	check(host.command(1,{"op":"use_tool","tool":"core","index":3})!="","Cannot reach a distant rock")
	check(host.command(1,{"op":"hop"})=="","Hop off a still boot")
	check(host.command(1,{"op":"hop"})!="","No double jump")
	var y: float = w.h
	host.advance(0.47)
	check(absf(w.h-y-Walk.HOP*0.47+Ground.G*0.47*0.47/2)<0.0001,"Same gravity as the lander")
	check(host.command(1,{"op":"step_in"})!="","No boarding in the air")
	for k in range(12):
		host.command(2,gas)
		host.advance(0.1)
	check(host.command(2,{"op":"step_out"})!="","No stepping off a moving rover")
	check(w.grounded and absf(w.h-y)<0.0001,"Land in place")
	check(Hiker.go(host,1,Walk.PAD_ROCK+Vector2.RIGHT*1.53),"Walk to nearby sample")
	var initial := Rover.position(r)
	for i in range(21):
		check(host.command(1,{"op":"use_tool","tool":"core","index":3})=="","Live corer")
		check(host.command(2,gas)=="","Simultaneous driving")
		host.advance(0.09)
		valid(host,"Core")
	check(host.command(1,{"op":"use_tool","tool":"core","index":3})=="","Complete coring")
	host.advance(0.13)
	var driven := Rover.position(r).distance_to(initial)
	print("Travel during coring ",driven," m, cores ",e.cores," samples ",e.samples)
	check(e.cores==[3] and e.samples.is_empty() and driven>2.0 and r.speed>1 and e.walkers["1"].vx==0,"Independent geology and driving")
	check(host.command(1,{"op":"step_in"})!="","No remote boarding")
	check(Hiker.go(host,1,Walk.sensor(3)+Vector2(0,1.35)),"Walk around the rock")
	check(Hiker.work(host,1,"sensor",3) and e.sensors==[3],"Install the seismometer")
	var near := Rover.initial("empty")
	near.x = Walk.sensor(3).x
	check(Tools.vibration(near,3)==0,"No motion, no signal")
	near.speed = 3.0
	var pass_by := Tools.vibration(near,3)
	near.cargo = "habitat"
	check(Tools.vibration(near,3)>pass_by and pass_by>0,"Heavier load transmits more vibration")
	near.x += 30.0
	check(Tools.vibration(near,3)<pass_by,"Signal diminishes with distance")
	near.grounded = false
	check(Tools.vibration(near,3)==0,"No signal over a free-fall arc")
	check(host.command(1,{"op":"use_tool","tool":"sensor","index":3})!="","No duplicate instrument")
	check(host.command(2,{"op":"step_out"})=="","Two free suits")
	check(Rover.mass(r)==226 and r.away==3,"Empty seats have no crew mass")
	var second: Dictionary = e.walkers["2"]
	check(host.command(2,{"op":"stride","east":NAN,"south":0,"fast":true})!="","Reject a malformed input")
	check(host.command(2,Hiker.stride(Vector2.ONE,true))=="","Walk independently")
	host.advance(1.1)
	check(second.ttl==0 and second.vx==0 and second.vz==0 and second.metres<1.0,"Stale suit stops")
	valid(host,"Separate suits")
	var parked := Walk.position(second)
	host.leave()
	host.advance(0.4)
	host.join()
	check(Walk.position(e.walkers["2"])==parked and e.sensors==[3],"Rejoin in the same boots")
	check(host.command(1,{"op":"recover_seat"})!="","A connected partner cannot be recalled")
	host.leave()
	check(host.command(1,{"op":"recover_seat"})=="" and e.walkers.keys()==["1"],"Host can safely continue alone")
	check(Hiker.board(host,1) and Rover.mass(r)==496,"Walk back to stopped Trail")


func site_plans() -> void:
	for legacy: bool in [true,false]:
		var layout := Plan.default_layout(legacy)
		check(Plan.issue(layout)=="","Existing plan works "+Plan.issue(layout))
	for i in range(3):
		var host := start("builder",i)
		var e: Dictionary = host.flight.s.expedition
		var copy: Dictionary = e.layout.duplicate(true)
		for spec: Variant in [[NAN,0,0],[0,4,0],[12,0,0],[-6.5,-1.5,1.0],[0,-4,0],[2,-9.5,0],null,[1,2]]:
			check(host.command(2,{"op":"plan_site","kind":"habitat","revision":0,"spec":spec})!="","Invalid footprint rejected")
		check(e.layout==copy,"Bad edits are never applied")
		var edit := {"op":"plan_site","kind":"habitat","revision":0,"spec":[8.5,-2.5,-PI/4]}
		check(host.command(2,edit)=="" and e.layout.habitat[0]==8.5,"Partner plans habitat")
		check(host.command(1,edit)!="","Stale draft refused")
		valid(host,"New layout")
		for kind: String in ["habitat","grid","garden"]:
			check(e.project==kind,"Next kit "+kind)
			check(host.command(1,{"op":"test_kit"})!="","Cannot skip foundations")
			check(Hiker.assemble(host,1),"Assemble "+kind+" at "+str(i))
			if failures: return
			valid(host,"Built "+kind)
			check(Driver.configure(host) or e.phase=="build","Run "+kind+" test")
			check(host.command(2,{"op":"plan_site","kind":kind,"revision":e.plan_revision,"spec":copy[kind]})!="","Anchored modules cannot move")
			valid(host,"Completed "+kind)
		check(e.phase=="return" and e.modules.size()==3,"Three buildings in one exercise")
		check(host.command(1,{"op":"hangar"})=="" and host.outpost==Session.Outpost.initial(),"Independent lab")


func fasteners() -> void:
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	for i in range(2):
		check(host.command(i+1,{"op":"step_out"})=="","Both leave")
		check(Hiker.go(host,i+1,Tools.point(e,"level",i,true)),"Stand at "+str(i))
	if failures: return
	var op := {"op":"use_tool","tool":"level","index":0}
	check(host.command(1,op)=="","Begin placing")
	check(host.command(2,{"op":"use_tool","tool":"level","index":1})!="","Only one leveller")
	host.advance(0.7)
	check(e.build.stage=="plan","Timeout cancels work")
	check(Hiker.work(host,1,"level",0),"Place a foundation")
	var w: Dictionary = e.walkers["1"]
	check(not Hiker.work(host,1,"driver",0,0.3) and w.result=="Too loose","Undertorque")
	check(not Hiker.work(host,2,"driver",1,2.7) and e.walkers["2"].result=="Too tight","Overtorque")
	for tool: String in ["driver","welder"]:
		for tick in range(15 if tool=="driver" else 21):
			for i in range(2):
				check(host.command(i+1,{"op":"use_tool","tool":tool,"index":i})=="","Separate "+tool)
			host.advance(0.1)
			valid(host,"Paired "+tool)
		for i in range(2): host.command(i+1,{"op":"release_tool"})
	check(e.build.stage=="ready" and e.modules.is_empty(),"No building before seal check")
	check(host.command(2,{"op":"test_kit"})=="","Both start the plant while outside")
	valid(host,"Boots on ground")
	Driver.configure(host)
	check(e.modules==["habitat"] and e.phase=="build" and e.walkers.size()==2,"Astronauts stay outside for next kit")


func resume_lab() -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-builder-%d" % OS.get_process_id())
	var host := Session.new(folder)
	var cmd := {"op":"rover_lab","exercise":"builder","site":1}
	check(host.command(1,cmd)=="","Build in Frost Hollow")
	var e: Dictionary = host.flight.s.expedition
	check(Hiker.assemble(host,1,false),"Assemble the habitat before leaving")
	if failures: return
	host.advance(0.5)
	check(not host.archive.exists(Session.Archive.PROGRAM),"Build lab never writes campaign data")
	var saved := host.archive.read(Session.Archive.BUILDER)
	check(Session.BuildRecord.valid(saved) and saved.build.stage=="ready","Welds survive a mid-test quit")
	var other := Session.new(folder)
	check(other.command(1,{"op":"rover_lab","exercise":"builder","site":2})=="","Reopen the original site")
	e = other.flight.s.expedition
	check(e.site==1 and e.walkers.is_empty() and e.build.stage=="ready","No stale triggers or positions")
	other.join()
	valid(other,"Ready to retest")
	check(other.command(1,{"op":"test_kit"})=="" and Driver.configure(other),"Retest and commission the habitat")
	check(Hiker.assemble(other,2,false) and Driver.configure(other),"Add the power plant")
	check(Hiker.assemble(other,2,false) and Driver.configure(other),"Add grow beds")
	check(other.command(1,{"op":"hangar"})=="","Back to campus")
	var next := Session.new(folder)
	next.command(1,cmd)
	next.join()
	valid(next,"All lab buildings")
	check(next.flight.s.expedition.modules==["habitat","grid","garden"],"Return with three buildings")
	check(next.command(2,{"op":"restart_lab","fresh":true})!="","Guest cannot clear a lab")
	check(next.command(1,{"op":"restart_lab","fresh":true})=="" and next.flight.s.expedition.modules.is_empty(),"Host can restart")
	var bad := saved.duplicate(true)
	bad.layout.grid = [0,0,0]
	next.archive.write(Session.Archive.BUILDER,bad)
	var path := folder.path_join(Session.Archive.BUILDER)
	var original := FileAccess.get_file_as_bytes(path)
	var corrupt := Session.new(folder)
	check(corrupt.damaged_building and corrupt.command(1,cmd)=="","A damaged lab opens in memory")
	corrupt.advance(0.5)
	check(FileAccess.get_file_as_bytes(path)==original,"Preserve unreadable original")


func _initialize() -> void:
	independent()
	site_plans()
	fasteners()
	resume_lab()
	print(checks," moonwalk checks: ",failures," failures")
	quit(int(failures>0))
