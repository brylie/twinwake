# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each seat can run what-if tests without changing the shared airframe.
const UI := preload("res://game/ui/surface.gd")
const Art := UI.Art
const Workshop := preload("res://game/model/workshop.gd")
const TestRange := Workshop.TestRange
const Assembly := Workshop.Assembly
const Technology := preload("res://game/model/technology.gd")
const TechnologyTree := preload("res://game/ui/technology_tree.gd")
const Program := Workshop.Program
const PAGES := {"range":"Test range   R","tech":"Technology   T","shelf":"My designs   Y"}
const STARTS := TestRange.STARTS
const GRID := Rect2(105,185,673,233)
const MIST := Color("aec4da")
var page := ""
var tree := TechnologyTree.new()
var id := ""
var revision := -1
var seconds := 13.0
var turn := 0
var confirm := ""
var confirm_at := 0.0
var compare := ""
var trace := {}
var ghost := {}
var cached := []
var forecast := {}
var forecast_key := []
var span_seconds := 0.0


func open(c: UI, target: String) -> void:
	var state := c.link.state
	if state.assignment!=id or revision<0:
		id = state.assignment
		seconds = STARTS.get(TestRange.profile(id),20.0)
		turn = 250 if TestRange.profile(id) in ["arc","orbit"] else 0
		compare = "last" if id!="" and state.shelf.last.get("id")==id and state.shelf.last.get("samples",[]).size()>1 else ""
	if page=="" and not state.timing.is_empty():
		seconds = state.timing.seconds
		turn = int(state.timing.turn)
	revision = state.design.revision
	confirm = ""
	c.focus_id = ""
	page = target
	if page=="tech":
		tree.mission = c.lessons.selected if c.browsing else ""
		tree.select(state.proposal)


func close(c: UI) -> void:
	page = ""
	c.focus_id = ""


func press(c: UI, action: String) -> void:
	var key := action.get_slice(":",1)
	var value := action.get_slice(":",2)
	var state := c.link.state
	var d: Dictionary = state.design
	if key in PAGES:
		open(c,key)
		if key=="tech" and value!="": tree.select(value)
		return
	match key:
		"node","next","research","prerequisite","proposal","withdraw","cancel": tree.press(c,key,value)
		"close","done": close(c)
		"time": seconds = clampf(seconds+float(value),0.5,TestRange.MAX_SECONDS)
		"burnout":
			var full := TestRange.rehearse(d,id,TestRange.MAX_SECONDS,turn)
			if "cutoff" in full:
				seconds = clampf(ceilf(full.cutoff.x*2.0)*0.5,0.5,TestRange.MAX_SECONDS)
		"plot":
			var position := c.get_local_mouse_position()
			if GRID.has_point(position):
				seconds = clampf(snappedf((position.x-GRID.position.x)/GRID.size.x*span_seconds,0.5),0.5,TestRange.MAX_SECONDS)
		"turn": turn = int(value)
		"mark":
			c.link.send({"op":"mark_cutoff","revision":revision,"seconds":seconds,"turn":turn,"clear":value=="clear"})
		"stage","swap":
			c.link.send({"op":"add_stage" if key=="stage" else "swap_stages","revision":revision})
		"compare":
			compare = value if value!=compare else ""
			open(c,"range")
		"pin","recall":
			var replace: bool = key=="recall" or value in state.shelf.slots
			if replace and action!=confirm:
				confirm = action
				confirm_at = c.clock
				return
			confirm = ""
			c.link.send({"op":"pin_design" if key=="pin" else "recall_design","slot":value,"revision":d.revision})
			if key=="recall" and c.link.state.design.revision!=revision:
				c.fit_once = true
				c.choice = ""
				c.modules = false
				close(c)
			return
	confirm = ""


func draw(c: UI) -> void:
	var state := c.link.state
	if state.assignment!=id: open(c,page)
	if page=="tech":
		tree.draw(c)
		return
	if confirm_at+4.0<c.clock or revision!=state.design.revision: confirm = ""
	revision = state.design.revision
	Art.stars(c,Rect2(0,0,1280,742),325,423)
	Art.logo(c,Vector2(50,49),1.0)
	c.label(87,58,"Flight workshop",28,UI.PAPER,true)
	var i := 0
	for key: String in PAGES:
		c.button("bench:"+key,Rect2(330+181*i,29,170,42),PAGES[key],UI.SEA if page==key else UI.FIELD,true,16)
		i += 1
	c.button("program",Rect2(892,29,171,42),"Missions    P",UI.FIELD,true)
	c.button("bench:close",Rect2(1075,29,176,42),"Back    Esc",UI.FIELD,true)
	match page:
		"range": test_range(c,state)
		"shelf": shelf(c,state)
	var hint := "Change the test without spending fuel. Both seats can set a timing cue for the pilot."
	if page=="shelf": hint = "The host saves and recalls shared designs. Each seat can compare two designs in the test range."
	c.footer(state.shelf_error if state.shelf_error!="" else hint)


func warning(d: Dictionary, mission: String) -> String:
	if mission not in Program.SUBORBITAL: return ""
	if forecast_key!=[mission,d]:
		forecast = TestRange.rehearse(d,mission,TestRange.MAX_SECONDS,250 if mission=="arc" else 0)
		forecast_key = [mission,d.duplicate(true)]
	if "error" in forecast: return forecast.error
	if forecast.peak<TestRange.goal(mission):
		return "Test peak %.2f km. Try more fuel or a different engine. You can still fly." % (forecast.peak/1000.0)
	return ""


static func title(d: Dictionary) -> String:
	var names := PackedStringArray()
	for unit: Dictionary in Assembly.stages(d):
		if "motor" in unit:
			names.append(("2× " if unit.kind=="radial" else "")+Assembly.motor(unit).name)
	return "Airframe" if names.is_empty() else "  /  ".join(names)


static func stat(c: UI, x: float, y: float, w: float, key: String, value: String, tone: Color=UI.PAPER) -> void:
	c.label(x,y,key,15,MIST)
	c.label(x,y,value,16,tone,true,w,HORIZONTAL_ALIGNMENT_RIGHT)


func test_range(c: UI, state: Dictionary) -> void:
	var d: Dictionary = state.design
	var reference := Workshop.draft(state.shelf,compare)
	var query := [d,id,seconds,turn,compare,state.shelf.last if compare=="last" else reference]
	if query!=cached:
		cached = query.duplicate(true)
		trace = TestRange.rehearse(d,id,seconds,turn)
		if compare=="last": ghost = Workshop.recorded(state.shelf.last)
		else: ghost = TestRange.rehearse(reference,id,seconds,turn) if not reference.is_empty() else {}
	var target := TestRange.goal(id)
	var usable := "error" not in trace
	c.box(Rect2(28,98,787,438),UI.PANEL,13,UI.EDGE)
	c.label(51,136,"Climb test",22,UI.PAPER,true)
	c.label(210,135,"R%03d    ·    " % d.revision+title(d),15,UI.SKY,true,385)
	c.label(576,135,"After clamp release",14,UI.MUTED,false,214,HORIZONTAL_ALIGNMENT_RIGHT)
	if usable:
		plot(c,target)
	else:
		c.centered(Rect2(54,256,733,47),"Finish the launch vehicle to test it.",21,UI.PAPER)
		c.centered(Rect2(54,305,733,32),trace.error,16,UI.GOLD)
	c.label(51,501,"Cut thrust at",16,MIST,true)
	c.button("bench:time:-5",Rect2(193,475,60,39),"−5",UI.FIELD,seconds>0.5)
	c.button("bench:time:-0.5",Rect2(259,475,63,39),"−0.5",UI.FIELD,seconds>0.5)
	c.centered(Rect2(328,474,103,39),"%.1f s" % seconds,19,UI.GOLD)
	c.button("bench:time:0.5",Rect2(437,475,63,39),"+0.5",UI.FIELD,seconds<TestRange.MAX_SECONDS)
	c.button("bench:time:5",Rect2(506,475,60,39),"+5",UI.FIELD,seconds<TestRange.MAX_SECONDS)
	c.button("bench:burnout",Rect2(580,475,212,39),"Run to fuel out",UI.FIELD,seconds<TestRange.MAX_SECONDS,15,"Run to burnout or the 180 s / 40 km plot limit.")
	staging(c,state)
	c.box(Rect2(830,98,422,630),UI.PANEL,13,UI.EDGE)
	c.label(853,134,"FLIGHT PLAN",13,UI.SKY,true)
	c.label(853,170,Program.FLIGHTS[id].name if id!="" else "Free flight",24,UI.PAPER,true,375)
	var shape := Assembly.geometry(d)
	stat(c,854,207,373,"Launch mass","%.0f kg" % (shape.dry+shape.fuel))
	stat(c,854,235,373,"Carrier propellant","%.0f kg" % (shape.fuel-shape.reserve))
	stat(c,854,263,373,"Ideal delta-v","%.0f m/s" % Assembly.ideal_delta_v(d) if usable else "—")
	c.line(853,284,1228,284)
	if usable:
		stat(c,854,312,373,trace.stop+" at %.1f s" % trace.cutoff.x,"%.0f kg used" % trace.used,UI.GOLD)
		stat(c,854,342,373,"Climb at limit" if trace.limited else "Predicted peak","%.2f km" % (trace.peak/1000.0),UI.SEA if trace.peak>=target else UI.RED)
		if "peak" in ghost:
			stat(c,854,372,373,"Last flight trace" if compare=="last" else "Design "+compare+" at same settings","%.2f km" % (ghost.peak/1000.0),UI.SKY)
		elif id=="arc":
			stat(c,854,372,373,"Range at top of plot","%.2f km" % (trace.range/1000.0))
		elif target>0:
			stat(c,854,372,373,"Required height","%.2f km" % (target/1000.0))
		else:
			stat(c,854,372,373,"Stage count",str(Assembly.stages(d).size()))
		c.paragraph(854,407,369,TestRange.advice(id,trace,target),15,UI.PAPER,21)
	if TestRange.profile(id) in ["arc","orbit"]:
		c.label(854,471,"Turn north" if id in Program.POLAR else "Turn east",15,MIST,true)
		for j in range(TestRange.TURNS.size()):
			var height: int = TestRange.TURNS[j]
			c.button("bench:turn:"+str(height),Rect2(853+j*95,486,89,35),"Vertical" if height==0 else "%d m" % height,UI.SKY if turn==height else UI.FIELD,true,14)
	else:
		c.label(854,478,"Vertical launch",16,UI.PAPER,true)
		if compare!="":
			c.button("bench:compare:"+compare,Rect2(853,490,373,34),"Clear comparison",UI.FIELD,true,14)
		else:
			c.label(854,508,"Compare another rocket in My designs.",15,MIST)
	c.line(853,541,1228,541)
	c.paragraph(854,568,370,"Full throttle after ramp-up. Assumes immediate staging. The plot ends at the peak, 40 km or 180 s.",14,MIST,20)
	var marked: bool = state.timing.get("seconds")==seconds and state.timing.get("turn")==turn
	var enabled: bool = id!="" and usable and trace.stop=="Cutoff"
	c.button("bench:mark"+(":clear" if marked else ""),Rect2(853,624,374,45),"Remove timing cue" if marked else "Set cutoff cue for both seats",UI.GOLD,enabled or marked,16)
	var note := "A reminder only. The pilot cuts thrust with X."
	if not state.timing.is_empty(): note = "Cue set at %.1f s after release   ·   Pilot cuts with X" % state.timing.seconds
	if state.guided: note = "Timing cues apply in hand flight only."
	if id=="": note = "Choose a mission to share a timing cue."
	c.label(853,699,note,14,UI.SEA if marked and not state.guided else MIST,false,374,HORIZONTAL_ALIGNMENT_CENTER)


func staging(c: UI, state: Dictionary) -> void:
	var d: Dictionary = state.design
	var units := Assembly.stages(d)
	var complete := Assembly.check(d,false)==""
	c.box(Rect2(28,549,787,179),UI.PANEL,13,UI.EDGE)
	c.label(50,581,"Firing order",18,UI.PAPER,true)
	c.label(206,581,"Full power   ·   Weight on Ardin",14,UI.MUTED)
	var available := id=="" or Technology.allowed("decoupler",state.research)
	var fits: bool = complete and d.parts.size()+3<=Assembly.MAX_PARTS and not d.parts.any(func(p: Dictionary) -> bool: return p.kind=="decoupler")
	if complete and not fits and d.parts.any(func(p: Dictionary) -> bool: return p.kind=="decoupler"):
		c.button("bench:swap",Rect2(610,559,181,32),"Swap stages",UI.FIELD,available,14,"Swap both engines and their tanks. Compare lift and delta-v before flying.")
	else:
		c.button("bench:stage" if available else "bench:tech:decoupler",Rect2(610,559,181,32),"+  Lower stage" if available else "View stage ring   ›",UI.FIELD,not available or fits,14,"Add a ring, tank and Kestrel below the current engine." if available else "Open the stage ring in Technology.")
	var x := [52,303,397,487,580,687]
	var headers := ["Stage  /  engine","Thrust","Fuel","T/W","Burn","Ideal Δv"]
	for j in range(x.size()): c.label(x[j],612,headers[j],13,UI.MUTED,true)
	c.line(51,620,790,620)
	if not complete:
		c.label(52,654,Assembly.check(d,false),15,UI.GOLD)
		return
	for j in range(units.size()):
		var unit: Dictionary = units[j]
		var line := ["%d    %s   ·   %s" % [j+1,"Main" if units.size()==1 else unit.kind.capitalize(),Assembly.motor(unit).name],
			"%.0f kN" % (unit.thrust/1000.0),"%.0f kg" % unit.fuel,"%.2f" % unit.twr,
			"%.1f s" % (unit.fuel/unit.flow),"%.0f m/s" % unit.dv]
		if unit.get("crossfeed",false): line[0] += " + core"
		for k in range(line.size()):
			var tone := UI.PAPER
			if k==3: tone = UI.SEA if unit.twr>1 else UI.RED
			c.label(x[k],645+31*j,line[k],14,tone,k in [0,3])


func plot(c: UI, target: float) -> void:
	var high := maxf(1.0,maxf(trace.peak,maxf(ghost.get("peak",0),target)))
	var span := maxf(trace.samples[-1].x,ghost.samples[-1].x if "samples" in ghost else 0.0)
	var tick := maxf(250.0,ceilf(high/1000.0)*250.0)
	if high>16000: tick = ceilf(high/4000.0)*1000.0
	span_seconds = maxf(5.0,ceilf(span/5.0)*5.0)
	var scale := Vector2(GRID.size.x/span_seconds,-GRID.size.y/(tick*4.4))
	var zero := Vector2(GRID.position.x,GRID.end.y)
	for i in range(5):
		var y := zero.y+i*tick*scale.y
		var x := zero.x+GRID.size.x*i/4.0
		c.line(zero.x,y,GRID.end.x,y,UI.EDGE)
		c.line(x,GRID.position.y,x,zero.y,Color(UI.EDGE,0.65))
		c.label(39,y+5,"%.2f" % (i*tick/1000.0),13,MIST,false,51,HORIZONTAL_ALIGNMENT_RIGHT)
		c.centered(Rect2(x-41,zero.y+6,82,27),"%.1f s" % ((x-zero.x)/scale.x),13,MIST,false)
	c.label(57,178,"km",13,MIST,true)
	if target>0:
		var y := zero.y+target*scale.y
		if id=="hop":
			var band := Program.BULLSEYE+Program.TOLERANCE
			var start := maxf(GRID.position.y,zero.y+band*scale.y)
			var stop := zero.y+(band-2*Program.TOLERANCE)*scale.y
			if stop>start:
				c.draw_rect(Rect2(zero.x,start,GRID.size.x,stop-start),Color(UI.SEA,0.09))
		c.draw_dashed_line(Vector2(zero.x,y),Vector2(GRID.end.x,y),Color(UI.SEA,0.77),1.4,6.0)
		c.label(zero.x+6,y-7,"%.1f km" % (target/1000.0),13,UI.SEA,true)
	for data: Dictionary in [ghost,trace]:
		if "samples" not in data: continue
		var path := PackedVector2Array()
		for sample: Vector2 in data.samples: path.append(zero+sample*scale)
		if is_same(data,ghost):
			c.draw_polyline(path,Color(UI.SKY,0.63),2,true)
			continue
		var pivot: int = data.pivot
		if pivot>0: c.draw_polyline(path.slice(0,pivot+1),UI.GOLD,3.0,true)
		if pivot<path.size()-1: c.draw_polyline(path.slice(pivot),UI.SEA,3.0,true)
		for point: Vector2 in data.splits: c.draw_circle(zero+point*scale,5,UI.RED,true,-1,true)
		c.draw_dashed_line(path[pivot],Vector2(path[pivot].x,zero.y),UI.GOLD,1.3,4)
		c.draw_circle(path[pivot],5,UI.GOLD,true,-1,true)
		c.draw_circle(path[-1],5,UI.SEA,true,-1,true)
	if c.hot("bench:plot",GRID,"Pick a cutoff time on the graph. Use ← / → to adjust it by half a second.") and GRID.has_point(c.get_local_mouse_position()):
		var x := c.get_local_mouse_position().x
		var at := maxf(0.5,snappedf((x-GRID.position.x)/scale.x,0.5))
		c.line(x,GRID.position.y,x,zero.y,Color(UI.PAPER,0.5),1)
		var label_x := clampf(x-43,GRID.position.x,GRID.end.x-86)
		c.box(Rect2(label_x,GRID.position.y,86,26),UI.PAPER,5)
		c.centered(Rect2(label_x,GRID.position.y,86,26),"%.1f s" % at,14,UI.BG)
	for i in range(4):
		if i==3 and "samples" not in ghost: break
		var x := 310.0+i*122
		c.line(x,164,x+20,164,[UI.GOLD,UI.SEA,UI.RED,UI.SKY][i],3.0)
		c.label(x+27,169,["Thrust","Coast","Stage","Reference"][i],13,MIST)


static func engine_icon(c: UI, part: Dictionary, rect: Rect2) -> void:
	var bells: int = Assembly.motor(part).bells
	var width := rect.size.x/bells
	for i in range(bells):
		Art.part(c,"engine",Rect2(rect.position.x+i*width,rect.position.y,width,rect.size.y))


static func tank_icon(c: UI, part: Dictionary, rect: Rect2, tone: Color) -> void:
	Art.part(c,"tank",rect,tone)
	var gauge := Rect2(rect.position+rect.size*Vector2(0.25,0.17),rect.size*Vector2(0.5,0.66))
	c.draw_rect(gauge,Art.INK)
	var charge: float = gauge.size.y*part.get("fill",100)/100.0
	c.draw_rect(Rect2(gauge.position.x,gauge.end.y-charge,gauge.size.x,charge),UI.GOLD if Assembly.solid(part) else UI.SEA)


static func miniature(c: UI, d: Dictionary, x: float, y: float) -> void:
	var g := Assembly.geometry(d)
	var pair := Assembly.kit(d,"radial")
	var height := maxf(g.height,2.23+pair.length if not pair.is_empty() else 1.0)
	var scale := minf(25.0,minf(177.0/height,165.0/maxf(1.0,g.span)))
	var top: float = y+(0.5*height-g.height)*scale
	if "lander" in d:
		var w := Assembly.width_m(d.lander)*scale
		var h: float = g.fore*scale
		Art.part(c,"nose",Rect2(x-w/2,top,w,h*0.40),Art.SILVER)
		Art.part(c,"tank",Rect2(x-w/2,top+h*0.40,w,h*0.60),Art.SHADOW)
		top += h
	for p: Dictionary in d.parts:
		var w := Assembly.width_m(p)*scale
		var h := Assembly.length_m(p)*scale
		var tone: Color = {"Oxide":UI.RED,"Graphite":Art.SHADOW,"Titanium":Art.SILVER}.get(p.get("finish",""),Art.CORAL)
		var rect := Rect2(x-w/2,top,w,h)
		if p.kind=="engine": engine_icon(c,p,rect)
		elif p.kind=="tank": tank_icon(c,p,rect,tone)
		else: Art.part(c,p.kind,rect,tone,p.get("profile","ogive"))
		top += h
	if not pair.is_empty():
		for side in [-1,1]:
			var w: float = pair.diameter*scale
			var at: float = x+side*g.offset*scale-w/2
			var h: float = pair.length*scale
			engine_icon(c,pair,Rect2(at,top-1.15*scale,w,1.15*scale))
			tank_icon(c,pair,Rect2(at,top-1.15*scale-h,w,h),Art.CORAL)
			Art.part(c,"nose",Rect2(at,top-2.23*scale-h,w,1.08*scale))


func shelf(c: UI,state: Dictionary) -> void:
	var current: Dictionary = state.design
	var stock: Dictionary = state.shelf
	c.label(32,127,"Keep a design, change one thing, try again",24,UI.PAPER,true)
	c.label(32,160,"Overlay a real flight or test a saved design. Refit keeps your current mission.",16,MIST)
	c.label(833,127,"In the bay    /    R%03d"%current.revision,16,UI.SKY,true,410,HORIZONTAL_ALIGNMENT_RIGHT)
	var shape := Assembly.geometry(current)
	c.label(833,160,"%.0f kg wet   ·   %.0f m/s ideal Δv"%[shape.dry+shape.fuel,Assembly.ideal_delta_v(current)],15,MIST,false,410,HORIZONTAL_ALIGNMENT_RIGHT)
	for j in range(4):
		var x := 28+j*309
		var slot: String = ["last","A","B","C"][j]
		var d := Workshop.draft(stock,slot)
		var blue := UI.GOLD if j==0 else UI.SKY
		c.box(Rect2(x,188,295,536),UI.PANEL,12,UI.EDGE)
		c.label(x+21,222,"Last flight" if j==0 else "Design "+slot,19,blue,true)
		if d.is_empty():
			c.draw_dashed_line(Vector2(x+147,273),Vector2(x+147,417),UI.EDGE,1.5,6.0)
			c.draw_arc(Vector2(x+147,345),57,0,TAU,60,UI.EDGE,1.4,true)
			c.centered(Rect2(x+17,447,261,40),"Awaiting first flight" if j==0 else "Empty slot",17,MIST)
			if j==0:
				c.paragraph(x+27,526,241,"Fly one of the first four missions. Even a failed launch can help with the next design.",15,MIST,22)
		else:
			c.label(x+167,222,"R%03d" % d.revision,14,UI.MUTED,true,106,HORIZONTAL_ALIGNMENT_RIGHT)
			c.box(Rect2(x+17,238,261,193),Color("0b182a"),8)
			for k in range(5): c.line(x+32,263+k*36,x+264,263+k*36,Color(UI.EDGE,0.44))
			miniature(c,d,x+147,335)
			if not d.parts.is_empty() and d.parts[0].kind=="nose":
				c.label(x+27,257,Assembly.nose_shape(d.parts[0]).name,13,MIST,true)
			c.centered(Rect2(x+13,435,269,37),title(d),15,UI.PAPER,true)
			var g := Assembly.geometry(d)
			stat(c,x+21,491,253,"Wet mass","%.0f kg" % (g.dry+g.fuel))
			stat(c,x+21,516,253,"Ideal Δv","%.0f m/s" % Assembly.ideal_delta_v(d) if Assembly.check(d,false)=="" else "Unfinished")
			stat(c,x+21,540,253,"Carrier fuel","%.1f kg" % (g.fuel-g.reserve),UI.SEA)
			var issue := Program.hardware_issue(d,state.research,state.pending_freight) if id!="" else ""
			var host: bool = c.link.seat==1
			var can_plot: bool = stock.last.get("samples",[]).size()>1 if j==0 else Assembly.check(d)==""
			var caption := "Trace" if j==0 else "Compare"
			c.button("bench:compare:"+slot,Rect2(x+20,550,121,43),"Clear" if compare==slot else caption,UI.FIELD,can_plot and Assembly.check(current)=="",15,"Overlay measured heights from the last flight." if j==0 else "Run the same test on both flight-ready stacks.")
			c.button("bench:recall:"+slot,Rect2(x+150,550,125,43),"Confirm?" if confirm=="bench:recall:"+slot else ("Locked" if issue!="" else "Refit"),UI.FIELD,host and issue=="",15,issue if issue!="" else "Press twice to replace the current stack. Your mission stays selected.")
			if j==0:
				c.label(x+22,629,Program.FLIGHTS[stock.last.id].name,16,UI.PAPER,true)
				c.label(x+22,657,stock.last.outcome+"   ·   %.2f km peak" % (stock.last.peak/1000.0),15,MIST)
				c.label(x+22,685,"Hand cutoff   %.1f s" % stock.last.cutoff if stock.last.cutoff>0 else ("Ascent assist" if stock.last.guided else "No manual cutoff"),14,MIST)
		if j>0:
			c.button("bench:pin:"+slot,Rect2(x+20,651,255,48),"Confirm replace?" if confirm=="bench:pin:"+slot else "Save current as "+slot,UI.SEA if d.is_empty() else UI.FIELD,c.link.seat==1 and not current.parts.is_empty(),16)
