# SPDX-License-Identifier: Apache-2.0
extends RefCounted

const Spacewalk := preload("res://game/model/spacewalk.gd")
const Maintenance := preload("res://game/model/maintenance.gd")
const Planner := preload("res://game/model/planner.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const StageDrift := preload("res://game/model/stage_drift.gd")
const TestRange := preload("res://game/model/test_range.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Attitude := preload("res://game/model/attitude.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Solar := preload("res://game/model/solar.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
const Survey := preload("res://game/model/survey.gd")
const Program := preload("res://game/model/program.gd")
const Payload := preload("res://game/model/payload.gd")
const Yard := Payload.Yard
const Rendezvous := preload("res://game/model/rendezvous.gd")
const Lander := preload("res://game/model/lander.gd")
const Expedition := preload("res://game/model/expedition.gd")
const STEP := Vehicle.STEP
const GUARD := 5.0
const RATES := [1, 10, 50, 200]
const APPROACH := {
	"join":"Lunar rendezvous burn approaching.",
	"landing":"Lunar ground track burn approaching.",
	"air": "Entering the atmosphere.",
	"impact": "Surface impact ahead.",
	"enter": "Approaching Oru’s gravity.",
	"exit": "Leaving Oru’s gravity.",
	"insert": "Orbit burn approaching.",
	"maneuver": "Maneuver approaching.",
	"watch": "Observation at normal time."
}

var eva: Spacewalk
var paired_eva := false
var instruments: Array[String] = []
var ports := []
var debris: StageDrift
var s: Dictionary
var stages: Array
var events := []
var rate := 1
var votes := {}
var last_stop := ""
var watch := {}
var radar := false
var wide_radar := false
var survey := Survey.new()
var field := Expedition.new()
var estimate_at := -1.0
var estimate := 0.0
var climb_log := []
var recording_climb := false
var profile_log := []
var recording_profile := false


func _init(design: Dictionary, guided: bool = true, assignment: String = "", outpost: Dictionary = {}) -> void:
	stages = Assembly.stages(design)
	eva = Spacewalk.new(design)
	var geometry := Assembly.geometry(design)
	ports = geometry.ports
	debris = StageDrift.new(design,geometry)
	s = Vehicle.on_pad(stages, design, guided)
	if "lander" in s.ops.kits: s.oru = {"target":{}}
	s.training = Program.initial(assignment)
	recording_climb = assignment in TestRange.TARGETS
	recording_profile = assignment in Program.SUBORBITAL
	if "manifest" in s.ops:
		var manifest: Dictionary = s.ops.manifest
		var base := Program.Outpost.rehearsal(manifest) if assignment=="" or outpost.is_empty() else outpost
		s.expedition = Expedition.shipment(assignment,manifest,base)
	elif assignment=="":
		s.expedition = Expedition.training_field(s.ops.freight)
	else:
		s.expedition = Expedition.begin(assignment,s.ops.freight,outpost if not outpost.is_empty() else Program.Outpost.initial())
		if assignment=="courier":
			s.ops.collect = mini(2,s.expedition.get("stock",{}).get("cold",0))
			s.ops.cases = 0
	if "rover_kit" in s.ops and Expedition.scouting(s.expedition):
		s.expedition.rover_kit = s.ops.rover_kit.duplicate()
	if assignment == "hop":
		s.recovery.auto = false
	radar = not Assembly.kit(design, "mapper").is_empty()
	wide_radar = Assembly.kit(design,"mapper").get("option")=="swath"
	for kind: String in ["gravity", "light"]:
		if not Assembly.kit(design, kind).is_empty():
			instruments.append(kind)


func normal(reason: String = "") -> void:
	votes.clear()
	rate = 1
	last_stop = reason


static func hand_climb(v: Dictionary) -> bool:
	return v.training.id!="" and not v.training.insert and v.mode=="manual" and v.body==Orbit.HOME \
		and v.recovery.phase=="stowed" and not v.impacted and v.plan.is_empty() and Orbit.dot_rv(v)>0 \
		and (not v.guided or v.training.id in TestRange.TARGETS) and not Orbit.stable(v)


func prediction() -> float:
	if Assembly.solid(stages[s.stage]) and s.fuel[s.stage]>0.0: return 0.0
	if not hand_climb(s):
		return 0.0
	if s.time-estimate_at>=0.1:
		estimate = minf(1e9,TestRange.coast_peak(s,stages))
		estimate_at = s.time
	return estimate


func mark(id: String) -> void:
	if s.training.id == "" or id not in Program.steps(s):
		return
	for event: Dictionary in events:
		if event.id == id:
			return
	Objectives.record(events,s,id,Program.STEPS[id][0])


func sample_climb(height: float) -> void:
	# Both pilots see one clock. Fast coasts can pass several half-second
	# marks in one tick. Recover each from the same vacuum trajectory.
	var elapsed: float = s.time-s.release_at
	# The hangar compares climbs up to the peak. The short-flight map
	# keeps the rest, including the descent, for a seat joining late.
	var at := (profile_log.size() if recording_profile else climb_log.size())*0.5
	var limit := TestRange.PROFILE_SECONDS if recording_profile else TestRange.MAX_SECONDS
	while at<=minf(elapsed,limit)+1e-8:
		var lag := elapsed-at
		var point := Orbit.coast(s,-lag) if lag>STEP and height>=Orbit.AIR else s
		var altitude := Orbit.distance(point)-Orbit.R
		if at>TestRange.MAX_SECONDS or altitude>=TestRange.CEILING or Orbit.dot_rv(point)<0:
			recording_climb = false
			if not recording_profile: return
		if lag<=STEP:
			altitude -= lag*Orbit.dot_rv(s)/(height+Orbit.R)
		var meters := maxi(0,roundi(altitude))
		if recording_climb: climb_log.append(meters)
		if recording_profile: profile_log.append(meters)
		at += 0.5
	if elapsed>=TestRange.PROFILE_SECONDS: recording_profile = false
	if elapsed>=TestRange.MAX_SECONDS or height>=TestRange.CEILING or Orbit.dot_rv(s)<0:
		recording_climb = false


func measure() -> void:
	var t: Dictionary = s.training
	if t.id == "" or s.body != Orbit.HOME:
		return
	var r := Orbit.distance(s)
	var h := r-Orbit.R
	if (recording_climb or recording_profile) and s.mode not in ["pad","spool"]:
		sample_climb(h)
	if t.peak < 1500 and h >= 1500:
		mark("hop_alt")
	if t.peak < Orbit.AIR and h >= Orbit.AIR:
		mark("clear_air")
	t.peak = maxf(t.peak,h)
	if TestRange.profile(t.id) in ["arc","orbit"] and not t.turn and h>200 and s.mode=="manual" and s.throttle>0 and Orbit.metrics(s).vt>5.0 and Orbit.dot_rv(s)>0:
		t.turn = true
		mark("tip")
	t.range = Orbit.R*acos(clampf(s.x/r,-1.0,1.0))
	if t.id in Program.POLAR and radar and Survey.available(s) and absf(Orbit.metrics(s).inclination-PI/2.0)<0.02:
		mark("polar_orbit")
		if t.id=="polar" and absf(s.z/r)>sin(deg_to_rad(70.0)) and "high_latitude" not in Program.marks(events,s):
			mark("high_latitude")
			normal("Polar pass reached at 1×.")
	if t.id == "orbit" and s.rcs.mode == "retrograde" and not Attitude.turning(s) and Orbit.stable(s):
		mark("retro")


func steer_beam(value: Variant) -> String:
	if not radar or not Survey.available(s):
		return "Surface radar needs a stable low orbit around Ardin."
	if not Assembly.whole(value, -1, 1):
		return "Aim left, down or right of the ground track."
	s.beam = int(value)
	if s.beam != 0:
		mark("beam")
	survey.last_scan = -INF
	survey.scan(s,wide_radar)
	return ""


func observe(kind: Variant) -> String:
	if kind == "cancel":
		if not watch.is_empty():
			normal()
			watch = {}
		return ""
	if kind not in Skywatch.TARGETS:
		return "Choose a viewing stop from Science."
	if not watch.is_empty():
		return "Finish or cancel the current observation."
	if rate != 1 or restriction() != "" or not s.plan.is_empty():
		return "Observe on a clear coast at 1×."
	var prediction := Skywatch.next(s, kind)
	if prediction.is_empty():
		return "No pass ahead. Try a low equatorial orbit of Ardin."
	normal()
	watch = prediction
	return ""


func restriction() -> String:
	if s.mode == "pad":
		return "Waiting for ignition."
	if s.mode == "spool":
		return "Launch clamps engaged."
	if s.recovery.phase == "splash":
		return "Capsule recovered."
	if not eva.suits.is_empty():
		return "Crew outside. Board to resume."
	if s.impacted:
		return "Flight ended on impact."
	if not s.lander.is_empty():
		if s.lander.phase not in Lander.COAST:
			return "Lander operations run at 1×."
		if s.lander.date>=0.0 and s.lander.date-s.time<=GUARD+STEP:
			return APPROACH.landing if s.lander.phase in Lander.Course.COAST else APPROACH.join
	if Payload.busy(s):
		return "Equipment moving. Wait for it to clear."
	if s.ops.state!="":
		return "Close operations run at 1×."
	if s.throttle > 0.0 or (s.mode != "manual" and s.ascent != "coast"):
		return "Cut thrust before accelerating time."
	if s.mode == "ascent" and (s.insert_at < 0 or s.insert_at - s.time <= GUARD + STEP):
		return "Ascent computer steering."
	if s.body == Orbit.HOME and Orbit.distance(s) <= Orbit.R + Orbit.AIR:
		return "Climb above 6.5 km first."
	if s.time < s.cool_until:
		return "Waiting for separation."
	if Attitude.turning(s):
		return "RCS aligning the ship."
	if not s.plan.is_empty() and s.plan.start - s.time <= GUARD + STEP:
		return "Maneuver approaching."
	if not watch.is_empty() and watch.time - s.time <= GUARD + STEP:
		return APPROACH.watch
	var event := Orbit.next_event(s, GUARD + STEP)
	if event.kind != "":
		return APPROACH[event.kind]
	return ""


func vote(player: int, crew: Array, requested: Variant) -> String:
	if not Assembly.whole(requested, 1, 200) or not int(requested) in RATES:
		return "Choose a listed time rate."
	if requested == 1:
		normal("Normal time requested.")
		return ""
	var reason := restriction()
	if reason != "":
		return reason
	if rate > 1:
		return "Return to 1× before choosing a new rate."
	if not votes.is_empty() and not int(requested) in votes.values():
		votes.clear()
	votes[str(player)] = int(requested)
	if votes.size() == crew.size():
		rate = int(requested)
		votes.clear()
		last_stop = ""
	return ""


func eva_reason() -> String:
	if s.ops.remote: return "The researchers are on Oru. This return is remote."
	if not s.lander.is_empty():
		return "Return to the orbiter before a spacewalk."
	if Payload.busy(s) or (s.ops.state not in ["","grappled"] and not Yard.docked(s.ops)):
		return "Wait for the payload arm and approach to finish."
	if s.training.id=="eva" and not s.ops.power:
		return "Extend the solar wings to reach the damaged hinge."
	if s.training.id=="service" and s.ops.state!="grappled":
		return "Capture Kite with the arm before stepping outside."
	if Recovery.capsule(s) or s.recovery.phase != "stowed":
		return "Finish recovery with both crew aboard."
	if rate != 1 or s.mode != "manual" or s.impacted or not Orbit.stable(s):
		return "EVA needs a stable orbit at 1×."
	if stages[s.stage].kind == "radial" or Attitude.turning(s):
		return "Release side boosters and steady the ship."
	if s.time < s.cool_until or not s.plan.is_empty():
		return "Finish staging or cancel the plan first."
	return ""


func payload(op: String) -> String:
	if not s.lander.is_empty():
		return "The orbiter controls are offline during the landing."
	if rate!=1 or s.mode!="manual" or not Orbit.stable(s) or s.impacted or not eva.suits.is_empty() or s.recovery.phase!="stowed":
		return "Use the equipment in a stable orbit at 1× with everyone inside."
	if s.stage+1<stages.size() or s.time<s.cool_until or not s.plan.is_empty() or Attitude.turning(s):
		return "Clear the lower stages and settle the ship before operating equipment."
	var issue := Payload.command(s,events,op)
	if issue=="":
		if op=="deploy_sat":
			var ratio: float = Assembly.LOAD_MASS[s.ops.cargo]/Vehicle.mass(s,stages)
			for k: String in ["vx","vy","vz"]:
				s[k] -= ratio*(s.ops.deployed[k]-s[k])
		normal()
		watch = {}
	return issue


static func reading_at(vessel: Dictionary, sensors: Array) -> Dictionary:
	var a := Orbit.metrics(vessel)
	var reading := {"time":vessel.time, "altitude":a.alt, "body":vessel.body}
	if "gravity" in sensors: reading.gravity = Orbit.mu(vessel.body)/(a.r*a.r)
	if "light" in sensors: reading.flux = Solar.star(vessel).flux
	return reading


static func sample_issue(vessel: Dictionary, sensors: Array, speed: int) -> String:
	if not vessel.lander.is_empty(): return "Use the lander’s surface sample case."
	if sensors.is_empty(): return "Fit a sensor to the upper tank in the hangar."
	if vessel.training.id in Program.SUBORBITAL:
		if Recovery.capsule(vessel) or vessel.impacted: return "The sensors stayed with the tank."
		if speed!=1 or vessel.throttle>0 or Orbit.metrics(vessel).alt<500.0: return "Coast above 500 m at 1× to record."
		return ""
	if vessel.panel!="fixed": return "Complete the EVA power test to activate the sensors."
	if speed!=1 or not Orbit.stable(vessel) or Recovery.capsule(vessel) or vessel.impacted:
		return "Collect readings in a stable orbit at 1×."
	return ""


func sample() -> String:
	var problem := sample_issue(s,instruments,rate)
	if problem!="": return problem
	var reading := reading_at(s,instruments)
	if s.training.id=="arc" and "gravity" in reading and reading.altitude>=Orbit.AIR and "coast_survey" not in Program.marks(events,s):
		Objectives.record(events,s,"coast_survey","Gravity recorded above the atmosphere")
	if s.body not in s.science:
		Objectives.record(events,s,"science","Surveyed "+s.body)
	s.science[s.body] = reading
	return ""


func spacewalk(player: int, cmd: Dictionary, paired: bool=false, pilot: int=1) -> String:
	var who := str(player)
	paired_eva = paired
	if cmd.op == "eva":
		var reason := eva_reason()
		if reason != "":
			return reason
		if who in eva.suits:
			return "Already outside."
		normal()
		watch = {}
		Attitude.target(s, s.pitch, s.heading)
		eva.station_port = INF
		if not Yard.docked(s.ops): Maintenance.start(s,pilot)
		eva.wings = s.ops.power
		eva.lark = "lander" in s.ops.kits and not s.ops.lander_gone
		eva.service = s.work.kind=="kite" and s.ops.state=="grappled"
		eva.exit_pod(player,ports[stages[s.stage].part_count],stages[s.stage].diameter,
			eva.service and Maintenance.station(s.work,player,paired)=="site")
		if Yard.docked(s.ops): Yard.enter(s,eva,player,pilot)
		mark("walk")
		return ""
	if not who in eva.suits:
		return "Leave the pod to inspect the hull."
	if Yard.docked(s.ops):
		return Yard.command(s,events,eva,player,cmd,paired)
	var w: Dictionary = s.work
	var place := Maintenance.station(w,player,paired)
	if cmd.op in Spacewalk.PACK_COMMANDS:
		var issue := eva.move(player,cmd)
		if issue=="" and Spacewalk.interrupts_work(cmd):
			Maintenance.interrupt(w,place)
		return issue
	if cmd.op=="meet":
		if s.panel!="fixed" or not paired:
			return "Both crew can invite each other after the repair."
		if eva.greeting>=0.0:
			return "The greeting is complete. Fly away to start another."
		eva.navigate(who,w,"meet")
		return ""
	if cmd.op=="approach":
		if s.panel=="fixed":
			return "Repairs finished. Fly freely or return to the hatch."
		Maintenance.interrupt(w,place)
		eva.navigate(who,w,place)
		return ""
	if not eva.on_site(w,place,who):
		return "Brake at your marked work station to use these controls."
	var supported := not paired or eva.on_site(w,"desk",str(int(w.operator)))
	var problem := Maintenance.perform(s,events,cmd,place,supported,paired)
	if problem=="" and cmd.op=="restore_power":
		events.back().paired = paired
		if not instruments.is_empty(): sample()
	return problem


func update_eva(dt: float) -> void:
	eva.advance(dt)
	if Yard.docked(s.ops):
		Yard.advance(s,events,eva,dt,paired_eva)
		return
	var w: Dictionary = s.work
	if w.fitted and not eva.on_site(w,"site",str(3-int(w.operator)) if paired_eva else "1"):
		Maintenance.interrupt(w,"site")
	if w.pulse>0.0 and not eva.on_site(w,"desk",str(int(w.operator)) if paired_eva else "1"):
		Maintenance.interrupt(w,"desk")
	eva.update_meeting(s.time)
	if eva.suits.is_empty() and s.panel=="fixed":
		mark("boarded")


static func lark_issue(state: Dictionary) -> String:
	var vessel: Dictionary = state.vessel
	if vessel.stage+1<state.stages.size(): return "Release the lower stages first."
	if state.rate!=1 or vessel.mode!="manual" or vessel.throttle>0 or vessel.time<vessel.cool_until or not vessel.plan.is_empty():
		return "Settle at 1× before separating Lark."
	if vessel.impacted or not state.suits.is_empty() or vessel.ops.state!="" or Payload.busy(vessel) or vessel.recovery.phase!="stowed":
		return "Board and clear all operations first."
	return landing_issue(vessel)


static func landing_issue(vessel: Dictionary) -> String:
	var issue := Lander.release_issue(vessel)
	if issue!="": return issue
	if "manifest" in vessel.ops:
		if not Assembly.Cargo.landing(vessel.ops.manifest): return "This flight ends in orbit. Return the crew to Ardin."
		if vessel.ops.exchanged<Assembly.Cargo.transfers(vessel.ops.manifest).size(): return "Finish the Waystation transfer first."
	var e: Dictionary = vessel.expedition
	if (e.get("job") in Program.Outpost.SURFACE or "trip" in e) and not Expedition.scouting(e) and not e.synced:
		return "Download the site fix from Waystation first."
	return ""


func control(cmd: Dictionary) -> String:
	if s.mode == "pad":
		if cmd.op == "course":
			if not Assembly.whole(cmd.get("value"), -60, 90) or int(cmd.value) not in Vehicle.COURSES:
				return "Choose a listed launch course."
			s.course = int(cmd.value)
			return ""
		if cmd.op != "ignite":
			return "Ignite the engines to lift off."
		if s.training.id in Program.POLAR and s.course != 90:
			return "Set a 90° northbound path in G before ignition."
		if s.training.id != "" and s.training.id not in Program.POLAR and s.course != 0:
			return "Choose the eastbound course for this flight."
		if not Vehicle.ignite(s, stages):
			return "Too little propellant for ignition. Refit in the hangar."
		Objectives.evaluate(events, s)
		return ""
	if s.mode == "spool":
		if cmd.op != "cut":
			return "Engines starting. Cut thrust to stop the launch."
		s.mode = "pad"
		s.release_at = -1.0
		s.throttle = 0.0
		Objectives.record(events, s, "abort", "Engine start aborted")
		return ""
	if s.recovery.phase == "splash":
		return "The capsule has splashed down."
	if not eva.suits.is_empty():
		return "Wait for everyone to board before flight operations."
	if s.impacted:
		return "Flight ended. Return to the hangar."
	if Assembly.solid(stages[s.stage]) and s.fuel[s.stage]>0 and cmd.op in ["cut","stage","throttle","call_cut"]:
		return "Pipit burns at full power. Drop the boosters after burnout."
	if Payload.busy(s):
		return "Wait for the equipment to finish moving."
	if s.ops.state!="":
		if Attitude.turning(s):
			return "Wait for the collars to align."
		return Rendezvous.command(s,events,cmd.op)
	if cmd.op in ["aim_landing","clear_landing"]:
		if not s.plan.is_empty() or s.throttle>0 or s.mode!="manual":
			return "Finish the maneuver before selecting a destination."
		return Lander.Course.command(s,cmd)
	if cmd.op in Expedition.ENGINEER+Expedition.PILOT:
		if rate!=1 or s.mode!="manual" or not s.plan.is_empty() or s.throttle>0 or s.time<s.cool_until:
			return "Settle at 1× before field operations."
		return Expedition.command(s,events,cmd)
	if cmd.op=="detach":
		if s.stage+1<stages.size(): return "Release the lower stages first."
		var issue := landing_issue(s)
		if issue!="": return issue
	if cmd.op=="ascend" and not s.expedition.is_empty() and s.expedition.phase!="done":
		return "Finish the field work and park Trail first."
	if not s.lander.is_empty() or cmd.op=="detach":
		if rate!=1 or s.mode!="manual" or not s.plan.is_empty() or (s.lander.is_empty() and (s.throttle>0 or s.time<s.cool_until or s.recovery.phase!="stowed")):
			return "Finish the maneuver and return to 1×."
		var error := Lander.command(s,events,cmd.op,port_offset())
		if error=="":
			normal()
			watch = {}
		return error
	if cmd.op == "release_pod":
		if rate != 1 or not Recovery.can_release(s):
			return "Release on an inbound coasting trajectory at 1×."
		release_pod()
		return ""
	if Recovery.capsule(s):
		if cmd.op == "deploy" and Recovery.can_deploy(s):
			deploy()
			return ""
		if cmd.op == "auto_chutes" and cmd.get("enabled") is bool and s.recovery.chutes:
			s.recovery.auto = cmd.enabled
			return ""
		return "The capsule is on its recovery trajectory."
	match cmd.op:
		"rendezvous":
			if rate!=1 or s.mode!="manual" or not s.plan.is_empty() or s.stage+1<stages.size() or s.time<s.cool_until:
				return "Use the upper stage on a clear coast at 1×."
			if cmd.get("target") not in Rendezvous.TARGETS or not s.ops.link:
				return "Connect the radio and choose a rendezvous target."
			if cmd.target in Rendezvous.PORTS and "port" not in s.ops.kits:
				return "Fit a docking collar before meeting a station."
			if cmd.target=="waystation":
				if not Payload.waiting(s.ops):
					return "Schedule a transfer at Waystation in the freight desk."
			if cmd.target=="kite" and "arm" not in s.ops.kits:
				return "Fit the cargo arm to capture Kite."
			if cmd.target=="kite" and s.ops.cargo!="empty" and not s.ops.delivered and s.ops.deployed.is_empty():
				return "The arm needs a clear payload bay to bring Kite in."
			if s.ops.open or s.recovery.phase!="stowed":
				return "Close the bay and keep the service stage attached."
			var proposed := Rendezvous.plan(s,stages,cmd.target)
			if "error" in proposed:
				return proposed.error
			if Vehicle.delta_v(s,stages)<2.1*proposed.dv+55.0:
				return "Save fuel for matching speed and returning to Ardin."
			normal()
			watch = {}
			s.ops.target = cmd.target
			s.plan = proposed
		"call_cut":
			if not hand_climb(s) or s.throttle<=0.0:
				return "Call cutoff while the pilot is climbing under power."
			if cutoff_called(s,events): return "Cutoff already called."
			log_climb("call_cut","Engineer called cutoff")
		"tip":
			var hand: bool = hand_climb(s) and TestRange.profile(s.training.id) in ["arc","orbit"] and s.throttle>0.0
			if (not hand and (s.training.id!="arc" or s.mode!="ascent")) or s.training.turn or Orbit.distance(s)<Orbit.R+200.0 or Orbit.dot_rv(s)<=0.0:
				return "Call the turn while climbing under power above 200 m."
			s.training.turn = true
			if hand:
				Attitude.target(s,TestRange.turn_pitch(s.training.id),Vehicle.ascent_heading(s),"ascent")
			mark("tip")
		"queue":
			if can_queue(s):
				# Hand-flown climbs join the same insertion controller at
				# their actual cutoff. The pilot still has to get there.
				s.mode = "ascent"
				s.ascent = "coast"
				s.insert_at = -1.0
			elif s.training.id != "orbit" or s.mode != "ascent" or s.ascent != "coast" or s.training.insert:
				return "Queue the orbit burn during the coast to the high point."
			s.training.insert = true
			mark("queue")
		"trial":
			if s.training.id!="orbit" or not Planner.can_try(s) or rate!=1 or s.stage+1<stages.size() or s.time<s.cool_until:
				return "Use the entry chart on a steady coast after staging."
			if not Assembly.whole(cmd.get("value"),-Program.TRIAL_LIMIT,Program.TRIAL_LIMIT):
				return "Try a whole number between −60 and +60 m/s."
			s.training.trial = int(cmd.value)
		"plan", "deorbit":
			if rate != 1 or not s.plan.is_empty():
				return "Return to 1× and clear the current plan."
			if cmd.op == "deorbit" and s.training.id == "orbit" and "retro" not in Program.marks(events,s):
				return "Turn retrograde first. Wait for the RCS jets to settle."
			var proposed := Planner.deorbit(s,stages) if cmd.op == "deorbit" else Planner.plan(s, stages)
			if "error" in proposed:
				return proposed.error
			normal()
			watch = {}
			s.plan = proposed
			if cmd.op=="deorbit": mark("entry_plot")
		"arm":
			if s.plan.is_empty() or s.plan.armed or s.mode != "manual":
				return "Choose a maneuver first."
			if s.plan.start - s.time < 5.5:
				return "Too late to align. Cancel and plan another window."
			normal()
			s.plan.armed = true
			Attitude.target(s, s.plan.pitch, s.plan.heading, "burn")
		"cancel":
			if s.mode != "manual":
				return "Cut thrust to interrupt a burn."
			manual()
		"cut":
			set_power(0.0)
		"throttle":
			if not Assembly.number(cmd.get("value"), 0.0, 1.0):
				return "Throttle must be between zero and full."
			if s.fuel[s.stage] <= 0.0:
				return "Empty stage. Separate it first."
			set_power(float(cmd.value))
		"aim":
			if not Assembly.number(cmd.get("pitch"), -PI, PI) or not Assembly.number(cmd.get("heading"), -PI, PI):
				return "Invalid attitude."
			manual()
			Attitude.target(s, float(cmd.pitch), float(cmd.heading))
		"prograde", "retrograde":
			if Orbit.speed(s) < 0.1:
				return "No velocity to track."
			manual()
			Attitude.track(s, cmd.op)
		"stage":
			if s.stage + 1 >= stages.size():
				return "No more stages."
			manual()
			separate()
		_:
			return "Unknown flight command."
	return ""


static func cutoff_called(vessel: Dictionary, logbook: Array) -> bool:
	for i in range(logbook.size()-1,-1,-1):
		var event: Dictionary = logbook[i]
		if event.id in ["cutoff","stage"] or vessel.time-event.time>5.0: return false
		if event.id=="call_cut": return true
	return false


func log_climb(key: String, title: String) -> void:
	# Keep the latest call and actual cutoff, in time order. Repeated
	# corrections cannot grow the shared log on every throttle tap.
	for i in range(events.size()-1,-1,-1):
		if events[i].id==key:
			events.remove_at(i)
			break
	Objectives.record(events,s,key,title)


func set_power(power: float) -> void:
	if power==0 and s.throttle>0 and hand_climb(s):
		log_climb("cutoff","Pilot cutoff at %.0f m" % (Orbit.distance(s)-Orbit.R))
	# Trimming thrust during a hand-flown pitch-over leaves the target
	# alone. Cutting, steering or taking over from guidance cancels it.
	manual(s.mode=="manual" and power>0.0)
	s.throttle = power


static func can_queue(vessel: Dictionary) -> bool:
	if TestRange.profile(vessel.training.id)!="orbit" or not hand_climb(vessel) or vessel.throttle>0:
		return false
	var a := Orbit.metrics(vessel)
	return a.bound and a.ap>Orbit.HOME_CLEAR and vessel.fuel[vessel.stage]>0


func manual(keep_turn: bool = false) -> void:
	normal()
	watch = {}
	if s.rcs.mode == "burn" or (s.rcs.mode == "ascent" and not keep_turn):
		Attitude.target(s, s.pitch, s.heading)
	s.mode = "manual"
	s.ascent = "complete"
	s.plan = {}


func separate() -> void:
	debris.release(s,stages,false)
	var lateral: bool = stages[s.stage].kind == "radial"
	s.fuel[s.stage] = 0.0
	s.stage += 1
	s.throttle = 0.0
	s.cool_until = s.time + 2.0
	normal()
	Objectives.record(events, s, "stage", "Side boosters released" if lateral else "Core stage separated")


func release_pod() -> void:
	debris.release(s,stages,true)
	normal("Capsule separated.")
	Recovery.release_pod(s)
	Attitude.track(s, "retrograde")
	Objectives.record(events, s, "capsule", "Capsule separated")


func deploy() -> void:
	Recovery.deploy(s)
	Objectives.record(events, s, s.recovery.phase, "Main parachutes open" if s.recovery.phase=="mains" else "Drogue deployed")


func advance(real_seconds: float) -> void:
	if s.mode == "pad":
		return
	var remaining := real_seconds
	while remaining > 1e-10 and not s.impacted and s.recovery.phase != "splash":
		var dt := minf(remaining, STEP)
		remaining -= dt
		tick(dt)
		if not debris.pieces.is_empty():
			debris.advance(s,dt)
		if s.work.begun and not s.work.tested:
			Maintenance.adjust(s.work,dt)
		if s.ops.operation!="":
			Payload.update(s,events)
		measure()
	# Contact can stop the ship partway through this frame. Spend the
	# unused time on free bodies only, including on subsequent frames.
	if remaining>1e-10 and not debris.pieces.is_empty():
		debris.advance(s,remaining)


func port_offset() -> float:
	return ports[stages[s.stage].part_count]*0.5+Assembly.Size.COLLAR


func arrival_offset() -> float:
	# Kite is met broadside at a pin reachable by the payload arm,
	# whereas Harbor is met nose-first at the forward docking ring.
	if s.ops.target=="kite":
		return port_offset()-Assembly.Size.COLLAR-eva.panel_at+Payload.Arm.pickup_offset().y
	if "lander" in s.ops.kits and not s.ops.lander_gone:
		return port_offset()-Assembly.Size.COLLAR+Assembly.Size.LARK_FORE
	return port_offset()


func complete_burn() -> void:
	var burn: Dictionary = s.plan
	if burn.kind in ["return","deorbit"]:
		s.recovery.phase = "inbound"
	Objectives.record(events,s,burn.kind+"_burn",burn.kind.capitalize()+" burn complete")
	s.throttle = 0.0
	manual()
	if burn.kind=="rendezvous":
		var brake := Rendezvous.match_burn(s,stages,burn.target,burn.arrival)
		if "error" in brake:
			last_stop = brake.error
		else:
			s.plan = brake
	elif burn.kind=="match":
		if not Rendezvous.engage(s,events,arrival_offset()):
			last_stop = "Missed the hold point. Restore a checkpoint."


func tick(dt: float) -> void:
	if not s.lander.is_empty():
		if s.lander.phase in Lander.COAST:
			Attitude.advance(s,dt)
			drift(dt)
		else:
			var descending: bool = s.lander.phase=="descent"
			Lander.step(s,events,dt)
			if descending and s.lander.get("phase")=="surface": field.touchdown(s)
			if Expedition.active(s): field.step(s,events,dt)
		return
	if s.ops.state!="":
		if not eva.suits.is_empty() or "fit" in s.ops:
			update_eva(dt)
		Rendezvous.follow(s,stages,events,dt,arrival_offset(),eva.panel_radius-Spacewalk.PANEL_OFFSET)
		return
	if s.mode == "spool":
		var held := minf(dt, s.release_at - s.time)
		Vehicle.hold_down(s, stages, held)
		if s.release_at - s.time <= 1e-10:
			s.time = s.release_at
			s.mode = "ascent" if s.guided else "manual"
			if not s.guided and s.course!=0:
				# Roll onto the crew's selected azimuth while still vertical.
				# The pilot decides when to pitch over and cut thrust.
				Attitude.target(s,PI/2,Vehicle.ascent_heading(s),"ascent")
			Objectives.record(events, s, "liftoff", "Clamps released")
			if dt - held > 1e-10:
				tick(dt - held)
		return
	if s.mode == "manual" and s.ascent == "climb":
		s.throttle = Vehicle.power_limit(s)
		if s.throttle >= 1.0:
			s.ascent = "complete"
	if not watch.is_empty() and s.time >= watch.time + Skywatch.AFTER:
		watch = {}
	if not eva.suits.is_empty():
		update_eva(dt)
	if s.panel == "intact" and s.training.id not in Program.SUBORBITAL and s.body == Orbit.HOME and Orbit.distance(s) >= Orbit.R + Orbit.AIR:
		s.panel = "loose"
		Objectives.record(events, s, "panel", "Panel rattled loose during ascent")
	if s.ops.get("fairing_at",0.0)<0.0 and (s.body==Orbit.MOON or Orbit.distance(s)>=Orbit.R+Orbit.AIR):
		s.ops.fairing_at = s.time
		Objectives.record(events,s,"fairing","Fairing clear. Lark stays coupled until Oru orbit.")
	if s.mode == "ascent":
		var phase: String = s.ascent
		Vehicle.guide_ascent(s, stages)
		if phase != s.ascent:
			var changes := {"turn": "Turning east", "coast": "Coasting to apoapsis", "insert": "Circularization burn"}
			if s.course != 0:
				changes.turn = "Turning for a %d° survey orbit" % absi(s.course)
			if s.ascent in changes:
				Objectives.record(events, s, "ascent", changes[s.ascent])
	if Recovery.capsule(s) and Recovery.auto_deploy(s):
		deploy()
	var in_air: bool = s.body == Orbit.HOME and Orbit.distance(s) <= Orbit.R + Orbit.AIR
	if s.throttle > 0.0 or in_air:
		if rate != 1 or not votes.is_empty():
			normal()
		var step := dt
		if s.mode == "burn":
			step = minf(step, s.plan.start + s.plan.duration - s.time)
		if s.throttle > 0.0:
			step = minf(step, s.fuel[s.stage] / (s.throttle * Vehicle.flow(s, stages)))
		# A burnout splits this tick between two stages. The next tick
		# consumes the remainder, including its share of steering.
		Attitude.advance(s,step)
		powered(step)
		if s.mode == "burn" and s.time >= s.plan.start + s.plan.duration - 1e-9:
			complete_burn()
		if s.fuel[s.stage] < 1e-7 and not s.impacted:
			s.throttle = 0.0
			s.fuel[s.stage] = 0.0
			if s.mode == "ascent" and s.stage + 1 < stages.size():
				separate()
			else:
				manual()
		if step < dt - 1e-10 and not s.impacted and s.recovery.phase != "splash":
			Objectives.evaluate(events, s)
			tick(dt - step)
	else:
		Attitude.advance(s,dt)
		drift(dt)
	Objectives.evaluate(events, s)
	if radar:
		survey.scan(s,wide_radar)
	# Record the reading before Session can archive the newly stable orbit.
	if s.panel == "fixed" and not instruments.is_empty() and s.body not in s.science and not Recovery.capsule(s):
		sample()


func powered(dt: float) -> void:
	if Recovery.capsule(s):
		Recovery.heat(s, dt)
		if s.recovery.heat > 0.025 and s.recovery.ablator <= 0.0:
			s.impacted = true
			Objectives.record(events, s, "heat", "Shield lost during entry")
			return
	var next := Vehicle.integrate(s, stages, dt)
	# Powered crossings use the same integrator to locate the event, never
	# a separate prediction copied into the flight.
	var kinds := ["impact", "enter"] if s.body == Orbit.HOME else ["impact", "exit"]
	for kind: String in kinds:
		if Orbit.boundary(next, kind)[0] > 0:
			continue
		var lo := 0.0
		var hi := dt
		for i in range(35):
			var mid := (hi + lo) / 2.0
			if Orbit.boundary(Vehicle.integrate(s, stages, mid), kind)[0] > 0.0:
				lo = mid
			else:
				hi = mid
		s = Vehicle.integrate(s, stages, hi)
		encounter(kind)
		if not s.impacted and s.recovery.phase != "splash" and dt - hi > 1e-10:
			tick(dt - hi)
		return
	s = next


func drift(real_dt: float) -> void:
	var seconds := real_dt * rate
	var event := Orbit.next_event(s, seconds + GUARD)
	if s.lander.get("date",-1.0)>=0.0:
		var wait := maxf(0.0,s.lander.date-s.time)
		if wait<=seconds+GUARD and wait<event.dt:
			event = {"kind":"landing" if s.lander.phase in Lander.Course.COAST else "join","dt":wait}
	# A viewing stop changes only the clock. It never ignites, changes
	# attitude or teleports the vehicle, even if a vote arrives very late.
	if not watch.is_empty() and (rate > 1 or not votes.is_empty()):
		var wait: float = watch.time - s.time
		if wait <= seconds + GUARD and wait < event.dt:
			event = {"kind": "watch", "dt": wait}
	if s.mode == "ascent" and s.ascent == "coast" and s.insert_at >= 0.0:
		var delay := maxf(0.0, s.insert_at - s.time)
		if delay <= seconds + GUARD and delay < event.dt:
			event = {"kind": "insert", "dt": delay}
	if not s.plan.is_empty():
		var until: float = maxf(0.0, s.plan.start - s.time)
		if until <= seconds + GUARD and until < event.dt:
			event = {"kind": "maneuver", "dt": until}
	if event.kind != "" and (rate > 1 or not votes.is_empty()):
		if rate > 1 and event.dt > GUARD:
			var high_time: float = event.dt - GUARD
			var unused := real_dt - high_time / rate
			s.merge(Orbit.after(s, high_time), true)
			normal(APPROACH[event.kind])
			if unused > 1e-10:
				tick(unused)
			return
		normal(APPROACH[event.kind])
		seconds = real_dt
	if event.dt <= seconds:
		s.merge(Orbit.after(s, event.dt), true)
		encounter(event.kind)
		if not s.impacted and s.recovery.phase != "splash" and seconds - event.dt > 1e-10:
			tick(seconds - event.dt)
	else:
		s.merge(Orbit.after(s, seconds), true)


func encounter(kind: String) -> void:
	normal()
	match kind:
		"join","landing":
			Lander.impulse(s,events)
		"insert":
			if s.training.id == "orbit" and not s.training.insert:
				manual()
				last_stop = "Missed the orbit burn. Recover the capsule and retry."
				return
			s.ascent = "insert"
			Objectives.record(events, s, "ascent", "Circularization burn")
		"maneuver":
			if s.plan.armed and not Attitude.turning(s):
				s.mode = "burn"
				s.throttle = 1.0
				Objectives.record(events, s, "ignition", s.plan.kind.capitalize() + " ignition")
			else:
				last_stop = "Alignment incomplete." if s.plan.armed else "Unarmed plan expired."
				Attitude.target(s, s.pitch, s.heading)
				s.plan = {}
		"impact":
			if s.body == Orbit.HOME and s.recovery.mains >= 0.0 and Orbit.speed(s) <= Recovery.IMPACT_LIMIT:
				s.recovery.phase = "splash"
				s.recovery.speed = Orbit.speed(s)
				s.rcs = Attitude.initial(s.pitch, s.heading)
				s.vx = 0.0
				s.vy = 0.0
				s.vz = 0.0
				if Objectives.completed(events) != 5:
					Objectives.record(events, s, "recovery", "Capsule recovered at sea")
				Objectives.evaluate(events, s)
				return
			s.impacted = true
			s.throttle = 0.0
			s.mode = "manual"
			s.plan = {}
			Objectives.record(events, s, "impact", "Impact on " + s.body)
		"air":
			# Round-off at the root must leave the craft on the atmospheric side.
			var ratio := (Orbit.R + Orbit.AIR - 1e-7) / Orbit.distance(s)
			for k: String in ["x", "y", "z"]:
				s[k] *= ratio
			Objectives.record(events, s, "entry", "Atmospheric entry")
			if s.recovery.phase == "inbound":
				release_pod()
		"enter", "exit":
			Orbit.switch_frame(s)
			s.rcs = Attitude.initial(s.pitch, s.heading)
			if kind == "exit" and s.recovery.phase == "inbound":
				Attitude.track(s, "retrograde")
			if s.mode == "burn":
				s.throttle = 0.0
				s.mode = "manual"
			s.plan = {}
			Objectives.record(events, s, "frame", "Tracking " + s.body)
	Objectives.evaluate(events, s)
