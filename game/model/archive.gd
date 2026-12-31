# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Only the host instantiates this with a writable directory. Slot names are
## internal constants, never paths provided by a client.
const Assembly := preload("res://game/model/assembly.gd")
const Flight := preload("res://game/model/flight.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const FORMAT := 9
const DESIGN := "design.json"
const COAST := "campaign.json"
const RECORD := "oru.json"
const FINISH := "recovery.json"
const SURVEY := "ardin.json"
const FREE_MOON := "free-oru.json"
const PROGRAM := "program.json"
const PRE_RESEARCH := "program-before-0.11.3.json"
const BUILDER := "building-lab.json"
const WORKSHOP := "workshop.json"
const MAX_BYTES := 1024 * 1024

var root: String


func _init(directory: String) -> void:
	root = ProjectSettings.globalize_path(directory) if directory != "" else ""


func exists(name: String) -> bool:
	return root != "" and FileAccess.file_exists(root.path_join(name))


# Preserve the original bytes only when committing a converted program.
# A failed backup must leave the playable older program in place.
func preserve_program() -> String:
	var source := root.path_join(PROGRAM)
	var backup := root.path_join(PRE_RESEARCH)
	if exists(PRE_RESEARCH):
		if FileAccess.get_sha256(source)==FileAccess.get_sha256(backup): return ""
		backup = backup.get_basename()+"-%d.json" % int(Time.get_unix_time_from_system())
	if FileAccess.file_exists(backup) or DirAccess.copy_absolute(source,backup+".tmp")!=OK \
			or DirAccess.rename_absolute(backup+".tmp",backup)!=OK:
		return "Cannot back up the older program. Progress stays in memory."
	return ""


func write(name: String, data: Dictionary) -> String:
	if root.is_empty() or DirAccess.make_dir_recursive_absolute(root) != OK:
		return "Cannot create the host save folder."
	var path := root.path_join(name)
	var serialized := JSON.stringify(data, "  ", false, true)
	# Large atlases spend more space on indentation than measurements.
	if "moon" in data or name==FREE_MOON:
		if serialized.to_utf8_buffer().size()>MAX_BYTES: serialized = JSON.stringify(data,"",false,true)
	if serialized.to_utf8_buffer().size() > MAX_BYTES:
		return "Save file too large."
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return "Cannot write to the host save folder."
	file.store_string(serialized)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return "Host could not finish the save."
	return ""


func read(name: String) -> Dictionary:
	if not exists(name):
		return {}
	var file := FileAccess.open(root.path_join(name), FileAccess.READ)
	if not file or file.get_length() > MAX_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		return json.data
	return {}


func save_flight(name: String, design: Dictionary, f: Flight) -> String:
	if name == FINISH:
		if f.s.recovery.phase != "splash":
			return "Splash down first."
	elif f.rate != 1 or f.restriction() != "" or not f.votes.is_empty() or f.s.mode != "manual":
		return "Save during safe coasting at 1×. Clear any time votes first."
	var data := {"format": FORMAT, "design": design, "vessel": f.s, "events": f.events}
	if not f.climb_log.is_empty():
		data.climb = {"samples":f.climb_log,"active":f.recording_climb}
	if not f.profile_log.is_empty():
		data.profile = {"samples":f.profile_log,"active":f.recording_profile}
	return write(name,data)


static func restore_climb(f: Flight, climb: Variant) -> bool:
	if not climb is Dictionary or not climb.get("active") is bool: return false
	if not Flight.TestRange.valid_samples(climb.get("samples")) or climb.samples.is_empty(): return false
	var s := f.s
	if s.training.id not in Flight.TestRange.TARGETS or not Assembly.number(s.get("release_at"),0,s.time): return false
	var elapsed: float = s.time-s.release_at
	var expected := Flight.TestRange.sample_count(elapsed,Flight.TestRange.MAX_SECONDS)
	if climb.samples.size()>expected: return false
	# Never fill a gap by extrapolating a coast backwards through a burn.
	if climb.active and (climb.samples.size()!=expected or elapsed>=Flight.TestRange.MAX_SECONDS or s.body!=Orbit.HOME or Orbit.dot_rv(s)<0):
		return false
	# JSON decodes numbers as floats. Match the live integer metre readings.
	for value: Variant in climb.samples: f.climb_log.append(int(value))
	f.recording_climb = climb.active
	return true


static func restore_profile(f: Flight, profile: Variant) -> bool:
	if not profile is Dictionary or not profile.get("active") is bool: return false
	if not Flight.TestRange.valid_profile(profile.get("samples"),f.s,profile.active): return false
	for value: Variant in profile.samples: f.profile_log.append(int(value))
	f.recording_profile = profile.active
	return true


func restore(name: String) -> Dictionary:
	var raw := read(name)
	if not Assembly.whole(raw.get("format"), 1, FORMAT):
		return {}
	var design := Assembly.decode(raw.get("design"))
	# Previous flights could carry a non-operational Lark without a
	# collar. Restore the original flying mass, never grant a new port.
	if design.is_empty() or Assembly.check(design,false) != "":
		return {}
	var f := Flight.new(design)
	var s: Variant = raw.get("vessel")
	if raw.format < 3 and s is Dictionary:
		s.beam = 0
		s.course = 0
		s.training = Flight.Program.initial()
		s.ops = Flight.Payload.initial(design)
		s.work = Flight.Maintenance.initial()
		s.lander = {}
	if raw.format<4 and s is Dictionary:
		s.expedition = {}
		if s.get("ops") is Dictionary:
			s.ops.freight = "empty"
			s.ops.remote = false
			if s.ops.get("passengers")==2: s.ops.passenger_kg = Flight.Payload.EARLIER_KG
		if s.get("lander") is Dictionary and not s.lander.is_empty():
			if not Assembly.number(s.lander.get("contact"),2,36): return {}
			s.lander.contact = f.ports[f.stages[-1].part_count]*0.5+Assembly.Size.COLLAR+Flight.Lander.PORT
			s.lander.cargo_kg = 0.0
			s.lander.remote = false
	if raw.format==4 and s is Dictionary and s.get("expedition") is Dictionary and not s.expedition.is_empty():
		Flight.Expedition.upgrade(s.expedition)
	if raw.format<9 and s is Dictionary and s.get("expedition") is Dictionary and not s.expedition.is_empty():
		Flight.Expedition.Soil.upgrade(s.expedition)
	if raw.format<8 and s is Dictionary and s.get("expedition") is Dictionary:
		for key: String in ["stock","trip"]:
			if s.expedition.get(key) is Dictionary:
				Flight.Program.Logistics.upgrade_station(s.expedition[key])
				if key=="trip": s.expedition.trip.cached = false
	if raw.format<7 and "lander" in design and s is Dictionary and s.get("ops") is Dictionary:
		# Old saves start in space or after recovery. Keep the original
		# payload mass, propellant and burn times, with the fairing gone.
		var old := []
		for part: Dictionary in raw.design.kits:
			if part.kind in Assembly.MODULES: old.append(part.kind)
		if s.ops.get("kits")!=old: return {}
		s.ops.kits = f.s.ops.kits
		s.ops.fairing_at = 0.0
		s.ops.spent = {}
	if raw.format == 1 and s is Dictionary:
		# Preserve the original vessel. Recompute any finite burn below,
		# once all of the old numeric fields have passed validation.
		if not Assembly.number(s.get("pitch"), -PI, PI) or not Assembly.number(s.get("heading"), -PI, PI):
			return {}
		s.merge({"rcs": Flight.Attitude.initial(s.pitch, s.heading), "guided": true, "science": {},
			"recovery": f.s.recovery, "ascent": "complete", "insert_at": -1.0})
	if not valid_vessel(s, design, f.stages, name == FINISH) or not valid_events(raw.get("events"), s):
		return {}
	f.s = s
	if "climb" in raw and not restore_climb(f,raw.climb): return {}
	if "profile" in raw:
		if not restore_profile(f,raw.profile): return {}
	elif "climb" in raw and s.training.id in Flight.Program.SUBORBITAL:
		# Older checkpoints have at most the ascent. Never fill a gap
		# between the last measured height and the current position.
		f.profile_log = f.climb_log.duplicate()
		f.recording_profile = f.recording_climb
	f.s.stage = int(s.stage)
	f.s.beam = int(s.beam)
	f.s.course = int(s.course)
	f.s.revision = int(s.revision)
	f.s.training.trial = int(f.s.training.trial)
	Flight.Payload.normalize(f.s.ops)
	Flight.Expedition.normalize(f.s.expedition)
	for key: String in Flight.Maintenance.INTEGER_FIELDS:
		f.s.work[key] = int(f.s.work[key])
	f.events = raw.events
	if raw.format<8:
		# Older recovery logs printed the mission order inside the award
		# text. Keep the earned names and physical counts on screen. The
		# archive on disk stays intact.
		var ordinal := RegEx.create_from_string("(^Earned +|· +)[0-9]{2} +")
		for event: Dictionary in f.events:
			if event.id in ["earned","receipt"] and event.title.begins_with("Earned "):
				event.title = ordinal.sub(event.title,"$1",true)
	if raw.format == 1 and not f.s.plan.is_empty():
		upgrade_burn(f)
	f.normal("Resumed at 1×.")
	if name != FINISH and f.restriction() != "":
		return {}
	return {"design": design, "flight": f}


static func upgrade_burn(f: Flight) -> void:
	# The new instruments, shield and parachutes increase dry mass. Preserve
	# the original window and delta-v, never the old motor duration.
	var old: Dictionary = f.s.plan
	f.s.plan = {}
	var mid := Orbit.after(f.s, old.start + old.duration * 0.5 - f.s.time)
	var aim := Orbit.direction(mid,old.pitch,old.heading)
	var next := Flight.Planner.maneuver(f.s,f.stages,mid,old.kind,aim.x*old.dv,aim.y*old.dv,aim.z*old.dv)
	if not next.has("error") and next.start - f.s.time > Flight.GUARD + Flight.STEP:
		if next.kind == "transfer":
			var entry := Flight.Planner.predict_entry(next.departure,3800.0)
			if not entry.is_empty():
				next.arrival = entry.time
				next.pe = Orbit.metrics(entry).pe
		elif next.kind == "capture" and Orbit.stable(next.departure):
			next.pe = Orbit.metrics(next.departure).pe
		if valid_plan(next,f.s) and next.pe >= Orbit.LUNAR_CLEAR:
			f.s.plan = next
			next.armed = old.armed
			if next.armed:
				Flight.Attitude.target(f.s,next.pitch,next.heading,"burn")
			return
	Objectives.record(f.events, f.s, "upgrade", "Replan after the equipment upgrade")


static func valid_state(s: Variant, finished: bool = false) -> bool:
	if not s is Dictionary or not s.get("body") in [Orbit.HOME, Orbit.MOON]:
		return false
	for k: String in ["x", "y", "z", "vx", "vy", "vz"]:
		if not Assembly.number(s.get(k), -1.0e14, 1.0e14):
			return false
	if not Assembly.number(s.get("time"), 0.0, 1.0e12) or Orbit.speed(s) > 50000:
		return false
	var r := Orbit.distance(s)
	if finished:
		return s.body == Orbit.HOME and absf(r - Orbit.R) < 0.001 and Orbit.speed(s) < 0.01
	if s.body == Orbit.MOON:
		return r > Orbit.LUNAR_R and r <= Orbit.SOI + 0.001
	return r > Orbit.R + Orbit.AIR and Orbit.boundary(s, "enter")[0] >= -0.001


static func valid_plan(plan: Variant, s: Dictionary) -> bool:
	if not plan is Dictionary:
		return false
	if plan.is_empty():
		return true
	if plan.get("kind") not in (["transfer","align","deorbit","rendezvous","match"] if s.body == Orbit.HOME else ["capture","return","rendezvous","match"]):
		return false
	if not plan.get("armed") is bool or not valid_state(plan.get("departure")):
		return false
	if not Assembly.number(plan.get("start"), s.time + Flight.GUARD, s.time + 60000):
		return false
	if not Assembly.number(plan.get("duration"), 0.000001, 600.0) or not Assembly.number(plan.get("dv"), 0, 30000):
		return false
	if not Assembly.number(plan.get("pitch"), -PI, PI) or not Assembly.number(plan.get("heading"), -PI, PI):
		return false
	if plan.departure.body != s.body or absf(plan.departure.time - plan.start - plan.duration) > 0.001:
		return false
	if plan.kind == "return":
		return valid_state(plan.get("exit")) and plan.exit.body == Orbit.HOME and Assembly.number(plan.get("pe"), -5000, 0) and Assembly.number(plan.get("arrival"), plan.exit.time, plan.exit.time + 4200)
	if plan.kind == "deorbit":
		if s.training.id=="orbit":
			return Assembly.number(plan.get("pe"),Flight.Planner.TRIAL_LOW,Flight.Planner.TRIAL_HIGH) and absf(Orbit.metrics(plan.departure).pe-plan.pe)<0.1 and absf(plan.dv+s.training.trial)<0.001
		return Assembly.number(plan.get("pe"), -2010,-1990) and absf(Orbit.metrics(plan.departure).pe-plan.pe)<0.1
	if plan.kind in ["rendezvous","match"]:
		if s.body==Orbit.MOON:
			if plan.get("target")!="waystation" or s.ops.target!="waystation" or ("manifest" not in s.ops and "collect" not in s.ops): return false
			if not Assembly.number(plan.get("pe"),Orbit.LUNAR_CLEAR,40000) or not Orbit.stable(plan.departure): return false
			return plan.kind=="match" or Assembly.number(plan.get("arrival"),plan.departure.time+5,plan.departure.time+12000)
		if plan.get("target")=="waystation" or plan.get("target") not in Flight.Rendezvous.TARGETS or plan.target!=s.ops.target or not Assembly.number(plan.get("pe"),Orbit.HOME_CLEAR,45000):
			return false
		return plan.kind=="match" or Assembly.number(plan.get("arrival"),plan.departure.time+5,plan.departure.time+1800)
	if not Assembly.number(plan.get("pe"), 0, Orbit.SOI):
		return false
	if plan.kind == "align":
		return Orbit.stable(plan.departure) and Orbit.metrics(plan.departure).inclination <= Flight.Planner.MAX_INCLINATION
	return plan.kind == "capture" or Assembly.number(plan.get("arrival"), plan.start, plan.start + 4000)


static func valid_vessel(s: Variant, design: Dictionary, stages: Array, finished: bool = false) -> bool:
	if not valid_state(s, finished) or s.get("mode") != "manual" or s.get("revision") != design.revision:
		return false
	if not valid_systems(s, design, finished):
		return false
	if not s.get("panel") in ["intact", "loose", "inspected", "fixed"]:
		return false
	if s.get("throttle") != 0.0 or s.get("impacted") != false:
		return false
	if not Assembly.number(s.get("pitch"), -PI, PI) or not Assembly.number(s.get("heading"), -PI, PI):
		return false
	if not Assembly.number(s.get("cool_until"), 0, s.time) or not valid_plan(s.get("plan"), s):
		return false
	if not Assembly.whole(s.get("stage"), 0, stages.size() - 1):
		return false
	if not s.lander.is_empty():
		if not s.ops.get("spent",{}).is_empty(): return false
		var sockets: Array = Assembly.geometry(design).ports
		var contact: float = sockets[stages[s.stage].part_count]*0.5+Assembly.Size.COLLAR+Flight.Lander.PORT
		if not s.plan.is_empty() or s.stage!=stages.size()-1 or absf(contact-s.lander.contact)>0.00001:
			return false
	if not s.get("fuel") is Array or s.fuel.size() != stages.size():
		return false
	for i in range(stages.size()):
		if not Assembly.number(s.fuel[i], 0, stages[i].fuel + 0.00001):
			return false
		if i < s.stage and s.fuel[i] != 0:
			return false
	return true


static func valid_systems(s: Dictionary, design: Dictionary, finished: bool) -> bool:
	if not Flight.Program.valid_training(s.get("training")):
		return false
	if not Flight.Payload.valid(s.get("ops"),s.time,design) or s.ops.state != "" or s.ops.operation != "":
		return false
	if "lander" in design and s.ops.fairing_at<0 and (not finished or s.ops.lander_gone):
		return false
	if not Flight.Lander.valid(s.get("lander"),s) or (not s.lander.is_empty() and s.lander.phase not in Flight.Lander.COAST):
		return false
	if not Flight.Expedition.valid(s): return false
	if not Flight.Maintenance.valid_job(s) or s.work.fitted or s.work.pulse>0.0:
		return false
	if not Assembly.whole(s.get("beam"), -1, 1):
		return false
	if not Assembly.whole(s.get("course"), -60, 90) or int(s.course) not in Flight.Vehicle.COURSES:
		return false
	if not s.get("rcs") is Dictionary or s.rcs.get("mode") not in ["hold", "burn", "prograde", "retrograde"]:
		return false
	for k: String in ["pitch", "heading", "pitch_rate", "heading_rate", "jet_pitch", "jet_heading"]:
		if not Assembly.number(s.rcs.get(k), -PI, PI):
			return false
	if not s.get("guided") is bool or s.get("ascent") != "complete" or not Assembly.number(s.get("insert_at"), -1, 1e12):
		return false
	var rec: Variant = s.get("recovery")
	if not rec is Dictionary or not rec.get("auto") is bool or rec.get("phase") not in ["stowed", "inbound", "capsule", "splash"]:
		return false
	if finished != (rec.phase == "splash"):
		return false
	if rec.get("shield") != (not Assembly.kit(design, "shield").is_empty()) or rec.get("chutes") != (not Assembly.kit(design, "chute").is_empty()):
		return false
	if not Assembly.number(rec.get("ablator"), 0, Flight.Recovery.ABLATOR) or not Assembly.number(rec.get("speed"), 0, Flight.Recovery.IMPACT_LIMIT):
		return false
	for key: String in ["heat", "peak", "released", "drogue", "mains"]:
		if not Assembly.number(rec.get(key), -1.0, s.time):
			return false
	if (rec.released >= 0.0) != (rec.phase in ["capsule", "splash"]):
		return false
	if finished and (not rec.chutes or rec.mains <= rec.drogue or rec.drogue < rec.released):
		return false
	if not finished and (rec.mains >= 0.0 or rec.drogue >= 0.0):
		return false
	if not s.get("science") is Dictionary:
		return false
	for body: String in s.science:
		var item: Variant = s.science[body]
		if body not in [Orbit.HOME, Orbit.MOON] or not item is Dictionary or item.get("body") != body:
			return false
		if not Assembly.number(item.get("time"), 0, s.time) or not Assembly.number(item.get("altitude"), 0, Orbit.DISTANCE):
			return false
		for k: String in ["gravity", "flux"]:
			if k in item and not Assembly.number(item[k], 0, 2000.0):
				return false
	return true


static func valid_events(events: Variant, s: Dictionary) -> bool:
	if not events is Array or events.is_empty():
		return false
	var last := 0.0
	var step := 0
	for event: Variant in events:
		if not event is Dictionary or event.get("revision") != s.revision:
			return false
		if not Assembly.number(event.get("time"), last, s.time) or not event.get("id") is String:
			return false
		if not event.get("title") is String or event.title.length() > 90:
			return false
		for goal: Dictionary in Objectives.STEPS:
			if goal.id == event.id:
				if step >= Objectives.STEPS.size() or event.id != Objectives.STEPS[step].id:
					return false
				step += 1
		last = event.time
	return events[0].id == "launch" and events[0].time == 0.0
