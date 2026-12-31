# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Host a temporary site for the exported guest. Only the guest window
## can send a drive command after the host leaves the rover.
const Link := preload("res://game/net/link.gd")
const Hiker := preload("res://tests/hiker.gd")
var host := Link.new()


func _initialize() -> void:
	exercise.call_deferred()


func exchange(ms: int) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<ms:
		host.tick(0.01)
		if not host.agreed: return false
		OS.delay_msec(10)
	return true


func handover(e: Dictionary) -> bool:
	host.send({"op":"step_out"})
	if e.rover.away!=1 or e.rover.drive_ttl!=0:
		printerr("Exit failed at ",e.build.stage,". ",host.notice)
		return false
	# A fresh input from the other seat confirms the packaged game has
	# decoded the new state and taken over driving.
	var start := Time.get_ticks_msec()
	while exchange(10):
		if e.rover.drive_ttl>0: return true
		if Time.get_ticks_msec()-start>5000: break
	printerr("Missing drive input after ",Time.get_ticks_msec()-start," ms at stage ",e.build.stage)
	return false


func guest_ready() -> bool:
	# Wait through two receive cycles. The first can happen in the same
	# physics poll that reads a snapshot, before a slow terrain frame.
	for i in range(2):
		var since := host.channel.last_rx
		while host.channel.last_rx==since:
			if not exchange(20): return false
		print("Guest heartbeat after ",host.channel.last_rx-since," ms")
	return true


func fit_carrier() -> bool:
	# The release guest must accept the bay, Lark sockets and a full manifest
	# from a Free flight host before changing over to the practice flight.
	var design: Dictionary = host.authority.design
	for kind in ["port","radio","solar","bay","lander"]:
		host.send({"op":"attach","kind":kind,"revision":design.revision})
		if Link.Assembly.kit(design,kind).is_empty(): return false
		if kind=="bay":
			host.send({"op":"load_bay","id":Link.Assembly.kit(design,kind).id,"payload":"relay"})
	var bay := Link.Assembly.kit(design,"bay")
	var plan := Link.Assembly.Cargo.plan("grid","fuel")
	host.send({"op":"dispatch","id":"","stack":"keep","plan":plan,"revision":design.revision,"base":host.state.outpost.revision})
	if Link.Assembly.check(design)!="" or design.lander.get("manifest")!=plan or bay.get("payload")!="relay": return false
	if {"bottom_of":design.lander.id,"top_of":design.parts[0].id} not in design.connections: return false
	return guest_ready()


func build() -> bool:
	var start := Time.get_ticks_msec()
	while not host.agreed and Time.get_ticks_msec()-start<8000:
		host.tick(0.01)
		OS.delay_msec(10)
	if not host.agreed or not fit_carrier(): return false
	print("Release guest lunar stage and cargo bay PASS")
	host.authority.debug_shortcuts = true
	host.send({"op":"rover_lab","exercise":"builder","site":0})
	var e: Dictionary = host.authority.flight.s.expedition
	if not handover(e): return false
	print("Exported guest took the wheel after ",Time.get_ticks_msec()-start," ms")
	if not guest_ready(): return false
	if not Hiker.gather(host.authority): return false
	host.sync()
	if not exchange(160): return false
	for task: Array in Hiker.steps(e):
		var target := Hiker.Tools.point(e,task[0],task[1],true)
		if not Hiker.go(host.authority,1,target) or not Hiker.work(host.authority,1,task[0],task[1]):
			printerr("Work failed on ",task," at ",target,". ",e.walkers["1"])
			return false
		host.sync()
		if not exchange(160): return false
		print(task," reached ",e.build.stage)
	if e.build.stage!="ready" or not Hiker.board(host.authority,1):
		printerr("Boarding failed at ",e.build.stage)
		return false
	host.sync()
	return guest_ready() and handover(e)


func exercise() -> void:
	if not host.host(0,"127.0.0.1",""):
		printerr(host.notice)
		quit(1)
		return
	print("Local host ready ",host.server.get_local_port())
	var ok := build()
	if ok: print("Release guest foundation and driver handoff PASS")
	else: printerr("Release guest failed on Oru. ",host.notice)
	host.stop()
	quit(0 if ok else 1)
