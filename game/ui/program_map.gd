# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each seat can browse the dependency graph without changing the crew's
## assignment. Selection remains local until the host prepares a vehicle.
const Program := preload("res://game/model/program.gd")
const UI := preload("res://game/ui/surface.gd")
const Art := preload("res://game/ui/art.gd")
const LOCATIONS := {
	"hop":Vector2(103,173), "edge":Vector2(299,173), "arc":Vector2(495,173), "orbit":Vector2(691,173),
	"polar":Vector2(126,324), "relay":Vector2(406,324), "eva":Vector2(691,324),
	"imager":Vector2(100,476), "station":Vector2(320,476), "service":Vector2(537,476), "oru":Vector2(750,476),
	"supply":Vector2(127,629), "rescue":Vector2(321,629), "land":Vector2(686,629),
}
const MUTED_LINE := Color("36506d")
const MIST := Color("b8cce1")
const PAD := Color("102038")
const READY := Color("8fdfff")
var selected := ""


func open(state: Dictionary, next: bool = false) -> void:
	selected = state.assignment if state.assignment!="" and not next else Program.next_flight(state.records)


func draw(c: UI) -> void:
	var state := c.link.state
	var records: Dictionary = state.records
	Art.stars(c,Rect2(0,0,870,741),260,3629)
	for r in [371.0,406.0,449.0]:
		c.draw_arc(Vector2(81,788),r,-1.47,-0.047,120,Color("26395655"),1.0,true)
	c.draw_arc(Vector2(683,640),114,-2.62,0.64,100,Color("37527768"),1.0,true)
	c.draw_arc(Vector2(683,640),129,-2.96,0.68,100,Color("3752774e"),1.0,true)
	Art.logo(c,Vector2(51,46),1.1)
	c.label(91,55,"Flight program",30,UI.PAPER,true)
	c.label(355,53,"%02d / 14  recovered" % records.size(),16,UI.SEA,true)
	for j in range(14):
		c.box(Rect2(528+j*21,42,16,6),UI.SEA if j<records.size() else UI.EDGE,3)
	c.label(33,102,"Choose a mission to see the route, crew jobs and rewards.",16,MIST)
	c.button("free_flight",Rect2(878,24,179,44),"Free flight",UI.FIELD,c.link.seat==1,16,"Open the unrestricted hangar.")
	c.button("hangar_view",Rect2(1068,24,184,44),"Back to hangar",UI.FIELD,true,16)
	c.line(873,87,873,726,Color("2a425baa"))
	var hover := ""
	for id: String in LOCATIONS:
		if c.hot("brief:"+id,Rect2(LOCATIONS[id]-Vector2(87,39),Vector2(174,100)),Program.FLIGHTS[id].goal):
			hover = id
	for id: String in LOCATIONS:
		for before: String in Program.FLIGHTS[id].needs:
			path(c,before,id,records)
	for id: String in LOCATIONS:
		badge(c,id,records,hover==id)
	info(c,records)
	for spec: Array in [[39,UI.SEA,"Recovered"],[210,READY,"Ready"],[339,MUTED_LINE,"Locked"],[469,UI.GOLD,"Selected"]]:
		c.draw_circle(Vector2(spec[0],721),5,spec[1],true,-1,true)
		c.label(spec[0]+14,726,spec[2],14,MIST)
	if state.assignment!="":
		c.label(600,726,"Current    "+Program.number(state.assignment)+"   "+Program.FLIGHTS[state.assignment].name,14,UI.GOLD,true,245,HORIZONTAL_ALIGNMENT_RIGHT)
	c.footer(state.program_error if state.program_error!="" else "Both seats can browse. The host chooses the flight. Earn each award by returning safely.")


func path(c: UI, before: String, after: String, records: Dictionary) -> void:
	var a: Vector2 = LOCATIONS[before]
	var b: Vector2 = LOCATIONS[after]
	var horizontal := a.y==b.y
	var active := after==selected or before==selected
	var line_color := UI.SEA if after in records else (READY if before in records else MUTED_LINE)
	if active: line_color = UI.GOLD
	var points := PackedVector2Array()
	if horizontal:
		for j in range(41):
			points.append(a.lerp(b,j/40.0))
	else:
		# Rounded shared routes stay clear of labels below each patch.
		var y := a.y+79.0
		a.y += 65
		b.y -= 34
		var d := signf(b.x-a.x)
		var inset := minf(13.0,absf(b.x-a.x)*0.25)
		var start := Vector2(a.x+d*inset,y)
		var end := Vector2(b.x-d*inset,y)
		for j in range(13):
			points.append(a.bezier_interpolate(Vector2(a.x,y),Vector2(a.x,y),start,j/12.0))
		for j in range(1,21):
			points.append(start.lerp(end,j/20.0))
		for j in range(1,19):
			points.append(end.bezier_interpolate(Vector2(b.x,y),Vector2(b.x,y),b,j/18.0))
	c.draw_polyline(points,Color(line_color,0.88 if active else 0.66),2.3 if active else 1.5,true)
	if horizontal and before in records or active:
		var ratio := fposmod(c.clock*0.36,1.0)
		var index := floori(ratio*(points.size()-1))
		c.draw_circle(points[index],3,line_color,true,-1,true)
	if horizontal:
		var mid := a.lerp(b,0.5)
		c.draw_polyline(PackedVector2Array([mid+Vector2(-4,-5),mid+Vector2(2,0),mid+Vector2(-4,5)]),line_color,2,true)


func badge(c: UI, id: String, records: Dictionary, hovered: bool) -> void:
	var p: Vector2 = LOCATIONS[id]
	var earned := id in records
	var ready := Program.available(id,records)
	var chosen := selected==id
	var tint := UI.SEA if earned else (READY if ready else MUTED_LINE)
	if chosen:
		tint = UI.GOLD
		c.draw_circle(p,41+1.6*sin(c.clock*2.7),Color(UI.GOLD,0.09),true,-1,true)
		c.draw_arc(p,38,-1.30,4.52,80,tint,1.4,true)
	c.draw_circle(p,32,Color("193251") if ready or chosen else PAD,true,-1,true)
	c.draw_circle(p,32,UI.PAPER if hovered else tint,false,2.1,true)
	c.draw_circle(p,28,Color(tint,0.16),false,1,true)
	insignia(c,p,id)
	if not ready and not chosen and not hovered:
		c.draw_circle(p,28,Color("08122267"),true,-1,true)
	if earned:
		var q := p+Vector2(23,-22)
		c.draw_circle(q,10,UI.SEA,true,-1,true)
		c.draw_polyline(PackedVector2Array([q+Vector2(-4,0),q+Vector2(-1,4),q+Vector2(5,-3)]),UI.BG,2.2,true)
	elif not ready:
		var q := p+Vector2(24,-22)
		c.draw_circle(q,10,PAD,true,-1,true)
		c.draw_arc(q-Vector2(0,1.5),3,PI,TAU,16,UI.MUTED,1.6,true)
		c.box(Rect2(q-Vector2(4,1),Vector2(8,6)),UI.MUTED,1)
	var caption: String = Program.number(id)+"   "+Program.FLIGHTS[id].name
	c.centered(Rect2(p+Vector2(-93,39),Vector2(186,23)),caption,15,UI.GOLD if chosen else (UI.PAPER if ready or hovered else UI.MUTED))


func insignia(c: UI, at: Vector2, id: String) -> void:
	c.draw_set_transform(at,0,Vector2.ONE*1.35)
	var center := Vector2.ZERO
	match id:
		"hop": Art.equipment(c,"chute",center)
		"edge":
			c.draw_set_transform(at,0.46,Vector2.ONE*1.25)
			Art.part(c,"nose",Rect2(-5,-17,10,10))
			Art.part(c,"tank",Rect2(-5,-7,10,16))
			Art.part(c,"engine",Rect2(-4,9,8,7))
			c.line(-9,-5,-9,10,UI.SKY,1.6)
			c.line(9,3,9,14,UI.SEA,1.6)
		"arc":
			c.draw_arc(Vector2(0,7),14,-PI,-0.14,36,UI.GOLD,2.0,true)
			c.draw_arc(Vector2(0,44),38,-1.98,-1.16,32,UI.SKY,3.8,true)
			c.draw_circle(Vector2(5,-6),3,UI.PAPER,true,-1,true)
		"orbit","polar","oru":
			if id=="oru": Art.moon(c,center,12.7)
			else: Art.planet(c,center,11.3)
			c.draw_set_transform(at,1.57 if id=="polar" else -0.5,Vector2(1.34,0.71))
			c.draw_arc(center,17,-0.57,3.8,48,UI.GOLD,2,true)
			c.draw_set_transform(at,1.57 if id=="polar" else -0.5,Vector2.ONE)
			c.draw_circle(Vector2(21.3,-4.9),3.7,UI.PAPER,true,-1,true)
		"eva":
			c.draw_circle(center,14,UI.PAPER,true,-1,true)
			c.draw_circle(Vector2(0,2),11,UI.FIELD,true,-1,true)
			c.draw_arc(Vector2(0,3),9,3.56,5.97,24,UI.GOLD,3,true)
			c.draw_circle(Vector2(-4,-2),2,UI.PAPER,true,-1,true)
			c.line(-7,13,7,13,UI.SEA,3)
		"relay","imager":
			c.draw_set_transform(at,-0.5,Vector2.ONE*1.38)
			Art.equipment(c,"solar",center)
			if id=="imager":
				c.draw_circle(center,6,UI.PAPER,true,-1,true)
				c.draw_circle(center,4,UI.BG,true,-1,true)
				c.draw_circle(center,2,UI.SEA,true,-1,true)
			else:
				c.draw_arc(Vector2(0,-6),8,3.9,5.53,18,UI.SEA,2,true)
				c.draw_circle(Vector2(0,-7),2,UI.PAPER,true,-1,true)
		"station":
			c.draw_set_transform(at,-0.45,Vector2.ONE)
			Art.equipment(c,"solar",Vector2(0,9))
			Art.equipment(c,"solar",Vector2(0,-9))
			c.box(Rect2(-4,-19,8,38),UI.PAPER,3)
			c.line(-19,0,19,0,UI.GOLD,4)
			c.draw_circle(center,5,Art.SILVER,true,-1,true)
		"service": Art.equipment(c,"arm",center)
		"supply": Art.equipment(c,"bay",center)
		"rescue":
			c.draw_circle(center,14,Color("c24944"),true,-1,true)
			c.line(-9,0,9,0,UI.PAPER,6)
			c.line(0,-9,0,9,UI.PAPER,6)
		"land": Art.equipment(c,"lander",center)
	c.draw_set_transform(Vector2.ZERO)


func info(c: UI, records: Dictionary) -> void:
	var item: Dictionary = Program.FLIGHTS[selected]
	var ready := Program.available(selected,records)
	var host := c.link.seat==1
	var x := 899.0
	var status := "RECOVERED" if selected in records else ("AVAILABLE" if ready else "LOCKED")
	c.label(x,119,"MISSION   "+Program.number(selected),15,UI.GOLD,true)
	c.label(x,119,status,14,UI.SEA if selected in records else UI.MUTED,true,343,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,167,item.name,29,UI.PAPER,true)
	c.paragraph(x,202,342,item.goal,17,UI.PAPER,23)
	c.label(x,293,"WHY IT WORKS",13,UI.SKY,true)
	c.paragraph(x,319,342,item.why,16,MIST,21)
	c.label(x,420,"FLY TOGETHER",13,UI.SKY,true)
	c.paragraph(x,447,342,item.crew,16,MIST,21)
	c.line(x,512,x+343,512)
	c.label(x,540,"BEFORE THIS FLIGHT",13,UI.MUTED,true)
	if item.needs.is_empty():
		c.label(x,570,"Start here. No flight experience needed.",15,UI.PAPER)
	else:
		for i in range(item.needs.size()):
			var id: String = item.needs[i]
			var rect := Rect2(x,549+i*24,342,24)
			var hover := c.hot("need:"+id,rect)
			c.label(x,rect.position.y+18,Program.number(id)+"   "+Program.FLIGHTS[id].name,15,UI.GOLD if hover else UI.PAPER,true)
			c.label(x,rect.position.y+18,"Done" if id in records else "View  ›",14,UI.SEA if id in records else UI.MUTED,true,342,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,624,"AFTER RECOVERY",13,UI.MUTED,true)
	c.label(x,649,item.award,15,UI.SEA,true,348)
	var title := "Fly again" if selected in records else "Prepare flight"
	if not host: title = "Host selects the flight"
	elif not ready: title = "Complete prerequisites"
	c.button("prepare",Rect2(x,673,346,52),title,UI.GOLD,host and ready,18)
