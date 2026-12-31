# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A navigation grid, deliberately blank except for flight paths and
## observations. The pin belongs to this seat until the navigator sets it.
const UI := preload("res://game/ui/surface.gd")
const Moon := preload("res://game/model/lunar_atlas.gd")
const Course := Moon.Course
const Lander := preload("res://game/model/lander.gd")
const Orbit := Course.Orbit
const INK := Color("07172af9")
const MERIDIAN := Color("263f5a")
var plot := Rect2()
var pin := {}
var page := 0
var dragging := false


static func available(s: Dictionary) -> bool:
	return s.body==Orbit.MOON and "lander" in s.ops.kits and not s.ops.lander_gone and s.lander.is_empty() \
		and s.ops.state=="" and s.mode=="manual" and not s.impacted and Orbit.stable(s)


func open(v) -> void:
	var nav: Dictionary = v.s.get("oru",{})
	pin = nav.get("target",{}).duplicate()
	if pin.is_empty() and Course.follows_beacon(v.s) and "region" in v.s.expedition:
		pin = v.s.expedition.region.point.duplicate()
	page = 0
	dragging = false


func location(fix: Dictionary) -> Vector2:
	return plot.position+plot.size*Vector2(0.5+fix.lon/360000.0,0.5-fix.lat/180000.0)


func select_point(p: Vector2, chart: Dictionary) -> void:
	var uv := ((p-plot.position)/plot.size).clamp(Vector2.ZERO,Vector2.ONE)
	pin = Course.fix((0.5-uv.y)*180.0,(uv.x-0.5)*360.0)
	var closest := 9.0
	for entry: Dictionary in chart.places:
		var d := p.distance_to(location(entry.point))
		if d<closest:
			pin = entry.point.duplicate()
			closest = d


func pointer(v, event: InputEvent) -> bool:
	if Course.follows_beacon(v.s): return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and plot.grow(3).has_point(event.position):
			dragging = true
			v.pressed_id = ""
		if dragging:
			select_point(event.position,v.link.state.moon)
			dragging = event.pressed
			return true
	if dragging and event is InputEventMouseMotion:
		select_point(event.position,v.link.state.moon)
		return true
	return false


func key(v, code: Key, echo: bool) -> void:
	if not echo and code in [KEY_ESCAPE,KEY_G]: v.toggle_drawer("")
	if not echo and code in [KEY_ENTER,KEY_KP_ENTER]: press(v,"set")
	if Course.follows_beacon(v.s): return
	var step := 0.001 if Input.is_key_pressed(KEY_SHIFT) else (0.05 if Input.is_key_pressed(KEY_ALT) else 1.0)
	var d := Vector2(int(code==KEY_RIGHT)-int(code==KEY_LEFT),int(code==KEY_UP)-int(code==KEY_DOWN))
	if d==Vector2.ZERO: return
	if pin.is_empty(): pin = Course.at(v.s)
	pin = Course.fix(pin.lat*0.001+d.y*step,pin.lon*0.001+d.x*step)


func press(v, op: String) -> void:
	var chart: Dictionary = v.link.state.moon
	if op=="back":
		v.toggle_drawer("")
		return
	if op=="older" or op=="newer":
		page = clampi(page+(1 if op=="older" else -1),0,maxi(0,ceili(chart.places.size()/3.0)-1))
		return
	if Course.follows_beacon(v.s): return
	if op.begins_with("pin_"):
		var i := int(op.trim_prefix("pin_"))
		if i>=0 and i<chart.places.size(): pin = chart.places[i].point.duplicate()
		return
	if op not in ["direct","set"] or not v.owns_systems(): return
	if op=="set" and pin.is_empty(): return
	if op=="direct": pin = {}
	if pin.is_empty():
		v.link.send({"op":"clear_landing"})
	else:
		v.link.send({"op":"aim_landing","latitude":pin.lat*0.001,"longitude":pin.lon*0.001})
	v.toggle_drawer("")


func track(v, axis: Dictionary, radial: Dictionary, color: Color) -> void:
	var tangent := Course.cross(axis,radial)
	var previous := Vector2.INF
	for step in 241:
		var a := TAU*step/240.0
		var point := {}
		for key_name: String in Course.AXES:
			point[key_name] = cos(a)*radial[key_name]+sin(a)*tangent[key_name]
		var current := location(Course.at(point))
		# Longitude jumps at a pole as well as at the date line. Joining
		# those samples draws a spurious east-west leg across the chart.
		if absf(current.x-previous.x)<plot.size.x*0.18:
			v.draw_line(previous,current,color,1.8,true)
		previous = current


func grid(v, normal: Dictionary) -> void:
	v.box(plot,Color("0a2039"),6,UI.EDGE)
	for i in 13:
		var x := plot.position.x+plot.size.x*i/12.0
		v.line(x,plot.position.y,x,plot.end.y,UI.EDGE if i==6 else MERIDIAN)
		if i%2==0:
			v.centered(Rect2(x-30,plot.end.y+3,60,21),"%d°" % ((i-6)*30),12,UI.MUTED,false)
	for i in 7:
		var y := plot.position.y+plot.size.y*i/6.0
		v.line(plot.position.x,y,plot.end.x,y,UI.EDGE if i==3 else MERIDIAN)
		v.label(plot.position.x-40,y+4,"%d°" % ((3-i)*30),12,UI.MUTED,false,32,HORIZONTAL_ALIGNMENT_RIGHT)
	if not pin.is_empty():
		var aim := Course.direction(pin)
		var heading := Course.node(aim,normal)
		track(v,Course.unit(Course.cross(heading,aim)),heading,Color("d79f4e"))
	track(v,normal,Course.unit(v.s),UI.SKY)
	for entry: Dictionary in v.link.state.moon.places:
		var dot := location(entry.point)
		v.draw_circle(dot,6,UI.BG,true,-1,true)
		v.draw_circle(dot,4,UI.SEA,true,-1,true)
	var ship := location(Course.at(v.s))
	v.draw_circle(ship,7,UI.SKY,true,-1,true)
	v.draw_circle(ship,3,UI.BG,true,-1,true)
	if pin.is_empty(): return
	var marker := location(pin)
	if absf(pin.lat)==90000:
		# Every longitude meets here. Put the cross on the approaching
		# meridian, keeping the stored fix canonical at longitude zero.
		marker.x = location(Course.at(Course.node(Course.direction(pin),normal))).x
	v.draw_arc(marker,10,0,TAU,32,UI.GOLD,2.1,true)
	for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.UP,Vector2.LEFT]:
		v.draw_line(marker+axis*6,marker+axis*15,UI.GOLD,1.7,true)


func draw(v) -> void:
	var chart: Dictionary = v.link.state.moon
	var coupled := Course.follows_beacon(v.s)
	var can_plot: bool = v.owns_systems() and not coupled
	v.regions.clear()
	v.ui_rects.clear()
	var card := Rect2(Vector2.ZERO,Vector2(minf(v.size.x-32,1160),minf(v.size.y-32,684)))
	card.position = ((v.size-card.size)*0.5).round()
	var x := card.position.x
	var y := card.position.y
	var side := card.end.x-321
	var width := side-x-92
	var bottom := card.end.y
	plot = Rect2(x+60,y+103,width,minf(width*0.5,card.size.y-258))
	v.draw_rect(Rect2(Vector2.ZERO,v.size),Color("0109168c"))
	v.plate(card,INK)
	v.label(x+25,y+42,"Land on Oru",26,UI.PAPER,true)
	var subtitle := "This delivery follows the outpost beacon." if coupled else "Choose a coordinate in orbit. Surface readings come from the crew on the ground."
	v.label(x+26,y+69,subtitle,14,UI.MUTED)
	v.button("landing:back",Rect2(card.end.x-132,y+18,112,36),"Close   G",UI.FIELD,true,14)
	var normal := Lander.orbital_normal(v.s)
	grid(v,normal)
	var row := plot.end.y+49
	for item: Array in [[0,"Current orbit",UI.SKY],[148,"Landing orbit",UI.GOLD],[302,"Visited",UI.SEA]]:
		v.draw_circle(Vector2(plot.position.x+item[0],row-5),4,item[2],true,-1,true)
		v.label(plot.position.x+item[0]+12,row,item[1],14,UI.PAPER)
	var hint := "Click or drag a pin. Arrow keys move 1°. Hold Shift for 0.001°."
	if coupled: hint = "Fly a survey mission to explore a different landing site."
	v.paragraph(plot.position.x,row+31,width,hint,14,UI.MUTED,19)
	var margin := Lander.margin(v.s,pin)
	var caution := margin<0.0
	var advice := "Allows for a steep approach and the flight back to the orbiter."
	if caution:
		advice = "Lower the orbit to save fuel for the return." if coupled else "Risk of stranding the crew. Lower the orbit or choose a pin nearer the blue line."
	var color := UI.GOLD if caution else UI.SEA
	v.label(plot.position.x,row+64,"Estimated return margin   ·   %+.0f m/s" % margin,16,color,true)
	v.paragraph(plot.position.x,row+86,width,advice,14,UI.MUTED,18)
	v.line(side-17,y+85,side-17,bottom-22,UI.EDGE)
	var active := Moon.entry_at(chart,pin)
	var name := "Direct descent" if pin.is_empty() else "Unexplored"
	if not active.is_empty(): name = Moon.name_for(Moon.region(chart.seed,pin))
	if coupled: name = "Outpost beacon"
	v.label(side,y+104,name,20,UI.GOLD,true,298)
	v.label(side,y+131,Course.coordinates(pin) if not pin.is_empty() else "Follow the current ground track",15,UI.PAPER)
	var tilt := 0.0 if pin.is_empty() else Course.inclination(normal,pin)
	var return_speed := sqrt(Orbit.LUNAR_MU/(Orbit.LUNAR_R+Lander.PARK))
	var cost: float = 2.0*(Orbit.metrics(v.s).vt+return_speed)*sin(tilt*0.5)
	v.label(side,y+164,"Change of plane",14,UI.MUTED)
	v.label(side+161,y+164,"%.1f°" % rad_to_deg(tilt),14,UI.PAPER,true,131,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(side,y+188,"Extra Δv both ways",14,UI.MUTED)
	v.label(side+147,y+188,"≈ %.0f m/s" % cost,15,UI.GOLD if cost>250 else UI.SEA,true,145,HORIZONTAL_ALIGNMENT_RIGHT)
	v.box(Rect2(side,y+202,292,5),UI.EDGE,2)
	v.box(Rect2(side,y+202,clampf(cost/535,0,1)*292,5),UI.GOLD if cost>250 else UI.SEA,2)
	var guidance := "Farther from the blue track, Lark uses more fuel to turn. It must turn again to meet the orbiter."
	if not active.is_empty():
		var slope := Moon.slope(Moon.region(chart.seed,pin))
		guidance = "%.1f° slope on last visit. " % slope + ("Allow extra fuel for a slower touchdown." if slope>=3 else "Gentle approach. Save fuel for the turn back.")
	v.paragraph(side,y+230,294,guidance,14,UI.MUTED,19)
	v.label(side,y+301,"Landing log   ·   "+str(chart.places.size()),16,UI.PAPER,true)
	if chart.places.size()>3:
		v.button("landing:older",Rect2(side+207,y+278,39,30),"‹",UI.FIELD,page*3+3<chart.places.size())
		v.button("landing:newer",Rect2(side+253,y+278,39,30),"›",UI.FIELD,page>0)
	if chart.places.is_empty(): v.label(side,y+338,"No landings recorded yet.",14,UI.MUTED)
	for n in 3:
		var i: int = chart.places.size()-1-page*3-n
		if i<0: break
		var entry: Dictionary = chart.places[i]
		var place := Moon.name_for(Moon.region(chart.seed,entry.point))
		v.button("landing:pin_"+str(i),Rect2(side,y+318+n*38,292,33),place,UI.SEA if Course.same(pin,entry.point) else UI.FIELD,not coupled,14,Course.coordinates(entry.point))
	if can_plot:
		v.button("landing:direct",Rect2(side,bottom-61,111,40),"Fly direct",UI.FIELD,true,14,"Clear the pin and brake on separation.")
		v.button("landing:set",Rect2(side+121,bottom-61,171,40),"Set course   ↵",UI.GOLD,not pin.is_empty(),15,"The pilot still separates Lark.")
	else:
		var status := "Your crewmate sets the course."
		if coupled: status = "Beacon synced." if v.s.expedition.synced else "Sync the fix before separation."
		v.paragraph(side,bottom-46,294,status,14,UI.SEA,18)
