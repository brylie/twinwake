# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Physical work sites, shared fasteners and seat-local tool triggers.
## Installations grow only as the host observes work at those locations.
const Walk := preload("res://game/model/moonwalk.gd")
const Rover := Walk.Rover
const Plan := Walk.Plan
const Ground := Walk.Ground
const Assembly := Walk.Assembly
const Objectives := preload("res://game/model/objectives.gd")
const SECONDS := {"level":1.35,"driver":2.35,"welder":2.05,"core":1.95,"sensor":1.55}
const ACTION := {"level":"Place foundation","driver":"Tighten anchor","welder":"Weld seam",
	"core":"Take core","sensor":"Set seismometer","check":"Test equipment"}
const LOW := 1.06
const HIGH := 1.96
const REACH := 1.87


static func vibration(r: Dictionary, station: int) -> float:
	# A teaching signal in relative units, not a calibrated seismogram.
	# Wheel loading and motion excite the soil. Geometric spreading and
	# damping reduce the signal as Trail moves away from the receiver.
	if not r.grounded: return 0.0
	var distance := Rover.position(r).distance_to(Walk.sensor(station))
	var contact := Rover.mass(r)/496.0
	var motion := absf(r.speed)/Rover.MAX_SPEED
	var axle := absf(r.force)*0.065+absf(r.vertical)*0.18
	var propagation := exp(-0.027*distance)/sqrt(1.0+distance/4.0)
	return clampf(1.43*(motion+axle)*contact*propagation,0.0,1.0)


static func fresh() -> Dictionary:
	return {"stage":"plan","anchors":[],"seams":[]}


static func locked(e: Dictionary) -> Array:
	var result: Array = e.modules.duplicate()
	if not e.build.is_empty() and e.build.stage!="plan": result.append(e.project)
	return result


static func material(e: Dictionary) -> String:
	if e.build.is_empty(): return ""
	return {"plan":"level","anchor":"driver","frame":"welder","ready":"check"}[e.build.stage]


static func point(e: Dictionary, tool: String, i: int, stand: bool=false) -> Vector2:
	if tool=="core": return Walk.rock(i)
	if tool=="sensor": return Walk.sensor(i)
	return Ground.site_at(e.site)+Plan.socket(e.layout,e.project,i,stand)


static func progress(e: Dictionary) -> Array:
	if e.build.is_empty(): return []
	match e.build.stage:
		"anchor": return e.build.anchors
		"frame": return e.build.seams
	return []


static func reserved(e: Dictionary, who: String, tool: String, i: int) -> bool:
	for k: String in e.walkers:
		if k==who: continue
		var other: Dictionary = e.walkers[k]
		if other.tool==tool and (other.index==i or tool=="level"): return true
	return false


static func targets(e: Dictionary, who: String) -> Array:
	var tasks := []
	if e.phase=="build":
		var tool := material(e)
		for i in range(2):
			if i in progress(e) or reserved(e,who,tool,i): continue
			tasks.append([tool,i])
	for i in range(4):
		var tool := "sensor" if i in e.cores else "core"
		if i not in e.sensors and not reserved(e,who,tool,i): tasks.append([tool,i])
	return tasks


static func nearest(e: Dictionary, who: String, construction_only: bool=false) -> Dictionary:
	var w: Dictionary = e.walkers[who]
	var best := {}
	var distance := INF
	for pair: Array in targets(e,who):
		if construction_only and pair[0] in ["core","sensor"]: continue
		var p := point(e,pair[0],pair[1])
		var d := Walk.position(w).distance_to(p)
		# Prefer a reachable target, then unfinished construction over
		# optional geology when they are both further afield.
		var score := d+(120.0 if e.phase=="build" and pair[0] in ["core","sensor"] and d>REACH else 0.0)
		if score>=distance: continue
		distance = score
		best = {"tool":pair[0],"index":pair[1],"point":p,"distance":d}
	return best


static func footprint_clear(e: Dictionary) -> String:
	var centre := Ground.site_at(e.site)
	for item: Vector3 in Plan.bodies(e.layout,e.project):
		var p := centre+Vector2(item.x,item.z)
		if p.distance_to(Rover.position(e.rover))<item.y+1.79: return "Move Trail clear of the pad."
		for suit: Dictionary in e.walkers.values():
			if p.distance_to(Walk.position(suit))<item.y+Walk.RADIUS+0.012:
				return "Step outside the foundation and stairs."
	return ""


static func issue(e: Dictionary, who: String, tool: String, index: int) -> String:
	if who not in e.walkers: return "Step out of Trail to use a hand tool."
	var w: Dictionary = e.walkers[who]
	if tool not in Walk.TOOLS or index<0 or index>3: return "Choose a tool station."
	if not w.grounded or Vector2(w.vx,w.vz).length()>0.17: return "Stand still to use a tool."
	if reserved(e,who,tool,index): return "Your partner is working here."
	if tool in ["core","sensor"]:
		if tool=="core" and index in e.cores: return "Core already catalogued."
		if tool=="sensor" and (index not in e.cores or index in e.sensors): return "Sample this rock before setting up the sensor."
	else:
		if e.phase!="build" or index>1 or tool!=material(e) or index in progress(e): return "Check the current build step."
		if tool=="level":
			var room := footprint_clear(e)
			if room!="": return room
	var p := point(e,tool,index)
	if p.distance_to(Walk.position(w))>REACH: return "Move closer to the marked point."
	if tool=="sensor":
		if p.distance_to(Rover.position(e.rover))<2.1: return "Move Trail clear of the sensor."
		for suit: Dictionary in e.walkers.values():
			if p.distance_to(Walk.position(suit))<0.82: return "Leave room for the instrument."
	return ""


static func begin(e: Dictionary, who: String, cmd: Dictionary) -> String:
	if who not in e.walkers: return "Step out of Trail to use tools."
	var w: Dictionary = e.walkers[who]
	var tool: Variant = cmd.get("tool")
	if tool not in Walk.TOOLS or not Assembly.whole(cmd.get("index"),0,3): return "Choose a marked work point."
	var index := int(cmd.index)
	if w.tool!="":
		if w.tool!=tool or index!=w.index: return "Release the tool before changing jobs."
		w.trigger = Rover.TIMEOUT
		return ""
	var reason := issue(e,who,tool,index)
	if reason!="": return reason
	Walk.interrupt(w)
	w.vx = 0.0
	w.vz = 0.0
	w.fade = 0.0
	w.tool = tool
	w.index = index
	w.trigger = Rover.TIMEOUT
	return ""


static func release(s: Dictionary, events: Array, who: String, abort: bool) -> String:
	var e: Dictionary = s.expedition
	if who not in e.walkers: return ""
	var w: Dictionary = e.walkers[who]
	if w.tool=="driver" and not abort and issue(e,who,"driver",w.index)=="":
		if w.age>=LOW and w.age<=HIGH:
			e.build.anchors.append(w.index)
			if e.build.anchors.size()==2:
				e.build.stage = "frame"
				Objectives.record(events,s,"anchors",Plan.NAMES[e.project]+" anchors secured")
			Walk.report(w,"Anchor set")
		else: Walk.report(w,"Too loose" if w.age<LOW else "Too tight")
	else: Walk.cancel(w)
	return ""


static func survey(s: Dictionary, events: Array, index: int) -> void:
	var e: Dictionary = s.expedition
	if e.phase!="survey" or index>=3 or index in e.samples: return
	e.samples.append(index)
	if e.working==index:
		e.work = 0.0
		e.working = -1
	if e.waypoint==index: e.waypoint = -1
	var id: String = ["survey_one","survey_two","survey_three"][e.samples.size()-1]
	Objectives.record(events,s,id,"Measured light and ice at "+Ground.SITES[index].name)


static func step(s: Dictionary, events: Array, who: String, dt: float) -> void:
	var e: Dictionary = s.expedition
	var w: Dictionary = e.walkers[who]
	if w.tool=="": return
	w.trigger = maxf(0,w.trigger-dt)
	if w.trigger<=0 or issue(e,who,w.tool,w.index)!="":
		Walk.report(w,"Tool free")
		return
	var direction := point(e,w.tool,w.index)-Walk.position(w)
	w.yaw = wrapf(rotate_toward(w.yaw,Ground.bearing(direction),dt*10.0),-PI,PI)
	w.age += dt
	if w.age<SECONDS[w.tool]: return
	match w.tool:
		"core":
			e.cores.append(w.index)
			Objectives.record(events,s,"core","Suit 0%s sealed a core of %s" % [who,Walk.ROCKS[w.index].to_lower()])
			survey(s,events,w.index)
			Walk.report(w,"Core sealed")
		"sensor":
			e.sensors.append(w.index)
			Objectives.record(events,s,"sensor","Suit 0%s installed seismometer 0%d" % [who,w.index+1])
			Walk.report(w,"Station online")
		"level":
			e.build.stage = "anchor"
			e.plan_revision += 1
			Objectives.record(events,s,"foundation",Plan.NAMES[e.project]+" foundation levelled")
			Walk.report(w,"Pad level")
		"driver":
			Walk.report(w,"Too tight")
		"welder":
			e.build.seams.append(w.index)
			if e.build.seams.size()==2:
				e.build.stage = "ready"
				Objectives.record(events,s,"seams",Plan.NAMES[e.project]+" frame sealed")
			Walk.report(w,"Seam sealed")


static func indices(values: Variant, last: int) -> bool:
	if not values is Array or values.size()>last+1: return false
	for i: Variant in values:
		if not Assembly.whole(i,0,last) or values.count(i)!=1: return false
	return true


static func valid_science(data: Dictionary) -> bool:
	if not indices(data.get("cores"),3) or not indices(data.get("sensors"),3): return false
	for i: Variant in data.sensors:
		if i not in data.cores: return false
	return true


static func valid(e: Dictionary) -> bool:
	if not valid_science(e) or Plan.issue(e.get("layout"))!="": return false
	if not Assembly.whole(e.get("plan_revision"),0,2147483647): return false
	if not e.get("build") is Dictionary or not e.get("project") in Plan.KINDS+["","annex"]: return false
	if e.project=="annex" and ("trip" not in e or "habitat" not in e.modules): return false
	if not Walk.valid(e): return false
	var b: Dictionary = e.build
	if e.phase!="build": return b.is_empty()
	if e.site<0 or e.project not in Plan.KINDS+["annex"] or e.project in e.modules: return false
	if e.project=="annex" and b.get("stage")=="plan": return false
	if not indices(b.get("anchors"),1) or not indices(b.get("seams"),1): return false
	match b.get("stage"):
		"plan","anchor": return b.anchors.is_empty() and b.seams.is_empty() if b.stage=="plan" else b.anchors.size()<2 and b.seams.is_empty()
		"frame": return b.anchors.size()==2 and b.seams.size()<2
		"ready": return b.anchors.size()==2 and b.seams.size()==2
	return false
