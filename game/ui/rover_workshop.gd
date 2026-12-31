# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each seat can inspect the live vehicle and run local tests. A change
## to a shared part still requires the reservation on Lark.
const UI := preload("res://game/ui/surface.gd")
const Assembly := UI.Assembly
const Studio := preload("res://game/world/rover_studio.gd")
const Kit := Assembly.TrailKit
var scene: Studio
var selected := "drive"
var id := -1
var reset_until := -1.0
var reset_revision := -1


func open(c: UI) -> void:
	var lander: Dictionary = c.link.state.design.get("lander",{})
	if lander.get("payload")!="scout" or scene: return
	id = int(lander.id)
	c.focus_id = ""
	scene = Studio.new()
	c.add_child(scene)
	scene.start()
	c.scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var parts: Dictionary = lander.get("rover_kit",Kit.STOCK)
	selected = "drive"
	for slot: String in Kit.SLOTS:
		if slot not in parts:
			selected = slot
			break


func close(c: UI) -> void:
	if not scene: return
	scene.queue_free()
	scene = null
	c.scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	c.focus_id = ""
	reset_until = -1.0


func current(c: UI) -> bool:
	var lark: Dictionary = c.link.state.design.get("lander",{})
	return lark.get("id")==id and lark.get("payload")=="scout"


func owned(c: UI) -> bool:
	return c.link.state.locks.get(str(id))==c.link.seat


func fit(c: UI, slot: String, part: String) -> void:
	if not owned(c) or not current(c): return
	reset_until = -1.0
	selected = "drive" if slot=="frame" else slot
	c.link.send({"op":"rover_part","id":id,"slot":slot,"part":part,"revision":c.link.state.design.revision})


func press(c: UI, action: String) -> void:
	if not scene or not current(c): return
	var option := action.get_slice(":",2)
	match action.get_slice(":",1):
		"close": close(c)
		"reset":
			scene.reset_camera()
			scene.render_target_update_mode = SubViewport.UPDATE_ONCE
		"brake": scene.brake()
		"mass": scene.change(scene.setup_parts,not scene.ballast)
		"take": c.link.send({"op":"reserve","id":id})
		"release":
			reset_until = -1.0
			if owned(c): c.link.send({"op":"release"})
		"clear":
			if reset_until<c.clock or reset_revision!=c.link.state.design.revision:
				reset_until = c.clock+4.0
				reset_revision = c.link.state.design.revision
			else: fit(c,"frame","")
		"fit": fit(c,option,action.get_slice(":",3))
		"remove": fit(c,option,"")


func key(c: UI, code: Key) -> void:
	if code==KEY_ESCAPE: close(c)
	elif code==KEY_C: press(c,"trail:reset")
	elif code==KEY_R: press(c,"trail:release" if owned(c) else "trail:take")
	elif code==KEY_B: scene.brake()
	elif code==KEY_G and Kit.valid(scene.setup_parts) and not scene.testing: press(c,"trail:mass")
	elif code in [KEY_DELETE,KEY_BACKSPACE]: fit(c,selected,"")
	elif code>=KEY_1 and code<=KEY_5:
		var slot: String = Kit.SLOTS[code-KEY_1]
		var list: Array = Kit.CHOICES[slot]
		var next := (list.find(scene.setup_parts.get(slot,""))+1)%list.size()
		fit(c,slot,list[next])


func draw(c: UI) -> void:
	var design: Dictionary = c.link.state.design
	var parts: Dictionary = design.lander.get("rover_kit",Kit.STOCK)
	var complete := Kit.valid(parts)
	var editing := owned(c)
	var kg := Kit.mass(parts)
	scene.change(parts,scene.ballast and complete)
	c.label(30,46,"Build Trail",28,UI.PAPER,true)
	c.label(30,72,"Lark   /   Two-seat surface rover",15,UI.MUTED)
	c.label(394,47,"%.0f kg" % kg,23,UI.SEA,true)
	c.label(394,71,"Launch cargo",13,UI.MUTED)
	if complete and Assembly.check(design)=="":
		c.label(562,47,"%.0f m/s" % Assembly.ideal_delta_v(design),23,UI.PAPER,true)
		c.label(562,71,"Carrier Δv",13,UI.MUTED)
	else:
		c.label(562,47,"%d / 5" % parts.size(),23,UI.PAPER,true)
		c.label(562,71,"Parts fitted",13,UI.MUTED)
	var confirmation: bool = reset_until>=c.clock and reset_revision==design.revision
	if editing:
		c.button("trail:release",Rect2(704,26,151,42),"Release Lark   R",UI.FIELD,true,15)
		c.button("trail:clear",Rect2(867,26,166,42),"Clear parts?" if confirmation else "Strip to frame",Color("713a3b") if confirmation else UI.FIELD,not parts.is_empty(),15)
	else:
		var free_lark: bool = not str(id) in c.link.state.locks
		c.button("trail:take",Rect2(807,26,226,42),"Reserve Lark   R" if free_lark else "Crew editing",UI.SEA if free_lark else UI.FIELD,free_lark,15)
	c.button("trail:close",Rect2(1045,26,207,42),"Back to rocket   Esc",UI.FIELD,true,16)
	c.draw_texture_rect(scene.get_texture(),Studio.DISPLAY,false)
	c.draw_rect(Studio.DISPLAY,UI.EDGE,false)
	c.button("trail:reset",Rect2(43,114,105,34),"Reset   C",UI.FIELD,true,14)
	c.label(484,137,"Drag to rotate   ·   Scroll to zoom",14,UI.PAPER,false,278,HORIZONTAL_ALIGNMENT_RIGHT)
	c.box(Rect2(806,98,446,630),UI.PANEL,13,UI.EDGE)
	c.label(825,132,"Chassis    ·    %.0f kg" % Kit.FRAME_KG,18,UI.PAPER,true)
	c.label(1051,132,"%d of 5 fitted" % parts.size(),15,UI.SEA if complete else UI.GOLD,true,180,HORIZONTAL_ALIGNMENT_RIGHT)
	var inspect := ""
	for i in Kit.SLOTS.size():
		var slot: String = Kit.SLOTS[i]
		var y := 151.0+91*i
		var choices: Array = Kit.CHOICES[slot]
		var installed: String = parts.get(slot,"")
		c.line(825,y,1232,y,UI.EDGE)
		c.label(825,y+27,"%d    %s" % [i+1,Kit.NAMES[slot]],16,UI.PAPER,true)
		c.label(1056,y+27,"%.0f kg" % Kit.PARTS[installed].kg if installed!="" else "Empty",14,UI.SEA if installed!="" else UI.GOLD,true,176,HORIZONTAL_ALIGNMENT_RIGHT)
		var width := 369.0/choices.size()
		for j in choices.size():
			var pick: String = choices[j]
			var key_name := "trail:fit:"+slot+":"+pick
			var rect := Rect2(825+width*j,y+38,width-7,39)
			var part: Dictionary = Kit.PARTS[pick]
			c.button(key_name,rect,part.name,UI.SEA if pick==installed else UI.FIELD,editing,14)
			if rect.has_point(c.get_local_mouse_position()) or c.focus_id==key_name: inspect = pick
		c.button("trail:remove:"+slot,Rect2(1194,y+38,38,39),"×",UI.FIELD,editing and installed!="",19,"Remove "+Kit.NAMES[slot].to_lower())
	if inspect=="": inspect = parts.get(selected,"")
	c.line(825,607,1232,607,UI.EDGE)
	if inspect=="":
		c.label(825,637,"Choose a part",17,UI.GOLD,true)
		c.paragraph(825,663,402,"Hover for weight and performance. Fit each assembly or use keys 1–5 to cycle the options.",15,UI.PAPER,21)
	else:
		var part: Dictionary = Kit.PARTS[inspect]
		c.label(825,637,"%s    ·    %.0f kg" % [part.name,part.kg],17,UI.GOLD,true)
		c.paragraph(825,663,402,part.info,15,UI.PAPER,21)
	draw_test(c,complete)
	c.footer("Parts are shared. Your camera and brake test are local. Release Lark to let your partner edit." if editing else "Watching the shared build. Test the brakes any time. Reserve Lark to change parts.")


func draw_test(c: UI, complete: bool) -> void:
	var r := scene.test_car
	c.box(Rect2(27,603,755,125),UI.PANEL,11,UI.EDGE)
	c.label(46,634,"Brake test",18,UI.PAPER,true)
	c.label(164,634,"5 m/s   ·   Oru gravity   ·   two crew",14,UI.MUTED)
	c.button("trail:mass",Rect2(429,616,180,36),"Remove load   G" if scene.ballast else "Add 285 kg   G",UI.FIELD,complete and not scene.testing,14,"Test a habitat pallet on the rack. This does not change launch mass.")
	c.button("trail:brake",Rect2(619,616,145,36),"Braking" if scene.testing else "Test stop   B",UI.GOLD,complete and not scene.testing,15)
	if not complete:
		c.label(46,687,"Fit all five parts before testing the brakes or launching.",16,UI.GOLD,true)
		return
	var measured: bool = scene.testing or scene.elapsed>0
	var readout := [["Test mass","%.0f kg" % Studio.Rover.mass(r)],
		["Top speed","%.1f m/s" % Kit.part(r,"drive").speed],["Scan range","%.0f m" % Kit.part(r,"scanner").reach],
		["Speed" if scene.testing else "Braking time",("%.1f m/s" % r.speed if scene.testing else "%.2f s" % scene.elapsed) if measured else "—"],
		["Travel" if scene.testing else "Stopping distance","%.2f m" % r.odometer if measured else "—"]]
	for i in readout.size():
		var x := 46+143*i
		c.label(x,675,readout[i][0],14,UI.MUTED)
		c.label(x,706,readout[i][1],20,UI.SEA if i>=3 else UI.PAPER,true)
