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
	for arg: String in OS.get_cmdline_user_args():
		if arg in ["--host", "--host-local"]:
			link.host(Link.PORT, "127.0.0.1" if arg == "--host-local" else "*",
				"user://","--lunar-start" in OS.get_cmdline_user_args())
			break
		if arg.begins_with("--join="):
			link.join(arg.trim_prefix("--join="))
			break
	change_page()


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
