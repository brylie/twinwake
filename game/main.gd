# SPDX-License-Identifier: Apache-2.0
extends Control

const Effects := preload("res://game/ui/effects.gd")
const Link := preload("res://game/net/link.gd")
const Surface := preload("res://game/ui/surface.gd")
const Lobby := preload("res://game/ui/lobby.gd")
const FlightView := preload("res://game/ui/flight_view.gd")
const Hangar := preload("res://game/ui/hangar.gd")

var effects := Effects.new()
var link := Link.new()
var view: Surface
var page := ""
var exercise := 0


func _ready() -> void:
	add_child(effects)
	get_window().min_size = Vector2i(928, 580)
	var options := OS.get_cmdline_user_args()
	for arg: String in options:
		if arg.begins_with("--debug-start=") and OS.is_debug_build():
			if start_debug(arg.trim_prefix("--debug-start=")): break
		# A private practice host with an OS-assigned port can run next
		# to a real game. It never loads or writes the pilot's save slots.
		if arg=="--host-local=0":
			if link.host(0,"127.0.0.1","",false,true):
				print("Local host ready ",link.server.get_local_port())
			break
		if arg.begins_with("--join-local="):
			var port := arg.trim_prefix("--join-local=")
			if port.is_valid_int() and int(port)>0 and int(port)<=65535:
				link.join("127.0.0.1",int(port))
			break
		if arg in ["--host", "--host-local"]:
			link.host(Link.PORT, "127.0.0.1" if arg == "--host-local" else "*",
				"user://",OS.is_debug_build() and "--lunar-start" in options,true)
			break
		if arg.begins_with("--join="):
			link.join(arg.trim_prefix("--join="))
			break
	change_page()


func start_debug(task: String) -> bool:
	# Explicit developer launches never borrow a player's main save.
	if not OS.is_debug_build() or link.seat!=0: return false
	if task=="lunar": return link.host(Link.PORT,"127.0.0.1","user://",true,true)
	if task not in Link.Session.Program.PRACTICE_MISSIONS: return false
	if not link.host(Link.PORT,"127.0.0.1",""): return false
	link.authority.debug_shortcuts = true
	if task in Link.Session.Expedition.EXERCISES:
		link.send({"op":"rover_lab","exercise":task})
	else:
		link.send({"op":"eva_lab","kind":task})
	return true


func _physics_process(delta: float) -> void:
	link.tick(delta)
	effects.observe(link.state,link.seat)
	change_page()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		Surface.toggle_fullscreen(get_window())
		get_viewport().set_input_as_handled()


func change_page() -> void:
	var target: String = link.state.get("phase", "lobby")
	var activity: Dictionary = link.state.get("vessel",{}).get("expedition",{})
	var round_id := int(activity.get("exercise",activity.get("assembly_lab",0)))
	if page == target and round_id==exercise:
		return
	exercise = round_id
	page = target
	if view:
		remove_child(view)
		view.queue_free()
	match page:
		"lobby":
			view = Lobby.new()
		"hangar":
			view = Hangar.new()
		"flight":
			view = FlightView.new()
	view.link = link
	view.effects = effects
	add_child(view)


func _exit_tree() -> void:
	link.stop()
