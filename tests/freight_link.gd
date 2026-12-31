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
		if op=="detach" and not failures:
			check(guest.state.vessel.lander.has("release") and guest.state.vessel.ops.lander_gone,"both seats see the same separation")
			guest.stop()
			poll(12)
			check(host.crew==[1] and f.s.lander.phase=="descent","pilot retains the stage during a disconnect")
			handshake()
			# The wire format can change the last bit of a double. Compare
			# the two measured frames in metres and metres per second.
			var other: Dictionary = guest.state.vessel.lander
			var here: Dictionary = f.s.lander
			var error := Rendezvous.distance(other.parked,here.parked)
			var delta := Rendezvous.relative_speed(other.parked,here.parked)
			var axis := Rendezvous.distance(other.release.axis,here.release.axis)
			var step := Rendezvous.distance(other.release.side,here.release.side)
			print("Separation rejoin error (m, m/s, axis, m) ",[error,delta,axis,step])
			check(error<1e-8 and delta<1e-8 and absf(other.parked.time-here.parked.time)<1e-8,"rejoin at the original carrier state")
			check(axis<1e-10 and step<1e-8 and absf(other.release.offset-here.release.offset)<1e-8,"same release geometry on both seats")
		if op=="gear" and not failures:
			check(guest.state.vessel.lander.gear and not guest.state.vessel.lander.release.jets.is_empty(),"returning engineer deploys the legs during the RCS manoeuvre")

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

	func dock_lark() -> void:
		var s := f.s
		var l: Dictionary = s.lander
		host.advance(3.0)
		var before: Dictionary = s.ops.duplicate(true)
		var reserve: float = l.fuel
		check(l.phase=="berth" and absf(l.lane-Flight.Lander.HIGH_LANE)<0.08,"arrive in the high lane")
		check(host.command(2,{"op":"fly_join"})!="","pilot chooses manual approach")
		act("fly_join")
		if failures: return
		var o: Dictionary = l.approach
		check(o.state=="hold" and o.target=="orbiter" and not o.assisted,"hand-flown reunion")
		check(host.command(1,{"op":"dock"})!="" and host.command(1,{"op":"slide_in"})!="","engineer owns the jets and clamps")
		check(host.command(2,{"op":"close"})!="" and host.command(2,{"op":"dock"})!="","no closure by engineer or premature latch")
		act("close")
		host.advance(10)
		check(o.state=="ready" and absf(o.gap-Rendezvous.STANDOFF)<0.01,"brake at the inner gate")
		check(host.command(1,{"op":"final"})!="","cannot close off-axis")
		act("slide_in")
		host.advance(3)
		moment("translating")
		check(guest.state.vessel.lander.approach.slide<0 and o.level>0.4,"guest sees the glide it commanded")
		# Fly a second copy from this exact instant with assist taking
		# over the existing motion. The manual run continues below.
		var backup := Flight.new(host.design)
		backup.s = s.duplicate(true)
		var copy: Dictionary = backup.s.lander
		check(backup.control({"op":"rejoin"})=="" and copy.approach.assisted and copy.approach.slide==o.slide,"assist inherits side drift")
		check(backup.control({"op":"faster"})!="","assist takes the helm")
		backup.advance(48.0)
		check(backup.s.lander.is_empty() and not backup.s.ops.spent.is_empty() and Orbit.stable(backup.s),"assist completes an interrupted approach")
		guest.stop()
		poll(10)
		check(host.crew==[1] and o.demand<0,"remain underway after disconnect")
		check(host.command(1,{"op":"stop_slide"})=="","solo pilot can brake without the guest")
		host.advance(1.0)
		handshake()
		check(guest.state.vessel.lander.approach.slide==0,"engineer sees solo pilot brake")
		act("slide_in")
		for i in range(120):
			host.advance(0.1)
			if Rendezvous.stopping_point(o).length()<=0.12: break
		act("stop_slide")
		host.advance(4.0)
		check(Rendezvous.aligned(o),"engineer acquired centreline")
		act("final")
		host.advance(22)
		check(o.state=="ready" and o.recheck=="fast" and o.closing==0 and o.gap>Rendezvous.TRAVEL,"recoverable overspeed hold")
		act("final")
		check(Rendezvous.setting(o)==0.10,"slow retry")
		host.advance(7)
		moment("soft_capture")
		check(o.state=="capture" and guest.state.vessel.lander.approach.state=="capture","independent guest confirms soft contact")
		act("dock")
		host.advance(1)
		moment("locking")
		check(o.state=="locking" and o.gap>0 and o.gap<Rendezvous.TRAVEL,"spring compresses")
		host.advance(1)
		moment("crew_transfer")
		check(l.phase=="handover" and o.state=="docked" and l.gap==l.contact,"latch at the same port")
		check(l.fuel<reserve and s.ops==before,"only Lark consumed propellant while approaching")
		check(host.command(2,{"op":"dock"})!="","no second transfer")

	func conflicts() -> void:
		host = server.authority
		var desk := preload("res://game/model/freight_plan.gd").new()
		desk.start(server.state,"fuel")
		desk.stack = "pod"
		server.send(desk.command())
		poll()
		check(guest.state.pending_freight==desk.plan and guest.state.design.parts.size()==1, "Guest receives the order before construction: "+str(guest.state.pending_freight)+" "+guest.notice+" "+server.notice)
		assemble(Program.freighter(1,desk.plan,"standard"))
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

	func reconnect_outside() -> void:
		guest.stop()
		poll(12)
		check(host.crew==[1] and not "2" in f.eva.suits,"disconnect removes the loose suit")
		handshake()
		check(guest.state.phase=="flight" and not "2" in guest.state.suits,"return inside the ship")

	func yard_recovery() -> void:
		var before := host.outpost.duplicate(true)
		check("loft" in host.practice_options() and "truss" not in host.practice_options(),"Only the installed station module is available for training")
		host.debug_shortcuts = true
		act("eva_lab",{"kind":"truss"},1)
		f = host.flight
		if failures: return
		var team := AssemblyPilot.new(host)
		act("transfer_pallet",{},2)
		host.advance(Flight.Yard.LIFT+0.1)
		act("eva",{},1)
		act("eva",{},2)
		act("switch_job",{},1)
		act("switch_job",{},2)
		act("approach",{},2)
		team.wait_for(2)
		act("grab",{},2)
		act("approach",{},2)
		host.advance(1.0)
		server.sync()
		poll()
		if failures: return
		check(guest.state.vessel.ops.fit.holder==2 and guest.state.suits["2"].load_kg==14,"remote rigger in transit")
		reconnect_outside()
		check(guest.state.vessel.ops.fit.item=="reeling" and guest.state.suits["1"].station=="rig","see retrieval after reconnect")
		host.advance(9.0)
		act("approach",{},1)
		team.wait_for(1)
		act("grab",{},1)
		act("eva",{},2)
		act("approach",{},2)
		team.wait_for(2)
		act("drive",{},2)
		host.advance(0.52)
		check(f.s.ops.fit.driver==2,"guest restarts with a torque driver")
		reconnect_outside()
		var copy: Dictionary = guest.state.vessel.ops.fit
		check(copy.holder==1 and copy.bolts==0 and copy.driver==0 and copy.result=="interrupted","no ghost torque, host retains the unit")
		act("eva",{},2)
		act("approach",{},2)
		team.wait_for(2)
		act("drive",{},2)
		host.advance(Flight.Yard.requested(f.s.ops.fit)/Flight.Yard.RATE)
		act("release_driver",{},2)
		check(team.error=="" and guest.state.vessel.ops.fit.bolts==1,"recovered guest can finish the interrupted bolt")
		act("hangar",{},1)
		check(guest.state.phase=="hangar" and host.outpost==before,"practice never changes inventory")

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
		if not failures: yard_recovery()


func _initialize() -> void:
	var pair := Team.new()
	pair.exercise()
	pair.guest.stop()
	pair.server.stop()
	print(pair.count," shared freight checks: ",pair.failures," failures")
	quit(int(pair.failures>0))
