# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A host is also seat 1. Seat 2 only consumes snapshots and sends intentions.
const Assembly := preload("res://game/model/assembly.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
const Session := preload("res://game/model/session.gd")
const Survey := preload("res://game/model/survey.gd")
const Channel := preload("res://game/net/channel.gd")
const PROTOCOL := 12
const PORT := 42821

var server: TCPServer
var channel: Channel
var authority: Session
var seat := 0
var state := {}
var notice := ""
var notice_at := 0
var address := ""
var agreed := false
var dirty := false
var snapshot_age := 0.0
var show_program := false
var show_technology := false
var show_campus := false


func inform(message: String) -> void:
	notice = message
	notice_at = Time.get_ticks_msec()


func host(port: int = PORT, bind_ip: String = "*", directory: String = "user://",
		lunar: bool = false, program: bool = false) -> bool:
	stop()
	server = TCPServer.new()
	if server.listen(port, bind_ip) != OK:
		server = null
		inform("Can't host on port %d. Is another host running?" % port)
		return false
	seat = 1
	authority = Session.new(directory, lunar, program)
	if lunar and authority.damaged_program:
		stop("Cannot read Lunar start. Your saved files are unchanged.")
		return false
	show_program = lunar
	state = authority.snapshot()
	if bind_ip != "*":
		address = bind_ip
		inform("Hosting on %s, TCP %d." % [address, server.get_local_port()])
		return true
	address = "127.0.0.1"
	for ip: String in IP.get_local_addresses():
		if ip.count(".") == 3 and not ":" in ip and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			address = ip
			break
	inform("Hosting on TCP %d. Share your LAN address." % server.get_local_port())
	return true


func join(ip: String, port: int = PORT, protocol: int = PROTOCOL) -> void:
	stop()
	address = ip.strip_edges()
	var peer := StreamPeerTCP.new()
	if not address.is_valid_ip_address() or peer.connect_to_host(address, port) != OK:
		inform("Enter the host's LAN IP address.")
		return
	seat = 2
	channel = Channel.new(peer)
	channel.send({"type": "hello", "protocol": protocol})
	inform("Connecting to " + address + "…")


func stop(message: String = "") -> void:
	show_program = false
	show_technology = false
	show_campus = false
	if authority:
		authority.flush_survey()
	if channel:
		channel.close()
	if server:
		server.stop()
	channel = null
	server = null
	authority = null
	state = {}
	seat = 0
	agreed = false
	dirty = false
	inform(message)


func send(cmd: Dictionary) -> void:
	if seat == 1:
		apply(1, cmd)
		sync()
	elif agreed:
		channel.send({"type": "command", "body": cmd})


func apply(player: int, cmd: Dictionary) -> void:
	var reason := authority.command(player, cmd)
	if reason != "":
		if player == 1:
			inform(reason)
		else:
			channel.send({"type": "notice", "text": reason})
	else:
		dirty = true
		if cmd.op in ["save_design", "save", "load_design", "resume", "record", "finish", "sample"]:
			var note := "Saved on the host." if cmd.op in ["save_design", "save"] else "Host restored the shared save."
			if cmd.op == "sample":
				note = "Science readings updated."
			inform(note)
			if agreed:
				channel.send({"type": "notice", "text": note})
		elif player == 1:
			inform("")


func sync() -> void:
	state = authority.snapshot()
	snapshot_age = 0.0
	# Finish the current TCP frame before writing another full snapshot.
	# The local seat still sees every edit. A slow guest gets the newest
	# state on the first writable poll, even after returning to the hangar.
	if agreed and not channel.pending.is_empty():
		dirty = true
		return
	if agreed:
		channel.send({"type": "state", "body": state})
	dirty = false


func tick(delta: float) -> void:
	if seat == 0:
		return
	if server and server.is_connection_available():
		var guest := Channel.new(server.take_connection())
		if channel:
			guest.poll()
			guest.send({"type": "reject", "text": "Both seats are occupied."})
			guest.close()
		else:
			channel = guest
	if channel:
		# Network time keeps running while the mission clock is paused
		# or a minimized window steps physics less often.
		if agreed and channel.pending.is_empty() and Time.get_ticks_msec() - channel.last_tx >= 1000:
			channel.send({"type": "ping"})
		channel.poll()
		for message: Dictionary in channel.messages:
			receive(message)
			if not channel:
				return
			if channel.error != "":
				break
		channel.messages.clear()
		if channel.error != "":
			if seat == 2:
				stop(channel.error)
				return
			channel.close()
			channel = null
			if agreed:
				authority.leave()
				dirty = true
				inform("Crewmate disconnected. The host has control.")
			agreed = false
	if authority:
		authority.advance(delta)
		snapshot_age += delta
		# A short warp can reach a guard in less than one snapshot interval.
		if authority.flight and state.get("rate") != authority.flight.rate:
			dirty = true
		if dirty or (authority.flight and snapshot_age >= 1.0 / 20.0):
			sync()


func receive(message: Dictionary) -> void:
	var kind: Variant = message.get("type")
	if seat == 1:
		if not agreed:
			if kind != "hello" or message.get("protocol") != PROTOCOL:
				channel.send({"type": "reject", "text": "Protocol mismatch. Host needs v%d. Install the same build." % PROTOCOL})
				channel.error = "Protocol mismatch."
				return
			agreed = true
			authority.join()
			channel.send({"type": "welcome", "protocol": PROTOCOL})
			dirty = true
			inform("Your crewmate is aboard.")
		elif kind == "command" and message.get("body") is Dictionary:
			apply(2, message.body)
	elif kind == "reject" or kind == "notice":
		var reason := str(message.get("text", "Could not connect.")).left(120)
		if kind == "reject":
			stop(reason)
		else:
			inform(reason)
	elif kind == "welcome":
		if message.get("protocol") != PROTOCOL:
			stop("Incompatible protocol. Install the same build.")
			return
		agreed = true
		inform("Connected. Your controls are teal.")
	elif agreed and kind == "state" and message.get("body") is Dictionary:
		var decoded := Assembly.decode(message.body.get("design"))
		var body: Dictionary = message.body
		body.design = decoded
		if decoded.is_empty() or not valid_snapshot(body):
			stop("Incompatible snapshot. Install the same build.")
			return
		if state.is_empty() and body.phase=="hangar" and body.assignment!="" and body.get("lunar_start",false):
			show_program = true
		if state.get("phase")=="flight" and body.phase=="hangar" and body.assignment!="" and not body.get("refitting",false) and Session.Program.passed(state.vessel,state.events):
			show_program = true
		# Godot decodes JSON numbers as float. Array membership tests, hashes
		# and part lookups require integer identifiers on both sides.
		if body.phase=="hangar":
			body.shelf = Session.Workshop.decode(body.shelf)
			if not body.get("pending_freight", {}).is_empty():
				body.pending_freight.back = int(body.pending_freight.back)
		else:
			body.stages = Assembly.stages(decoded)
		Session.Outpost.normalize(body.outpost)
		body.crew = [int(body.crew[0]), int(body.crew[1])]
		body.pilot = int(body.pilot)
		for key: String in body.locks:
			body.locks[key] = int(body.locks[key])
		if body.phase == "flight":
			Session.Flight.Payload.normalize(body.vessel.ops)
			Session.Expedition.normalize(body.vessel.expedition)
			body.vessel.stage = int(body.vessel.stage)
			body.vessel.training.trial = int(body.vessel.training.trial)
			body.vessel.ops.pace = int(body.vessel.ops.pace)
			body.vessel.beam = int(body.vessel.beam)
			for key: String in Session.Flight.Maintenance.INTEGER_FIELDS:
				body.vessel.work[key] = int(body.vessel.work[key])
			for pin: Dictionary in body.survey.pins:
				pin.id = int(pin.id)
				pin.seat = int(pin.seat)
			body.rate = int(body.rate)
		state = body


static func valid_snapshot(body: Dictionary) -> bool:
	if not Session.Moon.valid(body.get("moon"),true) or not body.get("moon_warning") is String: return false
	if not body.get("practices") is Array: return false
	for task: Variant in body.get("practices",[]):
		if not task is String or task not in Session.Program.PRACTICE_MISSIONS: return false
	if not body.get("lunar_start",false) is bool: return false
	if not body.get("has_building") is bool or not body.get("building_error") is String: return false
	if not body.get("design") is Dictionary or not body.design.get("kits") is Array:
		return false
	if not body.get("assignment") is String or not Session.Program.valid_records(body.get("records")) or not body.get("program_error") is String:
		return false
	if not Session.Outpost.valid(body.get("outpost"),body.records): return false
	if not Session.Technology.valid(body.get("research"),body.records) or not body.get("proposal") is String: return false
	if body.proposal!="" and Session.Technology.issue(body.proposal,body.records,body.research)!="": return false
	if body.assignment!="" and not Session.Program.ready(body.assignment,body.records,body.research):
		return false
	if body.assignment!="" and body.get("guided")==true and "guidance" not in body.research:
		return false
	if not body.get("crew") is Array or body.crew.size() != 2 or body.crew[0] != 1 or body.crew[1] != 2:
		return false
	if not Assembly.whole(body.get("pilot"), 1, 2) or not body.get("locks") is Dictionary:
		return false
	if not body.get("timing") is Dictionary: return false
	if not body.timing.is_empty() and (body.timing.get("revision")!=body.design.get("revision") or not Session.TestRange.valid_mark(body.timing.get("seconds"),body.timing.get("turn"))):
		return false
	if body.get("phase") == "hangar":
		var plan: Variant = body.get("pending_freight", {})
		if not plan is Dictionary: return false
		if not plan.is_empty() and (body.assignment not in Assembly.Cargo.DISPATCH or "lander" in body.design or not Assembly.Cargo.valid(plan)):
			return false
		return body.get("guided") is bool and body.get("shelf_error") is String and not Session.Workshop.decode(body.get("shelf")).is_empty()
	if body.get("phase") != "flight" or not body.get("vessel") is Dictionary:
		return false
	if not Assembly.number(body.get("coast_peak"),0,1e9): return false
	if not Session.Program.valid_training(body.vessel.get("training")) or body.vessel.training.id != body.assignment:
		return false
	if not Assembly.number(body.vessel.get("time"),0,1e12) or not Session.Flight.Payload.valid(body.vessel.get("ops"),body.vessel.time,body.design):
		return false
	if not Session.Flight.Maintenance.valid_job(body.vessel) or not Assembly.number(body.get("greeting"),-1,body.vessel.time):
		return false
	if body.vessel.get("body") not in [Session.Flight.Orbit.HOME,Session.Flight.Orbit.MOON] or not Session.Flight.Lander.valid(body.vessel.get("lander"),body.vessel):
		return false
	if body.vessel.get("oru",{}).get("seed",body.moon.seed)!=body.moon.seed: return false
	if not Session.Expedition.valid(body.vessel,true): return false
	if not body.get("radar") is bool or not body.get("survey_error") is String or Survey.decode(body.get("survey")).is_empty():
		return false
	if not Assembly.whole(body.vessel.get("beam"), -1, 1):
		return false
	if not Assembly.whole(body.vessel.get("course"), -60, 90) or int(body.vessel.course) not in Session.Flight.Vehicle.COURSES:
		return false
	if body.vessel.get("mode") == "spool" and not Assembly.number(body.vessel.get("release_at"), 0.0, 1e12):
		return false
	if not body.get("stages") is Array or not body.get("events") is Array or not body.vessel.get("plan") is Dictionary:
		return false
	var design := Assembly.decode(body.design)
	if design.is_empty() or not body.vessel.get("fuel") is Array: return false
	var order := Assembly.stages(design)
	if "detached" in body and not Session.Flight.StageDrift.valid(body.detached,order,design,body.vessel): return false
	if "profile" in body and not Session.Flight.TestRange.valid_profile(body.profile,body.vessel): return false
	if body.stages.size()!=order.size() or body.vessel.fuel.size()!=order.size(): return false
	for i in range(order.size()):
		if not body.stages[i] is Dictionary or body.stages[i].get("motor")!=order[i].get("motor"): return false
		if not Assembly.number(body.vessel.fuel[i],0.0,order[i].fuel+0.001): return false
	if body.vessel.plan.get("kind") in ["rendezvous","match"] and (body.vessel.ops.target=="" or body.vessel.plan.get("target")!=body.vessel.ops.target):
		return false
	if body.events.is_empty() and body.vessel.get("mode") != "pad":
		return false
	if not body.vessel.get("rcs") is Dictionary or not body.vessel.get("recovery") is Dictionary:
		return false
	if not body.get("watch") is Dictionary:
		return false
	if not body.watch.is_empty():
		if body.watch.get("kind") not in Skywatch.TARGETS or not Assembly.number(body.watch.get("time"), 0, 1.0e12):
			return false
		if body.watch.kind in ["storm", "lightning"] and not Assembly.whole(body.watch.get("sector"), 0, Skywatch.SITES - 1):
			return false
	if not Assembly.whole(body.vessel.get("stage"), 0, body.stages.size() - 1):
		return false
	var yard := Session.Flight.Yard.docked(body.vessel.ops)
	if not body.get("suits") is Dictionary:
		return false
	for who: String in body.suits:
		var suit: Variant = body.suits[who]
		if who not in ["1", "2"] or not suit is Dictionary or not Assembly.number(suit.get("distance"), 0.0, 140.0):
			return false
		if not suit.get("near") is bool or not suit.get("ready") is bool or not suit.get("meeting") is bool:
			return false
		if not Assembly.number(suit.get("range"),0,140): return false
		if yard:
			if suit.get("station") not in ["rig","bolt","beam","beam_bolt","install","inspect"]: return false
		else:
			var expected := "meet" if suit.meeting else Session.Flight.Maintenance.station(body.vessel.work,int(who),true)
			if suit.get("station")!=expected or (suit.meeting and body.vessel.panel!="fixed"): return false
		if suit.get("mode") not in ["hold","panel","board","drift","brake","rescue"] or not suit.get("auto") is bool:
			return false
		if not suit.get("aft") is bool: return false
		for field: String in ["qx","qy","qz","qw","jet_x","jet_y","jet_z","wx","wy","wz"]:
			if not Assembly.number(suit.get(field),-1.6,1.6): return false
		if absf(Quaternion(suit.qx,suit.qy,suit.qz,suit.qw).length_squared()-1)>0.0002: return false
		for key: String in ["x","y","z","vx","vy","vz","ax","ay","az","tx","ty","tz","gx","gy","gz"]:
			if not Assembly.number(suit.get(key), -100.0, 100.0):
				return false
	if yard and not Session.Flight.Yard.valid_crew(body.vessel,body.suits): return false
	if body.vessel.work.fitted and not body.suits.get(str(3-int(body.vessel.work.operator)),{}).get("ready",false): return false
	return body.get("votes") is Dictionary and Assembly.whole(body.get("rate"), 1, 200)
