# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Start without program unlocks or a pre-existing outpost. Fly the
## ordinary starter plus Lark and the selected cargo, then recover.
const Pilot := preload("res://tests/expeditions.gd")


class Builder extends Pilot:
	var freight := ""

	func prepare(id: String) -> void:
		host = Session.new(folder)
		if host.free_moon.places.is_empty(): host.free_moon.seed = 159373
		host.join()
		check(id=="" and host.assignment=="" and host.records.is_empty(),"No prerequisites")
		var d := host.design
		for kit: String in ["port","solar","radio","lander"]:
			act("attach",{"kind":kit,"revision":d.revision},2)
			if kit=="lander":
				act("load_lander",{"id":Assembly.kit(d,kit).id,"payload":freight},2)
			act("release",{},2)
		print("Free flight · ",freight)
		act("launch",{"revision":d.revision,"guided":true})
		f = host.flight
		check(f!=null and Link.valid_snapshot(host.snapshot()),"Ready for free flight")
		if f:
			check(f.s.expedition.cargo==freight and not Flight.Expedition.practice(f.s),"A real flight, separate from the lab")

	func fly() -> void:
		for item: String in Assembly.FREIGHT:
			if item=="empty": continue
			freight = item
			reach_oru("")
			if failures: return
			landing(operations)
			if failures: return
			come_home("")
			if failures: return
			var reloaded := Session.new(folder)
			check(host.outpost==Outpost.initial() and reloaded.outpost==host.outpost,"No campaign delivery")
			check(host.records.is_empty() and reloaded.records.is_empty(),"No free-flight mission credits")


func _initialize() -> void:
	var pilot := Builder.new()
	pilot.fly()
	print(pilot.count," free flight checks: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
