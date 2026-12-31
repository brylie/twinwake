# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Physical work sites, shared fasteners and seat-local tool triggers.
## Installations grow only as the host observes work at those locations.
const Walk := preload("res://game/model/moonwalk.gd")
const Rover := Walk.Rover
const Soil := Rover.Soil
const Plan := Walk.Plan
const Ground := Walk.Ground
const Assembly := Walk.Assembly
const Objectives := preload("res://game/model/objectives.gd")
const INSERT := 0.60
const SECONDS := {"level":1.35,"driver":2.35,"welder":2.05,"core":1.95,"sensor":1.55,
	"take":0.85,"mount":3.40,"crimp":2.83,"pressure":3.35,"align":2.96,
	"sinter":3.90,"lift":1.55,"lay":INSERT+Soil.BLOCKS*1.0}
const FINISH := {"habitat":"welder","garden":"pressure","grid":"crimp","annex":"align"}
const CASES := {"habitat":["Wall panels A","Wall panels B"],"garden":["Glass pack A","Glass pack B"],
	"grid":["Array drive A","Drill feed B"],"annex":["Sample oven A","Optics kit B"]}
const STOPS := 3
# The frame and pressure skins ship on the pallet. A three-slot
# magazine supplies the ancillary fittings for each side in order.
const FITTINGS := {
	"habitat":[["Hatch rails","Window seals","Aft insulation"],["Door guides","Window seals","Aft insulation"]],
	"garden":[["Front clips","Side seals","Rear clamps"],["Front clips","Side seals","Rear clamps"]],
	"grid":[["Motor leads","Tank straps","Solar drive"],["Drill teeth","Tank straps","Ice feed"]],
	"annex":[["Oven liner","Heat shield","Thermocouple"],["Lens mount","Light baffle","Detector"]]
}
# Simulated ferrule diameters, seal test pressures and sight offsets.
# The two lamps and the centre of the release window all use the same
# transfer functions as the live instruments.
const TARGET := {"crimp":[13.0,10.2],"pressure":[49.0,43.0],"align":[0.0,0.0],"sinter":[1050.0,1050.0]}
const ERROR := {"crimp":1.24,"pressure":3.0,"align":0.775,"sinter":85.0}
const UNITS := {"crimp":" mm","pressure":" kPa","align":"°","sinter":" °C"}
const SCALE := {"crimp":Vector2(6.0,18.0),"pressure":Vector2(0.0,60.0),"align":Vector2(-6.0,6.0),"sinter":Vector2(0.0,1370.0)}
const ZERO := [-4.2,5.6]
const REVERSE := ["pressure","align","sinter"]
const SEALED := {"welder":"Seam sealed","crimp":"Connector crimped","pressure":"Seal holds","align":"Lens aligned"}
const ACTION := {"level":"Survey pad","driver":"Tighten anchor","welder":"Weld seam",
	"sinter":"Fire six blocks","lift":"Lift blocks","lay":"Lay footings",
	"core":"Take core","sensor":"Set seismometer","check":"Test equipment","take":"Pick up case",
	"mount":"Install parts","crimp":"Crimp terminal","pressure":"Check seal","align":"Align optics"}
const LOW := 1.06
const HIGH := 1.96
const REACH := 1.87


static func vibration(r: Dictionary, station: int, e: Dictionary={}) -> float:
	# A teaching signal in relative units, not a calibrated seismogram.
	# Wheel loading and motion excite the soil. Geometric spreading and
	# damping reduce the signal as Trail moves away from the receiver.
	if not r.grounded: return 0.0
	var distance := Rover.position(r).distance_to(Walk.sensor(station,e))
	var contact := Rover.mass(r)/496.0
	var motion := absf(r.speed)/Rover.MAX_SPEED
	var axle := absf(r.force)*0.065+absf(r.vertical)*0.18
	var propagation := exp(-0.027*distance)/sqrt(1.0+distance/4.0)
	return clampf(1.43*(motion+axle)*contact*propagation,0.0,1.0)


static func fresh() -> Dictionary:
	return {"stage":"plan","anchors":[],"seams":[],"courses":[0,0],"feed":[0.0,0.0],"dropped":[{},{}]}


static func upgrade(build: Dictionary) -> void:
	if build.is_empty(): return
	# Builder saves from earlier games can already contain sealed joints.
	build.merge({"courses":[STOPS if 0 in build.seams else 0,STOPS if 1 in build.seams else 0],
		"feed":[0.0,0.0],"dropped":[{},{}]})


static func block_feed(portion: float) -> float:
	# Clamp the carrier before the bottom block can enter the rails.
	return clampf((portion*SECONDS.lay-INSERT)/(SECONDS.lay-INSERT),0.0,1.0)


static func laid_count(portion: float) -> int:
	return floori(block_feed(portion)*Soil.BLOCKS+0.000001)


static func carried(e: Dictionary, i: int) -> String:
	for who: String in e.walkers:
		if e.walkers[who].bundle==i: return who
	return ""


static func set_down(e: Dictionary, who: String, blocks: Array) -> String:
	var w: Dictionary = e.walkers.get(who,{})
	if w.is_empty() or w.bundle<0: return "Pick up a case at the marked pallet first."
	if w.tool!="": return "Release the tool before setting down the case."
	if not w.grounded or Vector2(w.vx,w.vz).length()>0.17: return "Stop on solid ground to set down the case."
	var p := Walk.position(w)
	var there := false
	for turn: float in [0.0,PI/2,-PI/2,PI]:
		var aim := Walk.position(w)+Ground.forward(w.yaw+turn)*0.62
		if not Walk.clear(aim,e,who,blocks): continue
		var other: Dictionary = e.build.dropped[1-w.bundle]
		if not other.is_empty() and Vector2(other.x,other.z).distance_to(aim)<0.63: continue
		p = aim
		there = true
		break
	if not there: return "Take a step away from the work to set down your case."
	e.build.dropped[w.bundle] = {"x":p.x,"z":p.y}
	w.bundle = -1
	Walk.report(w,"Case down")
	return ""


static func reading(tool: String, i: int, stroke: float) -> float:
	match tool:
		"sinter": return 20.0+1440.0*(1.0-exp(-stroke/1.82))
		"crimp": return 18.0-4.0*stroke
		"pressure": return 65.0*(1.0-exp(-stroke/1.76))
		"align": return ZERO[i]-signf(ZERO[i])*2.5*stroke
	return stroke


static func travel(tool: String, i: int, value: float) -> float:
	match tool:
		"sinter": return -1.82*log(1.0-(value-20.0)/1440.0)
		"crimp": return (18.0-value)/4.0
		"pressure": return -1.76*log(1.0-value/65.0)
		"align": return (ZERO[i]-value)*signf(ZERO[i])/2.5
	return value


static func limits(tool: String, i: int) -> Vector2:
	if tool=="driver": return Vector2(LOW,HIGH)
	if tool not in TARGET: return Vector2.ZERO
	var a := travel(tool,i,TARGET[tool][i]-ERROR[tool])
	var b := travel(tool,i,TARGET[tool][i]+ERROR[tool])
	return Vector2(minf(a,b),maxf(a,b))


static func mark(tool: String, i: int) -> float:
	var band := limits(tool,i)
	return travel(tool,i,TARGET[tool][i]) if tool in TARGET else (band.x+band.y)*0.5


static func instrument(tool: String, i: int, stroke: float) -> String:
	var value := reading(tool,i,stroke)
	return "%.1f%s" % [0.0 if absf(value)<0.05 else value,UNITS[tool]]


static func dial(tool: String, i: int, stroke: float) -> Vector3:
	# Pointer and the low/high edges of the green sector, in display units.
	if tool=="driver": return Vector3(stroke,LOW,HIGH)/SECONDS.driver
	var value := reading(tool,i,stroke)
	var centre: float = TARGET[tool][i]
	var extent: Vector2 = SCALE[tool]
	var sample := Vector3(value,centre-ERROR[tool],centre+ERROR[tool])
	return (sample-Vector3.ONE*extent.x)/(extent.y-extent.x)


static func matched(tool: String, i: int, stroke: float) -> bool:
	if tool in TARGET: return absf(reading(tool,i,stroke)-TARGET[tool][i])<=ERROR[tool]+0.000001
	return tool=="driver" and stroke>=LOW and stroke<=HIGH


static func next(e: Dictionary, who: String, i: int) -> String:
	if e.build.stage not in ["frame","pave"]: return material(e)
	var taking: int = e.walkers.get(who,{}).get("bundle",-1)
	if e.build.stage=="pave":
		if taking>=0: return "lay" if taking==i else ""
		if i in e.build.laid or carried(e,i)!="": return ""
		return "lift" if i in e.build.fired else "sinter"
	if taking>=0: return "mount" if taking==i else ""
	if i in e.build.seams: return ""
	if e.build.courses[i]==STOPS: return FINISH[e.project]
	if carried(e,i)!="": return ""
	return "take"


static func locked(e: Dictionary) -> Array:
	var result: Array = e.modules.duplicate()
	if not e.build.is_empty() and e.build.stage!="plan": result.append(e.project)
	return result


static func needs_core(e: Dictionary) -> bool:
	# A core from the original scouting trip counts too. Earlier outposts
	# predate the local assay and keep their original commissioning test.
	return "region" in e and e.project=="annex" and e.phase=="build" and e.build.get("stage")=="ready" and e.site not in e.cores


static func material(e: Dictionary) -> String:
	if e.build.is_empty(): return ""
	return {"plan":"level","pave":"sinter","anchor":"driver","frame":"welder","ready":"check"}[e.build.stage]


static func fitting_name(e: Dictionary, i: int) -> String:
	var n: int = mini(STOPS-1,e.build.courses[i])
	return "%s%d  ·  %s" % ["A" if i==0 else "B",n+1,FITTINGS[e.project][i][n]]


static func point(e: Dictionary, tool: String, i: int, stand: bool=false) -> Vector2:
	if tool=="core": return Walk.rock(i,e)
	if tool=="sensor": return Walk.sensor(i,e)
	if tool in ["take","lift","sinter"]:
		var dropped: Dictionary = e.build.dropped[i]
		if not dropped.is_empty(): return Vector2(dropped.x,dropped.z)
		var d := -1.0 if i==0 else 1.0
		return Ground.site_at(e.site,e)+Ground.STORES+Vector2(d*(1.60 if stand else 0.435),0.632)
	if tool=="mount":
		var kind: String = "habitat" if e.project=="annex" else e.project
		var angle := Plan.fitting(e.layout,kind,i,mini(STOPS-1,e.build.courses[i]))
		var radial := Plan.axis(e.layout,kind,angle)
		return Ground.site_at(e.site,e)+Plan.offset(e.layout,kind)+radial*(Plan.RING[kind]+(1.05 if stand else 0.0))
	return Ground.site_at(e.site,e)+Plan.socket(e.layout,e.project,i,stand)


static func progress(e: Dictionary) -> Array:
	if e.build.is_empty(): return []
	match e.build.stage:
		"pave": return e.build.laid
		"anchor": return e.build.anchors
		"frame": return e.build.seams
	return []


static func reserved(e: Dictionary, who: String, tool: String, i: int) -> bool:
	for k: String in e.walkers:
		if k==who: continue
		var other: Dictionary = e.walkers[k]
		if other.tool==tool and (other.index==i or tool=="level"): return true
	return false


static func available_soil(e: Dictionary, i: int) -> float:
	# Heat reserves the other die's charge until release. Use this same
	# balance for trigger checks, suit guidance and both seats' ledgers.
	var held := Soil.BATCH if reserved(e,"","sinter",1-i) else 0.0
	return maxf(0.0,e.regolith.kg-held)


static func targets(e: Dictionary, who: String) -> Array:
	var tasks := []
	if e.phase=="build" and not needs_core(e):
		for i in range(2):
			var tool := next(e,who,i)
			if tool=="" or i in progress(e) or reserved(e,who,tool,i): continue
			tasks.append([tool,i])
		if e.walkers[who].bundle>=0: return tasks
	for i in range(4):
		var tool := "sensor" if i in e.cores else "core"
		if i not in e.sensors and not reserved(e,who,tool,i): tasks.append([tool,i])
	return tasks


static func nearest(e: Dictionary, who: String, construction_only: bool=false) -> Dictionary:
	var w: Dictionary = e.walkers[who]
	var best := {}
	var distance := INF
	for pair: Array in targets(e,who):
		var reference: bool = needs_core(e) and pair[0]=="core" and pair[1]==e.site
		if construction_only and pair[0] in ["core","sensor"] and not reference: continue
		var p := point(e,pair[0],pair[1])
		var d := Walk.position(w).distance_to(p)
		# Prefer a reachable target, then unfinished construction over
		# optional geology when they are both further afield.
		var score := d+(120.0 if e.phase=="build" and not reference and pair[0] in ["core","sensor"] and d>REACH else 0.0)
		# A finished stack remains usable even with no loose material left.
		# Guide the suit to it instead of the slightly nearer empty press.
		if pair[0]=="sinter" and available_soil(e,pair[1])<Soil.BATCH: score += 60.0
		if score>=distance: continue
		distance = score
		best = {"tool":pair[0],"index":pair[1],"point":p,"distance":d}
	return best


static func footprint_clear(e: Dictionary) -> String:
	var centre := Ground.site_at(e.site,e)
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
		if w.bundle>=0: return "Mount the parts or put the case down with G first."
		if tool=="core" and index in e.cores: return "Core already catalogued."
		if tool=="sensor" and (index not in e.cores or index in e.sensors): return "Sample this rock before setting up the sensor."
	else:
		if e.phase!="build" or index>1 or tool!=next(e,who,index) or index in progress(e): return "Check the current build step."
		if tool=="level":
			var room := footprint_clear(e)
			if room!="": return room
		if tool=="sinter":
			var missing := Soil.BATCH-available_soil(e,index)
			if missing>0:
				return "Bring %.1f kg more regolith in Trail." % (ceilf(missing*10.0)/10.0)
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
	var reverse: Variant = cmd.get("reverse",false)
	if not reverse is bool or (reverse and tool not in REVERSE): return "Check the tool direction."
	if tool=="mount" and cmd.has("course"):
		# Ignore repeat packets still in flight after a magazine seats.
		if index>1 or e.phase!="build" or e.build.courses[index]!=cmd.course: return ""
	if w.tool!="":
		if w.tool!=tool or index!=w.index: return "Release the tool before changing jobs."
		w.trigger = Rover.TIMEOUT
		w.reverse = reverse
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
	w.reverse = reverse
	if tool=="mount": w.age = e.build.feed[index]*SECONDS.mount
	if tool=="lay": w.age = e.build.feed[index]*SECONDS.lay
	if tool=="welder": w.age = e.build.feed[index]*SECONDS.welder
	return ""


static func finish(s: Dictionary, events: Array, w: Dictionary) -> void:
	var e: Dictionary = s.expedition
	e.build.feed[w.index] = 0.0
	e.build.seams.append(w.index)
	Objectives.record(events,s,"joint",CASES[e.project][w.index]+" · "+SEALED[w.tool])
	if e.build.seams.size()==2:
		e.build.stage = "ready"
		Objectives.record(events,s,"seams",Plan.NAMES[e.project]+" ready for commissioning")
	Walk.report(w,SEALED[w.tool])


static func release(s: Dictionary, events: Array, who: String, abort: bool) -> String:
	var e: Dictionary = s.expedition
	if who not in e.walkers: return ""
	var w: Dictionary = e.walkers[who]
	if w.tool=="sinter" and not abort and issue(e,who,w.tool,w.index)=="":
		if matched(w.tool,w.index,w.age):
			e.regolith.kg -= Soil.BATCH
			e.build.fired.append(w.index)
			e.build.fired_at[w.index] = s.time
			Objectives.record(events,s,"sinter","60 kg screened and fired into six footing blocks")
			Walk.report(w,"Six blocks fired")
		else: Walk.report(w,"Missed band")
	elif w.tool in TARGET and not abort and issue(e,who,w.tool,w.index)=="":
		if matched(w.tool,w.index,w.age): finish(s,events,w)
		else: Walk.report(w,"Missed band")
	elif w.tool=="driver" and not abort and issue(e,who,"driver",w.index)=="":
		if w.age>=LOW and w.age<=HIGH:
			e.build.anchors.append(w.index)
			if e.build.anchors.size()==2:
				e.build.stage = "frame"
				e.build.raised_at = s.time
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
	Objectives.record(events,s,id,"Measured light and ice at "+Ground.title(index,e))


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
	if w.tool in REVERSE:
		# The regulator vents and the sight backs up at half speed.
		# The stop at full travel lets a new player recover an overshoot.
		var rate := -0.5 if w.reverse else 1.0
		if w.tool=="sinter" and not w.reverse:
			# Same die temperature, longer exposure at a shaded site.
			rate = Ground.site(e.site,e).sun/93.0
		w.age = clampf(w.age+dt*rate,0,SECONDS[w.tool])
		return
	w.age += dt
	# The feed screw holds its position on release, even if a different
	# suit brings the case back or the original owner loses connection.
	if w.tool in ["mount","welder","lay"]: e.build.feed[w.index] = minf(1.0,w.age/SECONDS[w.tool])
	if w.age+0.000001<SECONDS[w.tool]: return
	match w.tool:
		"core":
			e.cores.append(w.index)
			Objectives.record(events,s,"core","Suit 0%s sealed a core of %s" % [who,Walk.mineral(w.index,e).to_lower()])
			survey(s,events,w.index)
			Walk.report(w,"Core sealed")
		"sensor":
			e.sensors.append(w.index)
			Objectives.record(events,s,"sensor","Suit 0%s installed seismometer 0%d" % [who,w.index+1])
			Walk.report(w,"Station online")
		"level":
			e.build.stage = "pave"
			e.build.laid = []
			e.build.fired = []
			e.build.fired_at = [-1.0,-1.0]
			e.plan_revision += 1
			Objectives.record(events,s,"survey_pad",Plan.NAMES[e.project]+" footprint surveyed")
			Walk.report(w,"Pad level")
		"lift":
			w.bundle = w.index
			e.build.dropped[w.index] = {}
			Walk.report(w,"Blocks lifted")
		"lay":
			e.build.feed[w.index] = 0.0
			e.build.laid.append(w.index)
			w.bundle = -1
			if e.build.laid.size()==2:
				e.regolith.pads.append(e.project)
				e.build.stage = "anchor"
				for key in ["fired","laid","fired_at"]: e.build.erase(key)
				Objectives.record(events,s,"foundation",Plan.NAMES[e.project]+" on twelve Oru blocks")
			Walk.report(w,"Footings set")
		"driver":
			Walk.report(w,"Too tight")
		"take":
			w.bundle = w.index
			e.build.dropped[w.index] = {}
			Walk.report(w,"Case lifted")
		"mount":
			# Each ratchet stop commits a set of real parts. A lost
			# trigger leaves the fitted sections in place for either seat.
			Objectives.record(events,s,"section",fitting_name(e,w.index)+" fitted")
			e.build.feed[w.index] = 0.0
			e.build.courses[w.index] += 1
			if e.build.courses[w.index]==STOPS:
				Objectives.record(events,s,"mounted",CASES[e.project][w.index]+" installed")
				w.bundle = -1
				Walk.report(w,"Pack fitted")
			else: Walk.report(w,"Section seated")
		"welder": finish(s,events,w)
		"crimp": Walk.report(w,"Missed band")


static func indices(values: Variant, last: int) -> bool:
	if not values is Array or values.size()>last+1: return false
	var bits := 0
	for i: Variant in values:
		if not Assembly.whole(i,0,last) or bits&(1<<int(i)): return false
		bits |= 1<<int(i)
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
	if not Walk.valid(e,SECONDS): return false
	var b: Dictionary = e.build
	if e.phase!="build": return b.is_empty()
	if not Assembly.number(b.get("raised_at",0.0),0,1e12): return false
	if e.site<0 or e.project not in Plan.KINDS+["annex"] or e.project in e.modules: return false
	if e.project=="annex" and b.get("stage") in ["plan","pave"]: return false
	if not indices(b.get("anchors"),1) or not indices(b.get("seams"),1): return false
	if b.get("stage") not in ["plan","pave","anchor","frame","ready"]: return false
	var paving: bool = b.stage=="pave"
	if paving and (not indices(b.get("fired"),1) or not indices(b.get("laid"),1) or b.laid.size()==2): return false
	# Snapshot and save validation run before normalization. Godot array
	# membership distinguishes JSON floats from the integer side keys.
	e = e.duplicate()
	b = b.duplicate()
	e.build = b
	for name: String in ["anchors","seams","fired","laid"]:
		if name in b and b[name] is Array and (paving or name in ["anchors","seams"]):
			b[name] = Array(PackedInt32Array(b[name]))
	if paving:
		if not b.get("fired_at") is Array or b.fired_at.size()!=2: return false
		for i in 2:
			if i in b.laid and i not in b.fired: return false
			if not Assembly.number(b.fired_at[i],-1,1e12): return false
			if b.fired_at[i]>=0 and i not in b.fired: return false
	elif "fired" in b or "laid" in b or "fired_at" in b: return false
	if not b.get("courses") is Array or b.courses.size()!=2 or not b.get("dropped") is Array or b.dropped.size()!=2: return false
	if not b.get("feed") is Array or b.feed.size()!=2: return false
	for i in 2:
		if not Assembly.whole(b.courses[i],0,STOPS): return false
		if not Assembly.number(b.feed[i],0,1) or b.feed[i]>=1.0: return false
		if b.feed[i]>0:
			if paving:
				if i not in b.fired or i in b.laid: return false
			elif b.stage!="frame" or i in b.seams: return false
		if b.feed[i]>0 and b.courses[i]==STOPS and e.project!="habitat": return false
		if b.courses[i] and b.stage not in ["frame","ready"]: return false
		if i in b.seams and b.courses[i]!=STOPS: return false
		var drop: Variant = b.dropped[i]
		if not drop is Dictionary: return false
		if not drop.is_empty():
			if paving:
				if i not in b.fired or i in b.laid: return false
			elif b.stage!="frame" or b.courses[i]==STOPS: return false
			if carried(e,i)!="": return false
			for axis: String in ["x","z"]:
				if not Assembly.number(drop.get(axis),-Ground.MAX_COORDINATE,Ground.MAX_COORDINATE): return false
	for who: String in e.walkers:
		var w: Dictionary = e.walkers[who]
		if w.bundle>=0:
			if paving:
				if int(w.bundle) not in b.fired or int(w.bundle) in b.laid: return false
			elif b.stage!="frame" or b.courses[w.bundle]>=STOPS: return false
			if carried(e,w.bundle)!=who: return false
		if w.tool not in ["","core","sensor"] and w.tool!=next(e,who,w.index): return false
		if w.tool in ["mount","welder","lay"] and absf(w.age/SECONDS[w.tool]-b.feed[w.index])>0.00001: return false
	match b.get("stage"):
		"pave": return b.anchors.is_empty() and b.seams.is_empty()
		"plan","anchor": return b.anchors.is_empty() and b.seams.is_empty() if b.stage=="plan" else b.anchors.size()<2 and b.seams.is_empty()
		"frame": return b.anchors.size()==2 and b.seams.size()<2
		"ready": return b.anchors.size()==2 and b.seams.size()==2
	return false
