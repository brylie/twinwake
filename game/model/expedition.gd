# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Flight-local work. Only a safe return lets the host copy a result
## to the permanent outpost. The lab runs this same state machine.
const Rover := preload("res://game/model/rover.gd")
const Ground := Rover.Ground
const Assembly := Rover.Assembly
const Outpost := preload("res://game/model/outpost.gd")
const Commission := preload("res://game/model/commission.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const ENGINEER := ["waypoint","pan","field_work","claim_site","sync_base","deploy_rover","set_secondary"]
const PILOT := ["drive_rover","park_rover","tow","set_primary"]
const ACTIVE := ["survey","haul","commission","return"]
const EXERCISES := ["practice","grid","habitat","garden"]
const WORK_TIME := 2.4
const ALIGN := 0.175
const SURVEY_M := 8.0
const WORK_M := 3.65
const PARK_M := 3.4
var ground := Ground.new()


static func begin(job: String, freight: String, base: Dictionary) -> Dictionary:
	if job not in Outpost.JOBS+["practice"]: return {}
	var modules := []
	for id: String in ["grid","habitat","crew","garden"]:
		if base[id]: modules.append(id)
	return {"job":job,"cargo":freight,"base":base.revision,"phase":"packed","site":base.site,
		"waypoint":-1,"chosen":-1,"samples":[],"modules":modules,"synced":false,"work":0.0,"working":-1,
		"rover":{},"setup":{},"crop":base.crop,"platform":base.platform.duplicate(true),"placed":-1.0,"started":-1.0}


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
		Rover.interrupt(s.expedition.rover)
		Commission.interrupt(s.expedition.setup)
		s.expedition.work = 0.0
		s.expedition.working = -1


static func nearest(p: Vector2, excluded: Array=[]) -> int:
	var found := -1
	var best := INF
	for i in range(Ground.SITES.size()):
		if i in excluded: continue
		var distance := p.distance_squared_to(Ground.site_at(i))
		if distance<best:
			found = i
			best = distance
	return found


static func target(e: Dictionary) -> int:
	if e.phase=="return": return -1
	if e.phase!="survey": return e.site
	if e.waypoint>=0: return int(e.waypoint)
	var p := Rover.position(e.rover)
	var i := nearest(p)
	if e.samples.size()<2 and i in e.samples: return nearest(p,e.samples)
	return i


static func error_angle(r: Dictionary, site: int) -> float:
	var delta := Ground.site_at(site)+Ground.PROBE-Rover.position(r)
	return angle_difference(r.angle,Ground.bearing(delta))


static func stopped(r: Dictionary) -> bool:
	return r.grounded and absf(r.speed)<0.12


static func check_work(e: Dictionary, site: int) -> String:
	if e.phase not in ["survey","haul"] or site<0: return "Choose a field site first."
	var r: Dictionary = e.rover
	var distance := Rover.position(r).distance_to(Ground.site_at(site))
	if distance>(SURVEY_M if e.phase=="survey" else WORK_M): return "Move inside the work circle."
	if not stopped(r): return "Brake and hold position."
	if e.phase=="survey" and site in e.samples: return "This site is already surveyed."
	if e.phase=="haul" and not clear_drop(e): return "Move closer to the site centre to clear the equipment."
	if absf(error_angle(r,site))>ALIGN: return "Turn the mast toward the target with Q and E."
	return ""


static func command(s: Dictionary, events: Array, cmd: Dictionary) -> String:
	var e: Dictionary = s.expedition
	if e.is_empty() or s.impacted: return "Select a field mission first."
	if cmd.op=="sync_base":
		if s.body!=Orbit.MOON or not Orbit.stable(s) or not s.ops.link or e.platform.is_empty() or e.site<0 or e.synced or not s.lander.is_empty():
			return "Connect the radio in Oru orbit to download a site fix."
		e.synced = true
		Objectives.record(events,s,"sync_base","Waystation transmitted the beacon coordinates")
		return ""
	if s.lander.get("phase")!="surface" or not s.lander.sample:
		return "Land and seal the rock sample first."
	if cmd.op=="deploy_rover":
		if e.phase!="packed" or e.job=="platform": return "Trail is already on Oru."
		if not scouting(e) and not e.synced: return "Download the site fix in Oru orbit first."
		e.phase = "survey" if scouting(e) else "haul"
		e.started = s.time
		e.rover = Rover.initial("empty" if scouting(e) else e.cargo)
		s.lander.cargo_kg = 0.0
		Objectives.record(events,s,"deploy_rover","Boarded Trail beside Lark")
		return ""
	if not active(s): return "Board Trail first."
	if e.phase=="commission":
		if cmd.op not in Commission.CONTROLS: return "Finish the instrument checks before moving Trail."
		return Commission.command(e.setup,cmd)
	# A final release may have crossed the completion snapshot in transit.
	if e.phase=="return" and e.job in Commission.JOBS and cmd.op in Commission.CONTROLS and cmd.get("value")==0:
		return ""
	var r: Dictionary = e.rover
	var p := Rover.position(r)
	match cmd.op:
		"drive_rover","pan":
			return Rover.command(r,cmd)
		"waypoint":
			if e.phase!="survey" or not Assembly.whole(cmd.get("index"),-1,Ground.SITES.size()-1):
				return "Choose a site on the survey chart."
			e.waypoint = int(cmd.index)
		"field_work":
			if e.working>=0: return "Keep the mast steady until the scan finishes."
			var site := nearest(p) if e.phase=="survey" else int(e.site)
			var issue := check_work(e,site)
			if issue!="": return issue
			e.working = site
			e.work = 0.0
		"claim_site":
			var site := nearest(p)
			if e.phase!="survey" or e.samples.size()<2 or site not in e.samples or not stopped(r) or p.distance_to(Ground.site_at(site))>SURVEY_M:
				return "Survey two sites and park at a measured site to place the beacon."
			if e.site>=0 and site!=e.site: return "Return to the established site. Its beacon stays in place."
			e.chosen = site
			e.phase = "return"
			e.placed = s.time
			Objectives.record(events,s,"claim_site","Beacon set at "+Ground.SITES[site].name)
		"park_rover":
			if e.phase!="return" or p.distance_to(Ground.HOME)>PARK_M or not stopped(r):
				return "Finish the site work and stop beside Lark."
			stop(s)
			e.phase = "done"
			r.speed = 0.0
			Objectives.record(events,s,"park_rover","Trail secured for the next expedition")
		"tow":
			if not stopped(r): return "Stop before requesting a recovery tow."
			# Recover to the pad with the same cargo, battery and survey.
			var tow := Rover.initial(r.cargo)
			for k: String in ["charge","odometer","remote"]: tow[k] = r[k]
			e.rover = tow
			stop(s)
		_:
			return "Unknown field command."
	return ""


static func obstacles(e: Dictionary, unloading: bool=false) -> Array:
	var blocks := []
	for site: Dictionary in Ground.SITES:
		var at: Vector2 = site.at+Ground.PROBE
		blocks.append(Vector3(at.x,0.91,at.y))
	var chosen: int = e.site if e.site>=0 else e.chosen
	if chosen<0: return blocks
	var centre := Ground.site_at(chosen)
	for item: Array in [["grid",Ground.SUN_BANK,2.17],["habitat",Ground.HAB,2.41],
			["habitat",Ground.STAIRS,0.84],["garden",Ground.FARM,2.26]]:
		if item[0] in e.modules or (unloading and item[0]==e.job):
			var pos: Vector2 = centre+item[1]
			blocks.append(Vector3(pos.x,item[2],pos.y))
	if e.job in ["sustain","crew"] and (unloading or e.placed>=0):
		var crates := centre+Ground.STORES
		blocks.append(Vector3(crates.x,0.87,crates.y))
	return blocks


static func clear_drop(e: Dictionary) -> bool:
	return Rover.obstruction(Rover.position(e.rover),obstacles(e,true))==""


static func profile(terrain: Ground, e: Dictionary, destination: int) -> Dictionary:
	# A straight sight line across the field, sampled at most 50 cm apart.
	# The engineer sees obstructions using the driver's own clearance limits.
	var p := Rover.position(e.rover)
	var end := Ground.site_at(destination)
	var metres := p.distance_to(end)
	var n := maxi(2,ceili(2.0*metres))
	var blocks := obstacles(e)
	var heights := PackedFloat32Array()
	var first := -1
	var reason := ""
	for i in range(n+1):
		var point := p.lerp(end,float(i)/n)
		heights.append(terrain.elevation(point))
		if first<0:
			reason = Rover.obstruction(point,blocks)
			if reason!="": first = i
	return {"origin":p,"destination":destination,"metres":metres,"first":first,
		"reason":reason,"heights":heights}


static func finish_delivery(s: Dictionary, events: Array) -> void:
	var e: Dictionary = s.expedition
	e.phase = "return"
	e.setup = {}
	Objectives.record(events,s,"delivery","Transferred "+Assembly.MANIFEST[e.cargo]+" to the outpost")


func step(s: Dictionary, events: Array, dt: float) -> void:
	var e: Dictionary = s.expedition
	if not active(s): return
	var r: Dictionary = e.rover
	Rover.step(ground,r,obstacles(e),dt)
	if e.phase=="commission":
		if Commission.step(e,dt): finish_delivery(s,events)
		return
	if e.working<0: return
	if check_work(e,e.working)!="":
		e.work = 0.0
		e.working = -1
		return
	e.work += dt
	if e.work<WORK_TIME: return
	if e.phase=="survey":
		e.samples.append(e.working)
		e.waypoint = -1
		var id: String = ["survey_one","survey_two","survey_three"][e.samples.size()-1]
		Objectives.record(events,s,id,"Measured light and ice at "+Ground.SITES[e.working].name)
	else:
		e.placed = s.time
		r.cargo = "empty"
		if e.job!="sustain" and e.job not in e.modules: e.modules.append(e.job)
		Rover.interrupt(r)
		r.speed = 0.0
		if e.job=="crew":
			r.remote = true
			s.lander.remote = true
			s.ops.remote = true
		if e.job in Commission.JOBS:
			if e.job=="garden": e.crop = "greens"
			e.phase = "commission"
			e.setup = Commission.initial()
		else: finish_delivery(s,events)
	e.work = 0.0
	e.working = -1


static func normalize(e: Dictionary) -> void:
	if e.is_empty(): return
	for k: String in ["base","site","chosen","working","waypoint"]: e[k] = int(e[k])
	for i in range(e.samples.size()): e.samples[i] = int(e.samples[i])


static func valid(s: Dictionary, allow_lab: bool=false) -> bool:
	var e: Variant = s.get("expedition")
	if not e is Dictionary: return false
	var job: String = s.training.id
	if e.is_empty(): return job not in Outpost.JOBS and not s.ops.remote
	if practice(s):
		if not allow_lab or job!="" or e.get("job") not in EXERCISES: return false
		if not Assembly.whole(e.exercise,1,2147483647): return false
		job = e.job
	elif job=="":
		job = task_for(s.ops.freight)
	if job not in Outpost.JOBS+["practice"] or e.get("job")!=job or e.get("cargo")!=s.ops.freight: return false
	if job in Outpost.SURFACE and (e.cargo not in Outpost.SUPPLIES if job=="sustain" else e.cargo!=Outpost.FREIGHT[job]): return false
	if not Assembly.whole(e.get("base"),0,2147483647) or not e.get("synced") is bool: return false
	for k: String in ["chosen","site","working","waypoint"]:
		if not Assembly.whole(e.get(k),-1,Ground.SITES.size()-1): return false
	if not Outpost.valid_samples(e.get("samples")) or not e.get("modules") is Array or e.modules.size()>4: return false
	for name: Variant in e.modules:
		if name not in ["grid","habitat","crew","garden"] or e.modules.count(name)!=1: return false
	if not e.get("platform") is Dictionary or (not e.platform.is_empty() and not Outpost.platform_valid(e.platform)): return false
	if s.training.id=="" and (e.base!=0 or not e.platform.is_empty() or job=="crew"): return false
	if job in Outpost.SURFACE and not scouting(e) and (e.site<0 or (s.training.id!="" and e.platform.is_empty())): return false
	if not Assembly.number(e.get("work"),0,WORK_TIME): return false
	for k: String in ["placed","started"]:
		if not Assembly.number(e.get(k),-1,s.time): return false
	if e.get("phase") not in ACTIVE+["packed","done"] or not e.get("rover") is Dictionary: return false
	if not Commission.valid(e) or e.get("crop") not in Outpost.CROPS: return false
	if not scouting(e) and (not e.samples.is_empty() or e.chosen!=-1): return false
	if e.phase=="packed":
		return e.rover.is_empty() and not s.ops.remote and e.started<0 and e.work==0 and e.working<0 and e.samples.is_empty() and e.placed<0 and e.chosen<0
	if job=="platform" or e.started<0 or (active(s) and s.lander.get("phase")!="surface"): return false
	if (e.work>0 and e.working<0) or (e.working>=0 and e.phase not in ["survey","haul"]): return false
	if not scouting(e) and not e.synced: return false
	if e.phase in ["commission","return","done"]:
		if e.placed<e.started or (scouting(e) and (e.samples.size()<2 or e.chosen not in e.samples)): return false
		if scouting(e) and e.site>=0 and e.site!=e.chosen: return false
		if s.ops.remote!=(job=="crew"): return false
	elif e.phase!=("survey" if scouting(e) else "haul") or s.ops.remote or e.placed>=0 or e.chosen>=0: return false
	var r: Dictionary = e.rover
	if r.get("cargo")!=(e.cargo if e.phase=="haul" else "empty") or r.get("remote")!=s.ops.remote: return false
	if not r.get("grounded") is bool or not r.get("brake") is bool or r.get("blocked") not in ["","Station","Boulder","Radio limit","Lark"]: return false
	for k: String in Rover.initial("empty"):
		if k in ["remote","cargo","brake","grounded","blocked"]: continue
		if not Assembly.number(r.get(k),-1e9,1e9): return false
	if Rover.position(r).length()>Ground.LIMIT+0.001 or absf(r.speed)>9 or r.charge<0 or r.charge>1: return false
	if r.odometer<0 or r.drive_ttl<0 or r.pan_ttl<0 or r.pan_ttl>Rover.TIMEOUT or r.drive_ttl>Rover.TIMEOUT: return false
	if absf(r.gas)>1 or absf(r.turn)>1 or absf(r.pan)>1 or absf(r.steer)>Rover.LOCK+0.00001: return false
	if e.working>=0 and check_work(e,e.working)!="": return false
	if e.phase=="commission" and (not stopped(r) or Rover.position(r).distance_to(Ground.site_at(e.site))>WORK_M): return false
	if e.phase=="done" and (not stopped(r) or Rover.position(r).distance_to(Ground.HOME)>PARK_M+0.001): return false
	return true
