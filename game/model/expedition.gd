# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Flight-local work. Only a safe return lets the host copy a result
## to the permanent outpost. The lab runs this same state machine.
const Rover := preload("res://game/model/rover.gd")
const Soil := Rover.Soil
const Ground := Rover.Ground
const Assembly := Rover.Assembly
const Outpost := preload("res://game/model/outpost.gd")
const Cargo := Assembly.Cargo
const Logistics := Outpost.Logistics
const Lander := preload("res://game/model/lander.gd")
const Commission := preload("res://game/model/commission.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Tools := Outpost.Fieldwork
const Plan := Tools.Plan
const Walk := Tools.Walk
const ENGINEER := ["waypoint","pan","field_work","claim_site","finish_survey","sync_base","deploy_rover","set_secondary",
	"lower_drum","raise_drum","tip_hopper"]
const PILOT := ["drive_rover","park_rover","tow","set_primary"]
const PERSONAL := ["step_out","step_in","stride","hop","use_tool","release_tool","put_down","plan_site","test_kit"]
const ACTIVE := ["survey","haul","build","commission","return","collect"]
const EXERCISES := ["practice","grid","habitat","garden","builder"]
const WORK_TIME := 2.4
const ALIGN := 0.175
const SURVEY_M := 8.0
const WORK_M := Soil.DROP
const PARK_M := 3.4
var ground := Ground.new()


func touchdown(s: Dictionary) -> void:
	var e: Dictionary = s.expedition
	if e.is_empty() or not "landed" in s.get("oru",{}): return
	var where := Ground.Atlas.surface(s)
	if scouting(e) and e.site>=0 and not Ground.Atlas.same_field(e.get("region",{}),where):
		# Do not display or bring the existing base to a new landing.
		e = begin("scout","scout",Outpost.initial())
		e.base = s.expedition.base
		e.platform = s.expedition.platform
		if "rover_kit" in s.expedition: e.rover_kit = s.expedition.rover_kit.duplicate()
		e.recon = true
		s.expedition = e
	e.region = where
	ground = Ground.new(where)


static func begin(job: String, freight: String, base: Dictionary) -> Dictionary:
	if job not in Outpost.JOBS+["practice","builder"]: return {}
	var modules := []
	for id: String in ["grid","habitat","crew","garden"]:
		if base[id]: modules.append(id)
	if base.freight.parts.size()==2: modules.append("annex")
	var result := {"job":job,"cargo":freight,"base":base.revision,"phase":"packed","site":base.site,
		"waypoint":-1,"chosen":-1,"samples":[],"modules":modules,"synced":false,"work":0.0,"working":-1,
		"walkers":{},"build":{},"layout":base.layout.duplicate(true),"plan_revision":0,"regolith":base.regolith.duplicate(true),
		"project":job if job in Plan.KINDS else "","cores":base.cores.duplicate(),"sensors":base.sensors.duplicate(),
		"rover":{},"setup":{},"crop":base.crop,"platform":Outpost.at_launch(base),"placed":-1.0,"started":-1.0}
	if "region" in base: result.region = base.region.duplicate(true)
	if "rover_kit" in base and job!="scout": result.rover_kit = base.rover_kit.duplicate()
	if base.freight.flights:
		result.stock = {}
		for k: String in ["rack","depot","truss","pier","cold","fuel","parts"]: result.stock[k] = base.freight[k]
		result.stock = result.stock.duplicate(true)
	return result


static func shipment(job: String, p: Dictionary, base: Dictionary) -> Dictionary:
	var e := begin("heavy" if job=="" else job,"empty",base)
	e.erase("stock")
	e.trip = Logistics.begin(p,base)
	if not e.trip.queue.is_empty(): e.cargo = e.trip.queue.front()
	e.project = Logistics.project(e)
	return e


static func more(e: Dictionary) -> bool:
	return "trip" in e and e.phase=="return" and e.trip.done.size()<e.trip.queue.size()


static func service_lark(s: Dictionary, events: Array) -> void:
	var e: Dictionary = s.expedition
	var t: Dictionary = e.trip
	if more(e):
		e.cargo = t.queue[t.done.size()]
		e.phase = "haul"
		e.project = Logistics.project(e)
		e.rover.cargo = e.cargo
		e.placed = -1.0
		s.lander.cargo_kg = Logistics.expected_cargo(e)
		Objectives.record(events,s,"reload","Trail loaded with "+Cargo.NAMES[e.cargo])
		return
	e.rover.cargo = "empty"
	s.lander.cargo_kg = t.back*Cargo.CASE_KG
	if t.top_up:
		t.taken = minf(minf(t.fuel,Cargo.CAN_KG),maxf(0,Lander.capacity(s.lander)-s.lander.fuel))
		s.lander.fuel += t.taken
		Objectives.record(events,s,"refuel","Pumped %.0f kg from the surface tank" % t.taken)


static func upgrade(e: Dictionary) -> void:
	e.merge({"walkers":{},"layout":Plan.default_layout(true),"plan_revision":0,"cores":[],"sensors":[],
		"build":{},"project":e.get("job") if e.get("job") in Plan.KINDS else ""},true)
	if e.get("rover") is Dictionary and not e.rover.is_empty(): e.rover.away = 0


static func yard(site: int, exercise: int) -> Dictionary:
	var base := Outpost.initial()
	base.site = site
	var e := begin("builder","scout",base)
	e.exercise = exercise
	e.synced = true
	e.project = "habitat"
	return e


static func task_for(freight: String) -> String:
	if freight in Outpost.SUPPLIES: return "sustain"
	if freight in ["scout","grid","habitat","garden"]: return freight
	return ""


static func training_field(freight: String, site: int=2, exercise: int=0) -> Dictionary:
	# Both the lab and a free flight supply only the equipment needed to
	# try the manifest. Neither owns a revision of the campaign outpost.
	var job := task_for(freight)
	if job=="": return {}
	var base := Outpost.initial()
	if job=="scout":
		if exercise>0: job = "practice"
	else:
		base.site = site
		base.grid = job!="grid"
		base.habitat = job in ["garden","sustain"]
		base.crew = base.habitat
	var e := begin(job,freight,base)
	e.synced = site>=0 and not scouting(e)
	if exercise>0: e.exercise = exercise
	return e


static func scouting(e: Dictionary) -> bool:
	return e.get("job") in ["practice","scout"]


static func active(s: Dictionary) -> bool:
	return s.get("expedition",{}).get("phase") in ACTIVE


static func practice(s: Dictionary) -> bool:
	return s.get("expedition",{}).has("exercise")


static func stop(s: Dictionary) -> void:
	if active(s):
		for w: Dictionary in s.expedition.walkers.values(): Walk.interrupt(w)
		Rover.interrupt(s.expedition.rover)
		Commission.interrupt(s.expedition.setup)
		s.expedition.work = 0.0
		s.expedition.working = -1


static func nearest(p: Vector2, excluded: Array=[], e: Dictionary={}) -> int:
	var found := -1
	var best := INF
	for i in range(Ground.SITES.size()):
		if i in excluded: continue
		var distance := p.distance_squared_to(Ground.site_at(i,e))
		if distance<best:
			found = i
			best = distance
	return found


static func target(e: Dictionary) -> int:
	if e.phase=="return" and e.job!="builder": return -1
	if e.phase!="survey": return e.site
	if e.waypoint>=0: return int(e.waypoint)
	var p := Rover.position(e.rover)
	var i := nearest(p,[],e)
	if e.samples.size()<2 and i in e.samples: return nearest(p,e.samples,e)
	return i


static func error_angle(r: Dictionary, site: int, e: Dictionary={}) -> float:
	var delta := Ground.site_at(site,e)+Ground.PROBE-Rover.position(r)
	return angle_difference(r.angle,Ground.bearing(delta))


static func stopped(r: Dictionary) -> bool:
	return Walk.stopped(r)


static func check_kit(e: Dictionary, who: String) -> String:
	if e.phase!="build" or e.build.stage!="ready": return "Complete both sides of the installation first."
	if Tools.needs_core(e): return "Step out with V. Drill a core at the marked rock."
	if e.rover.hopper>0 or e.rover.unload>0: return "Unload Trail at the beacon before testing."
	if e.rover.scoop or e.rover.depth>0: return "Raise the drums with R before testing."
	if not stopped(e.rover): return "Park Trail to stabilise the power feed."
	if Rover.position(e.rover).distance_to(Ground.site_at(e.site,e))>Plan.ZONE:
		return "Bring Trail back within 13 m of the beacon."
	for walker: Dictionary in e.walkers.values():
		if walker.tool!="" or not walker.grounded or Vector2(walker.vx,walker.vz).length()>0.17:
			return "Wait for both astronauts to stand still."
	if who in e.walkers and Walk.position(e.walkers[who]).distance_to(Ground.site_at(e.site,e)+Plan.offset(e.layout,e.project))>4.5:
		return "Walk up to the frame or board Trail to start the test."
	return ""


static func scan_range(e: Dictionary) -> float:
	return Assembly.TrailKit.part(e,"scanner").reach


static func check_work(e: Dictionary, site: int) -> String:
	if e.phase not in ["survey","haul","collect"] or site<0: return "Choose a field site first."
	var r: Dictionary = e.rover
	var distance := Rover.position(r).distance_to(Ground.site_at(site,e))
	if distance>(scan_range(e) if e.phase=="survey" else WORK_M): return "Move inside the work circle."
	if not stopped(r): return "Brake and hold position."
	if e.phase=="collect": return ""
	if e.phase=="survey" and site in e.samples: return "This site is already surveyed."
	if e.job=="crew" and not e.walkers.is_empty(): return "Both researchers must board Trail before moving in."
	if e.phase=="haul" and not clear_drop(e): return "Move closer to the site centre to clear the equipment."
	if absf(error_angle(r,site,e))>ALIGN: return "Turn the mast toward the target with Q and E."
	return ""


static func command(s: Dictionary, events: Array, cmd: Dictionary) -> String:
	var e: Dictionary = s.expedition
	if e.is_empty() or s.impacted: return "Select a field mission first."
	if cmd.op=="sync_base":
		if "trip" in e:
			if not Cargo.landing(s.ops.manifest): return "This flight has no landing."
			if s.ops.exchanged<Cargo.transfers(s.ops.manifest).size(): return "Complete the transfer at Waystation first."
		if s.body!=Orbit.MOON or not Orbit.stable(s) or not s.ops.link or e.platform.is_empty() or e.site<0 or e.synced or not s.lander.is_empty():
			return "Connect the radio in Oru orbit to download a site fix."
		e.synced = true
		if "region" in e: s.oru.target = e.region.point.duplicate()
		Objectives.record(events,s,"sync_base","Waystation transmitted the beacon coordinates")
		return ""
	if s.lander.get("phase")!="surface" or not s.lander.sample:
		return "Land and seal the rock sample first."
	if cmd.op=="deploy_rover":
		if e.phase!="packed" or e.job=="platform": return "Trail is already on Oru."
		if not scouting(e) and not e.synced: return "Download the site fix in Oru orbit first."
		e.phase = "survey" if scouting(e) else "haul"
		e.started = s.time
		e.rover = Rover.initial("empty" if scouting(e) or e.job=="builder" else e.cargo,e.get("rover_kit",{}))
		if "trip" in e and e.cargo=="empty":
			e.trip.done.append("empty")
			e.phase = "collect"
		if e.job=="builder":
			e.phase = "build"
			e.build = Tools.fresh()
			var yard_at := Ground.site_at(e.site,e)+Vector2(0,2.1)
			e.rover.x = yard_at.x
			e.rover.z = yard_at.y
			e.rover.h = Ground.site(e.site,e).height
		Rover.settle(e.rover,e)
		s.lander.cargo_kg = Logistics.expected_cargo(e) if "trip" in e else 0.0
		Objectives.record(events,s,"deploy_rover","Boarded Trail beside Lark")
		return ""
	if not active(s): return "Board Trail first."
	if e.phase=="commission":
		if cmd.op not in Commission.CONTROLS: return "Finish the instrument checks before moving Trail."
		return Commission.command(e.setup,cmd)
	# A final release may have crossed the completion snapshot in transit.
	if cmd.op in Commission.CONTROLS and cmd.get("value")==0:
		return ""
	var r: Dictionary = e.rover
	var p := Rover.position(r)
	match cmd.op:
		"lower_drum","raise_drum","tip_hopper":
			return Soil.command(e,cmd.op)
		"drive_rover","pan":
			return Rover.command(r,cmd)
		"waypoint":
			if e.phase!="survey" or not Assembly.whole(cmd.get("index"),-1,Ground.SITES.size()-1):
				return "Choose a site on the survey chart."
			e.waypoint = int(cmd.index)
		"field_work":
			if e.working>=0: return "Keep the mast steady until the scan finishes."
			var site := nearest(p,[],e) if e.phase=="survey" else int(e.site)
			var issue := check_work(e,site)
			if issue!="": return issue
			e.working = site
			e.work = 0.0
		"finish_survey":
			if e.job!="scout" or e.phase!="survey" or e.samples.is_empty() or e.working>=0 or not stopped(r):
				return "Measure a site and park Trail before ending the survey."
			# The log travels home even when no site is worth committing
			# to. Only a beacon completes First tracks and enables freight.
			e.log_only = true
			e.phase = "return"
			e.placed = s.time
			Objectives.record(events,s,"survey_log","Survey filed without a new beacon")
		"claim_site":
			var site := nearest(p,[],e)
			if e.phase!="survey" or e.samples.size()<2 or site not in e.samples or not stopped(r) or p.distance_to(Ground.site_at(site,e))>SURVEY_M:
				return "Survey two sites and park at a measured site to place the beacon."
			if e.site>=0 and site!=e.site: return "Return to the established site. Its beacon stays in place."
			var marker := Ground.site_at(site,e)+Ground.BEACON
			if p.distance_to(marker)<Ground.BEACON_RADIUS+Rover.CLEARANCE:
				return "Move Trail clear of the beacon tripod."
			for walker: Dictionary in e.walkers.values():
				if Walk.position(walker).distance_to(marker)<Ground.BEACON_RADIUS+Walk.RADIUS:
					return "Step clear of the beacon tripod."
			e.chosen = site
			e.phase = "return"
			e.placed = s.time
			Objectives.record(events,s,"claim_site","Beacon set at "+Ground.title(site,e))
		"park_rover":
			if e.job=="builder": return "Use the lab menu to return to campus."
			if not e.walkers.is_empty(): return "Wait for everyone to board Trail."
			if e.phase!="return" or p.distance_to(Ground.HOME)>PARK_M or not stopped(r):
				return "Finish the site work and stop beside Lark."
			stop(s)
			r.speed = 0.0
			if "trip" in e:
				service_lark(s,events)
				if e.phase=="haul": return ""
			e.phase = "done"
			Objectives.record(events,s,"park_rover","Trail secured for the next expedition")
		"tow":
			if not e.walkers.is_empty(): return "Bring both astronauts aboard before towing."
			if r.unload>0: return "Finish tipping the hopper first."
			if e.job=="builder": return "Use the lab menu to restart at this site."
			if not stopped(r): return "Stop before requesting a recovery tow."
			# Recover to the pad with the same cargo, battery and survey.
			var tow := Rover.initial(r.cargo,e.get("rover_kit",{}))
			for k: String in ["charge","odometer","remote","hopper"]: tow[k] = r[k]
			Rover.settle(tow,e)
			e.rover = tow
			stop(s)
		_:
			return "Unknown field command."
	return ""


static func seat_controls(e: Dictionary, seat: int, pilot: int, paired: bool, driving: bool) -> bool:
	if not e.is_empty() and e.phase in ACTIVE and e.phase!="commission":
		if str(seat) in e.walkers: return false
		if not e.walkers.is_empty(): return true
	return not paired or ((seat==pilot)==driving)


func personal(s: Dictionary, events: Array, seat: int, cmd: Dictionary) -> String:
	if not active(s) or s.impacted or s.lander.get("phase")!="surface": return "Deploy Trail on the surface first."
	var who := str(seat)
	var e: Dictionary = s.expedition
	if e.phase=="commission": return "Finish the instrument test first."
	match cmd.op:
		"step_out":
			if e.rover.unload>0: return "Wait for the hopper to finish tipping."
			return Walk.exit_rover(ground,e,who,obstacles(e))
		"step_in":
			return Walk.enter_rover(e,who)
		"stride","hop":
			if who not in e.walkers: return "Step out before using the suit."
			return Walk.input(e.walkers[who],cmd)
		"put_down": return Tools.set_down(e,who,obstacles(e))
		"use_tool":
			return Tools.begin(e,who,cmd)
		"release_tool":
			return Tools.release(s,events,who,cmd.get("abort",false)!=false)
		"plan_site":
			if maxi(e.site,e.chosen)<0: return "Mark a site to start a plan."
			if cmd.get("revision")!=e.plan_revision: return "Plan changed. Reopen the drawing."
			for w: Dictionary in e.walkers.values():
				if w.tool=="level": return "Wait for the foundation survey."
			var reason := Plan.edit(e.layout,Tools.locked(e),cmd)
			if reason!="": return reason
			if e.job=="builder" and e.phase=="build" and e.build.stage=="plan":
				e.project = cmd.kind
			e.plan_revision += 1
			return ""
		"test_kit":
			var issue := check_kit(e,who)
			if issue!="": return issue
			stop(s)
			for w: Dictionary in e.walkers.values(): w.fade = 0.0
			e.build = {}
			e.placed = s.time
			e.modules.append(e.project)
			e.phase = "commission"
			e.setup = Commission.initial()
			if e.project=="garden": e.crop = "greens"
			Objectives.record(events,s,"built","Assembled "+Plan.NAMES[e.project])
			return ""
	return "Unknown suit command."


static func obstacles(e: Dictionary, unloading: bool=false) -> Array:
	var blocks := []
	# Only deployed hardware belongs here. Sample outcrops support tyres.
	for i in e.sensors:
		var instrument := Walk.sensor(i,e)
		blocks.append(Vector3(instrument.x,0.38,instrument.y))
	var chosen: int = e.site if e.site>=0 else e.chosen
	if chosen<0: return blocks
	var centre := Ground.site_at(chosen,e)
	var marker := centre+Ground.BEACON
	blocks.append(Vector3(marker.x,Ground.BEACON_RADIUS,marker.y))
	for kind: String in Plan.KINDS:
		if kind not in Tools.locked(e): continue
		for item: Vector3 in Plan.bodies(e.layout,kind):
			blocks.append(item+Vector3(centre.x,0,centre.y))
	# Fuel and sealed cargo mount within the power plant footprint. The
	# processing pad stays occupied between flights only by surplus soil.
	var pallet: bool = e.phase=="build" or e.regolith.kg>0
	if unloading and e.project in Plan.KINDS+["annex"] and e.project not in e.modules: pallet = true
	if pallet:
		var crates := centre+Ground.STORES
		blocks.append(Vector3(crates.x,0.87,crates.y))
	return blocks


static func clear_drop(e: Dictionary) -> bool:
	var blocks := obstacles(e,true)
	for who: String in e.walkers:
		if not Walk.clear(Walk.position(e.walkers[who]),e,who,blocks): return false
	return Rover.obstruction(Rover.position(e.rover),blocks,Ground.rocks_for(e))==""


static func map_radius(e: Dictionary) -> float:
	var radius := Rover.position(e.rover).length()
	for w: Dictionary in e.walkers.values():
		radius = maxf(radius,Walk.position(w).length())
	for drop: Dictionary in e.build.get("dropped",[]):
		if not drop.is_empty(): radius = maxf(radius,Vector2(drop.x,drop.z).length())
	return maxf(Ground.RADIO_RANGE,radius*1.14)


static func approach(e: Dictionary) -> Vector2:
	# The plan reserves this strip even when buildings are rearranged.
	return Ground.site_at(e.site,e)+Vector2(0,Plan.ZONE+4.0)


static func profile(terrain: Ground, e: Dictionary, destination: int) -> Dictionary:
	# Keep long-range charts bounded. Check the continuous segment for
	# obstacles independently of the elevation sampling interval.
	var p := Rover.position(e.rover)
	var end := Ground.site_at(destination,e)
	var metres := p.distance_to(end)
	var n := clampi(ceili(2.0*metres),2,512)
	var hit := Rover.path(p,(end-p).normalized(),obstacles(e),e.walkers,terrain.boulders)
	var heights := PackedFloat32Array()
	var first := -1
	var reason := ""
	if hit.gap<metres:
		first = ceili(n*hit.gap/metres)
		reason = hit.label
	for i in range(n+1):
		var point := p.lerp(end,float(i)/n)
		heights.append(terrain.tyre_height(point))
	return {"origin":p,"destination":destination,"metres":metres,"first":first,
		"reason":reason,"heights":heights}


static func finish_delivery(s: Dictionary, events: Array) -> void:
	var e: Dictionary = s.expedition
	e.phase = "return"
	e.setup = {}
	if e.job=="builder":
		e.plan_revision += 1
		for next: String in ["habitat","grid","garden"]:
			if next not in e.modules:
				e.project = next
				e.build = Tools.fresh()
				e.phase = "build"
				return
		e.project = ""
		return
	if "trip" in e:
		var t: Dictionary = e.trip
		t.done.append(e.cargo)
		if e.cargo=="fuel": t.fuel += Cargo.CAN_KG
		if e.cargo in Cargo.ANNEX: t.parts.append(e.cargo)
		if more(e):
			Objectives.record(events,s,"pallet","Delivered "+Cargo.NAMES[e.cargo]+". Return to Lark for the next load.")
			return
		if t.back>0: e.phase = "collect"
	Objectives.record(events,s,"delivery","Transferred "+Assembly.MANIFEST[e.cargo]+" to the outpost")


func step(s: Dictionary, events: Array, dt: float) -> void:
	var e: Dictionary = s.expedition
	if not active(s): return
	var r: Dictionary = e.rover
	var blocks := obstacles(e)
	var before: float = r.odometer
	var contact: bool = r.grounded
	Rover.step(ground,r,blocks,dt,e.walkers)
	Soil.step(s,events,ground,r.odometer-before,contact,dt)
	if e.phase=="commission":
		if Commission.step(e,dt): finish_delivery(s,events)
		return
	for who: String in e.walkers:
		Walk.step(ground,e,who,blocks,dt)
		Tools.step(s,events,who,dt)
	if e.working<0: return
	if check_work(e,e.working)!="":
		e.work = 0.0
		e.working = -1
		return
	e.work += dt
	if e.work<WORK_TIME: return
	if e.phase=="survey":
		Tools.survey(s,events,e.working)
		e.waypoint = -1
	elif e.phase=="collect":
		r.cargo = Cargo.case_name(e.trip.back)
		e.trip.loaded = true
		e.phase = "return"
		e.placed = s.time
		Objectives.record(events,s,"load_cases","Loaded %.0f kg for Ardin" % (Cargo.CASE_KG*e.trip.back))
	else:
		r.cargo = "empty"
		Rover.interrupt(r)
		r.speed = 0.0
		if e.project in Commission.JOBS and e.project not in e.modules:
			e.phase = "build"
			e.build = Tools.fresh()
			if e.project=="annex": e.build.stage = "anchor"
			e.work = 0.0
			e.working = -1
			Objectives.record(events,s,"kit","Unloaded "+Plan.NAMES[e.project]+" kit")
			return
		e.placed = s.time
		if "trip" not in e and e.job!="sustain" and e.job not in e.modules: e.modules.append(e.job)
		if e.job=="crew":
			r.remote = true
			s.lander.remote = true
			s.ops.remote = true
		if e.project in Commission.JOBS:
			if e.project=="garden": e.crop = "greens"
			e.phase = "commission"
			e.setup = Commission.initial()
		else: finish_delivery(s,events)
	e.work = 0.0
	e.working = -1


static func normalize(e: Dictionary) -> void:
	if e.is_empty(): return
	if "trip" in e: e.trip.back = int(e.trip.back)
	for k: String in ["base","site","chosen","working","waypoint","plan_revision"]: e[k] = int(e[k])
	if not e.rover.is_empty(): e.rover.away = int(e.rover.away)
	for w: Dictionary in e.walkers.values():
		w.index = int(w.index)
		w.touches = int(w.touches)
		w.bundle = int(w.bundle)
	for list: Array in [e.samples,e.cores,e.sensors,e.build.get("anchors",[]),e.build.get("seams",[]),e.build.get("courses",[]),
			e.build.get("fired",[]),e.build.get("laid",[])]:
		for i in range(list.size()): list[i] = int(list[i])


static func valid(s: Dictionary, allow_lab: bool=false) -> bool:
	var e: Variant = s.get("expedition")
	if not e is Dictionary: return false
	var job: String = s.training.id
	var shipping: bool = "manifest" in s.ops
	if shipping!=("trip" in e): return false
	if "assembly_lab" in e:
		if not allow_lab or job!="" or not shipping or not Assembly.whole(e.assembly_lab,1,2147483647): return false
		if s.ops.manifest.slots.size()!=1 or s.ops.manifest.slots[0].kind not in Cargo.HARDWARE: return false
		if s.ops.state!="docked" or s.ops.target!="waystation": return false
	if "region" in e and not Ground.Atlas.valid_region(e.region): return false
	if "rover_kit" in e and not Assembly.TrailKit.valid(e.rover_kit): return false
	if e.get("job")=="scout" and e.get("rover_kit")!=s.ops.get("rover_kit"): return false
	if "mapped" in e and not Assembly.whole(e.mapped,0,7): return false
	if "recon" in e and (e.recon!=true or e.get("job")!="scout" or e.get("site")!=-1): return false
	if "region" in e and "landed" in s.get("oru",{}):
		if not Ground.Atlas.valid_nav(s) or not Ground.Atlas.Course.same(e.region.point,s.oru.landed) or e.region.seed!=s.oru.seed: return false
	if "stock" in e:
		var stock: Variant = e.stock
		if shipping or not stock is Dictionary or not Logistics.station_ok(stock): return false
		if not Logistics.stock_ok(stock.get("rack")) or not Logistics.parts_ok(stock.get("parts")): return false
		if not Assembly.number(stock.get("fuel"),0,Cargo.CAPACITY): return false
	if ("collect" in s.ops)!=(job=="courier"): return false
	if job=="courier":
		if not e.get("stock",{}).get("pier",false) or not e.get("platform") is Dictionary or e.platform.is_empty(): return false
		if e.stock.cold+s.ops.cases>Cargo.COLD or mini(2,e.stock.cold+s.ops.cases)!=s.ops.collect: return false
	if e.is_empty(): return job not in Outpost.JOBS and not s.ops.remote
	if shipping:
		if job=="": job = "heavy"
		if job not in Cargo.DISPATCH or practice(s) or s.ops.remote or not Logistics.valid_trip(e,s): return false
		if s.ops.lander_gone and s.lander.is_empty() and (e.phase!="done" or s.ops.cases!=(0 if e.trip.cached else e.trip.back)): return false
	elif practice(s):
		if not allow_lab or job!="" or e.get("job") not in EXERCISES: return false
		if not Assembly.whole(e.exercise,1,2147483647): return false
		job = e.job
	elif job=="":
		job = task_for(s.ops.freight)
	if job not in Outpost.JOBS+["practice","builder"] or e.get("job")!=job: return false
	if not shipping and (e.get("cargo")!=s.ops.freight or (job in Cargo.PROJECTS and job!="courier") or e.get("phase")=="collect"): return false
	if job=="builder" and (not practice(s) or e.cargo!="scout"): return false
	if not shipping and job in Outpost.SURFACE and (e.cargo not in Outpost.SUPPLIES if job=="sustain" else e.cargo!=Outpost.FREIGHT[job]): return false
	if not Assembly.whole(e.get("base"),0,2147483647) or not e.get("synced") is bool: return false
	for k: String in ["chosen","site","working","waypoint"]:
		if not Assembly.whole(e.get(k),-1,Ground.SITES.size()-1): return false
	if not Outpost.valid_samples(e.get("samples")) or not e.get("modules") is Array or e.modules.size()>5: return false
	if "log_only" in e and (e.log_only!=true or job!="scout" or e.chosen!=-1 or e.samples.is_empty() or e.get("phase") not in ["return","done"]): return false
	for name: Variant in e.modules:
		if name not in ["grid","habitat","crew","garden","annex"] or e.modules.count(name)!=1: return false
	if not e.get("platform") is Dictionary or (not e.platform.is_empty() and not Outpost.platform_valid(e.platform)): return false
	if shipping:
		if e.platform.is_empty() or (Cargo.landing(s.ops.manifest) and e.site<0): return false
	elif s.training.id=="" and (e.base!=0 or not e.platform.is_empty() or job=="crew"): return false
	elif job in Outpost.SURFACE and not scouting(e) and (e.site<0 or (s.training.id!="" and e.platform.is_empty())): return false
	if not Assembly.number(e.get("work"),0,WORK_TIME): return false
	for k: String in ["placed","started"]:
		if not Assembly.number(e.get(k),-1,s.time): return false
	if e.get("phase") not in ACTIVE+["packed","done"] or not e.get("rover") is Dictionary: return false
	if not Tools.valid(e) or not Commission.valid(e) or e.get("crop") not in Outpost.CROPS: return false
	if not Soil.valid(e): return false
	if not shipping and job!="builder" and e.project!=(job if job in Plan.KINDS else ""): return false
	if e.phase=="build" and not e.synced: return false
	if not scouting(e) and (not e.samples.is_empty() or e.chosen!=-1): return false
	if e.phase=="packed":
		return e.rover.is_empty() and not s.ops.remote and e.started<0 and e.work==0 and e.working<0 and e.samples.is_empty() and e.placed<0 and e.chosen<0
	if job=="platform" or e.started<0 or (active(s) and s.lander.get("phase")!="surface"): return false
	if (e.work>0 and e.working<0) or (e.working>=0 and e.phase not in ["survey","haul","collect"]): return false
	if not scouting(e) and not e.synced: return false
	if e.phase in ["commission","return","done","collect"]:
		if e.placed<e.started and e.phase!="collect": return false
		if scouting(e) and not "log_only" in e:
			if e.samples.size()<2 or e.chosen not in e.samples or (e.site>=0 and e.site!=e.chosen): return false
		if s.ops.remote!=(job=="crew"): return false
	elif e.phase=="build":
		if s.ops.remote or e.chosen>=0 or (e.placed>=0 and job!="builder"): return false
	elif e.phase!=("survey" if scouting(e) else "haul") or s.ops.remote or e.placed>=0 or e.chosen>=0: return false
	var r: Dictionary = e.rover
	if r.get("rover_kit")!=e.get("rover_kit") or ("rover_kit" in r)!=("rover_kit" in e): return false
	var load: String = e.cargo if e.phase=="haul" else "empty"
	if shipping and e.phase=="return" and e.trip.loaded: load = Cargo.case_name(e.trip.back)
	if r.get("cargo")!=load or r.get("remote")!=s.ops.remote: return false
	if not r.get("grounded") is bool or not r.get("brake") is bool or r.get("blocked") not in ["","Station","Boulder","Radio limit","Lark","Astronaut"]: return false
	for k: String in Rover.initial("empty"):
		if k in ["remote","cargo","brake","grounded","blocked","scoop"]: continue
		if not Assembly.number(r.get(k),-1e9,1e9): return false
	for k: String in ["pitch_rate","roll_rate"]:
		if not Assembly.number(r.get(k,0.0),-1.601,1.601): return false
	if r.spring<0 or r.spring>Rover.TRAVEL+0.001: return false
	if absf(r.x)>Ground.MAX_COORDINATE or absf(r.z)>Ground.MAX_COORDINATE or absf(r.speed)>9 or r.charge<0 or r.charge>1: return false
	if r.odometer<0 or r.drive_ttl<0 or r.pan_ttl<0 or r.pan_ttl>Rover.TIMEOUT or r.drive_ttl>Rover.TIMEOUT: return false
	if absf(r.gas)>1 or absf(r.turn)>1 or absf(r.pan)>1 or absf(r.steer)>Rover.LOCK+0.00001: return false
	if e.working>=0 and check_work(e,e.working)!="": return false
	if e.phase=="commission" and (not stopped(r) or Rover.position(r).distance_to(Ground.site_at(e.site,e))>Plan.ZONE): return false
	if e.phase=="done" and (not stopped(r) or Rover.position(r).distance_to(Ground.HOME)>PARK_M+0.001): return false
	return true
