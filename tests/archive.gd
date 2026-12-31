extends SceneTree
const Session := preload("res://game/model/session.gd")
const Archive := preload("res://game/model/archive.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Flight := preload("res://game/model/flight.gd")

var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: ", label)
		failures += 1


func act(host: Session, op: String) -> void:
	var reason := host.command(1, {"op": op})
	check(reason == "", op + " " + reason)


func _initialize() -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-archive-%d" % OS.get_process_id())
	var host := Session.new(folder)
	host.command(1, {"op": "reserve", "id": 6})
	host.command(1, {"op": "resize", "id": 6, "length": 3.7, "diameter": 1.9})
	act(host, "save_design")
	var fresh := Session.new(folder)
	act(fresh, "load_design")
	check(host.design == fresh.design and fresh.locks.is_empty(), "design recovery")
	fresh.command(1, {"op": "launch", "revision": 2, "guided": true})
	act(fresh, "ignite")
	check(fresh.command(1, {"op": "save"}) != "", "reject powered save")
	fresh.advance(133.0)
	act(fresh, "stage")
	fresh.advance(3.0)
	act(fresh, "plan")
	act(fresh, "arm")
	fresh.advance(5.5)
	act(fresh, "save")
	var school := Session.new(folder, false, true)
	var draft := school.design.duplicate(true)
	check(school.command(1, {"op":"resume"}).contains("Free flight") and school.phase == "hangar" and school.design == draft, "Sandbox save cannot silently leave the program")
	check(school.command(1, {"op":"assignment", "id":""}) == "", "Choose sandbox")
	act(school, "resume")
	check(school.assignment == "" and school.phase == "flight", "Explicit Free flight can open the same save")
	var resume := Session.new(folder)
	act(resume, "resume")
	if resume.flight == null:
		quit(1)
		return
	check(resume.flight.rate == 1 and resume.flight.votes.is_empty() and resume.pilot == 1, "fresh clock")
	check(resume.flight.s.plan.armed and resume.flight.s.revision == 2, "armed resume")
	for key: String in ["x", "y", "z", "vx", "vy", "vz", "time"]:
		check(absf(fresh.flight.s[key] - resume.flight.s[key]) < 1e-8, "preserve " + key)
	resume.command(1, {"op": "warp", "rate": 200})
	check(resume.command(1, {"op": "save"}) != "", "no saving at warp")
	resume.advance(12.0)
	resume.command(1, {"op": "warp", "rate": 200})
	resume.advance(14.0)
	check(resume.flight.s.body == Orbit.MOON, "arrived after restoring")
	act(resume, "plan")
	act(resume, "arm")
	resume.advance(5.5)
	act(resume, "save")
	var lunar := Session.new(folder)
	act(lunar, "resume")
	if lunar.flight == null:
		quit(1)
		return
	lunar.command(1, {"op": "warp", "rate": 200})
	lunar.advance(11.0)
	check(lunar.archive.exists(Archive.RECORD), "record persisted automatically")
	var final_host := Session.new(folder)
	act(final_host, "record")
	check(final_host.flight != null and Objectives.completed(final_host.flight.events) == 4, "completed events persisted")
	var bad := lunar.archive.read(Archive.COAST)
	bad.vessel.fuel[2] = -1.0
	lunar.archive.write(Archive.COAST, bad)
	check(lunar.archive.restore(Archive.COAST).is_empty(), "reject impossible fuel")
	bad.format = 99
	lunar.archive.write(Archive.COAST, bad)
	check(lunar.archive.restore(Archive.COAST).is_empty(), "reject incompatible version")
	check(lunar.archive.restore(Archive.RECORD).size() == 2, "campaign and record independent")
	act(final_host, "plan")
	act(final_host, "arm")
	final_host.advance(5.5)
	act(final_host, "save")
	var back := Session.new(folder)
	act(back, "resume")
	if back.flight == null:
		quit(1)
		return
	check(back.flight.s.plan.kind == "return" and back.flight.s.plan.armed, "return plan persistence")
	for duration: float in [21, 14, 160]:
		check(back.command(1, {"op": "warp", "rate": 200}) == "", "coast on return")
		back.advance(duration)
	check(back.archive.exists(Archive.FINISH), "splashdown recorded")
	var replay := Session.new(folder)
	act(replay, "finish")
	check(replay.flight != null and Objectives.completed(replay.flight.events) == 6, "six goals in recovered log")
	act(replay, "hangar")
	act(replay, "record")
	check(replay.flight != null and replay.flight.s.body == Orbit.MOON, "Oru checkpoint retained")
	legacy(folder.path_join("legacy"))
	second_release(folder.path_join("second-release"))
	third_release(folder.path_join("third-release"))
	fourth_release(folder.path_join("fourth-release"))
	print("Archive: ", failures, " failures")
	quit(1 if failures else 0)


func legacy(directory: String) -> void:
	# Reproduce the old mass budget and serialized schema without depending
	# on private save data or an installed previous release.
	var old := Assembly.starter(false)
	old.kits.clear()
	old.connections = Assembly.edges(old.parts)
	old.next_id = 8
	var f := Flight.new(old)
	f.control({"op":"ignite"})
	f.advance(140)
	f.control({"op":"stage"})
	f.advance(3)
	f.control({"op":"plan"})
	f.control({"op":"arm"})
	f.advance(5.5)
	var before := f.s.duplicate(true)
	var old_plan: Dictionary = before.plan
	check(old_plan.get("armed", false), "legacy fixture has an armed burn")
	for key: String in ["rcs","guided","science","recovery","insert_at","ascent"]:
		before.erase(key)
	old.erase("kits")
	old.version = 1
	var archive := Archive.new(directory)
	archive.write(Archive.COAST, {"format":1,"design":old,"vessel":before,"events":f.events})
	var load_result := archive.restore(Archive.COAST)
	check(not load_result.is_empty(),"old campaign opens")
	if load_result.is_empty():
		return
	var upgraded: Flight = load_result.flight
	check(upgraded.s.recovery.shield and upgraded.s.recovery.chutes and upgraded.instruments.size() == 2,"recovery kit added")
	check(upgraded.s.stage == f.s.stage and upgraded.s.fuel == f.s.fuel and load_result.design.parts == old.parts,"original fuel, stage and part IDs retained")
	check(upgraded.s.plan.get("armed",false) and upgraded.s.plan.duration > old_plan.duration, "old motor time updated")
	if upgraded.s.plan.is_empty():
		return
	check(absf(upgraded.s.plan.dv-old_plan.dv) < 0.00001,"target velocity preserved")
	upgrade_coast(upgraded)
	upgrade_coast(upgraded)
	check(upgraded.s.body == Orbit.MOON and not upgraded.s.impacted,"old transfer reaches Oru")
	check(archive.read(Archive.COAST).format == 1, "migration leaves source alone until next save")


func upgrade_coast(f: Flight) -> void:
	check(f.vote(1,[1],200) == "", "coast after upgrade")
	f.advance(14.0)


func second_release(directory: String) -> void:
	# Genuine 0.2.0 starter with an armed transfer, saved by that release.
	var path := "res://tests/fixtures/transfer-v2.json"
	var host := Session.new(directory)
	var archive := host.archive
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(archive.write(Archive.COAST,fixture)=="","Version 2 fixture")
	act(host,"resume")
	if host.flight==null: return
	var f := host.flight
	# JSON decodes numeric IDs as floats. The game restores integer IDs.
	for kit: Dictionary in fixture.design.kits:
		kit.id = int(kit.id)
	check(f.s.fuel==fixture.vessel.fuel and host.design.kits==fixture.design.kits,"Preserve the loaded stage and original kit list")
	check(f.s.training.id=="" and f.s.work==Flight.Maintenance.initial() and host.records.is_empty(),"No implied program credit for legacy saves")
	check(f.s.plan.armed and is_equal_approx(f.s.plan.dv,fixture.vessel.plan.dv),"Keep armed transfer and burn size")
	check(archive.read(Archive.COAST).format==2,"Version 2 original preserved on load")
	act(host,"save")
	check(archive.read(Archive.COAST).format==Archive.FORMAT,"Next save uses current version")
	upgrade_coast(f)
	upgrade_coast(f)
	check(f.s.body==Orbit.MOON and not f.s.impacted,"Transfer from 0.2.0 still reaches Oru")


func retained_history(host: Session, original: Dictionary) -> bool:
	# Only the explicit credit for converted equipment may be added.
	# Every measurement, event and flight revision must stay identical.
	var copy := host.records.duplicate(true)
	if "hop" not in copy: return false
	copy.hop.erase("prior_rp")
	var prior_balance := 1+2*original.size()
	return copy==original and not host.damaged_program \
			and Session.Technology.balance(host.records,host.research)>=prior_balance


func third_release(directory: String) -> void:
	# All three files came from the built-in pilot flying commit c8e2223.
	var old := Archive.new(directory)
	var program: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/program-v1.json"))
	var vessel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/lander-v3.json"))
	check(old.write(Archive.PROGRAM,program)=="" and old.write(Archive.COAST,vessel)=="","0.3.0 fixtures")
	var host := Session.new(directory)
	check(retained_history(host,program.records) and host.records.size()==14,"All fourteen recovery records migrate")
	check(host.outpost==Session.Outpost.initial() and Session.Program.available("scout",host.records),"Rover branch unlocks with a fresh site ledger")
	act(host,"resume")
	if host.flight==null: return
	var f := host.flight
	var l: Dictionary = f.s.lander
	check(f.s.training.id=="land" and f.s.expedition.is_empty() and not l.remote and l.cargo_kg==0.0,"Keep original lunar assignment")
	check(l.date==vessel.vessel.lander.date and l.fuel==vessel.vessel.lander.fuel and l.sample,"Keep intercept time, fuel and sealed rock")
	check(is_equal_approx(l.contact,f.port_offset()+Flight.Lander.PORT) and l.contact!=vessel.vessel.lander.contact,"New docking collar clearance")
	check(old.read(Archive.COAST).format==3 and old.read(Archive.PROGRAM).format==1,"Loading alone leaves both older files intact")
	act(host,"save")
	check(old.read(Archive.COAST).format==Archive.FORMAT,"Save upgraded lunar window")
	for i in range(2):
		check(host.command(1,{"op":"warp","rate":200})=="","Warp to rendezvous guard")
		for step in range(120):
			host.advance(0.1)
			if f.rate==1: break
		host.advance(6.0)
	check(l.phase=="berth","Reach orbiter with upgraded geometry")
	act(host,"rejoin")
	host.advance(28)
	check(f.s.lander.is_empty() and Orbit.stable(f.s),"Restore the return ship")
	host.store_program()
	var reopened := Session.new(directory)
	check(old.read(Archive.PROGRAM).format==Session.Program.FORMAT and reopened.records==host.records and retained_history(reopened,program.records),"Save upgraded program")
	check(old.read(Archive.PRE_RESEARCH)==program,"Keep exact earlier program for the old release")
	rescue_return(directory)


func rescue_return(directory: String) -> void:
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/rescue-v3.json"))
	var host := Session.new(directory)
	check(host.archive.write(Archive.COAST,before)=="","0.3.0 rescue checkpoint")
	act(host,"resume")
	if host.flight==null: return
	var s: Dictionary = host.flight.s
	check(s.training.id=="rescue" and s.ops.passengers==2 and Flight.Payload.passenger_mass(s.ops)==160,"Preserve the two earlier rescue masses")
	check(s.plan.armed and is_equal_approx(s.plan.duration,before.vessel.plan.duration),"Preserve the armed return burn")
	act(host,"save")
	host = Session.new(directory)
	act(host,"resume")
	if host.flight==null: return
	var f := host.flight
	check(Flight.Recovery.mass(f.s)==790,"Legacy mass persists after saving again")
	check(host.command(1,{"op":"warp","rate":200})=="","Coast to retrofire")
	host.advance(10.0)
	check(absf(Orbit.metrics(f.s).pe-before.vessel.plan.pe)<8.0,"Mass matches the entry prediction")
	for i in range(2200):
		if f.s.impacted or f.s.recovery.phase=="splash": break
		if Flight.Recovery.can_release(f.s): act(host,"release_pod")
		if Flight.Recovery.can_deploy(f.s) and not f.s.recovery.auto: act(host,"deploy")
		host.advance(0.25)
	check(Flight.Program.passed(f.s,f.events) and f.s.recovery.speed<=Flight.Recovery.IMPACT_LIMIT,"Recover the 0.3.0 rescue crew")


func fourth_release(directory: String) -> void:
	# Written by the 0.4.0 campaign pilot after the second supply flight.
	var old := Archive.new(directory)
	var program: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/program-v2.json"))
	var vessel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/supply-v4.json"))
	check(old.write(Archive.PROGRAM,program)=="" and old.write(Archive.FINISH,vessel)=="","0.4.0 fixtures")
	var host := Session.new(directory)
	check(retained_history(host,program.records) and host.records.size()==21,"Keep all 21 records")
	var before: Dictionary = program.outpost
	var layout := Session.Outpost.Plan.default_layout(true)
	check(host.outpost.layout==layout and host.outpost.crew and host.outpost.garden,"Retain earlier building positions")
	check(host.outpost.stock==before.stock and host.outpost.platform==before.platform and host.outpost.runs==2,"Keep the stores, orbit and supply history")
	check(host.outpost.cores.is_empty() and host.outpost.sensors.is_empty(),"Mast scans do not fabricate hand samples")
	act(host,"finish")
	if host.flight==null: return
	var e: Dictionary = host.flight.s.expedition
	check(e.layout==layout and e.walkers.is_empty() and e.rover.away==0 and e.job=="sustain" and e.phase=="done","Restore recovered rover and outpost")
	check(old.read(Archive.FINISH).format==4 and old.read(Archive.PROGRAM).format==2,"Migration leaves 0.4.0 files intact")
	host.store_program()
	check(Session.new(directory).outpost==host.outpost,"Reread upgraded program")
