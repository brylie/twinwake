# SPDX-License-Identifier: Apache-2.0
extends "res://tests/moonwalk.gd"
## Exercise the same session, tools and reload paths as a real crew.
const Soil := Tools.Soil
const Record := Session.BuildRecord
const Outpost := Session.Outpost
const Archive := Session.Archive
const MoonwalkHUD := preload("res://game/ui/moonwalk_hud.gd")
const LOWER := {"op":"lower_drum"}
const TIP := {"op":"tip_hopper"}
const BACK := {"op":"drive_rover","gas":-1,"turn":0,"brake":false}
const STOP := {"op":"drive_rover","gas":0,"turn":0,"brake":true}
const OUT := {"op":"step_out"}
const RELEASE := {"op":"release_tool"}


func cut() -> void:
	var scout := start()
	check(scout.command(2,LOWER)!="","Survey rover has no pallet attachment")
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	var r: Dictionary = e.rover
	var initial := Rover.mass(r)
	var sag := Rover.sag(r)
	var site := Ground.site_at(e.site)
	check(Soil.need(e)==120.0 and Soil.capacity(e)==180.0,"Plan local footings only")
	check(not Soil.loose(e,site) and not Soil.loose(e,site+Ground.STORES),"Protect the apron and press")
	check(not Soil.loose(e,site+Ground.HAB) and not Soil.loose(e,Walk.rock(1)),"Protect planned works and geology")
	check(Soil.loose(e,site+Vector2(0,8)),"South approach offers loose material")
	check(host.command(1,LOWER)!="" and host.command(2,TIP)!="","Respect roles and reject empty hopper")
	check(host.command(2,LOWER)=="" and host.command(2,BACK)!="","One engineer and one pilot")
	host.advance(0.39)
	check(r.depth>0 and r.depth<1 and r.hopper==0,"Lower forks before cutting")
	host.advance(1.0)
	check(r.depth==1 and r.hopper==0 and r.charge<1,"Stationary drums draw power without earning soil")
	for n in 10:
		host.command(1,BACK)
		host.advance(0.1)
	check(r.odometer>0 and r.hopper==0,"Driving on the apron cannot mint material")
	for n in 27:
		host.command(1,BACK)
		host.advance(0.1)
	check(r.hopper>0 and r.hopper<Soil.PAD and r.speed<0,"Reverse through the loose layer")
	valid(host,"Digging")
	var old: float = r.hopper
	var distance: float = r.odometer
	host.command(1,BACK)
	host.advance(0.1)
	check(is_equal_approx(r.hopper-old,(r.odometer-distance)*Soil.KG_PER_M),"Weight follows distance")
	var other: Dictionary = host.flight.s.duplicate(true)
	var airborne: Dictionary = other.expedition.rover
	var ground := Ground.new()
	airborne.grounded = false
	Soil.step(other,[],ground,1.0,true,0.1)
	airborne.grounded = true
	Soil.step(other,[],ground,1.0,false,0.1)
	Soil.step(other,[],ground,0,true,0.1)
	check(airborne.hopper==r.hopper,"Neither takeoff, landing nor wheel slip creates material")
	airborne.h += 0.30
	Soil.step(other,[],ground,1.0,true,0.1)
	check(airborne.hopper==r.hopper,"Fork at full reach over a hollow cannot collect")
	var tilt := Soil.drums(ground,r).rotated_local(Vector3.BACK,0.19)
	check(is_equal_approx(Soil.yield_per_metre(e,ground,tilt),Soil.KG_PER_M*0.5),"One contacting drum earns half the loose soil")
	for n in 70:
		host.command(1,BACK)
		host.advance(0.1)
	check(not r.scoop and r.hopper==Soil.HOPPER and r.speed==0 and r.brake,"Held throttle latches off at capacity")
	check(Rover.mass(r)==initial+180.0 and Rover.sag(r)>sag,"Slower, heavier suspension")
	var empty := r.duplicate()
	empty.hopper = 0.0
	empty.speed = 3.2
	var loaded := empty.duplicate()
	loaded.hopper = Soil.HOPPER
	check(Rover.braking_distance(loaded)>Rover.braking_distance(empty),"Full hopper adds to stopping distance")
	check(host.command(2,TIP)!="" and host.command(2,LOWER)!="","Full outside the gate")
	valid(host,"Loaded")
	host.command(1,STOP)
	for n in 130:
		var spacing := Rover.position(r).distance_to(site)
		if spacing<2.1: break
		host.command(1,{"op":"drive_rover","gas":1,"turn":0,"brake":r.speed>2.65})
		host.advance(0.1)
	check(Soil.near(e) and absf(r.speed)>0.12 and host.command(2,TIP)!="","Do not transfer while moving")
	host.command(1,STOP)
	host.advance(2.9)
	check(Soil.near(e) and host.command(2,TIP)=="","Engage the return feeder")
	host.command(1,BACK)
	host.advance(1.2)
	check(r.speed==0 and e.regolith.kg==0 and r.hopper==180,"No early balance or drive-off")
	check(host.command(2,TIP)!="" and host.command(1,OUT)!="","No repeat tip or exit while lifting")
	valid(host,"Tipping")
	for key in ["x","z","grounded","brake","speed"]:
		var broken := host.snapshot().duplicate(true)
		broken.vessel.expedition.rover.erase(key)
		check(not Link.valid_snapshot(broken),"A tipping snapshot requires "+key)
	var mid := Record.capture(e)
	check(Record.valid(mid) and mid.hopper==180 and mid.regolith.kg==0,"Tip checkpoint remembers one owner")
	host.leave()
	host.advance(2.0)
	check(r.hopper==0 and e.regolith.kg==180 and host.command(1,TIP)!="","A disconnect never pays twice")
	host.join()
	valid(host,"Delivered before rejoining")


func survey(host: Session) -> bool:
	var e: Dictionary = host.flight.s.expedition
	return host.command(1,OUT)=="" and Hiker.go(host,1,Tools.point(e,"level",0,true)) and Hiker.work(host,1,"level",0)


func heat(host: Session, seat: int, n: int, reverse: bool=false) -> bool:
	for i in n:
		if host.command(seat,{"op":"use_tool","tool":"sinter","index":seat-1,"reverse":reverse})!="": return false
		host.advance(0.1)
	return true


func two_dies() -> void:
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	check(survey(host),"A survey is possible before delivery")
	check(e.build.stage=="pave" and e.regolith.pads.is_empty(),"A survey never spawns a foundation")
	check(host.command(2,OUT)=="" and Hiker.go(host,1,Tools.point(e,"sinter",0,true)) and Hiker.go(host,2,Tools.point(e,"sinter",1,true)),"Work on opposite sides")
	if failures: return
	check(not heat(host,1,1),"Press needs delivered stock")
	e.regolith.kg = Soil.BATCH
	check(heat(host,1,3) and not heat(host,2,1),"The first trigger reserves the only charge")
	check(Tools.available_soil(e,0)==60 and Tools.available_soil(e,1)==0,"The idle die sees its partner's reservation")
	e.regolith.kg += 47.5
	check(Tools.available_soil(e,1)==47.5 and "12.5 kg" in Tools.issue(e,"2","sinter",1),"The second operator sees the exact shortfall")
	e.regolith.kg = Soil.BATCH
	valid(host,"Charge claimed")
	var damaged: Dictionary = host.snapshot().duplicate(true)
	damaged.vessel.expedition.regolith.kg = 0.0
	check(not Link.valid_snapshot(damaged),"Unfunded trigger cannot enter a peer snapshot")
	host.command(1,RELEASE)
	check(e.build.fired.is_empty() and e.regolith.kg==60,"Cold release loses no material")
	check(Tools.available_soil(e,1)==60,"Cold release makes the same charge available on the other side")
	check(heat(host,2,8),"The other die can retry")
	host.command(2,{"op":"release_tool","abort":true})
	check(e.build.fired.is_empty() and e.regolith.kg==60,"Aborted release loses no stock")
	check(heat(host,1,34),"Heat beyond the window")
	var w: Dictionary = e.walkers["1"]
	check(not Tools.matched("sinter",0,w.age),"Overheated die")
	check(heat(host,1,roundi((w.age-Tools.mark("sinter",0))*20),true),"Back off with the regulator")
	host.command(1,RELEASE)
	host.command(1,RELEASE)
	check(e.build.fired==[0] and e.regolith.kg==0 and Soil.need(e)==60,"Only one 60 kg debit")
	check(Tools.nearest(e,"2",true).tool=="lift","Find the completed stack even beside the unfunded die")
	valid(host,"One fired")
	var saved := Record.capture(e)
	check(Record.valid(saved),"One stack can be stored")
	for bad in [{"laid":[1]},{"fired":[0,0]},{"fired":[1],"feed":[0.5,0]},{"anchors":[0]},{"fired_at":[0,0]},{"laid":[0,1]}]:
		var bogus := saved.duplicate(true)
		bogus.build.merge(bad,true)
		check(not Record.valid(bogus),"Reject impossible charge "+str(bad))
	check(Hiker.work(host,1,"lift",0) and Hiker.go(host,1,Tools.point(e,"lay",0,true)),"Carry six blocks to socket A")
	for n in 27:
		host.command(1,{"op":"use_tool","tool":"lay","index":0})
		host.advance(0.1)
	host.command(1,RELEASE)
	var paid: float = e.build.feed[0]
	check(paid>0.3 and paid<0.5 and Record.valid(Record.capture(e)),"Hand feed holds its position")
	check(host.command(1,{"op":"put_down"})=="","Drop the partly used stack")
	valid(host,"Partial stack on the ground")
	check(Hiker.go(host,1,Ground.site_at(e.site)+Ground.STORES+Vector2(-1.6,0.632)),"First suit clears the socket")
	check(Hiker.go(host,2,Tools.point(e,"lift",0,true)) and Hiker.work(host,2,"lift",0),"Partner picks up the same stack")
	check(Hiker.go(host,2,Tools.point(e,"lay",0,true)) and Hiker.work(host,2,"lay",0,(1.0-paid)*Tools.SECONDS.lay+0.07),"Partner completes only the unpaid travel")
	check(e.build.laid==[0] and e.build.stage=="pave" and e.regolith.kg==0,"Anchor waits for the second half")
	valid(host,"First half")


func last_load() -> void:
	# Two locally built pads, a partial stock from the last flight, and
	# exactly one useful cut left. Fire the first batch while Trail rolls.
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	e.modules = ["grid","garden"]
	e.regolith = {"kg":73.375,"pads":e.modules.duplicate()}
	var r: Dictionary = e.rover
	var outstanding: float = Soil.PAD-e.regolith.kg
	check(survey(host) and Hiker.go(host,1,Tools.point(e,"sinter",0,true)),"Survey the last pad and approach the press")
	check(Soil.capacity(e)==outstanding and host.command(2,LOWER)=="","Last cut is capped below one batch")
	var fire := roundi(Tools.mark("sinter",0)*10)
	for tick in 55:
		host.command(2,BACK)
		if tick<fire: host.command(1,{"op":"use_tool","tool":"sinter","index":0})
		host.advance(0.1)
		if tick==fire-1:
			check(r.hopper>0 and r.hopper<outstanding and e.walkers["1"].tool=="sinter","Dig and fire simultaneously")
			host.command(1,RELEASE)
			check(e.build.fired==[0] and Soil.capacity(e)==outstanding,"Press debit cannot increase the collector ceiling")
			valid(host,"Concurrent firing and cutting")
	check(r.hopper==outstanding and not r.scoop and r.speed==0,"Last drum pass stops at the exact fractional requirement")
	for tick in 120:
		if Rover.position(r).distance_to(Ground.site_at(e.site))<2.8: break
		host.command(2,{"op":"drive_rover","turn":0,"gas":1,"brake":r.speed>1.8})
		host.advance(0.1)
	host.command(2,STOP)
	host.advance(1.7)
	check(host.command(2,TIP)=="","Return a short load while the partner is at the press")
	host.advance(Soil.TIP+0.25)
	check(e.regolith.kg==Soil.BATCH and host.command(2,LOWER)!="","One precise charge, no more excavation")
	check(Hiker.work(host,1,"lift",0) and Hiker.go(host,1,Tools.point(e,"lay",0,true)) and Hiker.work(host,1,"lay",0),"Mount first stack")
	check(Hiker.pave(host,1,1),"Fire and place the last stack")
	check(e.regolith.kg==0 and e.regolith.pads.size()==3 and e.build.stage=="anchor","No surplus left after all twelve blocks")
	valid(host,"Last foundation")


func weather() -> void:
	var rates := []
	for site in Ground.SITES.size():
		var host := start("builder",site)
		var e: Dictionary = host.flight.s.expedition
		check(survey(host) and Hiker.gather(host),"A single driver can cut while the other suit works")
		check(Hiker.go(host,1,Tools.point(e,"sinter",0,true)) and heat(host,1,15),"Warm a die at site "+str(site))
		rates.append(e.walkers["1"].age)
		host.command(1,{"op":"release_tool","abort":true})
		check(Hiker.pave(host,1,0) and Hiker.pave(host,1,1),"Make both footings at "+Ground.SITES[site].name)
		check(e.build.stage=="anchor" and e.regolith.pads==[e.project] and e.regolith.kg==60,"Twelve blocks use 120 kg")
		check(Record.valid(Record.capture(e)),"Finished local pad is durable")
		valid(host,"Anchors open")
	check(rates[0]>rates[2] and rates[2]>rates[1],"Frost Hollow takes longer to heat than Copper Ridge and Sunrise Shelf")


func ledgers() -> void:
	var host := start("builder")
	var e: Dictionary = host.flight.s.expedition
	var old := Record.capture(e)
	old.format = 1
	old.erase("regolith")
	old.erase("hopper")
	check(Record.valid(old),"0.9 lab layout loads without invented stock")
	check(Hiker.gather(host),"Initial stock")
	Record.restore(e,old,0.0)
	check(e.regolith==Soil.initial() and e.rover.hopper==0,"No phantom surplus")
	var path := OS.get_temp_dir().path_join("twinwake-regolith-%d" % OS.get_process_id())
	var files := Archive.new(path)
	var previous := Outpost.initial()
	previous.erase("regolith")
	check(files.write(Archive.PROGRAM,{"format":5,"records":{},"outpost":previous})=="","Save previous campaign")
	var converted := Session.new(path)
	check(not converted.damaged_program and converted.outpost.regolith==Soil.initial(),"Migrate a 0.9 campaign")
	var current := Record.capture(e)
	for stock in [{"kg":-1,"pads":[]},{"kg":0,"pads":["habitat"]},{"kg":365,"pads":[]},{"kg":NAN,"pads":[]}]:
		var bad := current.duplicate(true)
		bad.regolith = stock
		check(not Record.valid(bad),"Reject bogus depot")
	current.regolith.kg = 300
	current.hopper = 110
	check(not Record.valid(current),"Reject more loose material than remaining pad capacity")
	check(not Soil.valid_stock({"kg":0,"pads":["habitat","habitat"]},["habitat"]),"No duplicate paid project")
	check(not Soil.valid_stock({"kg":1,"pads":[]},Plan.KINDS),"No raw backlog after all projects")


func partial_saves() -> void:
	var folder := OS.get_temp_dir().path_join("twinwake-load-%d" % OS.get_process_id())
	var lab := {"op":"rover_lab","exercise":"builder","site":2}
	var host := Session.new(folder)
	host.debug_shortcuts = true
	check(host.command(1,lab)=="" and host.command(1,LOWER)=="","Solo collector on Copper Ridge")
	var e: Dictionary = host.flight.s.expedition
	for tick in 46:
		host.command(1,BACK)
		host.advance(0.1)
	var collected: float = e.rover.hopper
	check(collected>Soil.BATCH and collected<Soil.HOPPER,"Short load measured")
	check(host.command(1,{"op":"hangar"})=="","Leave mid-cut")
	host = Session.new(folder)
	host.debug_shortcuts = true
	check(host.command(1,lab)=="","Resume lab with a partial hopper")
	e = host.flight.s.expedition
	check(is_equal_approx(e.rover.hopper,collected) and e.regolith.kg==0 and not e.rover.scoop,"Restore exact mass with the fork parked")
	check(host.command(1,TIP)=="","Start a short transfer")
	host.advance(1.38)
	check(host.command(1,{"op":"hangar"})=="","Leave during transfer")
	host = Session.new(folder)
	host.debug_shortcuts = true
	check(host.command(1,lab)=="","Reopen the hopper")
	e = host.flight.s.expedition
	check(e.rover.unload==0 and is_equal_approx(e.rover.hopper,collected) and e.regolith.kg==0,"A pending load returns to Trail")
	check(host.command(1,TIP)=="","Re-engage feeder")
	host.advance(Soil.TIP+0.2)
	check(e.rover.hopper==0 and is_equal_approx(e.regolith.kg,collected),"Partial transfer keeps the full precision")
	check(survey(host),"Lock the drawing")
	check(Hiker.go(host,1,Tools.point(e,"sinter",0,true)) and heat(host,1,8),"Begin a charge")
	check(host.command(1,{"op":"hangar"})=="","Leave the die hot")
	host = Session.new(folder)
	host.debug_shortcuts = true
	check(host.command(1,lab)=="","Resume outside a live tool hold")
	e = host.flight.s.expedition
	check(e.build.fired.is_empty() and e.build.stage=="pave" and is_equal_approx(e.regolith.kg,collected),"Unreleased batch remains loose")
	check(host.command(1,OUT)=="" and Hiker.go(host,1,Tools.point(e,"sinter",0,true)) and Hiker.work(host,1,"sinter",0),"Finish just one die")
	check(Hiker.work(host,1,"lift",0) and Hiker.go(host,1,Tools.point(e,"lay",0,true)),"Take the stack to the guide")
	for tick in 43:
		host.command(1,{"op":"use_tool","tool":"lay","index":0})
		host.advance(0.1)
		if tick==11:
			check(MoonwalkHUD.phase_text(e).ends_with("0/12"),"Do not count the first block while it is entering the guide")
	var feed: float = e.build.feed[0]
	check(Tools.laid_count(feed)==3,"Three fully seated blocks")
	check(MoonwalkHUD.phase_text(e).ends_with("3/12"),"The work summary matches the laying gauge")
	check(host.command(1,{"op":"hangar"})=="","Close lab with a stack held at the fourth block")
	host = Session.new(folder)
	host.debug_shortcuts = true
	check(host.command(1,lab)=="","Reopen a partial feed")
	host.join()
	e = host.flight.s.expedition
	check(e.build.fired==[0] and e.build.laid.is_empty() and is_equal_approx(feed,e.build.feed[0]),"Restore exact feed between teeth")
	check(is_equal_approx(e.regolith.kg,collected-60) and e.rover.hopper==0 and e.walkers.is_empty(),"No repeat debit or extra carrier")
	valid(host,"Partly laid row")
	check(host.command(2,OUT)=="" and Hiker.go(host,2,Tools.point(e,"lift",0,true)) and Hiker.work(host,2,"lift",0),"Guest retrieves the unfinished stack")
	check(Hiker.go(host,2,Tools.point(e,"lay",0,true)) and Hiker.work(host,2,"lay",0,(1.0-feed)*Tools.SECONDS.lay+0.07),"Finish after reopening without repeating the row")
	check(e.build.laid==[0] and not host.archive.exists(Archive.PROGRAM),"Standalone lab doesn't pay the campaign")
	check(MoonwalkHUD.phase_text(e).ends_with("6/12"),"A complete row still counts after resetting its feeder")


func _initialize() -> void:
	cut()
	two_dies()
	last_load()
	weather()
	ledgers()
	partial_saves()
	print(checks," regolith checks: ",failures," failures")
	quit(int(failures>0))
