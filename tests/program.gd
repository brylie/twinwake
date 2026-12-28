# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Pilot := preload("res://tests/pilot.gd")


func _initialize() -> void:
	var pilot := Pilot.new()
	pilot.certify()
	quit(1 if pilot.failures else 0)
