# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A local draft for either seat. Only a revision-checked dispatch changes
## the shared rocket. All figures use the flyable vehicles and their masses.
const Program := preload("res://game/model/program.gd")
const Assembly := Program.Assembly
const Cargo := Assembly.Cargo
const Outpost := Program.Outpost
const Logistics := Program.Logistics
const Lander := Program.Expedition.Lander
const Orbit := Program.Orbit
const STACKS := ["keep","standard","heavy"]
const TITLES := ["Current","Standard","Heavy"]
var project := ""
var stack := "heavy"
var plan := Cargo.plan("grid","habitat")
var bay := 0
var revision := 0
var base := 0
var suggestion := ""


func suggest_provisions(o: Dictionary) -> Dictionary:
	# Compare the same crop and the same number of berths. Ties
	# favour existing orbital stock and then a lighter descent.
	var best := {}
	var best_days := -1
	var best_pad := INF
	var best_down := INF
	for kind: String in Cargo.STORES:
		var line := Cargo.plan(kind)
		if kind in o.freight.rack: line.slots[0].route = "fetch"
		var days: int = Outpost.endurance(o,o.crop,kind).days
		var pad := Cargo.mass(Cargo.loaded(line))
		var down: float = Cargo.KG[kind]
		if days<best_days or (days==best_days and (pad>best_pad or pad==best_pad and down>=best_down)): continue
		best = line
		best_days = days
		best_pad = pad
		best_down = down
	var key: String = best.slots[0].kind
	suggestion = "%s covers %d days at this crop. Compare or combine supplies below." % [Cargo.NAMES[key],best_days]
	return best


func start(state: Dictionary, requested: String="") -> void:
	suggestion = ""
	revision = state.design.revision
	base = state.outpost.revision
	var kit := Assembly.kit(state.design,"lander")
	var active: String = state.assignment
	var current: bool = active=="" or active in Cargo.DISPATCH
	var keep: bool = current and (active!="" or not kit.is_empty()) and (requested==active or requested=="")
	bay = 0
	if requested=="practice":
		project = ""
	elif requested=="courier" and Program.available("courier",state.records):
		project = "returns"
	elif requested in Cargo.DISPATCH and Program.available(requested,state.records):
		project = requested
	elif keep and (active!="" or "manifest" in kit):
		project = active
	else:
		project = ""
		for id: String in ["heavy","depot","truss","pier","ferry","fuel","annex","returns","sustain","grid"]:
			if Program.available(id,state.records) and (id not in state.records or id=="sustain"):
				project = id
				break
	plan = Cargo.plan("grid","habitat") if project=="" else Logistics.proposal(state.outpost,project)
	if requested=="courier" and project=="returns":
		plan = Logistics.proposal(state.outpost,"courier")
		suggestion = "Return via Waystation. Leave your samples in cold storage for a later courier."
	if project=="sustain" and requested=="sustain": plan = suggest_provisions(state.outpost)
	if not kit.is_empty() and (keep and active==project or ("manifest" in kit and requested!="practice")):
		# J resumes an edit. Selecting a project explicitly requests the
		# next load, even if the same rocket flew the preceding leg.
		if requested=="" and active==project:
			if "manifest" in kit: plan = kit.manifest.duplicate(true)
			elif kit.payload in Cargo.KINDS: plan = Cargo.plan(kit.payload)
			if project!="" and Logistics.issue(state.outpost,plan)!="":
				plan = Logistics.proposal(state.outpost,project)
		stack = "keep"
	else:
		stack = "heavy" if Cargo.wide(plan) else "standard"
	if project != "":
		# The standard and heavy carriers are comparison examples. An
		# actual program order goes onto a vehicle built by the players.
		stack = "keep" if can_keep(state) else "pod"
		if requested == "" and active == project and not state.get("pending_freight", {}).is_empty():
			plan = state.pending_freight.duplicate(true)


func can_keep(state: Dictionary) -> bool:
	if project != "":
		return not state.design.parts.is_empty() and Program.hardware_issue(state.design, state.records, state.research) == ""
	return not Assembly.kit(state.design,"lander").is_empty()


func choose(kind: String) -> void:
	var line: Dictionary = plan.slots[bay]
	if bay==0: suggestion = ""
	line.kind = kind
	if kind in Cargo.HARDWARE: line.route = "store"
	if kind=="empty": line.route = "direct"


func twin(enabled: bool) -> void:
	if enabled and not Cargo.wide(plan):
		plan.slots.append(Cargo.slot("empty"))
		bay = 1
	elif not enabled and Cargo.wide(plan):
		plan.slots.pop_back()
		plan.back = mini(plan.back,1)
		bay = 0


func stale(state: Dictionary) -> bool:
	return revision!=state.design.revision or base!=state.outpost.revision


func command() -> Dictionary:
	return {"op":"dispatch","id":project,"base":base,"revision":revision,"plan":plan.duplicate(true),"stack":stack}


func comparison() -> Dictionary:
	var result := {}
	for preset: String in ["standard","heavy"]:
		var rocket := Program.freighter(1,plan,preset)
		var shape := Assembly.geometry(rocket)
		result[preset] = {"wet":shape.dry+shape.fuel,"dv":Assembly.ideal_delta_v(rocket)}
	# Compare the same job with two separate single-rack launches.
	# Pad masses add. Delta-v belongs to one vehicle, so report the
	# smaller of the two individual budgets instead of adding them.
	if Cargo.wide(plan) and (plan.slots[1].kind!="empty" or plan.back>1):
		var split := {"wet":0.0,"dv":INF}
		for i in range(2):
			var single := Cargo.plan(plan.slots[i].kind,"",1 if i<plan.back else 0)
			single.slots[0].route = plan.slots[i].route
			var rocket := Program.freighter(1,single,"standard")
			var shape := Assembly.geometry(rocket)
			split.wet += shape.dry+shape.fuel
			split.dv = minf(split.dv,Assembly.ideal_delta_v(rocket))
		result.split = split
	return result


func report(state: Dictionary) -> Dictionary:
	var problem := ""
	var d: Dictionary
	var example := ""
	if project != "" and stack in ["pod", "keep"] and (stack=="pod" or "lander" not in state.design or Assembly.check(state.design)!=""):
		example = "heavy" if Cargo.wide(plan) else "standard"
		d = Program.freighter(state.design.next_id,plan,example)
	elif stack=="keep" and can_keep(state):
		d = state.design.duplicate(true)
		Cargo.set_plan(Assembly.kit(d,"lander"),plan)
	else:
		d = Program.freighter(state.design.next_id,plan,stack)
	if stale(state): problem = "The rocket or stores changed. Refresh this plan."
	elif stack=="keep" and not can_keep(state): problem = "Start with a pod or use an unlocked rocket." if project!="" else "Fit Lark first or choose a rocket."
	elif project!="": problem = Logistics.issue(state.outpost,plan)
	else:
		problem = Program.preflight(project,d,state.records,state.outpost,state.research)
		if problem=="": problem = Assembly.check(d)
	var geometry := Assembly.geometry(d)
	var wet: float = geometry.dry+geometry.fuel
	var thrust: float = Assembly.stages(d)[0].thrust
	var dv := Assembly.ideal_delta_v(d)
	# To isolate the effect of cargo, keep the same tank and empty rack
	# hardware. A fetch can therefore cost zero carrier launch delta-v.
	var kit := Assembly.kit(d,"lander")
	var vacant := Cargo.plan("empty","empty" if Cargo.wide(plan) else "")
	Cargo.set_plan(kit,vacant)
	var cost := Assembly.ideal_delta_v(d)-dv
	var l := {"xl":Cargo.wide(plan),"cargo_kg":Cargo.mass(Cargo.ground(plan))}
	l.fuel = Lander.capacity(l)
	var ledger := Outpost.rehearsal(plan) if project=="" else state.outpost as Dictionary
	return {"problem":problem,"example":example,"preview":Outpost.preview(ledger,plan),"compare":comparison(),
		"wet":wet,"fuel":geometry.fuel,"twr":thrust/(wet*Orbit.MU/(Orbit.R*Orbit.R)),
		"dv":dv,"cost":cost,"pad":Cargo.mass(Cargo.loaded(plan)),"down":l.cargo_kg,
		"lander":Lander.budget(l),"home":0.0 if plan.get("cache",false) else plan.back*Cargo.CASE_KG}
