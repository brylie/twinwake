# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Pilot := preload("res://tests/expeditions.gd")


func _initialize() -> void:
	var pilot := Pilot.new()
	pilot.certify()
	if not pilot.failures: pilot.build_outpost()
	print(pilot.count," mission series checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
