extends SceneTree
## Connect to a local, newly launched release host and exercise the real wire
## format. The test never saves a design or changes a campaign slot.
const Link := preload("res://game/net/link.gd")
const Assembly := Link.Assembly
const STARTUP_MS := 4000
var guest := Link.new()
var port: int


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_valid_int() or int(args[0])<=0 or int(args[0])>65535:
		printerr("Provide the temporary loopback port from the packaged host.")
		quit(1)
		return
	port = int(args[0])
	exercise.call_deferred()


func connect_guest() -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < STARTUP_MS:
		if guest.seat == 0:
			guest.join("127.0.0.1",port)
		guest.tick(0.01)
		if not guest.state.is_empty():
			return true
		OS.delay_msec(10)
	return false


func fitted() -> bool:
	# All edits are temporary. Load Kite into the carrier and two
	# pallets on an axial Lark stage in the exported game.
	var revision: int = guest.state.design.revision
	var next_id: int = guest.state.design.next_id
	# Finish the guest's own stack after reconnecting. The host started
	# with just a pod and the first tank is already in place.
	var slot := 2
	for kind in ["nose","engine","decoupler","tank","engine"]:
		guest.send({"op":"insert","kind":kind,"slot":0 if kind=="nose" else slot,"revision":revision})
		revision += 1
		slot += 1
		next_id += 1
	for kind in ["radial","chute","shield","port","radio","solar","bay","lander"]:
		guest.send({"op":"attach","kind":kind,"revision":revision})
		revision += 1
		if kind=="bay":
			guest.send({"op":"load_bay","id":next_id,"payload":"relay"})
			revision += 1
		next_id += 1
	var plan := Assembly.Cargo.plan("grid","fuel")
	guest.send({"op":"dispatch","id":"heavy","stack":"keep","plan":plan,"revision":revision,"base":guest.state.outpost.revision})
	var start := Time.get_ticks_msec()
	while guest.agreed and Time.get_ticks_msec()-start<STARTUP_MS:
		guest.tick(0.01)
		if guest.state.get("design",{}).get("revision")==revision+1:
			var design: Dictionary = guest.state.design
			if Assembly.check(design)!="" or not "lander" in design: return false
			if design.lander.get("manifest")!=plan or Assembly.kit(design,"bay").get("payload")!="relay": return false
			return {"bottom_of":design.lander.id,"top_of":design.parts[0].id} in design.connections
		OS.delay_msec(10)
	return false


func exercise() -> void:
	if not connect_guest() or guest.state.phase != "hangar" or guest.state.design.revision != 1:
		printerr("No fresh exported host: ", guest.notice)
		quit(1)
		return
	if not guest.state.get("lunar_start",false) or not guest.show_program or "platform" not in guest.state.records or guest.state.outpost.site!=2 or guest.state.assignment!="heavy":
		printerr("Missing the packaged lunar checkpoint")
		quit(1)
		return
	print("Release lunar chapter PASS")
	if guest.state.design != Assembly.pod():
		printerr("A new crew should start with only the command pod.")
		quit(1)
		return
	guest.send({"op":"insert","kind":"tank","slot":1,"revision":1})
	guest.send({"op":"resize","id":2,"length":4.1,"diameter":2.0})
	# The first hangar frame can still be building its meshes when the
	# welcome snapshot arrives. Wait for the authoritative revision.
	var sent := Time.get_ticks_msec()
	while guest.agreed and Time.get_ticks_msec() - sent < STARTUP_MS:
		guest.tick(0.01)
		if guest.state.get("design", {}).get("revision") == 3:
			break
		OS.delay_msec(10)
	var revision: int = guest.state.get("design", {}).get("revision", -1)
	if revision != 3 or guest.state.get("locks", {}).get("2") != 2 or guest.state.design.parts[1].length != 4.1:
		printerr("Release edit failed at revision ",revision,". ",guest.notice)
		quit(1)
		return
	print("First edited design received after ",Time.get_ticks_msec()-sent," ms")
	guest.stop()
	OS.delay_msec(150)
	if not connect_guest() or not guest.state.locks.is_empty() or guest.state.design.revision != 3 or guest.state.design.parts[1].length != 4.1:
		printerr("Release host did not restore fresh state")
		quit(1)
		return
	if not fitted():
		printerr("Exported host did not load Lark and the orbiter bay independently. ",guest.notice)
		quit(1)
		return
	print("Release guest lunar stage and cargo bay PASS")
	guest.stop()
	print("Release TCP edit and reconnect PASS")
	quit()
