# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Two independent OS processes using the real TCP protocol. Only the ephemeral
## port is passed via a file. Every action is driven by an observed snapshot.
const Link := preload("res://game/net/link.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Tools := preload("res://tests/tools.gd")
const Work := preload("res://game/model/maintenance.gd")

var link := Link.new()
var host := false
var directory: String
var port: int
var step := 0
var finished := false
var error := ""
var last_time := 0.0
var start_ms := 0
var role := ""
var job := 0
var last_pulse := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Use scripts/smoke")
		quit(1)
		return
	role = args[0]
	host = role == "host"
	directory = args[1]
	run.call_deferred()


func next(description: String) -> void:
	print(role, " ", step, "  ", description)
	step += 1


func act(op: String, data: Dictionary = {}) -> void:
	var command := {"op": op}
	command.merge(data)
	link.send(command)


func warp(rate: int) -> void:
	act("warp", {"rate": rate})


func run() -> void:
	start_ms = Time.get_ticks_msec()
	var path := directory.path_join("port")
	if host:
		if not link.host(0, "127.0.0.1", directory):
			printerr(link.notice)
			quit(1)
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(str(link.server.get_local_port()))
		file.close()
	else:
		while port == 0 and Time.get_ticks_msec() - start_ms < 6000:
			if FileAccess.file_exists(path):
				port = int(FileAccess.get_file_as_string(path))
			OS.delay_msec(10)
		link.join("127.0.0.1", port)
	while not finished and error == "":
		link.tick(1.0 / 60.0)
		if Time.get_ticks_msec() - start_ms > 75000:
			error = "Timed out"
		elif link.seat == 0:
			error = "Link lost"
		elif not link.state.is_empty():
			if host:
				drive_host(link.state)
			else:
				drive_guest(link.state)
		OS.delay_usec(450)
	if error != "":
		printerr(role, " failed at ", step, ": ", error, " ", link.notice)
		if "vessel" in link.state:
			printerr("Last flight ", link.state.vessel, " votes ", link.state.votes)
	else:
		print(role, " PASS")
	link.stop()
	quit(1 if error != "" else 0)


func drive_host(t: Dictionary) -> void:
	match step:
		0:
			if t.crew.size() == 2:
				act("reserve", {"id": 6})
				act("resize", {"id": 6, "length": 4.0, "diameter": 2.0})
				next("edited booster")
		1:
			if t.design.revision == 3 and t.locks.get("3") == 2:
				if t.design.parts[2].length != 2.7:
					error = "Remote edit not visible"
					return
				act("save_design")
				act("pass")
				next("saved both edits and handed pilot to guest")
		2:
			if t.phase == "flight" and t.vessel.time > 1:
				act("cut")
				if not "pilot" in link.notice or t.vessel.fuel[0] >= t.stages[0].fuel:
					error = "Pilot boundary or fuel consumption"
				next("non-pilot rejected during synchronized ascent")
		3:
			if "2" in t.suits:
				act("eva")
				act("approach")
				next("joined crewmate outside")
		4:
			if t.suits["1"].ready:
				if t.suits["1"].station!="site" or t.suits["2"].station!="desk":
					error = "Incorrect roles after passing flight controls"
				act("inspect")
				next("technician located the loose joint")
		5:
			var w: Dictionary = t.vessel.work
			if job==0 and w.reserve:
				act("fit_tool")
				job = 1
			elif job==1 and w.braced and w.fitted:
				if w.fastened:
					act("remove_tool")
					job = 2
					print("host removed the socket crank")
				elif Work.error(w).length()<=Work.MAX_LOAD and t.vessel.time-last_pulse>0.095:
					link.send(Tools.advance_crank(w))
					last_pulse = t.vessel.time
			if t.vessel.panel == "fixed":
				if not t.events.any(func(ev: Dictionary) -> bool: return ev.id=="repair" and ev.get("paired",false)) or not t.vessel.science.has(Orbit.HOME):
					error = "Expected joint repair"
				if t.greeting>=0: error = "Unexpected automatic reunion"
				act("board")
				next("boarded after repair")
		6:
			if t.votes.get("2") == 10:
				warp(10)
				if link.state.rate != 10:
					error = "Missing agreement"
				next("agreed 10x")
		7:
			if t.rate == 1 and t.votes.get("2") == 50:
				warp(50)
				next("observed emergency slowdown and agreed 50x")
		8:
			if t.crew.size() == 1:
				if t.pilot != 1 or t.rate != 1 or not t.votes.is_empty():
					error = "Disconnect did not reset clock and pilot"
				next("disconnected guest returned pilot to host")
		9:
			if t.crew.size() == 2 and t.saved_time > 0:
				act("plan")
				act("arm")
				next("rejoined and armed transfer")
		10:
			if t.votes.get("2") == 200:
				warp(200)
				next("agreed warp to transfer")
		11:
			if t.votes.get("2") == 200:
				warp(200)
				next("agreed coast to moon")
		12:
			if t.vessel.body == Orbit.MOON:
				if t.rate != 1:
					error = "Entered moon frame while accelerated"
				act("pass")
				next("gave guest lunar capture")
		13:
			if not t.vessel.plan.is_empty() and t.vessel.plan.armed and t.restriction == "":
				warp(200)
				next("requested capture warp")
		14:
			if Objectives.completed(t.events) == 4 and t.pilot == 1:
				if not t.has_record or not Orbit.stable(t.vessel):
					error = "Final orbit or host record missing"
				act("plan")
				act("arm")
				next("host recorded lunar orbit and armed the return")
		15:
			if t.votes.get("2") == 200:
				warp(200)
				next("agreed departure from Oru")
		16:
			if t.votes.get("2") == 200:
				warp(200)
				next("coasting to Ardin")
		17:
			if t.vessel.body == Orbit.HOME and t.restriction == "":
				act("release_pod")
				next("jettisoned service stage")
		18:
			if t.votes.get("2") == 200:
				warp(200)
				next("agreed on coast to the atmosphere")
		19:
			if t.vessel.recovery.phase == "splash" and t.pilot == 1 and t.has_finish:
				act("pass")
				next("confirmed recovered capsule and science record")
		20:
			if t.pilot == 1:
				if Objectives.completed(t.events) != 6 or t.vessel.science.size() != 2 or not t.has_record:
					error = "Missing homecoming events, science or Oru checkpoint"
				finished = true


func drive_guest(t: Dictionary) -> void:
	match step:
		0:
			act("reserve", {"id": 3})
			act("resize", {"id": 3, "length": 2.7, "diameter": 1.6})
			next("edited upper tank")
		1:
			if t.pilot == 2 and t.saved_revision == 3:
				if t.design.parts[5].length != 4.0:
					error = "Host edit not visible"
				act("launch", {"guided": true, "revision": 3})
				next("launched shared design")
		2:
			if t.phase == "flight" and t.vessel.mode == "pad":
				if t.vessel.time != 0.0 or t.vessel.throttle != 0.0:
					error = "Engines active on the pad"
				act("ignite")
				next("held on pad until ignition")
		3:
			if t.phase == "flight" and Objectives.completed(t.events) == 2:
				if t.stages[t.vessel.stage].kind != "core":
					error = "Expected side boosters to have separated"
				act("stage")
				next("separated core in orbit")
		4:
			if t.vessel.stage == 2 and t.eva_reason == "":
				act("eva")
				act("approach")
				next("left pod for spacewalk")
		5:
			var w: Dictionary = t.vessel.work
			if job==0 and t.suits.get("2",{}).get("ready",false):
				act("reserve_power")
				job = 1
			elif job==1 and Work.aligned(w) and w.surveyed and w.reserve:
				act("brace")
				job = 2
			elif job>0 and Work.moving(w) and t.vessel.time-last_pulse>0.09:
				link.send(Tools.pulse(w))
				last_pulse = t.vessel.time
			elif job==2 and w.packed:
				act("restore_power")
				act("board")
				next("operator followed the spring, tested and boarded")
		6:
			if t.suits.is_empty() and t.vessel.panel == "fixed":
				warp(10)
				next("requested 10x")
		7:
			if t.rate == 10:
				warp(1)
				next("stopped warp immediately")
		8:
			if t.rate == 1 and t.votes.is_empty():
				warp(50)
				next("requested 50x")
		9:
			if t.rate == 50:
				last_time = t.vessel.time
				link.stop()
				OS.delay_msec(135)
				link.join("127.0.0.1", port)
				next("reconnecting during coast")
		10:
			if t.rate != 1 or t.pilot != 1 or t.vessel.stage != 2 or t.vessel.panel != "fixed" or t.vessel.time <= last_time or t.design.revision != 3 or Objectives.completed(t.events) != 2:
				error = "Incomplete authoritative refresh"
				return
			act("save")
			next("received complete refresh and saved coast")
		11:
			if not t.vessel.plan.is_empty() and t.vessel.plan.armed and t.restriction == "":
				warp(200)
				next("requested warp to transfer")
		12:
			if t.events.back().id == "transfer_burn" and t.restriction == "":
				warp(200)
				next("requested coast to Oru")
		13:
			if t.pilot == 2 and t.vessel.body == Orbit.MOON:
				act("plan")
				act("arm")
				next("armed capture")
		14:
			if t.votes.get("1") == 200:
				warp(200)
				next("agreed warp to capture")
		15:
			if Objectives.completed(t.events) == 4:
				if not t.has_record or not Orbit.stable(t.vessel) or t.events.back().revision != 3:
					error = "Guest did not see completion"
				print("Oru Pe ", Orbit.metrics(t.vessel).pe, " m, Ap ", Orbit.metrics(t.vessel).ap, " m")
				act("pass")
				next("guest confirmed Oru orbit")
		16:
			if t.vessel.plan.get("kind") == "return" and t.vessel.plan.armed and t.restriction == "":
				if t.vessel.science.size() != 2:
					error = "Missing second science reading"
				warp(200)
				next("requested return warp")
		17:
			if t.events.back().id == "return_burn" and t.restriction == "":
				warp(200)
				next("requested coast to sphere crossing")
		18:
			if t.vessel.recovery.phase == "capsule" and t.restriction == "":
				warp(200)
				next("requested coast to reentry")
		19:
			if t.vessel.recovery.phase == "drogue":
				if t.rate != 1 or t.vessel.recovery.ablator >= 36:
					error = "Unsafe entry"
				next("witnessed ablation and drogue")
		20:
			if t.vessel.recovery.phase == "mains":
				next("witnessed main chutes")
		21:
			if t.pilot == 2 and t.vessel.recovery.phase == "splash":
				if Objectives.completed(t.events) != 6 or t.vessel.recovery.speed > 12.0 or not t.has_finish:
					error = "Shared recovery missing"
				print("Splashdown at ", t.vessel.recovery.speed, " m/s")
				act("pass")
				next("guest confirms all six objectives")
				OS.delay_msec(75)
				finished = true
