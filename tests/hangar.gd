extends SceneTree

const Link := preload("res://game/net/link.gd")
const Assembly := preload("res://game/model/assembly.gd")

var host := Link.new()
var guest := Link.new()
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FAIL: ", message)
		failures += 1


func pump() -> void:
	for i in range(10):
		guest.tick(0.01)
		host.tick(0.01)
		OS.delay_msec(2)


func wait_for_bytes() -> bool:
	for _i in range(80):
		host.channel.socket.poll()
		if host.channel.socket.get_available_bytes()>0: return true
		OS.delay_msec(2)
	return false


func test_liveness(port: int) -> void:
	guest.join("127.0.0.1",port)
	pump()
	if not guest.agreed or not host.agreed:
		check(false, "Reconnect to test idle seats")
		return
	# Stage a long frame without a real eight-second sleep. No gameplay
	# ticks are needed to send the heartbeat or to consume it.
	guest.channel.last_tx = Time.get_ticks_msec()-1100
	guest.tick(0.0)
	check(wait_for_bytes(),"Idle guest sent a wall-clock heartbeat")
	host.channel.last_rx = Time.get_ticks_msec()-Link.Channel.TIMEOUT_MS-1
	host.tick(0.0)
	check(host.agreed and host.channel.last_rx>Time.get_ticks_msec()-500,"Read queued heartbeat before expiring peer")
	if not host.agreed: return
	guest.send({"op":"reserve","id":6})
	pump()
	check(host.state.locks.get("6")==2,"Connection still carries edits")
	host.channel.last_rx = Time.get_ticks_msec()-Link.Channel.TIMEOUT_MS-1
	host.tick(0.0)
	check(not host.agreed and host.channel==null and host.state.locks.is_empty(),"A silent peer times out and releases locks")
	guest.stop()
	guest.join("127.0.0.1",port)
	pump()
	if not host.agreed:
		check(false,"Rejoin after timeout")
		return
	guest.channel.socket.put_data("{".to_utf8_buffer())
	check(wait_for_bytes(),"Incomplete message arrived")
	host.channel.last_rx = Time.get_ticks_msec()-Link.Channel.TIMEOUT_MS-1
	host.tick(0)
	check(not host.agreed and host.channel==null,"An unfinished message cannot keep the seat occupied")
	guest.stop()


func _initialize() -> void:
	if not host.host(0, "127.0.0.1", OS.get_temp_dir().path_join("twinwake-views-%d" % OS.get_process_id())):
		printerr(host.notice)
		quit(1)
		return
	var port := host.server.get_local_port()
	guest.join("127.0.0.1", port)
	pump()
	if guest.state.is_empty():
		printerr("Handshake failed: ", guest.notice)
		quit(1)
		return
	check(1 in guest.state.crew and 2 in guest.state.crew, "both seats visible in guest header")
	check(Assembly.check(guest.state.design) == "", "valid starter")
	check(Assembly.decode(guest.state.design) == host.state.design, "JSON round trip")
	host.send({"op": "reserve", "id": 6})
	guest.send({"op": "reserve", "id": 3})
	pump()
	check(guest.state.locks == {"6": 1, "3": 2}, "concurrent reservations")
	guest.send({"op": "resize", "id": 3, "length": 2.8, "diameter": 1.6})
	host.send({"op": "resize", "id": 6, "length": 4.0, "diameter": 2.1})
	pump()
	check(guest.state.design == host.state.design and host.state.design.revision == 3, "concurrent edits")
	host.send({"op": "reserve", "id": 3})
	check(host.state.locks.get("3") == 2, "cannot steal lock")
	guest.send({"op": "delete", "id": 3})
	pump()
	check(host.state.design.revision == 3 and guest.state.locks == {"6": 1, "3": 2}, "cannot move instruments to a reserved tank")
	host.send({"op": "release"})
	var next_id: int = host.state.design.next_id
	guest.send({"op": "delete", "id": 3})
	pump()
	check(Assembly.check(host.state.design) != "", "incomplete stack blocked")
	check(Assembly.anchor(host.state.design.parts, "gravity") == 6, "remount on the remaining free tank")
	guest.send({"op": "insert", "kind": "tank", "slot": 2, "revision": 4})
	pump()
	check(guest.state.design.parts[2].id == next_id and Assembly.check(host.state.design) == "", "snap into gap")
	check(Assembly.anchor(guest.state.design.parts, "light") == next_id, "sensor follows the upper tank")
	host.send({"op": "reserve", "id": 6})
	guest.stop()
	pump()
	check(host.state.locks == {"6": 1}, "release after disconnect")
	guest.join("127.0.0.1", port, 999)
	pump()
	check(guest.seat == 0 and "mismatch" in guest.notice, "explain protocol mismatch: " + guest.notice)
	host.send({"op": "release"})
	test_liveness(port)
	host.stop()
	print("Hangar loopback: ", failures, " failures")
	quit(1 if failures else 0)
