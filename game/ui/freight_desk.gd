# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Flight planning belongs to a seat. The ledger, the physical manifest
## and the resulting vehicle belong to the host session.
const Draft := preload("res://game/model/freight_plan.gd")
const Program := Draft.Program
const Cargo := Draft.Cargo
const Logistics := Draft.Logistics
const Outpost := Draft.Outpost
const UI := preload("res://game/ui/surface.gd")
const Art := UI.Art
const ITEMS := ["grid","habitat","garden","mixed","water","food","cells","fuel","shell","bench","loft","truss","pier","empty"]
const DETAIL := {
	"grid":"Ship the array, drill and controls. Use the solar press for the 120 kg of local soil.",
	"habitat":"Bring the hull and air loop. Use 120 kg of Oru soil to make the footings.",
	"garden":"Bring glass, pumps and lamps. The foundation needs 120 kg of Oru soil.",
	"fuel":"A 156 kg pallet adds 120 kg of usable propellant to the 360 kg surface tank.",
	"loft":"Close three rings of the pressure hull on EVA. Adds four berths at Waystation.",
	"truss":"Join the bus bar and fly an 84 kg beam with two jet packs. Adds solar wings.",
	"pier":"Fit the pump, two cold berths and radiators. Adds four chilled sample lockers.",
	"shell":"Bring both lab parts in either order. The first waits in storage beside the habitat.",
	"bench":"Deliver the instrument bench. Mount the completed lab on the habitat and calibrate it.",
	"empty":"With one empty rack, choose at least one case to bring home."
}
const INK := Color("102038ed")
const TEAL := Color("123e4a")
var draft := Draft.new()
var showing := false
var page := "plan"
var pending := false
var cached := {}
var last := {}


func open(c: UI, requested: String="") -> void:
	showing = true
	pending = false
	page = "stores" if requested=="stock" else "plan"
	draft.start(c.link.state,requested)
	last = {}
	c.focus_id = ""


func close(c: UI) -> void:
	showing = false
	pending = false
	c.focus_id = ""


func map_button(c: UI) -> String:
	return "program:waystation" if c.browsing and c.lessons.page=="waystation" else "program:freight"


func press(c: UI, action: String) -> void:
	var value := action.get_slice(":",2)
	var state := c.link.state
	var p := draft.plan
	match action.get_slice(":",1):
		"close": close(c)
		"stores","plan","review": page = action.get_slice(":",1)
		"project": open(c,value)
		"reset","reset_live": open(c)
		"bay":
			if value=="add": draft.twin(true)
			elif value=="drop": draft.twin(false)
			else: draft.bay = int(value)
		"item": draft.choose(value)
		"route": p.slots[draft.bay].route = value
		"back":
			p.back = int(value)
			if not p.back: p.erase("cache")
		"cache":
			if p.get("cache",false): p.erase("cache")
			elif p.back: p.cache = true
		"pump": p.top_up = not p.top_up
		"stack": draft.stack = value
		"convert","shift":
			var cmd := {"op":action.get_slice(":",1),"revision":state.outpost.revision}
			if cmd.op=="shift": cmd.crop = state.outpost.crop
			else: cmd.recipe = value
			c.link.send(cmd)
		"dispatch":
			pending = true
			c.link.send(draft.command())
	last = {}


func accepted(state: Dictionary) -> bool:
	if not pending or state.design.revision==draft.revision: return false
	pending = false
	var kit := Draft.Assembly.kit(state.design,"lander")
	return state.assignment==draft.project and kit.get("manifest",state.get("pending_freight",{}))==draft.plan


func draw(c: UI) -> void:
	Art.stars(c,Rect2(0,0,1280,742),210,381)
	Art.logo(c,Vector2(50,49),1.0)
	c.label(87,58,"Lunar freight",28,UI.PAPER,true)
	c.button("ship:plan",Rect2(324,30,153,40),"Flight plan",UI.SEA if page=="plan" else UI.FIELD,true,16)
	c.button("ship:review",Rect2(487,30,152,40),"Flight review",UI.SEA if page=="review" else UI.FIELD,true,16)
	c.button("ship:stores",Rect2(649,30,204,40),"Stores and projects",UI.SEA if page=="stores" else UI.FIELD,true,16)
	c.button(map_button(c),Rect2(900,30,170,40),"Missions    P",UI.FIELD,true,15)
	c.button("ship:close",Rect2(1082,30,167,40),"Back    Esc",UI.FIELD,true,15)
	if page=="stores":
		inventory(c)
		c.footer("Every four-day shift uses food, water, oxygen and power. The field lab packs one case per shift.")
		return
	var state := c.link.state
	var cmd := draft.command()
	cmd.latest = [state.design.revision,state.outpost.revision]
	if cmd!=last:
		last = cmd
		cached = draft.report(state)
	if page=="review":
		review(c,cached)
		c.footer("This forecast assumes a safe recovery. The pilot still flies the rocket and arms each planned burn.")
	else:
		editor(c)
		c.footer("Load Lark’s racks and set a route for each pallet. The orbiter’s cargo bay stays free. Open Flight review to see the result.")
	performance(c,state,cached)


func editor(c: UI) -> void:
	var p := draft.plan
	var line: Dictionary = p.slots[draft.bay]
	var wide := Cargo.wide(p)
	var career := draft.project!=""
	c.box(Rect2(30,93,752,644),INK,16,UI.EDGE)
	var name: String = Program.FLIGHTS[draft.project].name if career else "Free flight    /    Rehearsal"
	c.label(54,133,name,22,UI.GOLD,true)
	var sub := "Practice with a temporary site. Career stock and awards stay unchanged."
	if career:
		sub = Logistics.progress(c.link.state.outpost.freight,draft.project)
		if sub=="": sub = Program.FLIGHTS[draft.project].goal
		if draft.suggestion!="": sub = draft.suggestion
	c.label(55,161,sub,14,UI.MUTED,false,685)
	c.button("ship:reset",Rect2(632,111,125,37),"Refresh",UI.FIELD,true,14,"Discard this draft and review the current shared plan.")
	for i in range(2):
		var x := 54.0+357.0*i
		var area := Rect2(x,183,346,75)
		if i==1 and not wide:
			c.button("ship:bay:add",area,"+   Add second rack   ·   Lark XL",UI.FIELD,true,16,"Adds a 142 kg rack and 280 kg of descent fuel.")
			continue
		var item: Dictionary = p.slots[i]
		var hover := c.hot("ship:bay:"+str(i),area)
		c.box(area,TEAL if draft.bay==i else UI.FIELD,10,UI.PAPER if hover else (UI.SEA if i==draft.bay else UI.EDGE))
		c.label(x+17,212,"A" if i==0 else "B",20,UI.SEA,true)
		c.label(x+48,212,Cargo.NAMES[item.kind],17,UI.PAPER,true)
		c.label(x+49,238,Cargo.ROUTE_NAMES[Cargo.ROUTES.find(item.route)]+"    ·    %.0f kg" % Cargo.KG[item.kind],14,UI.MUTED)
		if i==1: c.button("ship:bay:drop",Rect2(x+293,200,38,38),"×",UI.FIELD,true,20,"Remove rack B and the extra tank.")
	c.label(55,295,"PALLET FOR RACK "+("A" if draft.bay==0 else "B"),13,UI.SKY,true)
	c.label(320,295,"Maximum on board   ·   540 kg",14,UI.MUTED,false,436,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(ITEMS.size()):
		var k: String = ITEMS[i]
		var rect := Rect2(54+238*(i%3),304+48*floori(i/3.0),227,44)
		var chosen: bool = line.kind==k
		var hover := c.hot("ship:item:"+k,rect,detail(k))
		c.box(rect,TEAL if chosen else UI.FIELD,8,UI.PAPER if hover else (UI.SEA if chosen else UI.EDGE))
		var at := rect.position
		symbol(c,k,at+Vector2(24,22),UI.SEA if chosen else UI.SKY)
		c.label(at.x+48,at.y+18,Cargo.NAMES[k],15,UI.PAPER,true)
		var text := "%.0f kg" % Cargo.KG[k]
		var rack: Array = c.link.state.outpost.freight.rack
		if career and k in rack: text += "   ·   %d in orbit" % rack.count(k)
		if k=="fuel": text += "   ·   120 kg usable"
		c.label(at.x+48,at.y+36,text,13,UI.MUTED)
	c.label(55,564,"ROUTE",13,UI.SKY,true)
	for i in range(3):
		var key: String = Cargo.ROUTES[i]
		var enabled: bool = (key=="store" if line.kind in Cargo.HARDWARE else key=="direct" or line.kind!="empty")
		c.button("ship:route:"+key,Rect2(54+238*i,577,227,39),Cargo.ROUTE_NAMES[i],UI.SEA if line.route==key else UI.FIELD,enabled,15,
			["Unload this pallet at the surface beacon.","Dock with Waystation and leave the pallet in lunar orbit.","Launch this rack empty and collect a stored pallet before descent."][i])
	c.line(54,639,756,639)
	c.label(55,670,"Sample cases",16,UI.PAPER,true)
	c.label(55,699,"32 kg each",14,UI.MUTED)
	for i in range(3):
		c.button("ship:back:"+str(i),Rect2(195+53*i,659,46,43),str(i),UI.SEA if i==p.back else UI.FIELD,i<=p.slots.size(),16,"Carry one sealed case in each empty rack after unloading.")
	c.button("ship:cache",Rect2(370,659,170,43),"To Waystation" if p.get("cache",false) else "To Ardin",UI.SEA if p.get("cache",false) else UI.FIELD,p.back>0,15,"Switch between returning the cases to Ardin and leaving them for Sample courier at the pier.")
	c.button("ship:pump",Rect2(551,659,206,43),"Refuel at site    "+("ON" if p.top_up else "OFF"),UI.SEA if p.top_up else UI.FIELD,true,15,"Pump up to 120 kg from surface stock into Lark before ascent.")


static func detail(kind: String) -> String:
	if kind in Outpost.SUPPLIES:
		var pack: Dictionary = Outpost.SUPPLIES[kind]
		return "Food %.0f kg    ·    Water %.0f L    ·    Oxygen %.0f kg    ·    Battery %.0f kWh" % [pack.food,pack.water,pack.air,pack.power]
	return DETAIL[kind]


static func symbol(c: UI, kind: String, at: Vector2, color: Color) -> void:
	c.draw_set_transform(at)
	match kind:
		"fuel","water":
			for i in [-1,1]:
				c.box(Rect2(6*i-5,-11,10,23),color,4)
				c.line(i*6,-14,i*6,-11,UI.PAPER,3)
				c.box(Rect2(i*6-5,0,10,5),UI.GOLD if kind=="fuel" else UI.FIELD,1)
		"grid","loft","truss":
			for i in [-1,1]:
				c.box(Rect2(9*i-5,-8,10,16),UI.FIELD,1,color)
				for y in [-3,2]: c.line(9*i-4,y,9*i+4,y,color,1)
			c.box(Rect2(-3,-12,6,24),UI.PAPER,3)
		"habitat","shell","garden":
			c.draw_arc(Vector2(0,6),12,PI,TAU,32,color,2.0,true)
			c.line(-14,7,14,7,UI.PAPER,2.5)
			if kind=="garden":
				c.line(-5,-1,1,6,UI.SEA,2)
				c.line(0,6,5,-3,UI.SEA,2)
			elif kind=="habitat": c.box(Rect2(-4,0,8,7),UI.GOLD,1)
			else: c.line(-3,-10,3,-10,UI.GOLD,2.5)
		"empty":
			c.draw_circle(Vector2.ZERO,11,UI.MUTED,false,1.5,true)
			c.line(-8,8,8,-8,UI.MUTED,1.5)
		_:
			c.box(Rect2(-12,-10,24,21),UI.FIELD,3,color)
			c.line(-11,-4,11,-4,color,1.5)
			if kind in ["bench","cells"]:
				for dx in [-6,0,6]: c.line(dx,0,dx,6,UI.GOLD,2.0)
			else: c.line(0,-10,0,10,UI.SEA if kind=="food" else UI.GOLD,2.5)
	c.draw_set_transform(Vector2.ZERO)


func performance(c: UI, state: Dictionary, stats: Dictionary) -> void:
	var p := draft.plan
	var outward := Cargo.transfers(p).size()
	var cache: bool = p.get("cache",false)
	var transfers := outward+int(cache)
	var swap := transfers>0
	var landing := Cargo.landing(p)
	c.box(Rect2(802,93,448,644),INK,16,UI.EDGE)
	c.label(828,132,"Vehicle",21,UI.PAPER,true)
	c.label(979,132,"Lark XL   ·   Twin racks" if Cargo.wide(p) else "Lark   ·   Single rack",15,UI.SEA,true,245,HORIZONTAL_ALIGNMENT_RIGHT)
	var host := c.link.seat == 1
	var keep: bool = draft.can_keep(state) and (host or state.assignment==draft.project)
	if draft.project != "":
		c.button("ship:stack:keep",Rect2(827,155,195,37),"Use our rocket",UI.SEA if draft.stack=="keep" else UI.FIELD,keep,15,
			"Keep your vehicle and fit the cargo when Lark is attached.")
		c.button("ship:stack:pod",Rect2(1031,155,192,37),"Start with one pod",UI.SEA if draft.stack=="pod" else UI.FIELD,host,15,
			"Replace the vehicle with a command pod and keep this cargo order.")
	else:
		for i in range(3):
			var key: String = Draft.STACKS[i]
			c.button("ship:stack:"+key,Rect2(827+135*i,155,126,37),Draft.TITLES[i],UI.SEA if key==draft.stack else UI.FIELD,keep if key=="keep" else host,15,
				["Keep every edited part of the current rocket.","Load the standard two-stage carrier and side boosters.","Fit longer tanks, a wider core and larger side boosters."][i])
	var points := [Vector2(871,249),Vector2(1027,226),Vector2(1178,249)]
	var track := Color("40617b")
	c.draw_line(points[0],points[2],track if outward else UI.SEA,1.8,true)
	c.draw_line(points[0],points[1],UI.SEA if swap else track,1.8,true)
	c.draw_line(points[1],points[2],UI.SEA if swap and landing else track,1.8,true)
	Art.planet(c,points[0],19.5)
	symbol(c,"loft",points[1],UI.SEA if swap else UI.MUTED)
	Art.moon(c,points[2],18.0)
	for i in range(3):
		var sub: String = ["Ardin","Waystation","Outpost"][i]
		var values := ["%.0f kg" % stats.pad,("%d transfers" % transfers if transfers!=1 else "1 transfer") if swap else "Direct","%.0f kg" % stats.down if landing else "No landing"]
		c.centered(Rect2(points[i].x-64,274,128,21),sub,14,UI.MUTED,false)
		c.centered(Rect2(points[i].x-64,296,128,21),values[i],15,UI.SEA if i==1 and swap else UI.PAPER)
	c.line(827,333,1224,333)
	var rows := [["Launch mass","%.2f t" % (stats.wet/1000.0)],["Thrust / weight","%.2f" % stats.twr],
		["Carrier Δv","%.0f m/s" % stats.dv],["Lark Δv at separation","%.0f m/s" % stats.lander if landing else "—"],
		["To cold storage","%.0f kg" % (p.back*Cargo.CASE_KG)] if p.get("cache",false) else ["Return cargo","%.0f kg" % stats.home]]
	for i in range(rows.size()):
		var y := 364.0+i*30
		c.label(829,y,rows[i][0],16,UI.MUTED)
		c.label(1066,y,rows[i][1],17,UI.SEA if i==2 else UI.PAPER,true,157,HORIZONTAL_ALIGNMENT_RIGHT)
	c.line(827,504,1224,504)
	var tip := "These pallets cost %.0f m/s of launch Δv compared with empty racks on this rocket." % stats.cost
	if stats.cost<0.5: tip = "An empty launch saves carrier fuel. Collecting stock later adds mass to the descent."
	if cache:
		tip = "After the landing, dock the orbiter at the pier to store the cases. A courier can collect them later."
		if outward>0: tip = "Dock twice. Transfer the pallet before descent. After ascent, return to store the cases at the pier."
	if stats.example != "":
		tip = "Figures use a %s carrier for comparison. Build your own in Assembly." % stats.example
	c.paragraph(829,531,392,tip,15,UI.SKY,21)
	var issue: String = stats.problem
	var replacing: bool = draft.stack!="keep" or state.assignment!=draft.project
	if issue=="" and replacing and 2 in state.locks.values(): issue = "Ask the guest to release the selected part."
	if issue=="" and c.link.seat!=1 and replacing: issue = "The host chooses the project and rocket. Both seats can change the current load."
	var hint := "You can edit the rocket before launch. Recover safely to keep each delivery."
	if draft.project=="": hint = "Rehearsal uses temporary stores. This opens a fully flyable rocket in assembly."
	if draft.stack=="keep": hint = "Only the manifest changes. Your tank dimensions, finish and equipment stay in place."
	if stats.example != "": hint = "Fit Lark in Modules to load the planned cargo. Check your rocket’s flight figures in Assembly."
	if draft.stale(state): c.button("ship:reset_live",Rect2(828,583,395,52),"Refresh shared plan",UI.FIELD,true,16)
	else: c.paragraph(829,603,393,issue if issue!="" else hint,15,UI.RED if issue!="" else UI.MUTED,21)
	var action := "Load current rocket" if draft.stack=="keep" else "Prepare in assembly"
	if stats.example != "": action = "Plan cargo and build"
	if draft.project == "" and state.assignment != "": action = "Open in Free flight"
	c.button("ship:dispatch",Rect2(828,658,395,53),action,UI.GOLD,issue=="",18)


func inventory(c: UI) -> void:
	var state := c.link.state
	var o: Dictionary = state.outpost
	var d: Dictionary = o.freight
	var host := c.link.seat==1
	c.box(Rect2(30,93,603,643),INK,16,UI.EDGE)
	c.label(54,134,"Projects",23,UI.PAPER,true)
	c.label(210,133,"%d freight flights    ·    %d pallets lifted" % [d.flights,d.pallets],15,UI.MUTED,false,394,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(Cargo.FREIGHT.size()):
		var id: String = Cargo.FREIGHT[i]
		var ready := Program.available(id,state.records)
		var y := 158+i*90
		var text := Logistics.progress(d,id)
		if not ready:
			var needs := PackedStringArray()
			for k: String in Program.FLIGHTS[id].needs:
				if k not in state.records: needs.append(Program.FLIGHTS[k].name)
			text = "Requires  "+"  ·  ".join(needs)
		c.box(Rect2(54,y,553,79),UI.FIELD,10)
		c.label(70,y+32,Program.FLIGHTS[id].name,17,UI.SEA if id in state.records else UI.PAPER,true)
		c.label(70,y+58,text,14,UI.MUTED,false,390)
		c.button("ship:project:"+id if ready else "brief:"+id,Rect2(475,y+19,114,41),"Plan" if ready else "View",TEAL if ready else UI.PANEL,true,15)
	c.button("ship:project:sustain",Rect2(55,635,267,43),"Plan resupply" if o.crew else "Needs First residents",TEAL,o.crew,16,
		"Compare all four supply pallets and suggest the one with the most research days for your crop.")
	c.button("ship:project:practice",Rect2(333,635,274,43),"Rehearse in Free flight",UI.FIELD,true,16)
	c.label(55,708,"Rehearsals use a temporary site. Your program stays unchanged.",14,UI.MUTED)
	c.box(Rect2(651,93,599,643),INK,16,UI.EDGE)
	c.label(677,134,"Waystation",23,UI.PAPER,true)
	var status := "%d / 4 berths used" % d.rack.size() if d.depot else "Relay only" if not o.platform.is_empty() else "Awaiting deployment"
	c.label(935,132,status,15,UI.SEA if d.depot else UI.MUTED,true,288,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(Cargo.RACK):
		var x := 676+i%2*280
		var y := 158+floori(i/2.0)*59
		var kind: String = d.rack[i] if i<d.rack.size() else "empty"
		c.box(Rect2(x,y,269,51),UI.FIELD,8,UI.EDGE)
		symbol(c,kind,Vector2(x+25,y+25),UI.SKY)
		var title: String = Cargo.NAMES[kind] if d.depot else "Fit orbital habitat"
		c.label(x+52,y+31,title,15,UI.PAPER if kind!="empty" else UI.MUTED,kind!="empty")
	c.label(677,295,("Pier online     ·     %d / %d cold lockers used" % [d.cold,Cargo.COLD]) if d.pier else ("Power online" if d.truss else "Plan the next module"),14,UI.SEA,true)
	if map_button(c)=="program:waystation":
		c.button("program:freight",Rect2(1053,273,171,32),"Freight map   ›",UI.FIELD,true,14)
	else:
		c.button("program:waystation",Rect2(1053,273,171,32),"Station map   ›",UI.FIELD,true,14)
	c.label(677,330,"Surface stores",21,UI.PAPER,true)
	c.label(948,329,"Day %d    ·    %d cases ready" % [o.days,d.cases],15,UI.SEA,true,275,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(677,364,"Propellant     %.0f / %.0f kg" % [d.fuel,Cargo.CAPACITY],16,UI.GOLD,true)
	c.box(Rect2(925,351,295,12),UI.FIELD,5)
	if d.fuel>0: c.box(Rect2(925,351,295*d.fuel/Cargo.CAPACITY,12),UI.GOLD,5)
	c.line(1121,346,1121,369,UI.PAPER,2)
	c.label(677,391,"Water  %.0f L     ·     Battery  %.0f kWh     ·     Food  %.0f kg     ·     O₂  %.0f kg" % [o.stock.water,o.stock.power,o.stock.food,o.stock.air],15,UI.PAPER)
	c.label(677,414,"Regolith    %.1f kg at the press     ·     %d local foundations" % [o.regolith.kg,o.regolith.pads.size()],15,UI.SEA,true)
	var part := "Lab awaits delivery"
	if d.parts.size()==1: part = Cargo.NAMES[d.parts[0]]+" stored. Bring "+Cargo.NAMES["shell" if d.parts[0]=="bench" else "bench"].to_lower()+"."
	if d.parts.size()==2: part = "Lab online    ·    One case per four-day research shift"
	c.label(677,437,part,15,UI.SKY,true)
	c.button("ship:shift",Rect2(676,451,269,40),"Run four days",UI.FIELD,host and o.crew,15,"Use the current crop and life support settings. Prepare one case if the lab is online.")
	c.button("research",Rect2(956,451,268,40),"Life support and crops",UI.FIELD,true,15)
	c.button("ship:convert:cell",Rect2(676,505,269,41),"Run fuel cell",UI.FIELD,host and o.grid,15)
	c.button("ship:convert:split",Rect2(956,505,268,41),"Split water",UI.FIELD,host and d.returned>=2,15,"Return two cases to qualify the electrolyser.")
	c.label(677,570,"10 kg   →   9 kWh + up to 8 L",14,UI.MUTED)
	c.label(957,570,"18 kWh + 10 L   →   9 kg",14,UI.MUTED)
	c.line(676,593,1224,593)
	c.label(677,623,"LAST FREIGHT RECOVERY",13,UI.SKY,true)
	c.paragraph(677,651,541,"   ·   ".join(d.last) if not d.last.is_empty() else "Recover your first shipment to start the ledger.",15,UI.PAPER,22)


func review(c: UI, stats: Dictionary) -> void:
	var p := draft.plan
	var view: Dictionary = stats.preview
	var career := draft.project!=""
	c.box(Rect2(30,93,752,644),INK,16,UI.EDGE)
	c.label(55,133,"On safe return" if career else "Practice outcome",22,UI.GOLD,true)
	c.button("ship:plan:edit",Rect2(620,108,136,37),"Edit cargo",UI.FIELD,true,15)
	var goals := PackedStringArray()
	for id: String in view.get("awards",[]): goals.append(Program.FLIGHTS[id].name)
	var heading := "New awards    ·    " if career else "Would complete    ·    "
	var summary := heading+"     /     ".join(goals)
	if goals.is_empty():
		summary = "Stores and project progress update even when no new award is due." if career else "Trial flight with a temporary site. Your research program stays unchanged."
	if view.is_empty(): summary = "Resolve the cargo warning to see a forecast."
	c.label(55,166,summary,15,UI.SEA if not goals.is_empty() else UI.MUTED,true,700)
	for i in range(2):
		var x := 54.0+357.0*i
		c.box(Rect2(x,185,346,75),UI.FIELD,10)
		if i>=p.slots.size():
			c.label(x+17,215,"Single rack",16,UI.MUTED,true)
			c.label(x+17,239,"Add rack B to combine deliveries.",14,UI.MUTED)
			continue
		var line: Dictionary = p.slots[i]
		symbol(c,line.kind,Vector2(x+29,222),UI.SKY)
		c.label(x+56,215,("A   " if i==0 else "B   ")+Cargo.NAMES[line.kind],17,UI.PAPER,true)
		c.label(x+56,239,Cargo.ROUTE_NAMES[Cargo.ROUTES.find(line.route)]+"    ·    %.0f kg" % Cargo.KG[line.kind],14,UI.MUTED)
	if not view.is_empty():
		stores_preview(c,view)
	else:
		c.label(55,324,"Check the itinerary",20,UI.RED,true)
		c.paragraph(55,362,673,stats.problem,17,UI.PAPER,26)
		c.paragraph(55,446,673,"The planner checks how much each leg weighs. For a transfer, place any pallet leaving the ship on rack A to make room before filling rack B.",16,UI.SKY,23)
	c.line(54,570,756,570)
	var a: Dictionary = stats.compare.standard
	var b: Dictionary = stats.compare.heavy
	var split: bool = "split" in stats.compare
	c.label(55,602,"SAME CARGO",14,UI.SKY,true)
	c.label(246,603,"Standard",16,UI.PAPER,true,152,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(421,603,"Heavy",16,UI.PAPER,true,152,HORIZONTAL_ALIGNMENT_RIGHT)
	if split: c.label(599,603,"Two singles",16,UI.PAPER,true,152,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(2):
		var y := 635+i*27
		c.label(55,y,"Total launch mass" if i==0 else "Lowest launch Δv" if split else "Ideal carrier Δv",16,UI.MUTED)
		for j in range(3 if split else 2):
			var vehicle: Dictionary = [a,b,stats.compare.get("split")][j]
			var value := "%.2f t" % (vehicle.wet/1000) if i==0 else "%.0f m/s" % vehicle.dv
			c.label(248+176.5*j,y,value,16,UI.PAPER if i==0 else UI.SEA,true,150,HORIZONTAL_ALIGNMENT_RIGHT)
	var tip := "Heavy adds %.2f t at launch for %+.0f m/s. Extra fuel also needs thrust to lift it." % [(b.wet-a.wet)/1000,b.dv-a.dv]
	if split:
		tip = "Two singles use two standard rockets. One heavy launch saves %.2f t of liftoff mass." % ((stats.compare.split.wet-b.wet)/1000)
	c.label(55,704,tip,15,UI.SKY)


func stores_preview(c: UI, view: Dictionary) -> void:
	var old: Dictionary = view.before
	var next: Dictionary = view.after
	var d: Dictionary = next.freight
	var visits := maxi(Cargo.ground(draft.plan).size(),1 if draft.plan.back>0 else 0)
	var trips := ["No landing","1 rover trip","2 rover trips"][visits] as String
	var rack := "%d / 4 berths used" % d.rack.size() if d.depot else "Relay only"
	c.label(55,299,"Waystation    ·    "+rack,16,UI.SKY,true)
	c.label(355,299,"%s     ·     Day %d → %d" % [trips,old.days,next.days],16,UI.PAPER,true,400,HORIZONTAL_ALIGNMENT_RIGHT)
	var keys := Outpost.RESOURCES+["fuel","cases"]
	for i in range(keys.size()):
		var key: String = keys[i]
		var x := 55.0+357.0*(i%2)
		var y := 345.0+50.0*floori(i/2.0)
		var item: String = Outpost.LABELS.get(key,"Propellant" if key=="fuel" else "Cases ready")
		var unit: String = Outpost.UNITS.get(key,"kg" if key=="fuel" else "")
		var cap: float = Outpost.CAPACITY.get(key,Cargo.CAPACITY if key=="fuel" else Cargo.CASES)
		var before: float = old.stock.get(key,old.freight.get(key,0.0))
		var after: float = next.stock.get(key,d.get(key,0.0))
		var tint := UI.SEA if after>before else (UI.GOLD if after<before else UI.MUTED)
		var amounts := "%.1f → %.1f %s" % [before,after,unit]
		if key in ["fuel","cases"]: amounts = "%.0f → %.0f %s" % [before,after,unit]
		c.label(x,y,item,15,UI.PAPER)
		c.label(x+111,y,amounts,15,tint,true,229,HORIZONTAL_ALIGNMENT_RIGHT)
		c.box(Rect2(x,y+10,339,5),UI.FIELD,2)
		if after>0: c.box(Rect2(x,y+10,339*after/cap,5),tint,2)
		c.line(x+339*before/cap,y+7,x+339*before/cap,y+18,UI.PAPER,1.8)
	var line := "Lab parts  %d / 2     ·     Propellant %.0f / %.0f kg     ·     Science home %.0f kg" % [d.parts.size(),d.fuel,Cargo.CAPACITY,d.returned*Cargo.CASE_KG]
	if d.pier: line = "Cold lockers  %d / %d     ·     Ferry runs  %d     ·     Science home %.0f kg" % [d.cold,Cargo.COLD,d.ferries,d.returned*Cargo.CASE_KG]
	if view.soil_kg>0:
		line = "Soil   %.0f kg    ·    At press   %.1f kg    ·    Collect   %.1f kg    ·    %d hopper load%s" % [
			view.soil_kg,old.regolith.kg,ceilf(view.collect*10.0)/10.0,view.loads,"" if view.loads==1 else "s"]
	c.label(55,502,line,15,UI.PAPER,true)
	var advice := "Bring the crew to a powered habitat to begin research shifts."
	if next.crew:
		var supply := Outpost.endurance(next,next.crop)
		advice = "%d more research days at this crop. %s runs out first." % [supply.days,Outpost.LABELS[supply.limit]]
	if view.soil_kg>0:
		advice = "Fire %.0f kg of foundation blocks on Oru. Ship the frame and electronics from Ardin. Spare soil stays at the site." % view.block_kg
	if view.pumped>0: advice = "Assumes Lark takes up to %.0f kg before ascent. Pumping stops at a full tank." % view.pumped
	if not view.excess.is_empty():
		var parts := PackedStringArray()
		for k: String in view.excess: parts.append("%.1f %s %s" % [view.excess[k],Outpost.UNITS[k],Outpost.LABELS[k].to_lower()])
		advice = "Exceeds storage by "+", ".join(parts)+"."
	if view.paused!="": advice = "Research shift paused. "+view.paused
	c.paragraph(55,534,698,advice,15,UI.GOLD if not view.excess.is_empty() or view.paused!="" else UI.MUTED,19)
