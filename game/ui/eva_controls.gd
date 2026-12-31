# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Per-seat pack controls. Positive stick axes are right, up and backward.
## Send intent only. The host owns the suit's rotation and inertial velocity.
const REFRESH := 1.0/12.0
const SENSITIVITY := 0.0045
const TRIM := 0.22
var thrust := Vector3.ZERO
var spin := Vector3.ZERO
var next_thrust := 0.0
var next_spin := 0.0
var drag := Vector2.ZERO
var next_look := 0.0


static func down(view, code: Key, control: String) -> int:
	return int(Input.is_key_pressed(code) or view.pressed_id=="suit:"+control)


static func translation(view) -> Vector3:
	var stick := Vector3(
		down(view,KEY_D,"right")-down(view,KEY_A,"left"),
		down(view,KEY_SPACE,"up")-down(view,KEY_SHIFT,"down"),
		down(view,KEY_S,"out")-down(view,KEY_W,"in"))
	return stick.limit_length()


static func rotation(view) -> Vector3:
	# Rotation is expressed in the model's axes (+Z through the visor).
	var left := down(view,KEY_Q,"bank_left") or Input.is_key_pressed(KEY_COMMA)
	var right := down(view,KEY_E,"bank_right") or Input.is_key_pressed(KEY_PERIOD)
	var stick := Vector3(
		down(view,KEY_DOWN,"pitch_down")-down(view,KEY_UP,"pitch_up"),
		down(view,KEY_LEFT,"yaw_left")-down(view,KEY_RIGHT,"yaw_right"),
		int(right)-int(left))
	return stick.limit_length()


func reset() -> void:
	thrust = Vector3.ZERO
	spin = Vector3.ZERO
	drag = Vector2.ZERO


func steer(relative: Vector2) -> void:
	# Batch high-frequency mouse samples. A quick flick between two
	# frames still reaches the host after the button comes up.
	drag += relative*SENSITIVITY


func sample(view, focused: bool) -> void:
	var who := str(view.link.seat)
	if not view.link.state.get("suits",{}).has(who):
		reset()
		return
	var enabled: bool = focused and view.drawer in ["","instruments"] and not view.atlas.visible
	enabled = enabled and not Input.is_key_pressed(KEY_X) and not Input.is_key_pressed(KEY_CTRL)
	var trim := TRIM if Input.is_key_pressed(KEY_ALT) else 1.0
	var motion := translation(view)*trim if enabled else Vector3.ZERO
	var turn := rotation(view)*trim if enabled else Vector3.ZERO
	# Changes, especially releases and reversals, go out immediately.
	# Steady sticks refresh before the host's stale-input timeout.
	if spin!=turn or (not turn.is_zero_approx() and view.clock>=next_spin):
		spin = turn
		next_spin = view.clock+REFRESH
		view.link.send({"op":"spin","x":turn.x,"y":turn.y,"z":turn.z})
	if not enabled or not turn.is_zero_approx() or view.link.state.suits[who].get("coupled",false):
		drag = Vector2.ZERO
	elif not drag.is_zero_approx() and view.clock>=next_look:
		var step := (drag*trim).limit_length(2.6)
		drag = Vector2.ZERO
		next_look = view.clock+1.0/30.0
		view.link.send({"op":"look","yaw":-step.x,"pitch":step.y})
	if thrust!=motion or (not motion.is_zero_approx() and view.clock>=next_thrust):
		thrust = motion
		next_thrust = view.clock+REFRESH
		view.link.send({"op":"thrust","x":motion.x,"y":motion.y,"z":motion.z})
