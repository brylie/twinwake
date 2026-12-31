# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The host calls this same boundary for local and remote commands.
const Archive := preload("res://game/model/archive.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Flight := preload("res://game/model/flight.gd")
const Assembly := preload("res://game/model/assembly.gd")
const Survey := preload("res://game/model/survey.gd")
const Technology := preload("res://game/model/technology.gd")
const Program := preload("res://game/model/program.gd")
const Workshop := preload("res://game/model/workshop.gd")
const TestRange := Workshop.TestRange

const Outpost := Program.Outpost
const Cargo := Assembly.Cargo
const Expedition := Flight.Expedition
const BuildRecord := preload("res://game/model/build_record.gd")
const LUNAR_FOLDER := "lunar-start"
const LUNAR_CHECKPOINT := "res://game/lunar-start.json"
var lunar_start := false
const Moon := preload("res://game/model/lunar_atlas.gd")
var program_moon := Moon.fresh()
var free_moon := Moon.fresh()
var moon_warning := ""
var damaged_free_moon := false
var logged_samples := -1
var debug_shortcuts := false:
	set(value): debug_shortcuts = value and OS.is_debug_build()
var building := {}
var building_error := ""
var damaged_building := false
var outpost := Outpost.initial()
var lab_return := {}
var lab_round := 0
var crew := [1]
var pilot := 1
var design: Dictionary
var locks := {}
var phase := "hangar"
var saved_revision := 0
var guided := true
var flight: Flight
var archive: Archive
var record_status := ""
var saved_time := -1.0
var survey := Survey.new()
var stored_revision := 0
var write_delay := 0.0
var survey_error := ""
var damaged_chart := false
var assignment := ""
var records := {}
var research := []
var proposal := ""
var free_design := {}
var paused_program := {}
var recovered_design := {}
var pending_freight := {}
# Browsing the pallets on Lark should not dismantle a work in progress.
# The two hangars keep separate, temporary drafts for the same stage.
var rover_drafts := {}
var program_error := ""
var damaged_program := false
var backup_program := false
var scored := false
var shelf := Workshop.empty()
var shelf_error := ""
var damaged_shelf := false
var timing := {}
var logging_attempt := false
var refitting := false


func _init(directory: String = "", lunar: bool = false, program: bool = false) -> void:
	# Select the root before reading any slot. A Lunar start has its
	# own chart, lab, designs and flight checkpoints as well as awards.
	lunar = lunar and OS.is_debug_build()
	lunar_start = lunar
	if lunar and directory!="": directory = directory.path_join(LUNAR_FOLDER)
	archive = Archive.new(directory)
	if archive.exists(Archive.FREE_MOON):
		var sky := archive.read(Archive.FREE_MOON)
		if Moon.valid(sky):
			free_moon = sky
		else:
			damaged_free_moon = true
			moon_warning = "Unreadable Free flight chart. Discoveries stay in memory."
	if archive.exists(Archive.WORKSHOP):
		var saved := Workshop.decode(archive.read(Archive.WORKSHOP))
		if saved.is_empty():
			damaged_shelf = true
			shelf_error = "Unreadable workshop save. Changes stay in memory."
		else:
			shelf = saved
	if archive.exists(Archive.BUILDER):
		var saved := archive.read(Archive.BUILDER)
		if BuildRecord.valid(saved):
			building = saved
		else:
			building_error = "Unreadable lab save. Working in memory."
			damaged_building = true
	var existing := archive.exists(Archive.PROGRAM)
	if existing or lunar:
		var saved := archive.read(Archive.PROGRAM)
		if not existing:
			# The packaged checkpoint is the SurveyPilot recovery after
			# First tracks and Waystation core. It is never copied over an existing program.
			var source := JSON.new()
			if source.parse(FileAccess.get_file_as_string(LUNAR_CHECKPOINT))==OK and source.data is Dictionary:
				saved = source.data
		if saved.get("format")==1: saved.outpost = Outpost.initial()
		if saved.get("format")==2 and saved.get("outpost") is Dictionary:
			saved.outpost.merge({"layout":Outpost.Plan.default_layout(true),"cores":[],"sensors":[]},true)
		if Assembly.whole(saved.get("format"),2,3) and saved.get("outpost") is Dictionary:
			saved.outpost.freight = Outpost.Logistics.initial()
		if saved.get("format")==4 and saved.get("outpost") is Dictionary and saved.outpost.get("freight") is Dictionary:
			Outpost.Logistics.upgrade_station(saved.outpost.freight)
			saved.outpost.freight.merge({"relayed":0,"ferries":0})
		if Assembly.whole(saved.get("format"),1,5) and saved.get("outpost") is Dictionary:
			saved.outpost.regolith = Outpost.Soil.initial()
		if Assembly.whole(saved.get("format"),1,Program.FORMAT) and Program.valid_records(saved.get("records")) and Outpost.valid(saved.get("outpost"),saved.records):
			records = saved.records
			outpost = saved.outpost
			Outpost.normalize(outpost)
			if Moon.valid(saved.get("moon")) and (not "region" in outpost or saved.moon.seed==outpost.region.seed):
				program_moon = saved.moon
			elif "moon" in saved or "region" in outpost:
				if "region" in outpost: program_moon.seed = outpost.region.seed
				program_error = "Unreadable lunar chart. Progress stays in memory."
				damaged_program = true
			if saved.format<7: saved.research = []
			if saved.format<8:
				backup_program = existing
				saved.research = preload("res://game/model/legacy_research.gd").upgrade(saved.get("research"),records)
			if Technology.valid(saved.get("research"),records):
				research = saved.research
				if not records.is_empty() and "rocket" in saved:
					var rocket := Assembly.decode(saved.rocket)
					if not rocket.is_empty() and Assembly.check(rocket) == "" and Program.hardware_issue(rocket,research) == "":
						recovered_design = rocket
			else:
				# Keep recovered missions readable and leave the original intact.
				program_error = "Damaged research. Progress is in memory only."
				damaged_program = true
		else:
			program_error = "Damaged program. Awards are in memory only."
			damaged_program = true
	if archive.exists(Archive.SURVEY) and not survey.restore(archive.read(Archive.SURVEY)):
		damaged_chart = true
		survey_error = "Damaged chart. Exploring in memory only."
	# An empty assignment is the sandbox. Prepare a real mission before the
	# campus, workshop or first guest snapshot can see the shared rocket.
	if program or lunar:
		assignment = next_assignment()
		design = Assembly.pod() if recovered_design.is_empty() else recovered_design.duplicate(true)
		design.revision = 1
		guided = default_assist(assignment)
	else:
		design = Assembly.starter()


func next_assignment() -> String:
	if lunar_start and "heavy" not in records and Program.ready("heavy",records,research):
		return "heavy"
	var next := Program.next_flight(records)
	if Program.ready(next,records,research): return next
	# A flight can be next on the map while still missing hardware.
	# Restore an eligible assignment so the crew can earn more RP.
	for id: String in Program.FLIGHTS:
		if id not in records and Program.ready(id,records,research): return id
	var done := records.keys()
	done.reverse()
	for id: String in done:
		if Program.ready(id,records,research): return id
	return "hop"


func default_assist(id: String) -> bool:
	return id=="" or (id not in Program.SUBORBITAL and "guidance" in research)


func flush_survey() -> void:
	if damaged_chart or archive.root == "" or survey.revision == stored_revision:
		return
	survey_error = archive.write(Archive.SURVEY, survey.snapshot())
	write_delay = 0.75
	if survey_error == "":
		stored_revision = survey.revision


func connect_survey() -> void:
	flight.survey = survey
	survey.last_scan = -INF
	if flight.radar:
		survey.scan(flight.s,flight.wide_radar)


func snapshot() -> Dictionary:
	var result := {
		"moon":Moon.snapshot(moon_chart()),"moon_warning":moon_warning if assignment=="" else program_error,
		"practices":practice_options(),
		"lunar_start":lunar_start,
		"building_error":building_error,"has_building":not building.is_empty(),
		"assignment":assignment, "records":records, "program_error":program_error, "outpost":outpost,
		"research":research, "proposal":proposal,
		"crew": crew, "pilot": pilot, "design": design, "locks": locks,
		"phase": phase, "guided": guided, "saved_revision": saved_revision, "saved_time": saved_time,
		"record_status": record_status, "has_design": archive.exists(Archive.DESIGN),
		"has_campaign": archive.exists(Archive.COAST), "has_record": archive.exists(Archive.RECORD),
		"has_finish": archive.exists(Archive.FINISH)
	}
	result.timing = timing if timing.get("revision")==design.revision else {}
	if not flight:
		result.refitting = refitting
		result.pending_freight = pending_freight
		result.shelf = shelf
		result.shelf_error = shelf_error
	if flight:
		result.coast_peak = flight.prediction()
		if not flight.debris.pieces.is_empty():
			result.detached = flight.debris.pieces
		if not flight.profile_log.is_empty():
			result.profile = flight.profile_log
		result.merge({"vessel": flight.s, "stages": flight.stages, "events": flight.events,
			"rate": flight.rate, "votes": flight.votes, "restriction": flight.restriction(),
			"last_stop": flight.last_stop, "suits": flight.eva.suits,
			"greeting":flight.eva.greeting,
			"panel_at": flight.eva.panel_at, "hull_radius": flight.eva.hull_radius,
			"eva_reason": flight.eva_reason(), "instruments": flight.instruments, "watch": flight.watch,
			"radar": flight.radar, "survey": survey.snapshot(), "survey_error": survey_error})
	var copy := result.duplicate(true)
	if flight:
		var f: Dictionary = copy.vessel.ops.get("fit",{})
		if "beam" in f:
			f.beam.assist = crew.size()==1 and f.beam.ends[0].held
		for who: String in copy.suits:
			if Flight.Yard.docked(flight.s.ops):
				copy.suits[who].merge(Flight.Yard.telemetry(flight.s,copy.suits[who],crew.size()==2))
			else:
				copy.suits[who].merge(flight.eva.telemetry(flight.s.work,who,crew.size()==2))
			copy.suits[who].distance = flight.eva.distance(who)
			copy.suits[who].near = flight.eva.near_panel(int(who))
	return copy


func join() -> void:
	if not 2 in crew:
		crew.append(2)
		if flight:
			Flight.Maintenance.interrupt(flight.s.work)
			if "fit" in flight.s.ops and "1" in flight.eva.suits:
				var suit: Dictionary = flight.eva.suits["1"]
				var job := Flight.Yard.task(flight.s.ops.fit,suit,false)
				if job in ["rig","bolt"]: suit.job = job
				if Flight.Yard.Install.active(flight.s.ops.fit) and flight.s.ops.fit.install.ends[1].driver==1:
					Flight.Yard.Install.interrupt(flight.s.ops.fit,1,flight.s.time)
				if Flight.Yard.Beam.active(flight.s.ops.fit):
					Flight.Yard.Beam.reconnect(flight.s.ops.fit.beam,flight.eva)
			flight.paired_eva = true
	if flight:
		Expedition.stop(flight.s)
		flight.normal("Crew joined at 1×.")


func leave() -> void:
	crew.erase(2)
	proposal = ""
	release(2)
	if flight:
		Flight.Maintenance.interrupt(flight.s.work)
		flight.paired_eva = false
		Expedition.stop(flight.s)
		Flight.Yard.interrupt(flight.s,flight.eva,2)
		flight.eva.board(2)
		if flight.eva.suits.is_empty() and flight.s.panel=="fixed":
			flight.mark("boarded")
		flight.normal("Crew changed. Back at 1×.")
		if pilot == 2 and (flight.s.mode == "spool" or (flight.s.mode == "manual" and flight.s.throttle > 0)):
			flight.control({"op":"cut"})
	pilot = 1


func release(player: int) -> void:
	for key: String in locks.keys():
		if locks[key] == player:
			locks.erase(key)


func pause_program() -> void:
	# Sandbox experiments can include a different load on the very same
	# carrier. Keep an independent draft until the crew returns to the bay.
	if assignment == "": return
	paused_program = {"assignment":assignment, "design":design.duplicate(true), "guided":guided,
		"order":pending_freight.duplicate(true), "timing":timing.duplicate(true) if timing.get("revision")==design.revision else {}}


func return_program(player: int, cmd: Dictionary) -> String:
	if assignment != "" or cmd.get("revision") != design.revision:
		return "The rocket changed. Review it before returning."
	var target: String = paused_program.get("assignment", next_assignment())
	var rocket: Dictionary = paused_program.get("design", recovered_design)
	var issue := Program.hardware_issue(rocket,research) if not rocket.is_empty() else ""
	if issue != "": return issue
	var current := design
	issue = select_flight(player, target)
	if issue != "": return issue
	if not rocket.is_empty():
		design = Workshop.refit(rocket, current)
	if not paused_program.is_empty():
		# Keep a stowed rover tied to its carrier as refit assigns new IDs.
		var draft: Dictionary = rover_drafts.get(false,{})
		if "lander" in rocket and draft.get("id")==rocket.lander.id:
			draft.id = design.lander.id
		guided = paused_program.guided
		pending_freight = paused_program.order
		timing = paused_program.timing
		if not timing.is_empty(): timing.revision = design.revision
		paused_program = {}
	return ""


func select_flight(player: int, id: Variant, keep: bool=false) -> String:
	if player != 1:
		return "The host chooses the shared mission."
	if 2 in locks.values():
		return "Ask your crewmate to release their part first."
	if not id is String: return "Choose a mission on the map."
	if id!="" and not Program.available(id,records):
		return Program.unlock_hint(id,records)
	var missing := Program.research_issue(id,research)
	if missing!="": return missing
	if keep:
		if id == "": return "Choose a mission for this rocket."
		var error := Program.hardware_issue(design,research)
		if error!="": return error
		if design.parts.is_empty(): return "Build a rocket first."
		if assignment=="": free_design = design.duplicate(true)
		if assignment != id:
			assignment = id
			guided = default_assist(id)
			timing = {}
			pending_freight = {}
		locks.clear()
		return ""
	if id == "" and assignment == "":
		return ""
	if id == "": pause_program()
	if assignment == "":
		free_design = design.duplicate(true)
	var next := Assembly.pod(design.next_id) if id != "" else Assembly.starter(true, design.next_id)
	if id == "" and not free_design.is_empty():
		next = free_design
		next.next_id = maxi(next.next_id,design.next_id)
		free_design = {}
	next.revision = design.revision+1
	design = next
	assignment = id
	timing = {}
	pending_freight = {}
	locks.clear()
	guided = default_assist(id)
	saved_revision = 0
	return ""


func moon_chart() -> Dictionary:
	return free_moon if assignment=="" else program_moon


func prepare_moon(restoring: bool=false) -> void:
	logged_samples = -1
	var s := flight.s
	if "lander" not in s.ops.kits: return
	# A fresh host reopening an unvisited world has only the flight's
	# seed until the first touchdown writes the atlas. This includes
	# coasts after Lark separates from the carrier.
	var chart := moon_chart()
	if "seed" in s.get("oru",{}) and chart.places.is_empty(): chart.seed = s.oru.seed
	if s.ops.lander_gone: return
	if "oru" not in s: s.oru = {"target":{}}
	var e: Dictionary = s.expedition
	if assignment!="" and e.get("site",-1)>=0 and not "region" in e:
		# Original programs have no recorded latitude. Keep those structures
		# on their original terrain, with the original beacon and supply loop.
		return
	s.oru.seed = chart.seed
	# A saved empty pin is the crew's Fly direct choice.
	if not restoring and e.get("job")=="scout" and s.oru.target.is_empty():
		if "region" in e: s.oru.target = e.region.point.duplicate()
		elif not chart.places.is_empty(): s.oru.target = chart.places[-1].point.duplicate()


func log_landing() -> void:
	var s := flight.s
	if s.lander.get("phase")!="surface" or not "landed" in s.get("oru",{}): return
	var e: Dictionary = s.expedition
	var samples: Array = e.get("samples",[])
	if logged_samples==samples.size(): return
	logged_samples = samples.size()
	var chart := moon_chart()
	var point: Dictionary = s.oru.landed
	var changed := Moon.visit(chart,point,samples)
	if not e.is_empty(): e.mapped = Moon.entry_at(chart,point).mask
	if not changed or archive.root=="": return
	# Geographic observations survive a failed return. Project awards,
	# buildings and deliveries still go through award() at recovery.
	if assignment!="":
		store_program()
	elif not damaged_free_moon:
		moon_warning = archive.write(Archive.FREE_MOON,free_moon)


func store_program() -> void:
	if not damaged_program and archive.root!="":
		if backup_program:
			program_error = archive.preserve_program()
			if program_error!="": return
			backup_program = false
		var data := {"format":Program.FORMAT,"records":records,"research":research,"outpost":outpost,"moon":program_moon}
		if not recovered_design.is_empty(): data.rocket = recovered_design
		program_error = archive.write(Archive.PROGRAM, data)


func research_command(player: int, cmd: Dictionary) -> String:
	if not cmd.get("node") is String or cmd.get("revision")!=research.size():
		return "Check the latest technology tree."
	var id: String = cmd.node
	if cmd.op=="propose" and id=="":
		proposal = ""
		return ""
	if player!=1 and cmd.op!="propose": return "Only the host spends research points."
	var reason := Technology.issue(id,records,research)
	if reason!="": return reason
	if cmd.op=="propose":
		if player!=2: return "The other seat can suggest a technology."
		proposal = id
		return ""
	research.append(id)
	proposal = ""
	store_program()
	return ""


func store_shelf() -> void:
	if not damaged_shelf and archive.root!="":
		shelf_error = archive.write(Archive.WORKSHOP,shelf)


func log_attempt() -> void:
	if not logging_attempt or flight.s.mode in ["pad","spool"]: return
	logging_attempt = false
	shelf.last = Workshop.log_attempt(design,flight.s,flight.events,flight.climb_log)
	store_shelf()


func workshop_command(player: int, cmd: Dictionary) -> String:
	if cmd.get("revision")!=design.revision: return "The rocket changed. Review it before continuing."
	if cmd.op=="mark_cutoff":
		if cmd.get("clear")==true:
			timing = {}
			return ""
		if assignment=="" or not TestRange.valid_mark(cmd.get("seconds"),cmd.get("turn")):
			return "Choose a cutoff in the test range."
		if cmd.turn>0 and TestRange.profile(assignment) not in ["arc","orbit"]: return "Use a vertical test for this mission."
		if Assembly.check(design)!="": return "Finish the airframe first."
		timing = {"seconds":cmd.seconds,"turn":int(cmd.turn),"revision":design.revision}
		return ""
	if player!=1: return "The host manages shared designs."
	var slot: Variant = cmd.get("slot")
	if cmd.op=="pin_design":
		if slot not in Workshop.SLOTS or design.parts.is_empty(): return "Choose a shelf slot for this rocket."
		shelf.slots[slot] = design.duplicate(true)
		store_shelf()
		return shelf_error
	if slot not in Workshop.SLOTS+["last"]: return "Choose a design from the shelf."
	if 2 in locks.values(): return "Ask your crewmate to release their part first."
	var saved := Workshop.draft(shelf,slot)
	if saved.is_empty(): return "That slot is empty."
	if assignment!="":
		var issue := Program.hardware_issue(saved,research,pending_freight)
		if issue!="": return issue
	design = Workshop.refit(saved,design)
	mount_order()
	locks.clear()
	saved_revision = 0
	timing = {}
	return ""


func save_building(live: bool=false) -> void:
	if not flight or flight.s.expedition.get("job")!="builder": return
	var e: Dictionary = flight.s.expedition
	var record := BuildRecord.capture(e)
	# Checkpoint at each block, quarter turn or 5 kg of travel.
	# Release, interruption and exit retain the exact measurement.
	if live:
		var saved: Dictionary = building.get("build",{})
		if record.hopper>0 and e.rover.scoop:
			var last: float = building.get("hopper",0.0)
			record.hopper = minf(record.hopper,maxf(last,floorf(record.hopper/5.0)*5.0))
		for w: Dictionary in e.walkers.values():
			if w.tool in ["mount","welder","lay"]:
				var i: int = w.index
				var turn := floorf(record.build.feed[i]*4.0)/4.0
				if w.tool=="lay":
					var seated := Expedition.Tools.laid_count(record.build.feed[i])
					turn = 0.0 if seated==0 else (Expedition.Tools.INSERT+seated)/Expedition.Tools.SECONDS.lay
				# A release by the other seat can save a finer position
				# between marks. Never wind that pawl back on disk.
				if building.get("project")==e.project and saved.get("stage")==e.build.stage and "feed" in saved and saved.courses[i]==e.build.courses[i]:
					turn = maxf(turn,saved.feed[i])
				record.build.feed[i] = turn
	if record==building: return
	building = record.duplicate(true)
	if not damaged_building and archive.root!="":
		building_error = archive.write(Archive.BUILDER,building)


func practice_options() -> Array:
	return Program.PRACTICE_MISSIONS.keys().filter(func(task: String) -> bool:
		return debug_shortcuts or Program.PRACTICE_MISSIONS[task] in records)


func practice_issue(task: String) -> String:
	if task not in Program.PRACTICE_MISSIONS: return "Choose a practice exercise."
	if task in practice_options(): return ""
	return "Recover "+Program.FLIGHTS[Program.PRACTICE_MISSIONS[task]].name+" before practising this activity."


func start_simulator(rocket: Dictionary) -> String:
	if 2 in locks.values(): return "Ask your crewmate to release their part first."
	locks.clear()
	lab_return = {"design":design,"assignment":assignment,"guided":guided,"record_status":record_status,"saved_time":saved_time}
	design = rocket
	design.revision = lab_return.design.revision+1
	assignment = ""
	guided = true
	flight = Flight.new(design)
	var s := flight.s
	s.stage = flight.stages.size()-1
	for i in range(s.stage): s.fuel[i] = 0.0
	s.time = 1500.0
	s.body = Flight.Orbit.MOON
	s.mode = "manual"
	s.ascent = "complete"
	s.x = Flight.Orbit.LUNAR_R+15000.0
	s.vy = sqrt(Flight.Orbit.LUNAR_MU/s.x)
	s.ops.power = true
	s.ops.wing_at = 0.0
	s.ops.fairing_at = 0.0
	s.ops.link = true
	lab_round += 1
	return ""


func eva_practice(kind: String) -> String:
	var gate := practice_issue(kind)
	if gate!="": return gate
	var p := Cargo.plan("truss" if kind=="beam" else kind)
	p.slots[0].route = "store"
	var issue := start_simulator(Program.freighter(design.next_id,p,"standard"))
	if issue!="": return issue
	var s := flight.s
	s.expedition.assembly_lab = lab_round
	s.ops.merge({"target":"waystation","state":"docked","coupled_at":s.time-4.0},true)
	s.merge(Flight.Rendezvous.Lunar.point(s,s.time,flight.arrival_offset(),0,0,0,-Flight.Rendezvous.PORT_SIDE),true)
	s.pitch = 0.0
	s.rcs = Flight.Attitude.initial(s.pitch,s.heading)
	Objectives.record(flight.events,s,"dock","EVA lab · ship secured at Waystation")
	if kind=="beam":
		var f := Flight.Yard.initial("truss")
		f.stage = "work"
		f.item = "fitted"
		f.bolts = 2
		Flight.Yard.set_part(f,Flight.Yard.socket("truss"),Vector3.ZERO,Flight.Yard.keyed("truss"))
		f.beam = Flight.Yard.Beam.initial()
		s.ops.fit = f
		s.ops.arm_at = s.time-Flight.Yard.LIFT
		Objectives.record(flight.events,s,"tested_joint","Bus connected · lift the crossbeam")
	saved_time = -1.0
	record_status = "EVA lab"
	proposal = ""
	phase = "flight"
	return ""


func practice(task: String="practice", site: int=2, fresh: bool=false) -> String:
	# The simulator borrows the regular two seats but never overwrites the
	# rocket being edited, the program ledger or any flight checkpoint.
	if task not in Expedition.EXERCISES or site<0 or site>=Expedition.Ground.SITES.size(): return "Choose a lab exercise and site."
	var gate := practice_issue(task)
	if gate!="": return gate
	if task=="builder" and not building.is_empty() and not fresh: site = int(building.site)
	elif "region" in outpost and not debug_shortcuts: site = int(outpost.site)
	var reason := start_simulator(Program.blueprint("scout" if task in ["practice","builder"] else task,design.next_id))
	if reason!="": return reason
	var s := flight.s
	s.expedition = Expedition.yard(site,lab_round) if task=="builder" else Expedition.training_field(s.ops.freight,site,lab_round)
	if "rover_kit" in outpost and not debug_shortcuts: s.expedition.rover_kit = outpost.rover_kit.duplicate()
	if "region" in outpost and not debug_shortcuts:
		s.expedition.region = outpost.region.duplicate(true)
		flight.field.ground = Expedition.Ground.new(outpost.region)
	var issue := Flight.Lander.command(s,flight.events,"detach",flight.port_offset())
	if issue!="":
		finish_practice()
		return issue
	s.x = Flight.Orbit.LUNAR_R
	s.y = 0.0
	s.z = 0.0
	s.vx = 0.0
	s.vy = 0.0
	s.vz = 0.0
	for key: String in ["release","depart_pitch","depart_heading"]:
		s.lander.erase(key)
	s.lander.merge({"phase":"surface","gear":true,"gear_at":1480.0,"sample":true,"sample_at":1490.0},true)
	issue = Expedition.command(s,flight.events,{"op":"deploy_rover"})
	if issue!="":
		finish_practice()
		return issue
	if task=="builder" and not building.is_empty():
		if fresh: save_building()
		else: BuildRecord.restore(s.expedition,building,s.time)
	saved_time = -1.0
	record_status = "Rover lab"
	proposal = ""
	phase = "flight"
	return ""


func finish_practice() -> void:
	save_building()
	design = lab_return.design
	assignment = lab_return.assignment
	guided = lab_return.guided
	record_status = lab_return.record_status
	saved_time = lab_return.saved_time
	flight = null
	phase = "hangar"
	lab_return = {}


func award() -> void:
	if scored or assignment == "" or not Program.passed(flight.s,flight.events):
		return
	scored = true
	var next := outpost.duplicate(true)
	var earned := records.duplicate(true)
	var fresh := []
	if assignment in Outpost.JOBS:
		if not Outpost.complete(next,flight.s):
			program_error = "Outpost has changed. Launch a new shipment."
			return
	if "trip" in flight.s.expedition or assignment=="courier":
		# A sortie can advance, finish or leave untouched its selected
		# project. Only actual stock and construction grant milestones.
		for milestone: String in Outpost.milestones(next):
			if milestone not in earned:
				earned[milestone] = Program.result(flight.s)
				fresh.append(milestone)
	else:
		earned[assignment] = Program.record_flight(flight.s,design,flight.events,records)
	# Save the next repeat number with the flight. Resuming a coast can
	# pay once, even after a restart. A first flight has no such number.
	var replay: bool = assignment in records and fresh.is_empty() \
			and flight.s.training.get("replay",0)==int(records[assignment].get("replays",0))+1
	if replay:
		earned[assignment].replays = int(records[assignment].get("replays",0))+1
	if not Program.valid_records(earned) or not Outpost.valid(next,earned):
		program_error = "Recovery did not match the program. No stock or awards changed."
		return
	var gained := Technology.balance(earned,research)-Technology.balance(records,research)
	if gained>0:
		var details := PackedStringArray()
		for id: String in Technology.CHALLENGES:
			if Technology.achieved(id,earned) and not Technology.achieved(id,records):
				details.append(Technology.CHALLENGES[id].name)
		if replay: details.append("Repeat flight")
		var receipt := "+%d RP" % gained
		if not details.is_empty(): receipt += "   ·   "+", ".join(details)
		Objectives.record(flight.events,flight.s,"research",receipt)
	records = earned
	outpost = next
	# Preserve the launch design, including the stages discarded on this flight.
	# A later sandbox flight must never replace it.
	recovered_design = design.duplicate(true)
	if "trip" in flight.s.expedition or assignment=="courier":
		for id: String in fresh:
			Objectives.record(flight.events,flight.s,"earned","Earned "+Program.FLIGHTS[id].name)
		var note := ""
		if assignment=="courier":
			note = "%.0f kg from Waystation   ·   %.0f kg of science home" % [flight.s.ops.cases*Cargo.CASE_KG,next.freight.returned*Cargo.CASE_KG]
		else:
			note = Program.receipt(next,fresh,flight.s.ops.manifest)
		Objectives.record(flight.events,flight.s,"receipt",note.left(90))
	store_program()


func planned_shipment() -> Dictionary:
	# A refit changes the hardware. Keep a valid order even when its
	# stage is removed, but never replay a consumed Waystation pickup.
	if assignment not in Cargo.DISPATCH: return {}
	var order: Dictionary = Assembly.kit(design,"lander").get("manifest",pending_freight)
	if order.is_empty() or Outpost.Logistics.issue(outpost,order)!="": return {}
	return order.duplicate(true)


func mount_order() -> bool:
	if pending_freight.is_empty() or "lander" not in design: return false
	stow_rover(design.lander)
	Cargo.set_plan(design.lander, pending_freight)
	pending_freight = {}
	return true


func stow_rover(lander: Dictionary) -> void:
	if lander.get("payload")!="scout": return
	if assignment!="" and not Technology.allowed("trail",research): return
	rover_drafts[assignment==""] = {"id":lander.id,"parts":lander.get("rover_kit",Assembly.TrailKit.STOCK).duplicate()}


func load_freight(plan: Dictionary) -> void:
	# Cargo orders can precede construction. No rocket hardware arrives with
	# the order. The crew fits the Lark stage in the assembly building.
	pending_freight = plan.duplicate(true)
	pending_freight.back = int(plan.back)
	mount_order()
	design.revision += 1
	timing = {}


func dispatch(player: int, cmd: Dictionary) -> String:
	var id: Variant = cmd.get("id")
	if id!="" and id not in Cargo.DISPATCH:
		return "Choose an unlocked Oru freight project."
	if id!="" and not Program.available(id,records):
		return Program.unlock_hint(id,records)
	var missing := Program.research_issue(id,research)
	if missing!="": return missing
	if cmd.get("revision")!=design.revision or cmd.get("base")!=outpost.revision:
		return "Review the latest rocket and outpost before loading."
	var choices := ["keep","standard","heavy"] if id == "" else ["keep","pod"]
	if cmd.get("stack") not in choices or not Cargo.valid(cmd.get("plan")):
		return "Choose the rocket and the cargo on each Lark rack."
	var p: Dictionary = cmd.plan
	var issue := Outpost.Logistics.issue(Outpost.rehearsal(p) if id=="" else outpost,p)
	if issue!="": return issue
	if cmd.stack == "pod":
		issue = select_flight(player, id)
		if issue != "": return issue
		pending_freight = p.duplicate(true)
		pending_freight.back = int(p.back)
		return ""
	if cmd.stack=="keep":
		var kit := Assembly.kit(design,"lander")
		if design.parts.is_empty(): return "Start with a pod or build a rocket first."
		if kit.is_empty() and id=="": return "Fit the Lark stage first or choose a new rocket."
		if not kit.is_empty() and locks.get(str(kit.id),player)!=player: return "Your crewmate is editing Lark."
		if id!=assignment:
			if player!=1: return "The host chooses the project. Both seats can change the current load."
			if 2 in locks.values(): return "Ask your crewmate to release their part first."
			if id != "":
				issue = Program.hardware_issue(design,research,p)
				if issue!="": return issue
			if id=="": pause_program()
			if assignment=="": free_design = design.duplicate(true)
			assignment = id
			guided = default_assist(id)
			locks.clear()
		load_freight(p)
		return ""
	if player!=1: return "The host chooses a new rocket. Both seats can load the current one."
	if 2 in locks.values(): return "Ask your crewmate to release their part first."
	pause_program()
	var next := Program.freighter(design.next_id,p,cmd.stack)
	next.revision = design.revision+1
	design = next
	assignment = id
	timing = {}
	pending_freight = {}
	locks.clear()
	guided = true
	saved_revision = 0
	return ""


func command(player: int, cmd: Dictionary) -> String:
	if not player in crew or not cmd.get("op") is String:
		return "Unknown player or command."
	if cmd.op == "pass":
		if player != pilot or crew.size() < 2:
			return "Only the pilot can hand over to a crewmate."
		if flight:
			Expedition.stop(flight.s)
			flight.normal("Pilot changed.")
		pilot = 3 - pilot
		return ""
	if phase == "hangar":
		if cmd.op in ["research","propose"]: return research_command(player,cmd)
		if cmd.op in ["pin_design","recall_design","mark_cutoff"]: return workshop_command(player,cmd)
		if cmd.op=="dispatch": return dispatch(player,cmd)
		if cmd.op=="convert":
			if player!=1: return "The host authorises plant operations."
			if cmd.get("revision")!=outpost.revision or not cmd.get("recipe") is String: return "Review the latest stores."
			var reason := Outpost.convert(outpost,cmd.recipe)
			if reason=="":
				# Electrolysis can finish the reserve using resources
				# made available by the last sample-return flight.
				if outpost.freight.reserve and "fuel" not in records:
					records.fuel = records.returns.duplicate()
					records.fuel.erase("replays")
				store_program()
			return reason
		if cmd.op=="plan_site":
			if outpost.site<0: return "Recover a site survey before drawing plans."
			if cmd.get("revision")!=outpost.revision: return "The other desk updated your plan. Reopen it."
			var reason := Outpost.Plan.edit(outpost.layout,Outpost.Plan.installed(outpost),cmd)
			if reason!="": return reason
			outpost.revision += 1
			store_program()
			return ""
		if cmd.op=="eva_lab":
			if player!=1: return "The host starts shared EVA training."
			if cmd.get("kind","loft") not in Cargo.HARDWARE+["beam"]: return "Choose a Waystation component."
			return eva_practice(cmd.get("kind","loft"))
		if cmd.op=="rover_lab":
			if player!=1: return "The host starts shared rover training."
			if cmd.get("exercise","practice") not in Expedition.EXERCISES or not Assembly.whole(cmd.get("site",2),0,2):
				return "Choose a lab exercise and site."
			return practice(cmd.get("exercise","practice"),int(cmd.get("site",2)))
		if cmd.op=="shift":
			if player!=1: return "The host authorises research shifts."
			if cmd.get("revision")!=outpost.revision or cmd.get("crop") not in Outpost.CROPS: return "Review this shift first."
			var issue := Outpost.shift(outpost,cmd.crop)
			if issue=="": store_program()
			return issue
		if cmd.op == "return_program":
			return return_program(player,cmd)
		if cmd.op == "assignment":
			if cmd.get("revision", design.revision) != design.revision:
				return "The rocket changed. Review it before assigning it."
			if cmd.get("keep")==true:
				if "revision" not in cmd: return "Review the current rocket first."
				return select_flight(player,cmd.get("id"),true)
			if "payload" in cmd:
				if cmd.get("id")!="sustain" or cmd.payload not in Outpost.SUPPLIES:
					return "Select a supply pallet for Supply line."
				var plan := Cargo.plan(cmd.payload)
				var error := Outpost.Logistics.issue(outpost, plan)
				if error != "": return error
				error = select_flight(player,"sustain",true)
				if error!="": return error
				load_freight(plan)
				return ""
			return select_flight(player,cmd.get("id"))
		if cmd.op == "assist":
			if player != pilot or not cmd.get("enabled") is bool:
				return "Only the pilot can set ascent assist."
			if cmd.enabled and assignment!="" and "guidance" not in research:
				return "Research Guidance in Technology or fly by hand."
			guided = cmd.enabled
			return ""
		if cmd.op in ["empty", "starter", "load_design", "resume", "record", "finish"]:
			if cmd.get("revision", design.revision) != design.revision:
				return "The rocket changed. Review it before replacing it."
		if cmd.op in ["empty", "starter"]:
			if player != 1:
				return "Only the host can replace the whole rocket."
			if 2 in locks.values():
				return "Ask your crewmate to release their part first."
			pending_freight = planned_shipment()
			locks.clear()
			var revision: int = design.revision + 1
			var next_id: int = design.next_id
			if cmd.op == "empty":
				design = Assembly.empty(next_id)
			else:
				design = Assembly.pod(next_id) if assignment!="" else Assembly.starter(true,next_id)
			design.revision = revision
			timing = {}
			saved_revision = 0
			return ""
		if cmd.op in ["load_design", "resume", "record", "finish"]:
			if player != 1:
				return "Only the host can restore a save."
			if 2 in locks.values():
				return "Ask your crewmate to release their part first."
			return restore(cmd.op)
		if cmd.op == "save_design":
			var error := archive.write(Archive.DESIGN, design)
			if error.is_empty():
				saved_revision = design.revision
			return error
		if cmd.op == "launch":
			if player != pilot:
				return "Only the pilot can launch."
			if not cmd.get("guided") is bool or cmd.get("revision") != design.revision:
				return "Check the latest design before launch."
			if cmd.guided and assignment!="" and "guidance" not in research:
				return "Research Guidance in Technology or fly by hand."
			var issue := Assembly.check(design)
			if issue == "":
				issue = Program.preflight(assignment,design,records,outpost,research)
			if issue != "":
				return issue
			locks.clear()
			guided = cmd.guided
			flight = Flight.new(design,guided,assignment,outpost)
			if assignment in records:
				flight.s.training.replay = int(records[assignment].get("replays",0))+1
			prepare_moon()
			logging_attempt = assignment in Program.SUBORBITAL+["orbit"]
			if crew.size()==2 and assignment in Program.SUBORBITAL:
				flight.s.recovery.auto = false
			scored = false
			connect_survey()
			saved_time = -1.0
			record_status = ""
			proposal = ""
			phase = "flight"
			return ""
		return edit(player, cmd)
	if not lab_return.is_empty() and "assembly_lab" in flight.s.expedition:
		if player==1 and cmd.op in ["hangar","restart_lab"]:
			var kind: Variant = cmd.get("kind",flight.s.ops.manifest.slots[0].kind)
			if kind not in Cargo.HARDWARE+["beam"]: return "Choose a Waystation component."
			if cmd.op=="restart_lab" and kind not in practice_options(): return practice_issue(kind)
			finish_practice()
			return eva_practice(kind) if cmd.op=="restart_lab" else ""
		if cmd.op not in Flight.Yard.OPS+Flight.Spacewalk.PACK_COMMANDS+["eva","approach","transfer_pallet","commission"]:
			return "Finish EVA training or return to campus."
	elif not lab_return.is_empty():
		if cmd.op in ["hangar","restart_lab"] and player==1:
			var e: Dictionary = flight.s.expedition
			var task: Variant = cmd.get("exercise",e.job)
			var fresh: bool = e.job=="builder" and task=="builder" and cmd.get("fresh")==true
			if task not in Expedition.EXERCISES: return "Choose a rover exercise."
			if cmd.op=="restart_lab" and task not in practice_options(): return practice_issue(task)
			var site := maxi(e.site,e.chosen)
			finish_practice()
			return practice(task,site if site>=0 else 2,fresh) if cmd.op=="restart_lab" else ""
		if cmd.op not in Expedition.PILOT+Expedition.ENGINEER+Expedition.PERSONAL+["recover_seat"]: return "Finish the rover exercise or return to campus."
	if cmd.op=="recover_seat":
		var e: Dictionary = flight.s.expedition
		if crew.size()!=1 or not Expedition.active(flight.s) or "2" not in e.walkers or e.phase=="commission" or not Expedition.stopped(e.rover):
			return "Park Trail before recovering an offline seat."
		e.walkers.erase("2")
		e.rover.away = int(e.rover.away)&1
		return ""
	if cmd.op in Expedition.PERSONAL:
		if flight.rate!=1: return "Return to 1× to work outside."
		var issue := flight.field.personal(flight.s,flight.events,player,cmd)
		if issue=="" and cmd.op in ["plan_site","release_tool"]: save_building()
		return issue
	if cmd.op in Expedition.ENGINEER+Expedition.PILOT:
		var drive: bool = cmd.op in Expedition.PILOT
		if not Expedition.seat_controls(flight.s.expedition,player,pilot,crew.size()==2,drive):
			if str(player) in flight.s.expedition.get("walkers",{}): return "Board Trail to operate the vehicle."
			return "The pilot drives Trail." if drive else "The engineer controls the field instruments."
		return flight.control(cmd)
	var systems: bool = Program.split_roles(flight.s,crew.size()) and cmd.op in Program.SYSTEMS
	if cmd.op=="call_cut" and not systems: return "The other seat can call the cutoff."
	if systems and player==pilot:
		return "Your flight engineer runs that control. Pass the pilot seat in the menu to switch jobs."
	if cmd.op == "save":
		flush_survey()
		var error := archive.save_flight(Archive.COAST, design, flight)
		if error.is_empty():
			saved_time = flight.s.time
		return error
	if cmd.op == "sample":
		if assignment in Program.SUBORBITAL and crew.size()==2 and player==pilot: return "The engineer logs the coast reading."
		return flight.sample()
	if cmd.op in Program.SLIDE:
		return flight.control(cmd)
	if cmd.op in ["gear","sample_rock"] and not flight.s.lander.is_empty():
		return flight.control(cmd)
	if cmd.op in Flight.Payload.ACTIONS:
		return flight.payload(cmd.op)
	if cmd.op == "beam":
		return flight.steer_beam(cmd.get("value"))
	if cmd.op in ["pin", "unpin"]:
		var error := survey.edit_pin(player, cmd.get("id"), cmd.op == "pin")
		if error.is_empty():
			if cmd.op == "pin" and flight.radar and Survey.available(flight.s):
				flight.mark("site")
			flush_survey()
		return error
	if cmd.op == "observe":
		return flight.observe(cmd.get("kind"))
	if cmd.op in ["eva","approach","meet"] or cmd.op in Flight.Spacewalk.PACK_COMMANDS or cmd.op in Flight.Maintenance.OPS or cmd.op in Flight.Yard.OPS:
		return flight.spacewalk(player,cmd,crew.size()==2,pilot)
	if cmd.op == "warp":
		return flight.vote(player, crew, cmd.get("rate"))
	if cmd.op == "hangar" and player == 1:
		flush_survey()
		refitting = cmd.get("refit")==true
		log_attempt()
		logging_attempt = false
		flight = null
		phase = "hangar"
		return ""
	if player != pilot and not systems:
		return "Only the pilot can fly the vessel."
	return flight.control(cmd)


func advance(delta: float) -> void:
	if flight:
		flight.advance(delta)
		if not lab_return.is_empty():
			save_building(true)
			return
		log_landing()
		write_delay -= delta
		if write_delay <= 0.0:
			flush_survey()
		if (record_status == "" and Objectives.completed(flight.events) == 4
				and flight.rate == 1 and flight.votes.is_empty() and flight.restriction() == ""):
			var error := archive.save_flight(Archive.RECORD, design, flight)
			record_status = "Oru record saved" if error.is_empty() else error
		if flight.s.recovery.phase == "splash" and not record_status.begins_with("Recovery"):
			award()
			var error := archive.save_flight(Archive.FINISH, design, flight)
			record_status = "Recovery saved" if error.is_empty() else "Recovery save failed"
		if logging_attempt and (flight.s.impacted or flight.s.recovery.phase=="splash"):
			log_attempt()


func restore(op: String) -> String:
	if op == "load_design":
		var loaded := Assembly.decode(archive.read(Archive.DESIGN))
		if loaded.is_empty():
			return "Missing, incompatible or damaged design."
		if assignment != "":
			var issue := Program.hardware_issue(loaded,research,pending_freight)
			if issue != "": return issue + " Try this design in Free flight."
			design = Workshop.refit(loaded, design)
		else:
			design = loaded
		saved_revision = 0 if mount_order() else design.revision
	else:
		var slot: String = {"resume": Archive.COAST, "record": Archive.RECORD, "finish": Archive.FINISH}[op]
		var loaded := archive.restore(slot)
		if loaded.is_empty():
			return "Missing, incompatible or damaged flight save."
		var lesson: String = loaded.flight.s.training.id
		var chart := free_moon if lesson=="" else program_moon
		var navigation: Dictionary = loaded.flight.s.get("oru",{})
		if not chart.places.is_empty() and navigation.get("seed",chart.seed)!=chart.seed:
			return "This flight belongs to another Oru survey."
		if lesson == "" and assignment != "":
			return "Choose Free flight on the mission map to open this sandbox flight."
		if op!="finish" and lesson in Outpost.JOBS and loaded.flight.s.expedition.base!=outpost.revision:
			return "That flight predates the latest outpost update. Prepare a new launch."
		if lesson != "" and not Program.available(lesson,records):
			return "Restore the matching flight program first."
		if lesson != "":
			if loaded.flight.s.guided and "guidance" not in research:
				return "Research Guidance before loading this assisted flight."
			var missing := Program.research_issue(lesson,research)
			if missing!="": return missing
			var issue := Program.hardware_issue(loaded.design,research)
			if issue != "": return issue
		if lesson != "" and assignment == "":
			free_design = design.duplicate(true)
		assignment = lesson
		pending_freight = {}
		scored = op == "finish"
		design = loaded.design
		flight = loaded.flight
		prepare_moon(true)
		guided = flight.s.guided
		logging_attempt = op!="finish" and assignment in Program.SUBORBITAL+["orbit"]
		connect_survey()
		proposal = ""
		phase = "flight"
		pilot = 1
		saved_revision = 0
		saved_time = flight.s.time if op == "resume" else -1.0
		record_status = "Oru record loaded" if Objectives.completed(flight.events) >= 4 else ""
		if op == "finish":
			record_status = "Recovery loaded"
	timing = {}
	locks.clear()
	return ""


func prepare_part(part: Dictionary) -> void:
	# Sandbox defaults use Heron and a long booster. Even a bare insert
	# from a guest must produce a part this program can actually own.
	if assignment=="": return
	Program.training_part(part,assignment)
	if part.kind in ["engine","radial"] and not Technology.allowed(part.get("motor","heron"),research):
		part.motor = "kestrel"
	if part.kind in ["tank","radial"]:
		var size := Technology.limits(research)
		part.length = minf(part.length,size.x)
		part.diameter = minf(part.diameter,size.y)


func edit(player: int, cmd: Dictionary) -> String:
	var solid: bool = cmd.op=="attach" and cmd.get("kind")=="radial" and cmd.get("motor")=="pipit"
	if assignment != "" and cmd.op in ["insert","attach"] and cmd.get("kind") is String and not Technology.allowed("pipit" if solid else cmd.kind,research):
		return "That part is locked. Check Technology or try it in Free flight."
	if cmd.op == "release":
		release(player)
		return ""
	if cmd.op in ["add_stage","swap_stages"]:
		if assignment!="" and not Technology.allowed("decoupler",research): return "Research Stage ring in Technology."
		if cmd.get("revision")!=design.revision: return "The stack changed. Review the engine first."
		if cmd.op=="swap_stages":
			if Assembly.check(design,false)!="": return "Finish both stages before swapping."
			var ring := -1
			for j in range(2,design.parts.size()):
				if blocked(j,player): return "Ask your crewmate to release the stages first."
				if design.parts[j].kind=="decoupler": ring = j
			if ring<0: return "Fit two inline stages first."
			var parts: Array = design.parts
			var proposed := parts.slice(0,2)+parts.slice(ring+1)+[parts[ring]]+parts.slice(2,ring)
			if mount_conflict(proposed,player): return "Ask your crewmate to release the equipment."
			design.parts = proposed
			Assembly.reconnect(design)
			return ""
		if Assembly.check(design,false)!="" or design.parts.size()+3>Assembly.MAX_PARTS:
			return "Finish one stage and leave three open part slots."
		if design.parts.any(func(p: Dictionary) -> bool: return p.kind=="decoupler"):
			return "Two inline stages are already fitted."
		var pair := Assembly.kit(design,"radial")
		if blocked(design.parts.size()-1,player) or (not pair.is_empty() and (locks.get(str(pair.id),player)!=player or blocked(Assembly.index_of(design,Assembly.anchor(design.parts,"radial")),player))):
			return "Ask your crewmate to release the lower stage."
		Assembly.insert(design,design.parts.size(),"decoupler")
		Assembly.insert(design,design.parts.size(),"tank")
		design.parts[-1].merge({"length":1.4,"diameter":1.2,"fill":45},true)
		Assembly.insert(design,design.parts.size(),"engine")
		design.parts[-1].motor = "kestrel"
		release(player)
		locks[str(design.parts[-1].id)] = player
		return ""
	if cmd.op == "attach":
		if not cmd.get("kind") in Assembly.KITS or cmd.get("revision") != design.revision:
			return "Choose equipment for the current design."
		if "motor" in cmd and not solid: return "Choose the engine after fitting liquid boosters."
		var anchor := Assembly.anchor(design.parts, cmd.kind)
		if anchor < 0:
			if cmd.kind=="lander": return "Fit the nose above the pod first."
			return "Fit the command pod first." if cmd.kind in ["shield","chute","cabin","port"] else "Fit a fuel tank first."
		if locks.get(str(anchor), player) != player:
			return "Ask your crewmate to release the mounting point."
		var added := Assembly.attach(design, cmd.kind)
		if added < 0:
			return "Already fitted. Select it to edit."
		prepare_part(Assembly.lookup(design,added))
		if cmd.kind == "lander": mount_order()
		if solid: Assembly.fit_motor(Assembly.lookup(design,added),"pipit")
		release(player)
		locks[str(added)] = player
		return ""
	if cmd.op == "insert":
		if not Assembly.whole(cmd.get("revision"), design.revision, design.revision):
			return "The stack changed. Pick a socket again."
		if not cmd.get("kind") in Assembly.KINDS or not Assembly.whole(cmd.get("slot"), 0, design.parts.size()):
			return "Choose a part and an open socket."
		if "motor" in cmd:
			if cmd.kind!="engine" or not Assembly.fits_motor(cmd.kind,cmd.motor):
				return "Choose an engine model."
			if assignment!="" and not Technology.allowed(cmd.motor,research):
				return "Research "+Technology.NODES[cmd.motor].name+" in Technology."
		if design.parts.size() >= Assembly.MAX_PARTS:
			return "This bay holds up to 12 parts."
		var slot := int(cmd.slot)
		if blocked(slot, player) or blocked(slot - 1, player):
			return "Ask your crewmate to release the adjacent part."
		var proposed: Array = design.parts.duplicate()
		proposed.insert(slot, {"id": design.next_id, "kind": cmd.kind})
		if mount_conflict(proposed, player):
			return "Ask your crewmate to release the equipment."
		release(player)
		var added := Assembly.insert(design, slot, cmd.kind)
		prepare_part(design.parts[slot])
		if "motor" in cmd: design.parts[slot].motor = cmd.motor
		locks[str(added)] = player
		return ""
	if not Assembly.whole(cmd.get("id"), 1, 2147483647):
		return "Select a part first."
	var id := int(cmd.id)
	var i := Assembly.index_of(design, id)
	var item := Assembly.lookup(design, id)
	if item.is_empty():
		return "That part has already been removed."
	if cmd.op == "reserve":
		if locks.get(str(id), player) != player:
			return "Your crewmate is editing that part."
		release(player)
		locks[str(id)] = player
		return ""
	if locks.get(str(id)) != player:
		return "Reserve that part before editing."
	match cmd.op:
		"upgrade":
			if cmd.get("revision")!=design.revision or not cmd.get("enabled") is bool:
				return "Review the selected part first."
			if item.kind not in Assembly.OPTIONS or Assembly.solid(item): return "No upgrade for this part."
			var name: String = Assembly.OPTIONS[item.kind]
			if cmd.enabled:
				if assignment!="" and not (name in research):
					return "Research "+Technology.NODES[name].name+" first."
				item.option = name
			else:
				item.erase("option")
			design.revision += 1
			return ""
		"copy_tank":
			if item.kind!="tank" or cmd.get("revision")!=design.revision: return "Select the current tank."
			if design.parts.size()>=Assembly.MAX_PARTS: return "This bay holds up to 12 parts."
			if blocked(i+1,player): return "Ask your crewmate to release the adjacent part."
			var copy: Dictionary = item.duplicate(true)
			copy.id = design.next_id
			var proposed: Array = design.parts.duplicate()
			proposed.insert(i+1,copy)
			if mount_conflict(proposed,player): return "Ask your crewmate to release the equipment."
			design.parts = proposed
			design.next_id += 1
			Assembly.reconnect(design)
			release(player)
			locks[str(copy.id)] = player
			return ""
		"profile":
			if item.kind!="nose" or not cmd.get("profile") is String or cmd.profile not in Assembly.NOSES:
				return "Choose a listed nose profile."
			item.profile = cmd.profile
			design.revision += 1
			return ""
		"motor":
			if not Assembly.fits_motor(item.kind,cmd.get("motor")):
				return "Select an engine model."
			var pair_locked: bool = item.kind=="radial" and cmd.motor!="pipit" and not Technology.allowed("radial",research)
			if assignment!="" and pair_locked: return "Research Liquid pair in Technology."
			if assignment!="" and not Technology.allowed(cmd.motor,research):
				return "Research "+Technology.NODES[cmd.motor].name+" in Technology."
			Assembly.fit_motor(item,cmd.motor)
			design.revision += 1
			return ""
		"fill":
			if item.kind not in ["tank","radial"] or Assembly.solid(item) or not Assembly.valid_fill(cmd.get("fill")):
				return "Load 5 to 100 percent in steps of five."
			item.fill = int(cmd.fill)
			design.revision += 1
			return ""
		"rover_part":
			if cmd.get("revision")!=design.revision: return "Trail changed. Check the latest design."
			if assignment!="" and not Technology.allowed("trail",research): return "Research Trail rover in Technology."
			var problem := Assembly.TrailKit.fit(item,cmd.get("slot"),cmd.get("part"))
			if problem!="": return problem
			design.revision += 1
			return ""
		"load_lander":
			if item.kind!="lander" or cmd.get("payload") not in Assembly.FREIGHT:
				return "Choose one pallet for the Oru lander."
			if cmd.payload=="scout" and assignment!="" and not Technology.allowed("trail",research):
				return "Research Trail rover in Technology."
			if cmd.payload!="scout":
				stow_rover(item)
				item.erase("rover_kit")
			elif item.payload!="scout":
				var draft: Dictionary = rover_drafts.get(assignment=="",{})
				if draft.get("id")==item.id: item.rover_kit = draft.parts.duplicate()
				elif assignment!="": item.rover_kit = {}
			item.erase("manifest")
			item.payload = cmd.payload
			design.revision += 1
			return ""
		"load_bay":
			if item.kind != "bay" or cmd.get("payload") not in Assembly.PAYLOADS:
				return "Choose a listed cargo for the bay."
			item.payload = cmd.payload
			design.revision += 1
			return ""
		"finish_part":
			if item.kind not in Assembly.PAINTABLE or cmd.get("finish") not in Assembly.FINISHES:
				return "Choose one of the listed finishes."
			item.finish = cmd.finish
			design.revision += 1
			return ""
		"resize":
			if item.kind not in ["tank", "radial"] or not Assembly.dimensions_ok(cmd.get("length"), cmd.get("diameter")):
				return "Tank dimensions outside the permitted range."
			if Assembly.solid(item) and cmd.diameter!=Assembly.MIN_DIAMETER: return "Solid boosters use a fixed bore."
			if assignment != "":
				var cap := Technology.limits(research)
				if not Technology.fits(cmd.length,cmd.diameter,cap):
					return "Program limit is %.1f m long and %.1f m wide." % [cap.x,cap.y]
			item.length = roundf(cmd.length * 10.0) / 10.0
			item.diameter = roundf(cmd.diameter * 10.0) / 10.0
			design.revision += 1
			return ""
		"delete":
			if i < 0:
				if locks.get(str(Assembly.anchor(design.parts, item.kind)), player) != player:
					return "Ask your crewmate to release the mounting point."
				release(player)
				if item.kind=="lander":
					pending_freight = planned_shipment()
					design.erase("lander")
				else:
					design.kits.erase(item)
				Assembly.reconnect(design)
				return ""
			if blocked(i - 1, player) or blocked(i + 1, player):
				return "Ask your crewmate to release the adjacent part."
			var proposed: Array = design.parts.duplicate()
			proposed.remove_at(i)
			if mount_conflict(proposed, player):
				return "Detach the mounted equipment or release its reservation first."
			release(player)
			design.parts.remove_at(i)
			Assembly.reconnect(design)
			return ""
	return "Unknown edit."


func mount_conflict(proposed: Array, player: int) -> bool:
	for item: Dictionary in Assembly.fittings(design):
		var next := Assembly.anchor(proposed, item.kind)
		var old := Assembly.anchor(design.parts, item.kind)
		if next < 0 or (old != next and (locks.get(str(item.id), player) != player
				or locks.get(str(old), player) != player or locks.get(str(next), player) != player)):
			return true
	return false


func blocked(i: int, player: int) -> bool:
	if i < 0 or i >= design.parts.size():
		return false
	return locks.get(str(design.parts[i].id), player) != player
