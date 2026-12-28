# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Validate the actual graph, map layout and flight guide together.
## Inserting a mission never requires changing an index or count here.
const Map := preload("res://game/ui/program_map.gd")
const Program := Map.Program
const Lessons := preload("res://game/ui/mission_panel.gd")
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",message)
		failures += 1


func keyboard() -> void:
	var map := Map.new()
	var all := {}
	for page: String in Map.PAGES:
		map.switch_page(page,{})
		check(map.selected in map.locations,"first selection on "+page)
		for start: String in map.locations:
			var queue := [start]
			var seen := {}
			while not queue.is_empty():
				var id: String = queue.pop_front()
				if id in seen: continue
				seen[id] = true
				for key: Vector2 in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN]:
					map.selected = id
					map.neighbour(key)
					queue.append(map.selected)
			check(seen.size()==map.locations.size(),"arrow keys reach every node from "+start+" on "+page)
			all[start] = true
			for dep: String in Program.FLIGHTS[start].needs:
				var target := Map.new()
				target.choose(dep)
				check(dep==target.selected and dep in target.locations,"prerequisite "+dep+" for "+start)
	for id: String in Program.FLIGHTS: check(id in all,"map includes "+id)


func program() -> void:
	var records := {}
	var names := {}
	var guide := FileAccess.get_file_as_string("res://mission-series.md")
	for id: String in Program.FLIGHTS:
		var task: Dictionary = Program.FLIGHTS[id]
		check(id in Lessons.QUESTIONS and Lessons.QUESTIONS[id].size()==5,"prediction in "+id)
		check(not task.name.left(1).is_valid_int() and task.name not in names,"unique named mission "+id)
		names[task.name] = id
		var text: String = "| "+task.name+" | "
		var row := ""
		for line: String in guide.split("\n"):
			if not line.begins_with(text): continue
			row = line.get_slice("|",2).strip_edges()
			break
		var needs := PackedStringArray()
		for dep: String in task.needs: needs.append(Program.FLIGHTS[dep].name)
		var expected := "Start here" if needs.is_empty() else " and ".join(needs)
		var hint := Program.unlock_hint(id,{})
		check(hint=="" if needs.is_empty() else hint=="Complete "+expected+" to unlock "+task.name+".","name the open branches for "+id)
		if needs.size()==2:
			var partial := {task.needs[0]:true}
			check(Program.unlock_hint(id,partial)=="Complete "+needs[1]+" to unlock "+task.name+".","omit finished prerequisite for "+id)
		needs.reverse()
		check(row==expected or (needs.size()>1 and row==" and ".join(needs)),"guide prerequisites for "+task.name)
	# Out-of-order definitions should not affect eligibility.
	var reverse := Program.FLIGHTS.keys()
	reverse.reverse()
	for i in range(reverse.size()):
		var before := records.size()
		for id: String in reverse:
			if id not in records and Program.available(id,records): records[id] = true
		if records.size()==before: break
	check(records.size()==Program.FLIGHTS.size(),"all paths unlock without cycles")
	for id: String in Program.FLIGHTS:
		for dep: String in Program.FLIGHTS[id].needs:
			var missing := records.duplicate()
			missing.erase(dep)
			check(not Program.available(id,missing),"requires "+dep+" before "+id)
	var branch := {"hop":true,"edge":true,"arc":true,"orbit":true,"eva":true}
	check(Program.next_flight(branch,"eva")=="oru","keep lunar branch despite open polar branch")
	branch.relay = true
	branch.station = true
	branch.oru = true
	branch.land = true
	branch.platform = true
	check(Program.next_flight(branch,"depot")=="depot","return to incomplete shipment")
	branch.depot = true
	branch.truss = true
	check(Program.next_flight(branch,"depot")=="pier","skip completed truss after combined delivery")


func _initialize() -> void:
	keyboard()
	program()
	print(checks," branch and flight guide checks: ",failures," failures")
	quit(1 if failures else 0)
