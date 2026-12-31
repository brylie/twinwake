# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Per-seat pack controls. Positive stick axes are right, up and backward.
## Send intent only. The host owns the suit's rotation and inertial velocity.
const Walk := preload("res://game/model/spacewalk.gd")
const REFRESH := 1.0/12.0
const SENSITIVITY := 0.0045
const TRIM := 0.22
var thrust := Vector3.ZERO
var spin := Vector3.ZERO
var next_thrust := 0.0
var next_spin := 0.0
var drag := Vector2.ZERO
var next_look := 0.0
var mouse_flight := false
var glancing := false
var aiming := false
var bearing := Quaternion.IDENTITY
var dirty := false
var last_sample := 0.0
var held := {}


# Keep held keys local to this viewport. Polling the global input state
# also picks up keys from outside the game after a focus change.
func key(event: InputEventKey) -> void:
	if event.echo: return
	if event.pressed: held[event.keycode] = true
	else: held.erase(event.keycode)


func down(view, code: Key, control: String) -> int:
	return int(held.has(code) or view.pressed_id=="suit:"+control)


func translation(view) -> Vector3:
	var stick := Vector3(
		down(view,KEY_D,"right")-down(view,KEY_A,"left"),
		down(view,KEY_SPACE,"up")-down(view,KEY_SHIFT,"down"),
		down(view,KEY_S,"out")-down(view,KEY_W,"in"))
	return stick.limit_length()


func rotation(view) -> Vector3:
	# Rotation is expressed in the model's axes (+Z through the visor).
	var left := down(view,KEY_Q,"bank_left") or held.has(KEY_COMMA)
	var right := down(view,KEY_E,"bank_right") or held.has(KEY_PERIOD)
	var stick := Vector3(
		down(view,KEY_DOWN,"pitch_down")-down(view,KEY_UP,"pitch_up"),
		down(view,KEY_LEFT,"yaw_left")-down(view,KEY_RIGHT,"yaw_right"),
		int(right)-int(left))
	return stick.limit_length()


func reset() -> void:
	held.clear()
	thrust = Vector3.ZERO
	spin = Vector3.ZERO
	mouse_flight = false
	glancing = false
	clear_aim()


func clear_aim() -> void:
	drag = Vector2.ZERO
	aiming = false
	dirty = false
	next_look = 0.0


func steer(relative: Vector2) -> void:
	# Batch high-frequency mouse samples. A quick flick between two
	# frames still reaches the host after the button comes up.
	drag += relative*SENSITIVITY


func aim(view, suit: Dictionary, turn: Vector3, trim: float, dt: float) -> bool:
	# The camera leads at render rate. Send the latest absolute goal so
	# coalesced mouse events and the guest's snapshot lag can't add drift.
	if not drag.is_zero_approx() or not turn.is_zero_approx():
		var q := Walk.attitude(suit)
		var step := (drag*trim).limit_length(2.6)
		drag = Vector2.ZERO
		var delta := Quaternion(Vector3.UP,-step.x)*Quaternion(Vector3.RIGHT,step.y)
		if not turn.is_zero_approx():
			delta *= Quaternion(turn.normalized(),Walk.SPIN_SPEED*turn.length()*dt)
		bearing = Walk.turn_goal(q,bearing if aiming else q,delta)
		aiming = true
		dirty = true
	if not dirty or view.clock<next_look: return false
	next_look = view.clock+1.0/30.0
	dirty = false
	view.link.send({"op":"aim_suit","qx":bearing.x,"qy":bearing.y,"qz":bearing.z,"qw":bearing.w})
	return true


func sample(view, focused: bool) -> void:
	if not focused: held.clear()
	var who := str(view.link.seat)
	if not view.link.state.get("suits",{}).has(who):
		reset()
		return
	var enabled: bool = focused and view.drawer in ["","instruments"] and not view.atlas.visible
	enabled = enabled and not held.has(KEY_X) and not held.has(KEY_CTRL)
	var trim := TRIM if held.has(KEY_ALT) else 1.0
	var motion := translation(view)*trim if enabled else Vector3.ZERO
	var turn := rotation(view)*trim if enabled else Vector3.ZERO
	var dt := clampf(view.clock-last_sample,0.0,0.1)
	last_sample = view.clock
	var suit: Dictionary = view.link.state.suits[who]
	var shifted := false
	if mouse_flight and enabled and not suit.get("coupled",false):
		shifted = aim(view,suit,turn,trim,dt)
		turn = Vector3.ZERO
	# Changes, especially releases and reversals, go out immediately.
	# Steady sticks refresh before the host's stale-input timeout.
	if spin!=turn or (not turn.is_zero_approx() and view.clock>=next_spin):
		spin = turn
		next_spin = view.clock+REFRESH
		view.link.send({"op":"spin","x":turn.x,"y":turn.y,"z":turn.z})
	if not enabled or not turn.is_zero_approx() or suit.get("coupled",false):
		drag = Vector2.ZERO
	elif not mouse_flight and not drag.is_zero_approx() and view.clock>=next_look:
		var step := (drag*trim).limit_length(2.6)
		drag = Vector2.ZERO
		next_look = view.clock+1.0/30.0
		view.link.send({"op":"look","yaw":-step.x,"pitch":step.y})
	if thrust!=motion or (not motion.is_zero_approx() and (shifted or view.clock>=next_thrust)):
		thrust = motion
		next_thrust = view.clock+REFRESH
		# While the suit catches up, resolve the stick along the requested
		# view axes. The host applies the same bounded RCS pulse and inertia.
		var axis := Walk.visor_frame(bearing)*motion if aiming else motion
		view.link.send({"op":"move" if aiming else "thrust","x":axis.x,"y":axis.y,"z":axis.z})
