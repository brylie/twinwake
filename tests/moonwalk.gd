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
	host.debug_shortcuts = true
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


func walk_past_radio() -> void:
	var host := Session.new()
	host.debug_shortcuts = true
	check(host.command(1,{"op":"rover_lab"})=="" and host.command(1,{"op":"step_out"})=="","Leave Trail at Lark")
	if failures: return
	var e: Dictionary = host.flight.s.expedition
	var walker: Dictionary = e.walkers["1"]
	var origin := Walk.position(walker)
	for direction: Vector2 in [Vector2.UP,Vector2.DOWN]:
		for i in 700:
			if direction==Vector2.UP and walker.z< -150.0: break
			if direction==Vector2.DOWN and walker.z>origin.y-1.0: break
			host.command(1,Hiker.stride(direction,true))
			host.advance(0.12)
		host.command(1,Hiker.stride(Vector2.ZERO))
		host.advance(1.6)
		if direction==Vector2.UP:
			check(walker.z< -150 and e.rover.odometer==0,"Walk across the radio fringe with a parked rover")
			host.join()
			valid(host,"Guest arriving while the host is beyond radio range")
			host.leave()
	check(host.command(1,{"op":"step_in"})=="","Walk back through the fringe and board")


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
	check(Hiker.gather(host),"Collect a hopper before levelling")
	for i in range(2):
		check(host.command(i+1,{"op":"step_out"})=="","Both leave")
		check(Hiker.go(host,i+1,Tools.point(e,"level",i,true)),"Stand at "+str(i))
	if failures: return
	var op := {"op":"use_tool","tool":"level","index":0}
	check(host.command(1,op)=="","Begin placing")
	check(host.command(2,{"op":"use_tool","tool":"level","index":1})!="","Only one leveller")
	host.advance(0.7)
	check(e.build.stage=="plan","Timeout cancels work")
	check(Hiker.work(host,1,"level",0),"Survey a foundation")
	for i in 2: check(Hiker.pave(host,i+1,i),"Set six foundation blocks on side "+str(i))
	if failures: return
	var w: Dictionary = e.walkers["1"]
	check(not Hiker.work(host,1,"driver",0,0.3) and w.result=="Too loose","Undertorque")
	check(not Hiker.work(host,2,"driver",1,2.7) and e.walkers["2"].result=="Too tight","Overtorque")
	for tool: String in ["driver","mount","mount","mount","welder"]:
		if tool=="mount" and e.walkers["1"].bundle<0:
			check(host.command(1,{"op":"use_tool","tool":"welder","index":0})!="","A bare frame cannot be welded")
			for i in 2:
				check(Hiker.stock(host,i+1,i),"Fetch a different case for each suit")
				if failures: return
		elif tool in ["mount","welder"]:
			for i in 2:
				check(Hiker.go(host,i+1,Tools.point(e,tool,i,true)),"Move to separate "+tool+" sites")
				if failures: return
		for tick in range({"driver":15,"mount":ceili(Tools.SECONDS.mount*10),"welder":21}[tool]):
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


func case_handoff() -> void:
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	check(Hiker.gather(host),"Mine before carrying parts")
	check(host.command(1,{"op":"step_out"})=="","start a build")
	for job: Array in Hiker.steps(e).slice(0,9)+[["take",0],["mount",0]]:
		check(Hiker.go(host,1,Tools.point(e,job[0],job[1],true)) and Hiker.work(host,1,job[0],job[1]),"fit "+str(job))
	if failures: return
	var first: Dictionary = e.walkers["1"]
	check(first.bundle==0 and e.build.courses==[1,0],"one cartridge used")
	check(host.command(1,{"op":"hop"})!="" and host.command(1,{"op":"step_in"})!="","carrying occupies both hands")
	check(host.command(1,{"op":"use_tool","tool":"mount","index":0,"course":0})=="" and first.tool=="","ignore stale repeat from cartridge one")
	check(Hiker.go(host,1,Tools.point(e,"mount",0,true)),"approach the next track")
	for tick in 14:
		check(host.command(1,{"op":"use_tool","tool":"mount","index":0,"course":1})=="","advance second cartridge")
		host.advance(0.1)
	var stroke: float = e.build.feed[0]
	host.save_building()
	host.save_building(true)
	check(host.building.build.feed[0]==stroke,"A moving feed never rewinds after a fine save")
	check(host.command(1,{"op":"put_down"})!="" and first.bundle==0,"cannot put down the case with a tool engaged")
	check(host.command(1,{"op":"release_tool"})=="" and stroke>0.4,"pause partway along the rail")
	host.advance(0.5)
	check(first.tool=="" and e.build.feed[0]==stroke,"ratchet retains work without a trigger")
	check(host.command(1,{"op":"put_down"})=="" and first.bundle<0,"set case down")
	var p := Tools.point(e,"take",0)
	check(p.distance_to(Walk.position(first))<0.65,"case at boots")
	var saved := Session.BuildRecord.capture(e)
	check(Session.BuildRecord.valid(saved),"mid-install save")
	var original := e.duplicate(true)
	Session.BuildRecord.restore(original,saved,23.0)
	check(Tools.point(original,"take",0)==p and original.build.courses==[1,0] and original.build.feed[0]==stroke,"drop, travel and material count survive reload")
	var remote := saved.duplicate(true)
	remote.build.dropped[0] = {"x":-608.5,"z":840.25}
	check(Session.BuildRecord.valid(remote),"Keep a case set down beyond base radio")
	Session.BuildRecord.restore(original,remote,23.0)
	check(Hiker.Expedition.map_radius(original)>Tools.point(original,"take",0).length(),"Show remote supplies even after everyone returns")
	var wire: Dictionary = JSON.parse_string(JSON.stringify(host.snapshot()))
	wire.vessel.expedition.build.dropped = remote.build.dropped
	check(Link.valid_snapshot(wire),"A distant drop keeps both astronauts connected")
	remote.build.dropped[0].x = Ground.MAX_COORDINATE+1.0
	check(not Session.BuildRecord.valid(remote),"Reject invalid drop coordinates")
	var legacy := saved.duplicate(true)
	legacy.build.erase("dropped")
	legacy.build.erase("courses")
	legacy.build.erase("feed")
	legacy.build.seams = [0]
	check(Session.BuildRecord.valid(legacy),"accept the previous builder format")
	Session.BuildRecord.restore(original,legacy,23.0)
	check(original.build.courses==[3,0],"existing sealed side remains closed")
	var bad := saved.duplicate(true)
	bad.build.courses = [4,0]
	check(not Session.BuildRecord.valid(bad),"rejected fictitious material")
	bad = saved.duplicate(true)
	bad.build.feed = [1.01,0]
	check(not Session.BuildRecord.valid(bad),"rejected impossible feed travel")
	bad = saved.duplicate(true)
	bad.build.seams = [0]
	check(not Session.BuildRecord.valid(bad),"cannot seal an incomplete side")
	check(Hiker.go(host,1,Tools.point(e,"driver",1,true)),"make space for a partner")
	check(host.command(2,{"op":"step_out"})=="","second suit takes over")
	var approach := p+(p-Ground.site_at(e.site)-Plan.offset(e.layout,e.project)).normalized()*0.79
	check(Hiker.go(host,2,approach) and Hiker.work(host,2,"take",0),"pick up the case where the first suit set it down")
	if failures: return
	check(e.walkers["2"].bundle==0 and e.build.dropped[0].is_empty(),"one owner")
	bad = host.snapshot()
	bad.vessel.expedition.walkers["1"].bundle = 0
	check(not Link.valid_snapshot(bad),"cannot duplicate case ownership")
	check(Hiker.go(host,2,Tools.point(e,"mount",0,true)),"partner visits interrupted work")
	check(host.command(2,{"op":"use_tool","tool":"mount","index":0})=="" and absf(e.walkers["2"].age-1.4)<0.001,"resume at partial cartridge")
	host.advance(0.20)
	check(host.building.build.feed[0]>=stroke,"Second suit resumes the same feed on disk")
	host.leave()
	check(e.build.feed[0]>stroke,"guest disconnect keeps additional travel")
	check(host.command(1,{"op":"recover_seat"})=="","recover offline astronaut")
	check(e.build.courses==[1,0] and Tools.next(e,"1",0)=="take","unspent materials return to pallet")
	check(Hiker.stock(host,1,0) and Hiker.work(host,1,"mount",0),"pick up remaining stock")
	check(e.build.courses==[2,0],"resume at second cartridge")
	host.join()
	valid(host,"After handoff")


func resume_lab() -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-builder-%d" % OS.get_process_id())
	var host := Session.new(folder)
	host.debug_shortcuts = true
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
	other.debug_shortcuts = true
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
	next.debug_shortcuts = true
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
	corrupt.debug_shortcuts = true
	check(corrupt.damaged_building and corrupt.command(1,cmd)=="","A damaged lab opens in memory")
	corrupt.advance(0.5)
	check(FileAccess.get_file_as_bytes(path)==original,"Preserve unreadable original")


func instruments() -> void:
	for tool: String in Tools.TARGET:
		for i in 2:
			var t := Tools.mark(tool,i)
			var dial := Tools.dial(tool,i,t)
			check(dial.y>0 and dial.y<dial.x and dial.x<dial.z and dial.z<1,"reachable "+tool)
			check(absf(Tools.reading(tool,i,t)-Tools.TARGET[tool][i])<0.0001,"scale "+tool)
			for j in 121:
				var age: float = j*Tools.SECONDS[tool]/120.0
				dial = Tools.dial(tool,i,age)
				check(dial.x>=0 and dial.x<=1 and (dial.x>=dial.y and dial.x<=dial.z)==Tools.matched(tool,i,age),"display and physics agree "+tool)
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	check(Hiker.gather(host),"Gather the material for both welds")
	host.command(1,{"op":"step_out"})
	for job: Array in Hiker.steps(e):
		check(Hiker.go(host,1,Tools.point(e,job[0],job[1],true)),"weld station "+str(job))
		if job[0]=="welder":
			check(host.command(1,{"op":"use_tool","tool":"welder","index":job[1],"reverse":true})!="","cannot reverse a weld")
			check(not Hiker.work(host,1,"welder",job[1],0.93),"partial bead")
			check(e.build.feed[job[1]]>0.4 and job[1] not in e.build.seams,"unsealed partial seam recorded")
			check(Hiker.work(host,1,"welder",job[1],1.16),"finish only the remaining length")
		else: check(Hiker.work(host,1,job[0],job[1]),"prepare fitting "+str(job))
	check(e.build.feed==[0.0,0.0] and e.build.stage=="ready","both welds complete")


func seal_recovery() -> void:
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	check(Hiker.gather(host),"Prepare stock for the greenhouse")
	check(host.command(2,{"op":"plan_site","kind":"garden","revision":0,"spec":e.layout.garden.duplicate()})=="","Select the glass kit")
	check(e.project=="garden" and host.command(2,{"op":"step_out"})=="","Guest prepares to seal")
	if failures: return
	var w: Dictionary = e.walkers["2"]
	for job: Array in Hiker.steps(e):
		var i: int = job[1]
		check(Hiker.go(host,2,Tools.point(e,job[0],i,true)),"Go to "+str(job))
		if failures: return
		if job[0]!="pressure":
			check(Hiker.work(host,2,job[0],i),"Prepare seal "+str(job))
			continue
		var pump := {"op":"use_tool","tool":"pressure","index":i}
		var vent := pump.duplicate()
		vent.reverse = true
		check(not Hiker.work(host,2,"pressure",i,0.65) and w.result=="Missed band","Low reading leaves joint open")
		check(host.command(2,{"op":"use_tool","tool":"pressure","index":i,"reverse":1})!="","Reject a malformed direction")
		for tick in 38:
			check(host.command(2,pump)=="","Pump")
			host.advance(0.1)
		check(w.age==Tools.SECONDS.pressure and w.tool=="pressure" and i not in e.build.seams,"The stop never falsely seals a joint")
		check(host.command(2,vent)=="","Reverse at full travel")
		host.advance(0.2)
		check(w.reverse and absf(w.age-Tools.SECONDS.pressure+0.1)<0.0001,"Venting travels at half rate")
		valid(host,"Valve vents")
		for tick in 46:
			if Tools.matched("pressure",i,w.age): break
			host.command(2,vent)
			host.advance(0.1)
		check(host.command(2,{"op":"release_tool"})=="" and w.result=="Seal holds","Recover an overshoot at seal "+str(i))
		check(not w.reverse and e.build.seams.count(i)==1,"Stow the valve after a single seal")
	check(e.build.stage=="ready","Independent seal targets allow commissioning")


func _initialize() -> void:
	independent()
	walk_past_radio()
	site_plans()
	fasteners()
	case_handoff()
	instruments()
	seal_recovery()
	resume_lab()
	print(checks," moonwalk checks: ",failures," failures")
	quit(int(failures>0))
