# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## One shared layout, one local pencil per player. Commit a single
## footprint against the revision that was visible when editing started.
const UI := preload("res://game/ui/surface.gd")
const Tools := preload("res://game/model/fieldwork.gd")
const Plan := Tools.Plan
const Ground := Tools.Ground
const Soil := Tools.Soil
const COLOR := {"grid":UI.GOLD,"habitat":UI.SEA,"garden":UI.SKY}
const SIDE := 580.0
const SCALE := 20.0
var showing := false
var drawing := false
var kind := ""
var draft := {}
var revision := -1
var locked := []
var at := Vector2.ZERO
var centre := Vector2.ZERO
var chart := Rect2()
var grabbed := Vector2.ZERO
var in_flight := false
var site := -1
var warning := ""
var listing := false


func data(v) -> Dictionary:
	return v.link.state.vessel.expedition if in_flight else v.link.state.outpost


func rev(v) -> int:
	var state := data(v)
	return int(state.plan_revision if in_flight else state.revision)


func reload_plan(v) -> void:
	# A partner may have set a foundation while this drawing was open.
	# A fresh revision must include its new fixed footprints as well.
	var state := data(v)
	revision = rev(v)
	locked = Tools.locked(state) if in_flight else Plan.installed(state)
	draft = state.layout.duplicate(true)
	drawing = false


func open(v, field: bool) -> void:
	in_flight = field
	var state := data(v)
	site = maxi(state.site,state.get("chosen",-1))
	if site<0: return
	at = (v.size-Vector2(1072,706))*0.5
	centre = at+Vector2(318,390)
	chart = Rect2(centre-Vector2.ONE*SIDE*0.5,Vector2.ONE*SIDE)
	reload_plan(v)
	showing = true
	listing = has_parts(v) and state.build.stage in ["pave","frame","ready"]
	kind = state.get("project","")
	if kind not in Plan.KINDS or kind in locked:
		kind = "habitat"
		for k: String in Plan.KINDS:
			if k not in locked:
				kind = k
				break
	warning = ""
	v.focus_id = ""
	v.pressed_id = ""


func close() -> void:
	showing = false
	drawing = false
	listing = false


func has_parts(v) -> bool:
	return in_flight and data(v).phase=="build" and data(v).project in Tools.CASES


func point(p: Vector2) -> Vector2:
	return centre+p*SCALE


func select(v, id: String) -> void:
	if kind==id: return
	kind = id
	reload_plan(v)


func move_to(p: Vector2) -> void:
	if kind in locked: return
	draft[kind][0] = snappedf(clampf(p.x,-12.5,12.5),Plan.STEP)
	draft[kind][1] = snappedf(clampf(p.y,-12.5,12.5),Plan.STEP)


func pointer(v, event: InputEvent) -> bool:
	if not showing or listing: return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and chart.has_point(event.position):
			var p: Vector2 = (event.position-centre)/SCALE
			var hit := ""
			for k: String in Plan.KINDS:
				if p.distance_to(Plan.offset(draft,k))<=Plan.RADIUS[k]: hit = k
			if hit!="":
				select(v,hit)
				grabbed = p-Plan.offset(draft,kind)
			else:
				grabbed = Vector2.ZERO
				move_to(p)
			drawing = not kind in locked
			return true
		if not event.pressed and drawing:
			drawing = false
			return true
	if event is InputEventMouseMotion and drawing:
		move_to((event.position-centre)/SCALE-grabbed)
		return true
	return false


func press(v, op: String) -> void:
	if op=="close":
		close()
	elif op=="parts":
		drawing = false
		listing = not listing and has_parts(v)
	elif listing: return
	elif op in Plan.KINDS: select(v,op)
	elif op=="reset": open(v,in_flight)
	elif op=="revert": reload_plan(v)
	elif kind not in locked:
		if op in ["left","right"]:
			var sign_turn := 1.0 if op=="left" else -1.0
			draft[kind][2] = wrapf(draft[kind][2]+sign_turn*Plan.TURN,-PI,PI)
		if op=="apply" and Plan.issue(draft)=="" and revision==rev(v):
			v.link.send({"op":"plan_site","kind":kind,"revision":revision,"spec":draft[kind].duplicate()})
			close()


func key(v, code: Key) -> void:
	if code==KEY_I:
		press(v,"parts")
		return
	if listing and code not in [KEY_ESCAPE,KEY_B]: return
	var direction := Vector2.ZERO
	match code:
		KEY_ESCAPE,KEY_B: close()
		KEY_A,KEY_LEFT: direction.x = -1
		KEY_D,KEY_RIGHT: direction.x = 1
		KEY_W,KEY_UP: direction.y = -1
		KEY_S,KEY_DOWN: direction.y = 1
		KEY_E: press(v,"right")
		KEY_Q: press(v,"left")
		KEY_ENTER,KEY_KP_ENTER: press(v,"apply")
		KEY_R: press(v,"reset")
		KEY_1,KEY_2,KEY_3: select(v,Plan.KINDS[code-KEY_1])
	if direction!=Vector2.ZERO: move_to(Plan.offset(draft,kind)+direction*Plan.STEP)


func module(v, id: String) -> void:
	# Opening the parts list preserves an uncommitted drawing. The
	# work markers always refer to the current, shared footprint.
	var layout: Dictionary = data(v).layout if listing else draft
	var selected: bool = (id==kind) if not listing else (id==data(v).project or (id=="habitat" and data(v).project=="annex"))
	var p := point(Plan.offset(layout,id))
	var r: float = Plan.RADIUS[id]*SCALE
	var tint: Color = COLOR[id]
	var front := Plan.axis(layout,id)
	var lateral := front.orthogonal()
	if not listing and selected and warning!="": tint = UI.RED
	if selected:
		v.draw_arc(p,r+5.0,0,TAU,80,tint,1.9,true)
		for j in range(4):
			var d := Vector2.RIGHT.rotated(j*PI*0.5)
			v.draw_line(p+d*(r+5),p+d*(r+12),tint,2.0,true)
	if id=="habitat":
		var port := point(Plan.steps(layout))
		v.draw_line(p,port+front*6.0,tint,22,true)
		for i in range(5): v.draw_line(port-9*lateral+front*(6-i*5),port+9*lateral+front*(6-i*5),UI.BG,2,true)
	v.draw_circle(p,r,Color("132736"),true,-1,true)
	v.draw_circle(p,r,Color(tint,0.22 if id in locked else 0.095),true,-1,true)
	v.draw_arc(p,r,0,TAU,80,tint,1.5,true)
	if id=="grid":
		for s: float in [-1,1]:
			for i in range(3):
				var u := p+lateral*(s*(11+10*i))-front*7
				v.draw_line(u-12*front,u+12*front,tint,7,true)
		v.draw_line(p-front*18,p+front*18,tint,3,true)
		v.draw_circle(p+front*21,6,tint,true,-1,true)
	elif id=="garden":
		for i in range(3):
			var q := p+lateral*(i-1)*15
			v.draw_line(q-18*front,q+18*front,tint,7,true)
			for j in range(4):
				var spot := q+front*(9*j-13.5)
				v.draw_line(spot-2*lateral,spot+2*lateral,UI.BG,3,true)
	else:
		v.draw_arc(p,r-10.0,0,TAU,48,tint,1.4,true)
		v.draw_line(p-28*lateral,p+28*lateral,tint,1.4,true)
		v.draw_circle(p,12,tint,true,-1,true)
		v.draw_circle(p,8,UI.PANEL,true,-1,true)
	if not listing and id not in locked:
		for i in range(2):
			var bolt := point(Plan.socket(draft,id,i))
			v.draw_circle(bolt,5.6,UI.BG)
			v.draw_circle(bolt,3.8,UI.GOLD)
	v.draw_colored_polygon(PackedVector2Array([p+front*(r-5),p+front*(r-15)+lateral*5,p+front*(r-15)-lateral*5]),UI.PAPER)


func map(v) -> void:
	v.box(chart,Color("091e30"),13,UI.EDGE)
	var origin := point(Vector2.ZERO)
	for i in range(-14,15):
		var stripe := Color("24415a") if i%5==0 else Color("132e44")
		var x := centre.x+i*SCALE
		var y := centre.y+i*SCALE
		v.line(x,centre.y-280,x,centre.y+280,stripe)
		v.line(centre.x-280,y,centre.x+280,y,stripe)
	v.draw_arc(origin,Plan.ZONE*SCALE,0,TAU,180,Color("81a3b8"),1.8,true)
	v.draw_arc(origin,Soil.CLEAR*SCALE,0,TAU,96,Color("376079"),1,true)
	var r := Plan.ACCESS*SCALE
	v.draw_circle(origin,r,Color("26465c7d"))
	v.draw_rect(Rect2(origin-Vector2(r,0),Vector2(r*2,276)),Color("28465a82"))
	for d: float in [-1,1]:
		v.draw_dashed_line(origin+Vector2(d*r,0),origin+Vector2(d*r,268),UI.MUTED,1.25,8)
	v.draw_arc(origin,r,PI,TAU,64,UI.MUTED,1.25,true)
	var sample := point(Ground.PROBE)
	v.draw_circle(sample,18.6,Color("92755c"))
	v.draw_circle(sample+Vector2(-3,4),11,Color("c49f7b"))
	v.draw_circle(point(Ground.PROBE+Plan.SEISMIC),7.2,UI.MUTED)
	var pallet := point(Ground.STORES)
	v.box(Rect2(pallet-Vector2(17,11),Vector2(34,22)),UI.FIELD,3,UI.MUTED)
	for i in range(2): v.draw_line(pallet+Vector2(16*i-8,-10),pallet+Vector2(16*i-8,10),UI.MUTED,2)
	for id: String in Plan.KINDS:
		if id!=kind: module(v,id)
	module(v,kind)
	if in_flight:
		var s := data(v)
		if Soil.equipped(s) and s.build.stage in ["plan","pave"]:
			v.draw_arc(origin,Soil.DROP*SCALE,0,TAU,96,UI.SEA,1.5,true)
			v.draw_dashed_line(origin+Vector2(0,83),origin+Vector2(0,192),UI.GOLD,1.8,7,true)
			for d: float in [-1,1]:
				v.draw_line(origin+Vector2(0,192),origin+Vector2(d*8,180),UI.GOLD,2,true)
		if listing: work_points(v,s)
		var p := point(Tools.Rover.position(s.rover)-Ground.site_at(site,s))
		if p.distance_to(centre)<267:
			var front := Ground.forward(s.rover.yaw)
			var side := front.orthogonal()
			v.draw_line(p-front*26,p+front*26,UI.MUTED,32,true)
			for d: float in [-1,1]:
				for b: float in [-1,1]:
					var wheel := p+front*19*d+side*18*b
					v.draw_line(wheel-front*7,wheel+front*7,UI.PANEL,7)
			v.draw_line(p+front*14-side*11,p+front*14+side*11,UI.PAPER,3)
		for who: String in s.walkers:
			var here := point(Tools.Walk.position(s.walkers[who])-Ground.site_at(site,s))
			if here.distance_to(centre)<277:
				v.draw_circle(here,8,UI.PAPER)
				v.draw_circle(here,5,UI.GOLD if who=="1" else UI.SEA)
	v.centered(Rect2(centre.x-43,centre.y+200,86,24),"TRAIL",12,UI.PAPER)
	v.centered(Rect2(centre.x-43,centre.y+216,86,24),"ACCESS",12,UI.MUTED)
	v.label(chart.position.x+20,chart.position.y+26,"N ↑",15,UI.PAPER,true)
	v.label(chart.position.x+20,chart.end.y-31,"5 m",13,UI.PAPER,true)
	v.line(chart.position.x+20,chart.end.y-17,chart.position.x+20+5*SCALE,chart.end.y-17,UI.PAPER,2)
	v.label(chart.end.x-138,chart.end.y-14,"1 m squares",13,UI.MUTED,true,116,HORIZONTAL_ALIGNMENT_RIGHT)


func work_points(v, e: Dictionary) -> void:
	var local := Ground.site_at(e.site,e)
	for i in 2:
		if i in e.build.seams: continue
		var tint := UI.GOLD if i==0 else UI.SEA
		var letter := "A" if i==0 else "B"
		var feeding: bool = e.build.stage=="frame" and e.build.courses[i]<Tools.STOPS
		var paving: bool = e.build.stage=="pave" and i not in e.build.laid
		var socket := point(Tools.point(e,"mount" if feeding else "driver",i)-local)
		if feeding or paving:
			var owner := Tools.carried(e,i)
			var p := Tools.point(e,"lift" if paving else "take",i) if owner=="" else Tools.Walk.position(e.walkers[owner])
			var pack := point(p-local)
			if centre.distance_to(pack)<276:
				v.draw_dashed_line(pack,socket,Color(tint,0.64),1.6,6,true)
				if owner=="":
					v.box(Rect2(pack-Vector2(8,9),Vector2(16,18)),tint,3)
					v.centered(Rect2(pack-Vector2(8,9),Vector2(16,18)),letter,12,UI.BG)
		var set: bool = (e.build.stage=="anchor" and i in e.build.anchors) or (e.build.stage=="pave" and i in e.build.laid)
		v.draw_circle(socket,12,UI.BG)
		v.draw_arc(socket,10,0,TAU,32,tint,2.0,true)
		v.centered(Rect2(socket-Vector2(10,10),Vector2(20,20)),"✓" if set else letter,13,tint)


func materials(v, e: Dictionary, x: float, y: float) -> void:
	var b: Dictionary = e.build
	var fired: Array = b.get("fired",[])
	var laid: Array = b.get("laid",[])
	var need := Soil.need(e)
	var more := maxf(0.0,need-e.rover.hopper)
	v.label(x,y+116,Plan.NAMES[e.project].to_upper(),15,UI.PAPER,true,208)
	v.label(x+210,y+116,"Local footings    ·    %d / 2" % laid.size(),15,UI.SEA,true,194,HORIZONTAL_ALIGNMENT_RIGHT)
	v.box(Rect2(x,y+133,404,103),UI.FIELD,11,UI.EDGE)
	v.label(x+15,y+161,"At press    %.1f kg" % e.regolith.kg,16,UI.PAPER,true)
	v.label(x+201,y+161,"In Trail    %.1f kg" % e.rover.hopper,16,UI.GOLD,true,186,HORIZONTAL_ALIGNMENT_RIGHT)
	var stocked := minf(Soil.PAD,e.regolith.kg+fired.size()*Soil.BATCH)
	v.box(Rect2(x+16,y+177,370,9),UI.EDGE,4)
	if more<Soil.PAD: v.box(Rect2(x+16,y+177,maxf(3.0,370*(1.0-more/Soil.PAD)),9),UI.GOLD,4)
	if stocked>0: v.box(Rect2(x+16,y+177,maxf(3.0,370*stocked/Soil.PAD),9),UI.SEA,4)
	v.line(x+201,y+174,x+201,y+189,UI.PAPER,2)
	var note := "Both charges supplied" if need==0 else "Unload at the beacon"
	if more>0: note = "Collect %.1f kg more" % (ceilf(more*10.0)/10.0)
	v.label(x+16,y+216,note,15,UI.SEA if need==0 else UI.GOLD,true)
	v.label(x+238,y+216,"120 kg per pad",14,UI.MUTED,true,148,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var top := y+249+i*94
		var tint := UI.GOLD if i==0 else UI.SEA
		var owner := Tools.carried(e,i)
		var missing := Soil.BATCH-Tools.available_soil(e,i)
		var status := "Needs %.1f kg" % (ceilf(missing*10.0)/10.0) if missing>0 else "Ready to fire"
		if b.stage=="plan": status = "Level site first"
		elif i in laid: status = "Laid"
		elif owner!="": status = "Suit 0"+owner
		elif not b.dropped[i].is_empty(): status = "Set down"
		elif i in fired: status = "At press"
		elif Tools.reserved(e,"","sinter",i): status = "Heating"
		v.box(Rect2(x,top,404,82),UI.FIELD,11,UI.EDGE)
		v.label(x+16,top+29,"Side "+("A" if i==0 else "B"),16,tint,true)
		v.label(x+180,top+29,status,15,UI.PAPER,true,207,HORIZONTAL_ALIGNMENT_RIGHT)
		var count := Soil.BLOCKS if i in laid else Tools.laid_count(b.feed[i])
		for j in Soil.BLOCKS:
			var color := tint if j<count else (Color(tint,0.42) if i in fired else UI.EDGE)
			v.box(Rect2(x+16+39*j,top+44,34,19),color,3)
		v.label(x+260,top+60,"%d / 6 laid" % count,14,tint,true,127,HORIZONTAL_ALIGNMENT_RIGHT)
	var assay := Ground.site(e.site,e)
	v.label(x,y+467,"Solar press   ·   %d%% sun   ·   %d%% ore" % [assay.sun,assay.ore],17,UI.SEA,true)
	v.paragraph(x,y+494,402,"Each 60 kg charge yields six 8 kg blocks. The sieve leaves 12 kg of coarse rock behind.",15,UI.PAPER,21)
	var hint := "Heat with F. Release near 1050 °C in the teal band. Hold Shift to cool. Lift with F, press 5 to find the socket and hold F to lay the blocks."
	if b.stage=="plan": hint = "One suit can level the site with F while Trail collects regolith. Surveying locks this footprint."
	elif more>0: hint = "Lower the drums with R. Follow the arrow south with W or S. Return to the teal circle, brake with Space and tip with F."
	elif need>0: hint = "Return to the beacon. Brake with Space and use F to tip the hopper. Press V to step out and 5 to find the press."
	v.paragraph(x,y+554,402,hint,15,UI.PAPER,21)
	v.line(x,y+625,x+404,y+625,UI.EDGE)
	v.paragraph(x,y+650,402,"From Ardin    ·    Frame, electronics and both equipment cases arrive on the pallet.",14,UI.MUTED,20)


func parts(v, e: Dictionary, x: float, y: float) -> void:
	var b: Dictionary = e.build
	if Soil.equipped(e) and b.stage in ["plan","pave"]:
		materials(v,e,x,y)
		return
	var tool: String = Tools.FINISH[e.project]
	v.label(x,y+116,Plan.NAMES[e.project].to_upper(),15,UI.PAPER,true,228)
	v.label(x+222,y+116,"%d / %d sets fitted" % [b.courses[0]+b.courses[1],Tools.STOPS*2],15,UI.SEA,true,182,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var top := y+133+i*218
		var owner := Tools.carried(e,i)
		var tint := UI.GOLD if i==0 else UI.SEA
		var location := "Cargo pad"
		if owner!="": location = "Suit 0"+owner
		elif not b.dropped[i].is_empty(): location = "Set down"
		elif b.courses[i]==Tools.STOPS: location = "Empty"
		v.box(Rect2(x,top,404,205),UI.FIELD,11,UI.EDGE)
		v.label(x+16,top+31,Tools.CASES[e.project][i],18,tint,true,242)
		v.label(x+261,top+31,location,14,UI.PAPER,true,126,HORIZONTAL_ALIGNMENT_RIGHT)
		v.line(x+16,top+47,x+388,top+47,UI.EDGE)
		for j in Tools.STOPS+1:
			var finish := j==Tools.STOPS
			var label: String = Tools.ACTION[tool] if finish else Tools.FITTINGS[e.project][i][j]
			var done: bool = i in b.seams if finish else b.courses[i]>j
			var active: bool = not done and b.courses[i]==j and b.stage=="frame"
			var state := "Done" if done else "Packed"
			if finish:
				state = Tools.SEALED[tool] if done else "Pending"
				if not done and tool in Tools.TARGET: state = "Target   "+Tools.instrument(tool,i,Tools.mark(tool,i))
			elif active: state = "Fit next" if owner!="" else "Collect case"
			if active and b.feed[i]>0: state = "%d%% fitted" % mini(99,roundi(b.feed[i]*100))
			var base := top+77+j*35
			if active: v.box(Rect2(x+8,base-23,388,31),Color(tint,0.11),6)
			v.draw_circle(Vector2(x+22,base-5),4.3,tint if active else (UI.SEA if done else UI.MUTED),done or active,-1 if done or active else 1.4,true)
			v.label(x+39,base,label,15,UI.PAPER,true,191)
			v.label(x+226,base,state,14,tint if active else (UI.SEA if done else UI.MUTED),true,161,HORIZONTAL_ALIGNMENT_RIGHT)
	var hint := "Level the foundation and tighten both anchors to release the frame."
	if b.stage=="frame":
		hint = "Pick up a case with F. Press 5 to find the next fitting. Stop and press G to leave a case for your partner."
		var mine: Dictionary = e.walkers.get(str(v.link.seat),{})
		if mine.get("bundle",-1)>=0:
			hint = "Press 5 to follow your case to its next socket. Hold F to fit one set, or stop and use G to put the case down."
		elif b.courses.min()==Tools.STOPS or (b.courses.max()==Tools.STOPS and b.seams.is_empty()):
			hint = "Release F inside the teal band. The two sides have separate targets."
			if tool=="welder": hint = "Hold F to weld each seam. You can stop partway through and pick up where you left off."
			if tool in Tools.REVERSE: hint = "Release F inside the teal band. If you overshoot, keep F down and hold Shift to reverse slowly."
	if b.stage=="ready": hint = "Both sides are finished. Stand near the building or board Trail and press F to test the equipment."
	v.paragraph(x,y+601,398,hint,15,UI.PAPER,22)


func draw(v) -> void:
	var x := at.x
	var y := at.y
	if not has_parts(v): listing = false
	var stale := revision!=rev(v)
	warning = "Plan changed. Reload to see your partner’s edit." if stale else Plan.issue(draft)
	var spec: Array = draft[kind]
	var fixed := kind in locked
	v.draw_rect(Rect2(-v.position,v.get_parent_control().size),Color("020814a8"))
	v.regions.clear()
	v.box(Rect2(at,Vector2(1072,706)),Color("081525fb"),16,UI.EDGE)
	v.label(x+31,y+46,"Parts and tools" if listing else "Oru site plan",26,UI.PAPER,true)
	var note := "Cases are square. Circles mark the next work points." if listing else "26 m graded pad     ·     Keep the south approach clear."
	v.label(x+33,y+73,Ground.title(site,data(v))+"    /    "+note,15,UI.MUTED)
	if has_parts(v):
		v.button("plan:parts",Rect2(x+738,y+26,168,42),"Site plan   I" if listing else "Parts list   I",UI.SEA,true,15)
	v.button("plan:close",Rect2(x+920,y+26,123,42),"Close   B",UI.FIELD,true,15)
	map(v)
	x += 636
	if listing:
		parts(v,data(v),x,y)
		return
	v.label(x,y+116,"FOUNDATIONS",14,UI.SEA,true)
	v.label(x+165,y+116,"Regolith    %.1f kg" % data(v).regolith.kg,14,UI.MUTED,true,239,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(3):
		var id: String = Plan.KINDS[i]
		var top := y+133+i*59
		var item := Rect2(x,top,404,51)
		var hover: bool = v.hot("plan:"+id,item)
		v.box(item,UI.EDGE if hover else UI.FIELD,9,COLOR[id] if kind==id else UI.EDGE)
		v.box(Rect2(x+12,top+14,24,24),COLOR[id],6)
		v.centered(Rect2(x+12,top+14,24,24),str(i+1),14,UI.BG)
		v.label(x+49,top+31,Plan.NAMES[id],16,UI.PAPER,true)
		v.label(x+243,top+31,"Fixed" if id in locked else ("Editing" if id==kind else "Planned"),14,COLOR[id] if id==kind else UI.MUTED,true,143,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(x,y+345,"EAST",13,UI.MUTED,true)
	v.label(x+135,y+345,"NORTH",13,UI.MUTED,true)
	v.label(x+270,y+345,"ROTATION",13,UI.MUTED,true)
	v.label(x,y+373,"%+.1f m" % spec[0],21,UI.PAPER,true)
	v.label(x+135,y+373,"%+.1f m" % -spec[1],21,UI.PAPER,true)
	v.label(x+270,y+373,"%+.0f°" % rad_to_deg(spec[2]),21,UI.PAPER,true)
	v.button("plan:left",Rect2(x,y+394,198,41),"↶   15° left     Q",UI.FIELD,not fixed,15)
	v.button("plan:right",Rect2(x+206,y+394,198,41),"15° right     E   ↷",UI.FIELD,not fixed,15)
	v.paragraph(x,y+471,398,"Drag a footprint, click a new centre or use the arrow keys to move 0.5 m. Gold dots mark tool stations.",15,UI.PAPER,23)
	var text := "You and your partner will see this plan." if not fixed else "The foundation has been laid here."
	if fixed and kind in data(v).regolith.pads: text = "Twelve blocks made from Oru regolith support this foundation."
	if in_flight and kind==data(v).project and data(v).build.get("stage")=="pave":
		text = "Survey complete. Press I to check the regolith supply and both sides of the pad."
	if in_flight and data(v).job=="builder" and not fixed and data(v).build.get("stage")=="plan":
		text = "Applying selects this kit for the next build."
	if warning!="": text = warning
	v.box(Rect2(x,y+545,404,65),Color("182f40") if warning=="" else Color("462932"),9)
	v.paragraph(x+13,y+570,376,text,14,UI.SEA if warning=="" else UI.RED,20)
	v.button("plan:reset" if stale else "plan:revert",Rect2(x,y+628,124,48),"Reload   R" if stale else "Revert",UI.FIELD,true,15)
	v.button("plan:apply",Rect2(x+135,y+628,269,48),"Apply plan    Enter",UI.GOLD,not fixed and warning=="",16)
