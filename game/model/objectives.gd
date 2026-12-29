# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Progress is an ordered event log, shared across both seats.
const Orbit := preload("res://game/model/orbit.gd")
const STEPS := [
	{"id": "launch", "title": "Launch from Ardin"},
	{"id": "home_orbit", "title": "Orbit Ardin", "body": Orbit.HOME, "stable": true},
	{"id": "encounter", "title": "Reach Oru", "body": Orbit.MOON},
	{"id": "lunar_orbit", "title": "Orbit Oru", "body": Orbit.MOON, "stable": true},
	{"id": "return", "title": "Return to Ardin", "body": Orbit.HOME},
	{"id": "splashdown", "title": "Splash down safely", "body": Orbit.HOME},
]


static func completed(events: Array) -> int:
	var done := 0
	for event: Dictionary in events:
		if done < STEPS.size() and event.id == STEPS[done].id:
			done += 1
	return done


static func record(events: Array, s: Dictionary, id: String, title: String) -> void:
	events.append({"id": id, "title": title, "time": s.time, "revision": s.revision})


static func evaluate(events: Array, s: Dictionary) -> void:
	var index := completed(events)
	if index == STEPS.size() or s.impacted or s.mode == "pad":
		return
	var goal: Dictionary = STEPS[index]
	if goal.get("body", s.body) != s.body:
		return
	if goal.get("stable", false) and not Orbit.stable(s):
		return
	if goal.id == "splashdown" and s.recovery.phase != "splash":
		return
	record(events, s, goal.id, goal.title)
