# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Two real TCP endpoints. The engineer sends commands from the guest
## and validates the decoded snapshots during orbital and surface work.
const Pilot := preload("res://tests/freight_pilot.gd")
const Cargo := Pilot.Cargo


class Team extends Pilot:
	var server := Link.new()
	var guest := Link.new()

	func poll(steps: int=5) -> void:
		for i in range(steps):
			guest.tick(0)
			server.tick(0)
			guest.tick(0)
			OS.delay_msec(1)

	func handshake() -> void:
		guest.join("127.0.0.1",server.server.get_local_port())
		for i in range(50):
			poll(2)
			if guest.agreed and guest.state.has("phase"): break
		check(guest.agreed and server.agreed and guest.state.has("phase"),"establish link")

	func act(op: String, data: Dictionary={}, seat: int=0) -> void:
		if server.authority!=host:
			server.authority = host
			server.sync()
			poll()
		if seat==0: seat = 3-host.pilot if op in Program.SYSTEMS and host.crew.size()==2 else host.pilot
		if seat==1:
			super(op,data,1)
			server.sync()
			poll()
		else:
			var cmd := {"op":op}
			cmd.merge(data)
			guest.notice = ""
			guest.send(cmd)
			poll(7)
			check(guest.notice=="","guest action "+op+"  "+guest.notice)
		check(guest.agreed and server.agreed,"link alive at "+op+" "+guest.notice)

	func moment(name: String) -> void:
		server.sync()
		poll(7)
		if not guest.agreed or guest.state.get("phase")!="flight":
			check(false,"receive "+name+" "+guest.notice)
			return
		var copy: Dictionary = guest.state.vessel
		check(copy.ops.manifest==itinerary and copy.ops.exchanged==f.s.ops.exchanged,"cargo replicates at "+name)
		check(copy.expedition.trip.done==f.s.expedition.trip.done and copy.expedition.phase==f.s.expedition.phase,"surface work at "+name)
		check(copy.ops.manifest.back is int and copy.ops.exchanged is int,"wire counts are integers")
		if name=="locked":
			guest.stop()
			poll(12)
			check(host.crew==[1] and f.s.ops.state=="docked","disconnect during handoff")
			handshake()
			check(guest.state.vessel.ops.exchanged==0,"rejoin keeps transfer pending")

	func conflicts() -> void:
		host = server.authority
		var desk := preload("res://game/model/freight_plan.gd").new()
		desk.start(server.state,"fuel")
		server.send(desk.command())
		poll()
		var kit := Assembly.kit(guest.state.design,"lander")
		check(not kit.is_empty() and kit.manifest.slots[0].kind=="fuel","original load")
		if failures: return
		desk.start(guest.state)
		desk.twin(true)
		desk.choose("food")
		server.send({"op":"reserve","id":kit.id})
		guest.send(desk.command())
		poll(8)
		check(guest.notice.contains("editing") and not Cargo.wide(Assembly.kit(host.design,"lander").manifest),"other seat owns rack")
		server.send({"op":"release"})
		guest.send(desk.command())
		poll(8)
		check(Assembly.kit(host.design,"lander").manifest==desk.plan,"guest loads second berth")
		check(host.command(1,desk.command())!="","stale draft rejected")
		desk.start(guest.state)
		server.send({"op":"shift","crop":"greens","revision":host.outpost.revision})
		guest.send(desk.command())
		poll(8)
		check(guest.notice.contains("latest") and guest.state.outpost.days==host.outpost.days,"review resupply after a simultaneous shift")
		desk.start(guest.state)
		var bad := desk.command()
		bad.plan.slots[0].route = "store"
		bad.plan.back = 2.5
		guest.send(bad)
		poll(8)
		check(guest.agreed and guest.notice.contains("cargo"),"invalid plan does not disconnect crew")

	func exercise() -> void:
		resume_program()
		check(server.host(0,"127.0.0.1",folder),"start local freight host")
		handshake()
		if not failures: conflicts()
		if failures: return
		var p := Cargo.plan("loft","fuel")
		p.slots[0].route = "store"
		fly("depot",p)
		if failures: return
		check(guest.state.outpost.freight.depot and guest.state.outpost.freight.fuel==120,"guest sees combined recovery")
		check(guest.state.records.has("depot") and guest.state.records.has("heavy"),"shared milestones")
		var before := host.outpost.duplicate(true)
		act("hangar")
		check(host.command(1,{"op":"resume"})!="","stale checkpoint cannot duplicate stock")
		check(host.outpost==before,"no double recovery")


func _initialize() -> void:
	var pair := Team.new()
	pair.exercise()
	pair.guest.stop()
	pair.server.stop()
	print(pair.count," shared freight checks: ",pair.failures," failures")
	quit(int(pair.failures>0))
