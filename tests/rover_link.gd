# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Both roles use the public TCP transport and only their local snapshots.
## Host physics steps are accelerated independently of socket delivery.
const Link := preload("res://game/net/link.gd")
const Driver := preload("res://tests/driver.gd")
const Expedition := Driver.Expedition
const Rover := Driver.Rover
const Ground := Driver.Ground
var host := Link.new()
var guest := Link.new()
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message," / ",guest.notice)


func exchange(steps: int=5, step: float=0.01) -> void:
	for i in range(steps):
		guest.tick(0)
		host.tick(step)
		guest.tick(0)
		OS.delay_msec(1)


func board() -> bool:
	guest.join("127.0.0.1",host.server.get_local_port())
	for i in range(40):
		exchange(2)
		if guest.agreed and guest.state.has("phase"): break
	check(host.agreed and guest.agreed and guest.state.has("phase"),"Crew handshake")
	return failures==0


func field(link: Link) -> Dictionary:
	return link.state.vessel.expedition


func drive(link: Link, goal: Vector2) -> void:
	for i in range(380):
		var r: Dictionary = field(link).rover
		link.send(Driver.steer(r,goal,4.0))
		exchange(2,0.05)
		if not guest.agreed:
			check(false,"Guest lost in transit")
			return
		if Rover.position(r).distance_to(goal)<1.55 and Expedition.stopped(r): break
	exchange(10,0.06)
	for desk: Link in [host,guest]:
		var r: Dictionary = field(desk).rover
		check(Rover.position(r).distance_to(goal)<1.95 and Expedition.stopped(r),"Park at "+str(goal))
		check(r.brake and r.gas==0 and r.drive_ttl==0,"Stale drive input expires")


func survey(link: Link, site: int) -> void:
	for i in range(65):
		var r: Dictionary = field(link).rover
		if absf(Expedition.error_angle(r,site))<0.042: break
		link.send(Driver.aim(r,site))
		exchange(2,0.05)
	link.send({"op":"pan","value":0.0})
	link.send({"op":"field_work"})
	exchange(14,0.065)
	check(field(guest).work>0.0 and field(host).working==site,"Both desks see the scan")
	exchange(30,0.065)
	check(site in field(guest).samples and site in field(host).samples,"Received site "+str(site))


func traverse() -> void:
	if not board(): return
	var original: Dictionary = guest.state.design.duplicate(true)
	host.send({"op":"rover_lab"})
	exchange()
	check(guest.state.phase=="flight" and Expedition.practice(guest.state.vessel),"Enter the lab together")
	if failures: return
	guest.send({"op":"drive_rover","gas":1,"turn":1,"brake":false})
	exchange()
	check("pilot" in guest.notice and field(host).rover.odometer==0,"Only the pilot drives")
	host.send({"op":"waypoint","index":1})
	check("engineer" in host.notice and field(host).waypoint==-1,"Only the engineer picks a waypoint")
	guest.send({"op":"waypoint","index":0})
	exchange()
	check(field(host).waypoint==0 and field(guest).waypoint is int,"Engineer routes to Sunrise Shelf")
	drive(host,Ground.site_at(0))
	if failures: return
	guest.send({"op":"field_work"})
	exchange(6,0.09)
	check(field(host).work>0.0,"Survey underway")
	guest.stop()
	exchange()
	check(not host.agreed and field(host).work==0 and field(host).rover.brake,"Disconnect cancels live work")
	if not board(): return
	survey(guest,0)
	host.send({"op":"pass"})
	exchange()
	check(guest.state.pilot==2 and field(guest).samples==[0],"Guest takes the wheel")
	guest.send(Driver.steer(field(guest).rover,Ground.site_at(2)))
	exchange(2,0.06)
	check(field(host).rover.speed>0.01,"Remote throttle engaged")
	guest.stop()
	exchange()
	check(not host.agreed and host.state.pilot==1 and field(host).rover.brake,"Driver loss stops Trail and returns control")
	if not board(): return
	check(field(guest).samples==[0] and field(guest).samples.front() is int,"Survey survives a fresh client")
	host.send({"op":"pass"})
	exchange()
	drive(guest,Ground.site_at(2))
	if failures: return
	survey(host,2)
	host.send({"op":"claim_site"})
	exchange()
	check(field(guest).chosen==2 and field(guest).phase=="return","Both desks see the beacon")
	drive(guest,Ground.HOME)
	if failures: return
	guest.send({"op":"park_rover"})
	exchange()
	check(field(guest).phase=="done" and field(host).phase=="done","Rover secured")
	host.send({"op":"restart_lab","exercise":"habitat"})
	exchange()
	check(field(guest).site==2 and field(guest).rover.cargo=="habitat","Marked site and pressure module shared")
	if failures: return
	drive(guest,Ground.site_at(2))
	if failures: return
	for i in range(55):
		var r: Dictionary = field(host).rover
		if absf(Expedition.error_angle(r,2))<0.042: break
		host.send(Driver.aim(r,2))
		exchange(2,0.05)
	host.send({"op":"pan","value":0.0})
	host.send({"op":"field_work"})
	exchange(28,0.1)
	check(field(guest).phase=="build","The pallet opens into a kit")
	check(Driver.Hiker.assemble(host.authority),"Assemble the habitat before testing it")
	host.sync()
	exchange(12)
	check(field(guest).phase=="commission" and field(host).phase=="commission","Shared equipment panel")
	if failures: return
	for i in range(75):
		if field(guest).phase=="return" and field(host).phase=="return": break
		if field(guest).phase=="commission": guest.send(Driver.adjust(field(guest),0))
		if field(host).phase=="commission": host.send(Driver.adjust(field(host),1))
		exchange(2,0.05)
		if not guest.agreed: break
	check(guest.agreed and field(guest).phase=="return" and field(host).phase=="return","Both consoles complete the pressure test over TCP")
	if failures: return
	host.send({"op":"hangar"})
	exchange()
	check(guest.state.phase=="hangar" and guest.state.design==original,"Return both seats to the original build")
	check(guest.state.records.is_empty() and guest.state.outpost==Link.Session.Outpost.initial(),"No career credit for training")


func slow_guest() -> void:
	# Reproduce the sender's pending write during a slow first terrain
	# frame. Keep the stream live and hold back writes until the next poll.
	if host.state.pilot==2:
		guest.send({"op":"pass"})
		exchange()
	host.send({"op":"rover_lab"})
	exchange()
	if not guest.agreed:
		check(false,"Enter lab before slow frame")
		return
	var wire := host.channel
	wire.connected = false
	for tick in range(60):
		host.send({"op":"drive_rover","gas":1,"turn":0,"brake":false})
		host.authority.advance(0.05)
	host.send({"op":"drive_rover","gas":0,"turn":0,"brake":true})
	var metres: float = field(host).rover.odometer
	print("Blocked writes for 3 s · drove %.2f m · %d bytes queued" % [metres,wire.pending.size()])
	check(metres>4 and field(guest).rover.odometer==0,"Local driver keeps moving while guest is loading")
	check(wire.error=="" and wire.pending.size()>0 and wire.pending.size()<=Link.Channel.LIMIT,
		"Keep only the in-flight write during a stall · %d bytes · %s" % [wire.pending.size(),wire.error])
	if wire.error!="": return
	# No further simulation step is needed to receive the latest brake.
	exchange(12,0)
	check(guest.agreed and field(guest).rover.brake and is_equal_approx(field(guest).rover.odometer,metres),
		"Newest position and brake arrive after a stall")
	wire.connected = false
	host.sync()
	host.send({"op":"hangar"})
	exchange(12,0)
	check(guest.agreed and guest.state.phase=="hangar" and wire.pending.is_empty() and not host.dirty,
		"A phase transition reaches the guest even after the flight clock stops")


func _initialize() -> void:
	var dir := OS.get_temp_dir().path_join("twinwake-rover-%d"%OS.get_process_id())
	if host.host(0,"127.0.0.1",dir):
		host.authority.debug_shortcuts = true
		host.sync()
		traverse()
		if not failures: slow_guest()
	else:
		check(false,host.notice)
	guest.stop()
	host.stop()
	print(checks," shared rover checks: ",failures," failures")
	quit(int(failures>0))
