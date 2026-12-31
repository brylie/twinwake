# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each seat can browse the dependency graph without changing the crew's
## assignment. Selection remains local until the host prepares a vehicle.
const Technology := preload("res://game/model/technology.gd")
const Program := preload("res://game/model/program.gd")
const UI := preload("res://game/ui/surface.gd")
const Art := preload("res://game/ui/art.gd")
const LOCATIONS := {
	"hop":Vector2(103,173), "edge":Vector2(299,173), "arc":Vector2(495,173), "orbit":Vector2(691,173),
	"polar":Vector2(126,324), "relay":Vector2(406,324), "eva":Vector2(691,324),
	"imager":Vector2(100,476), "station":Vector2(320,476), "service":Vector2(537,476), "oru":Vector2(750,476),
	"supply":Vector2(127,629), "rescue":Vector2(321,629), "land":Vector2(686,629),
}
const LUNAR := {
	"land":Vector2(135,184), "scout":Vector2(398,184), "platform":Vector2(135,336),
	"grid":Vector2(398,336), "habitat":Vector2(684,336), "crew":Vector2(585,487),
	"garden":Vector2(396,632), "sustain":Vector2(689,632)
}
const FREIGHT := {
	"platform":Vector2(122,186),"scout":Vector2(320,186),"grid":Vector2(515,186),"crew":Vector2(722,186),
	"depot":Vector2(122,342),"heavy":Vector2(320,342),"fuel":Vector2(515,342),
	"annex":Vector2(722,342),"returns":Vector2(722,514)
}
const WAYSTATION := {
	"platform":Vector2(151,187),"depot":Vector2(435,187),"truss":Vector2(715,187),
	"scout":Vector2(151,340),"pier":Vector2(435,340),"annex":Vector2(715,340),
	"ferry":Vector2(260,495),"courier":Vector2(610,495)
}
const PAGES := {"flight":LOCATIONS,"oru":LUNAR,"freight":FREIGHT,"waystation":WAYSTATION}
const TABS := {"flight":"Spaceflight","oru":"Oru outpost","freight":"Lunar freight","waystation":"Waystation"}
var page := "flight"
var locations := LOCATIONS
const MUTED_LINE := Color("36506d")
const MIST := Color("b8cce1")
const PAD := Color("102038")
const READY := Color("8fdfff")
var selected := ""


func open(state: Dictionary, next: bool = false) -> void:
	if state.assignment!="" and not next:
		choose(state.assignment)
		return
	var last: Dictionary = Program.Assembly.kit(state.design,"lander").get("manifest",{})
	if next and last.get("cache",false) and state.outpost.freight.cold>0 and Program.available("courier",state.records):
		choose("courier")
	else:
		choose(Program.next_flight(state.records,state.assignment))


func choose(id: String, stay: bool=false) -> void:
	selected = id
	# A shared milestone belongs to more than one map. Keep the crew
	# where they clicked. Links to off-page prerequisites open its map.
	if stay and id in locations: return
	if id in Program.Cargo.TERMINAL or id=="depot": page = "waystation"
	elif id in Program.Cargo.FREIGHT: page = "freight"
	elif id in LUNAR and id!="land": page = "oru"
	else: page = "flight"
	locations = PAGES[page]


func switch_page(name: String, records: Dictionary) -> void:
	page = name
	locations = PAGES[page]
	var candidates: Array = locations.keys()
	if page=="waystation": candidates = ["platform","depot"]+Program.Cargo.TERMINAL
	elif page=="freight": candidates = Program.Cargo.FREIGHT
	elif page=="oru": candidates.erase("land")
	for id: String in candidates:
		if id not in records and Program.available(id,records):
			selected = id
			return
	for id: String in candidates:
		if id not in records:
			selected = id
			return
	selected = {"flight":"land","oru":"sustain","freight":"heavy","waystation":"ferry"}[page]


func neighbour(direction: Vector2) -> void:
	# Keyboard navigation follows the visible layout, independent of
	# how the mission definitions happen to be ordered on disk.
	var best := INF
	var current: Vector2 = locations[selected]
	for id: String in locations:
		var offset: Vector2 = locations[id]-current
		var along := direction.dot(offset)
		var across := absf(direction.cross(offset))
		if along<32.0 or across>along*1.6: continue
		if along+across*1.2<best:
			best = along+across*1.2
			selected = id


func draw(c: UI) -> void:
	var state := c.link.state
	var records: Dictionary = state.records
	Art.stars(c,Rect2(0,0,870,741),260,3629)
	for r in [371.0,406.0,449.0]:
		c.draw_arc(Vector2(81,788),r,-1.47,-0.047,120,Color("26395655"),1.0,true)
	c.draw_arc(Vector2(683,640),114,-2.62,0.64,100,Color("37527768"),1.0,true)
	c.draw_arc(Vector2(683,640),129,-2.96,0.68,100,Color("3752774e"),1.0,true)
	Art.logo(c,Vector2(51,46),1.1)
	c.label(91,55,"Lunar missions" if state.get("lunar_start",false) else "Mission map",29,UI.PAPER,true)
	c.label(324,53,"%d / %d  milestones" % [records.size(),Program.FLIGHTS.size()],16,UI.SEA,true)
	var progress := 134.0/Program.FLIGHTS.size()
	for j in range(Program.FLIGHTS.size()):
		c.box(Rect2(499+j*progress,42,progress*0.73,6),UI.SEA if j<records.size() else UI.EDGE,2)
	var tech := "Technology    %d RP    T" % Technology.balance(records,state.research)
	if state.proposal!="": tech = "Crew suggestion    T"
	c.button("bench:tech",Rect2(651,24,195,44),tech,UI.FIELD if state.proposal=="" else UI.GOLD,true,15,"Open the technology tree to spend research points.")
	var tab := 0
	for key: String in TABS:
		c.button("program:"+key,Rect2(31+tab*169,83,160,36),TABS[key],UI.SEA if page==key else UI.FIELD,true,15)
		tab += 1
	c.button("campus",Rect2(708,83,138,36),"Campus    K",UI.FIELD,true,15)
	if state.assignment=="":
		c.button("return_program",Rect2(878,24,179,44),"Program hangar",UI.FIELD,c.link.seat==1,16,"Return to the crew’s program rocket and earned hardware.")
	else:
		c.button("free_flight",Rect2(878,24,179,44),"Free flight",UI.FIELD,c.link.seat==1,16,"Set this build aside and try any part in the sandbox.")
	c.button("hangar_view",Rect2(1068,24,184,44),"Back to hangar",UI.FIELD,true,16)
	c.line(873,87,873,726,Color("2a425baa"))
	var hover := ""
	for id: String in locations:
		if c.hot("brief:"+id,Rect2(locations[id]-Vector2(87,39),Vector2(174,100)),Program.FLIGHTS[id].goal):
			hover = id
	for id: String in locations:
		for before: String in Program.FLIGHTS[id].needs:
			if before in locations and (page!="freight" or id in Program.Cargo.PROJECTS): path(c,before,id,records)
	for id: String in locations:
		badge(c,id,records,hover==id)
	if page=="waystation":
		terminal(c,state)
	elif page=="freight":
		var d: Dictionary = state.outpost.freight
		c.box(Rect2(41,438,543,235),Color("0c1c33ec"),12,UI.EDGE)
		c.label(64,475,"Copper Ridge   ·   Survey recovered" if state.get("lunar_start",false) else "Across all flights",21,UI.PAPER,true)
		c.label(64,507,"%.0f kg fuel     ·     %d / 2 lab parts     ·     %d kg returned" % [d.fuel,d.parts.size(),d.returned*Program.Cargo.CASE_KG],16,UI.SEA,true)
		c.paragraph(64,543,490,"Pack two pallets together or make several trips. Each safe return counts toward every goal you worked on.",16,MIST,22)
		c.button("logistics:stock",Rect2(64,604,228,43),"Stores and projects",UI.FIELD,true,15)
		c.button("logistics:practice",Rect2(303,604,255,43),"Rehearse in Free flight",UI.FIELD,true,15)
		c.paragraph(622,620,207,"Optional branches stay open as the base grows.",14,MIST,20)
	elif page=="oru":
		var o: Dictionary = state.outpost
		var place: String = Program.Outpost.Ground.title(o.site,o) if o.site>=0 else "Site not selected"
		c.box(Rect2(36,465,246,199),Color("0c1c33ec"),12,UI.EDGE)
		c.label(55,497,"FIELD REPORT",13,UI.SKY,true)
		c.label(55,530,place,19,UI.PAPER,true)
		c.label(55,559,"%d sites    ·    %.0f m driven" % [o.samples.size(),o.metres],15,MIST)
		c.label(55,586,"%d days    ·    %d supply runs" % [o.days,o.runs],15,MIST)
		c.button("research",Rect2(55,604,99,39),"Crops",UI.FIELD,true,14)
		c.button("logistics",Rect2(163,604,100,39),"Freight   J",UI.FIELD,true,14)
	info(c,records)
	for spec: Array in [[39,UI.SEA,"Recovered"],[210,READY,"Ready"],[339,MUTED_LINE,"Locked"],[469,UI.GOLD,"Selected"]]:
		c.draw_circle(Vector2(spec[0],721),5,spec[1],true,-1,true)
		c.label(spec[0]+14,726,spec[2],14,MIST)
	if state.assignment!="":
		c.label(600,726,"Current    "+Program.FLIGHTS[state.assignment].name,14,UI.GOLD,true,245,HORIZONTAL_ALIGNMENT_RIGHT)
	c.footer(state.program_error if state.program_error!="" else "Recover safely for RP. Buy equipment in Technology or save up. Re-fly a completed mission for +1 RP.")


func terminal(c: UI, state: Dictionary) -> void:
	var d: Dictionary = state.outpost.freight
	var seen: bool = not state.outpost.platform.is_empty()
	c.box(Rect2(40,593,796,84),Color("0c1c33ec"),12,UI.EDGE)
	c.label(59,625,"Oru orbit   /   "+("Ferry terminal" if d.pier else ("Power online" if d.truss else ("Cargo depot" if d.depot else ("Core online" if seen else "Proposed")))),18,UI.PAPER,true)
	var cargo := "%d / %d berths" % [d.rack.size(),Program.Cargo.RACK]
	if d.pier: cargo += "     ·     %d / %d cold lockers" % [d.cold,Program.Cargo.COLD]
	elif d.depot: cargo += "     ·     Next up, "+("Ferry pier" if d.truss else "Power truss")
	c.label(59,654,cargo if d.depot else "Recover your flights to open station services.",15,UI.SEA)
	c.button("logistics:stock",Rect2(444,614,160,43),"Station stores",UI.FIELD,true,15)
	if exercise() in state.practices:
		c.button("eva_lab",Rect2(615,614,200,43),"EVA lab    E",UI.SEA,c.link.seat==1,16,"Practise the completed assembly in orbit.")


func exercise() -> String:
	return {"truss":"truss","pier":"pier"}.get(selected,"loft")


func path(c: UI, before: String, after: String, records: Dictionary) -> void:
	var a: Vector2 = locations[before]
	var b: Vector2 = locations[after]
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
	var p: Vector2 = locations[id]
	var earned := id in records
	var ready := Program.ready(id,records,c.link.state.research)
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
	var caption: String = Program.FLIGHTS[id].name
	c.centered(Rect2(p+Vector2(-93,39),Vector2(186,23)),caption,15,UI.GOLD if chosen else (UI.PAPER if ready or hovered else UI.MUTED))


func insignia(c: UI, at: Vector2, id: String) -> void:
	c.draw_set_transform(at,0,Vector2.ONE*1.35)
	var center := Vector2.ZERO
	match id:
		"truss":
			c.line(-16,0,16,0,UI.PAPER,3)
			for i in [-1,1]:
				c.box(Rect2(11*i-5,-10,10,20),UI.SKY,1)
				for k in [-5,0,5]: c.line(11*i-4,k,11*i+4,k,UI.BG,1)
			c.line(0,-12,0,12,UI.GOLD,4)
		"pier":
			c.box(Rect2(-13,-12,26,10),UI.PAPER,2)
			for i in range(4): c.box(Rect2(-11+6*i,-10,4,6),UI.SKY,1)
			c.line(0,-3,0,5,UI.PAPER,5)
			c.draw_circle(Vector2(0,8),7,UI.SEA,false,3,true)
		"ferry":
			Art.equipment(c,"lander",center-Vector2(0,4))
			c.draw_arc(Vector2(0,31),19,-2.36,-0.79,22,UI.GOLD,2.7,true)
		"courier":
			c.draw_arc(center,15,0.2,4.7,30,UI.SKY,2,true)
			c.box(Rect2(-6,-8,12,17),UI.PAPER,3)
			c.line(-6,-3,6,-3,UI.GOLD,3)
			c.draw_polyline(PackedVector2Array([Vector2(4,-11),Vector2(13,-11),Vector2(13,-2)]),UI.SEA,2,true)
		"heavy":
			for i in [-1,1]:
				c.box(Rect2(7*i-6,-10,12,18),UI.PAPER,3)
				c.line(i*7,-7,i*7,4,UI.SKY,3)
				c.line(i*7,8,i*7,14,UI.GOLD,3)
		"depot":
			Art.moon(c,Vector2(5,5),9)
			c.draw_arc(center,14,-0.05,4.0,41,UI.SKY,1.8,true)
			for i in [-1,1]: c.box(Rect2(-4+9*i,-13,7,9),UI.SEA,1)
			c.box(Rect2(-4,-15,7,13),UI.PAPER,3)
		"fuel":
			for i in [-1,1]:
				c.box(Rect2(i*6-5,-11,10,23),UI.PAPER,4)
				c.box(Rect2(i*6-5,0,10,7),UI.GOLD,1)
				c.line(i*6,-14,i*6,-11,UI.SKY,3)
		"annex":
			c.draw_polyline(PackedVector2Array([Vector2(-4,-13),Vector2(-4,-3),Vector2(-12,10),Vector2(12,10),Vector2(4,-3),Vector2(4,-13)]),UI.PAPER,2,true)
			c.line(-7,-12,7,-12,UI.PAPER,2)
			c.line(-7,6,7,6,UI.SEA,3)
			c.draw_circle(Vector2(1,1),2,UI.SEA)
		"returns":
			Art.planet(c,Vector2(4,5),9)
			c.draw_arc(center,15,-PI,-0.7,32,UI.PAPER,2,true)
			c.draw_polyline(PackedVector2Array([Vector2(3,-9),Vector2(13,-8),Vector2(12,-17)]),UI.GOLD,2,true)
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
		"platform": Art.equipment(c,"solar",center)
		"sustain": Art.equipment(c,"bay",center)
		"grid":
			c.line(-9,11,9,11,UI.PAPER,2)
			c.line(0,0,0,11,UI.MUTED,3)
			c.box(Rect2(-14,-10,28,14),UI.SKY,2)
			for i in range(4): c.line(-10+i*6,-9,-10+i*6,3,UI.FIELD,1)
			c.line(-13,-3,13,-3,UI.FIELD,1)
		"scout":
			c.box(Rect2(-13,-3,26,8),UI.PAPER,2)
			for i in [-1,1]:
				c.draw_circle(Vector2(9*i,6),4.8,UI.BG)
				c.draw_circle(Vector2(9*i,6),3.7,UI.GOLD,false,1.6,true)
			c.line(6,-2,6,-11,UI.MUTED,2)
			c.box(Rect2(1,-13,10,6),UI.SEA,1)
		"habitat","garden":
			c.draw_arc(Vector2(0,6),13,PI,TAU,32,UI.PAPER,2.1,true)
			c.line(-15,8,15,8,UI.GOLD,3)
			if id=="habitat":
				c.box(Rect2(-4,-2,8,9),UI.SKY,2)
				c.line(-6,-6,-6,-14,UI.PAPER,1)
				c.draw_circle(Vector2(-6,-14),1.9,UI.SEA)
			else:
				c.draw_polyline(PackedVector2Array([Vector2(-6,-1),Vector2(0,3),Vector2(6,-3)]),UI.SEA,2.5,true)
				c.line(0,1,0,8,UI.SEA,2.0)
		"crew":
			for i in [-1,1]:
				c.draw_circle(Vector2(i*7,-3),6.2,UI.PAPER)
				c.box(Rect2(i*7-5,-6,10,6),UI.GOLD if i<0 else UI.SEA,3)
				c.box(Rect2(i*7-6,5,12,6),UI.PAPER,3)
	c.draw_set_transform(Vector2.ZERO)


static func equipment(id: String) -> String:
	var parts := PackedStringArray()
	for kind: String in Program.FLIGHTS[id].parts: parts.append(Program.Assembly.NAMES[kind])
	if id=="scout": parts.append("Trail rover")
	return ", ".join(parts)


static func research_list(nodes: Array) -> String:
	var names := PackedStringArray()
	for id: String in nodes: names.append(Technology.NODES[id].name)
	return ", ".join(names)


func info(c: UI, records: Dictionary) -> void:
	var item: Dictionary = Program.FLIGHTS[selected]
	var shipping := selected in Program.Cargo.PROJECTS
	var ready := Program.available(selected,records)
	var host := c.link.seat==1
	var x := 899.0
	var state := c.link.state
	var pending := Program.pending(selected,state.research)
	var cost := Technology.cost(pending)
	var short := cost-Technology.balance(records,state.research)
	var status := "RECOVERED" if selected in records else ("AVAILABLE" if ready else "LOCKED")
	if cost>0 and ready: status = "RESEARCH NEEDED"
	var reward := "REPEAT     +%d RP" % Technology.REPEAT if selected in records else "RECOVERY     +%d RP" % Technology.PER_MILESTONE
	if shipping and selected not in records: reward = "MILESTONE     +%d RP" % Technology.PER_MILESTONE
	c.label(x,110,reward,14,UI.GOLD,true)
	c.label(x,110,status,13,UI.SEA if selected in records else UI.MUTED,true,343,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,149,item.name,28,UI.PAPER,true)
	c.paragraph(x,180,344,item.goal,16,UI.PAPER,20)
	c.label(x,261,"WHY IT WORKS",13,UI.SKY,true)
	c.paragraph(x,284,344,item.why,15,MIST,19)
	c.label(x,365,"FLY TOGETHER",13,UI.SKY,true)
	c.paragraph(x,388,344,item.crew,15,MIST,19)
	c.line(x,452,x+343,452)
	c.label(x,472,"OPTIONAL CHALLENGES" if selected=="hop" else "BEFORE THIS FLIGHT",13,UI.MUTED,true)
	if item.needs.is_empty():
		challenge(c,"light",records,496)
		challenge(c,"precision",records,518)
	else:
		for i in range(item.needs.size()):
			var id: String = item.needs[i]
			var rect := Rect2(x,478+i*22,342,22)
			var hover := c.hot("need:"+id,rect)
			c.label(x,rect.position.y+18,Program.FLIGHTS[id].name,15,UI.GOLD if hover else UI.PAPER,true)
			c.label(x,rect.position.y+18,"Done" if id in records else "View  ›",14,UI.SEA if id in records else UI.MUTED,true,342,HORIZONTAL_ALIGNMENT_RIGHT)
		if selected=="edge": challenge(c,"pair",records,518)
		if selected=="arc": challenge(c,"survey",records,518)
	c.label(x,545,"REQUIRED EQUIPMENT",13,UI.SKY,true)
	var budget := "%d RP to research" % cost if cost else "Available"
	if short>0: budget = "%d RP   ·   %d short" % [cost,short]
	c.label(x,545,budget,14,UI.GOLD if cost else UI.SEA,true,344,HORIZONTAL_ALIGNMENT_RIGHT)
	c.paragraph(x,567,344,equipment(selected),14,UI.PAPER,18)
	if cost>0:
		var list := research_list(pending)
		c.paragraph(x,628,344,"Research  ·  "+list,14,UI.GOLD,18)
		if ready:
			var first: String = pending.front()
			var action := "bench:tech:"+first
			var name: String = Technology.NODES[first].name
			if short>0:
				c.button("replay:hop",Rect2(x,673,165,52),"Replay First splash",UI.GOLD,true,15,"Review First splash. A successful repeat earns 1 RP plus any new bonuses.")
				c.button(action,Rect2(x+175,673,171,52),"Technology   ›",UI.FIELD,true,16,"Review "+name+" and its cost.")
			else:
				c.button(action,Rect2(x,673,346,52),"Review "+name+"    ›",UI.GOLD,true,17,"Review your options in Technology. Only the host can confirm a purchase.")
			return
	elif shipping:
		c.label(x,628,Program.Logistics.progress(state.outpost.freight,selected),14,UI.SEA,true,344)
	else:
		c.paragraph(x,628,344,"Tip  ·  "+item.hint,14,UI.SEA,18)
	var title := "Start with one pod"
	if selected=="courier" and ready:
		if c.link.state.outpost.freight.cold==0:
			c.button("logistics:courier",Rect2(x,673,346,52),"Send cases to the pier",UI.GOLD,true,18)
			return
	elif shipping and ready:
		title = "Plan a shipment"
		c.button("logistics:"+selected,Rect2(x,673,346,52),title,UI.GOLD,true,18)
		return
	if not host: title = "Host selects the flight"
	elif not ready: title = "Complete prerequisites"
	var d: Dictionary = c.link.state.design
	var pod_only: bool = d.parts.size()==1 and d.parts[0].kind=="command" and d.kits.is_empty()
	if host and ready and not d.parts.is_empty() and not pod_only and Program.hardware_issue(d,c.link.state.research)=="":
		c.button("prepare",Rect2(x,673,163,52),"Start with one pod",UI.FIELD,true,15,"Replace the shared rocket with a single command pod.")
		c.button("keep_rocket",Rect2(x+172,673,174,52),"Use our rocket",UI.GOLD,true,16,"Keep the rocket in the bay and adapt it to this flight.")
		return
	c.button("prepare",Rect2(x,673,346,52),title,UI.GOLD,host and ready,18)


func challenge(c: UI, id: String, records: Dictionary, y: float) -> void:
	var earned := Technology.achieved(id,records)
	if Rect2(899,y-17,342,22).has_point(c.get_local_mouse_position()):
		var record: Dictionary = records.get(Technology.CHALLENGES[id].flight,{})
		var best := "Return safely to earn this bonus."
		if id=="light" and "leanest" in record: best = "Lightest successful load    %.1f kg" % record.leanest
		if id=="precision" and "closest" in record: best = "Closest to 2 km    %.0f m off target" % record.closest
		if id=="pair" and "tanks" in record: best = "Most inline tanks flown    %d" % record.tanks
		if id=="survey": best = "Fit the gravimeter. Record a coasting sample at 1× and return safely."
		c.tip = Technology.CHALLENGES[id].name+"    ·    "+best
	c.label(899,y,Technology.CHALLENGES[id].goal,14,UI.SEA if earned else UI.PAPER)
	c.label(899,y,"Done" if earned else "+1 RP",14,UI.SEA if earned else UI.GOLD,true,342,HORIZONTAL_ALIGNMENT_RIGHT)
