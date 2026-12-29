# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Exercise the wire format for viewing stops. The guest chooses each pass
## and reconnects before the night storm. Local camera settings stay local.
const Link := preload("res://game/net/link.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
const Survey := preload("res://game/model/survey.gd")

var host := Link.new()
var guest := Link.new()
var failures := 0


func check(result: bool, message: String) -> void:
	if not result:
		failures += 1
		printerr("FAIL: ", message, " ", guest.notice)


func exchange() -> void:
	# Leave mission time unchanged while the two endpoints drain their queues.
	for i in range(12):
		guest.tick(0.0)
		host.tick(0.0)
		OS.delay_msec(2)


func observe(target: String, propellant: Array) -> void:
	var flight := host.authority.flight
	guest.send({"op": "observe", "kind": target})
	exchange()
	if flight.watch.get("kind") != target or guest.state.get("watch", {}).get("kind") != target:
		check(false, "Start " + target)
		return
	var stop: float = flight.watch.time
	if target == "lightning":
		guest.stop()
		exchange()
		guest.join("127.0.0.1", host.server.get_local_port())
		exchange()
		check(flight.rate == 1 and guest.state.get("watch", {}).get("kind") == target, "Reconnect during observation")
		check(guest.state.survey.pins == flight.survey.pins and guest.state.survey.mask == flight.survey.packed, "Guest rejoins with chart")
		if guest.state.is_empty():
			return
	check(absf(stop - guest.state.watch.time) < 0.0001, "Shared arrival clock")
	guest.send({"op": "warp", "rate": 200})
	exchange()
	check(flight.rate == 1 and guest.state.votes.has("2"), "One vote keeps normal time")
	host.send({"op": "warp", "rate": 200})
	exchange()
	check(flight.rate == 200 and guest.state.rate == 200, "Both seats agree")
	host.tick((stop - flight.s.time - 5.0) / 200.0 + 0.01)
	exchange()
	check(guest.state.rate == 1 and absf(guest.state.vessel.time - stop + 4.99) < 0.001, "Five second guard")
	host.tick(stop - flight.s.time)
	exchange()
	check(absf(guest.state.vessel.time - stop) < 0.001 and guest.state.vessel.fuel == propellant, "Guest arrival")
	if target == "lightning":
		check(absf(Skywatch.pulse(guest.state.watch.sector, guest.state.vessel.time) - 0.079) < 0.001, "Flash in sync")
	guest.send({"op": "observe", "kind": "cancel"})
	exchange()
	check(guest.state.watch.is_empty(), "Guest ends observation")


func _initialize() -> void:
	var work := OS.get_temp_dir().path_join("twinwake-tour-%d" % OS.get_process_id())
	if not host.host(0, "127.0.0.1", work):
		printerr(host.notice)
		quit(1)
		return
	guest.join("127.0.0.1", host.server.get_local_port())
	exchange()
	host.send({"op": "launch", "guided": true, "revision": 1})
	host.send({"op": "ignite"})
	host.tick(135)
	host.send({"op": "stage"})
	host.tick(3)
	exchange()
	if not guest.state.has("vessel") or not Orbit.stable(guest.state.vessel):
		printerr("Missing the guest's stable orbit. ", guest.notice)
		quit(1)
		return
	var propellant: Array = guest.state.vessel.fuel.duplicate()
	var site := Survey.pin_id(Survey.position(guest.state.vessel))
	guest.send({"op":"pin","id":site})
	guest.send({"op":"beam","value":1})
	exchange()
	check(host.state.survey.pins == [{"id":site,"seat":2}] and guest.state.survey.pins == host.state.survey.pins, "Guest marks shared site")
	check(guest.state.vessel.beam == 1 and host.state.vessel.beam == 1, "Shared beam")
	for target: String in ["storm", "lightning", "aurora", "reefs", "sunrise"]:
		observe(target, propellant)
		if failures:
			break
	check(host.authority.command(1, {"op": "plan"}) == "", "Transfer still available")
	guest.stop()
	host.stop()
	print("Multiplayer observing tour: ", failures, " failures")
	quit(1 if failures else 0)
