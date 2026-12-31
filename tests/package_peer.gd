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


func expect(ok: bool, label: String) -> bool:
	if not ok:
		printerr("FAIL ",label,"   ",guest.notice)
		guest.stop()
		quit(1)
	else:
		print("PASS ",label)
	return ok


func arrival(condition: Callable) -> bool:
	var start := Time.get_ticks_msec()
	while guest.agreed and Time.get_ticks_msec()-start < 3400:
		guest.tick(0.01)
		if condition.call(): return true
		OS.delay_msec(10)
	return false


func exercise() -> void:
	if not expect(connect_guest(), "connected to the fresh release host"): return
	if not expect(not guest.state.lunar_start and guest.state.practices.is_empty() and guest.state.phase=="hangar","release ignores developer shortcuts"): return
	print("Release program gates PASS")
	if not expect(guest.state.assignment=="hop" and guest.state.records.is_empty() and guest.state.research.is_empty() and guest.state.design==Assembly.pod(), "first snapshot has a command pod only"): return
	guest.send({"op":"attach","kind":"radial","revision":1})
	if not expect(arrival(func():return guest.notice.contains("locked")) and guest.state.design==Assembly.pod(), "pair unavailable to guest before unlock"): return
	guest.send({"op":"insert","kind":"engine","motor":"heron","revision":1,"slot":1})
	if not expect(arrival(func():return guest.notice.contains("Research Heron")) and guest.state.design==Assembly.pod(), "missing engine research named without changing rocket"): return
	guest.send({"op":"propose","node":"shield","revision":0})
	if not expect(arrival(func():return guest.state.proposal=="shield") and guest.state.research.is_empty(), "guest can suggest the shield for Edge of space"): return
	guest.send({"op":"research","node":"shield","revision":0})
	if not expect(arrival(func():return guest.notice.contains("Only the host spends")) and guest.state.research.is_empty(), "guest cannot spend the shared RP"): return
	guest.send({"op":"assignment","id":"","revision":1})
	if not expect(arrival(func():return guest.notice.contains("host chooses")) and guest.state.assignment=="hop", "guest cannot switch the program to sandbox"): return
	guest.send({"op":"insert","kind":"nose","slot":0,"revision":1})
	guest.send({"op":"insert","kind":"tank","slot":2,"revision":2})
	guest.send({"op":"fill","id":3,"fill":25})
	guest.send({"op":"insert","kind":"engine","slot":3,"motor":"swift","revision":4})
	guest.send({"op":"attach","kind":"chute","revision":5})
	if not expect(arrival(func():return guest.state.get("design",{}).get("revision")==6), "guest assembled and adjusted a rocket from the pod"): return
	var original: Dictionary=guest.state.design.duplicate(true)
	if not expect(Assembly.check(original)=="" and original.parts[2].fill==25 and original.parts[3].motor=="swift" and Link.Session.Program.preflight("hop",original,guest.state.records,guest.state.outpost,guest.state.research)=="","ready for the launch pad"): return
	guest.stop()
	OS.delay_msec(210)
	if not expect(connect_guest() and guest.state.design==original and guest.state.locks.is_empty() and guest.state.assignment=="hop" and guest.state.proposal=="" and guest.state.research.is_empty(),"rejoined the same vehicle with released reservations and no purchase"): return
	guest.stop()
	print("Release TCP edit and reconnect PASS")
	quit()
