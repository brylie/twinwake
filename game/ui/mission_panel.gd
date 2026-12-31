# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Each seat chooses its own explanations. Only the authoritative mission
## log can mark steps complete or unlock a new flight.
const UI := preload("res://game/ui/surface.gd")
const Coach := preload("res://game/ui/coach.gd")
const Flight := Coach.Flight
const Orbit := Coach.Orbit
const Program := Coach.Program
const Assembly := UI.Assembly
const Workshop := preload("res://game/model/workshop.gd")
const QUESTIONS := {
	"hop":["The engine cuts while we’re climbing at 90 m/s. What happens next?","We fall immediately","We keep climbing",1,"Gravity takes time to bring upward speed to zero. Watch the sign of the climb rate."],
	"edge":["The longer tank adds fuel and mass. Which hangar reading compares how much speed we can add?","Ideal delta-v","Wet mass",0,"Ideal delta-v counts propellant and the mass it pushes. Drag and gravity still affect the flight."],
	"arc":["Which change carries the capsule farther east of the pad?","A sideways burn","A later chute",0,"A horizontal push lets the rocket cover distance while it is still climbing, coasting and falling."],
	"orbit":["We are at the high point. Which burn lowers the far side of the orbit for reentry?","Prograde","Retrograde",1,"Retrograde subtracts orbital speed. Gravity bends the path more sharply. Turning without thrust leaves the orbit unchanged."],
	"polar":["Which launch direction lets the radar pass over the poles?","East","North",1,"A northbound launch from the equator puts both poles in the orbital plane."],
	"relay":["What keeps the relay moving after release?","Its orbital speed","Its radio",0,"The relay inherits our sideways speed. Gravity curves its path even with its motor off."],
	"eva":["You release the suit controls as you approach the panel. What stops you?","An opposite pulse","Waiting",0,"There is no air brake on a spacewalk. Thrust in the opposite direction to cancel the drift."],
	"imager":["What determines the highest latitude Tern can pass over?","Antenna length","Orbital inclination",1,"The plane of the orbit sets the ground track. A polar path can reach very high latitudes."],
	"station":["Harbor is ahead in a higher orbit. Where can we catch up?","A lower orbit","An even higher orbit",0,"A lower orbit takes less time. Get ahead of the launch site, then raise the far side to meet Harbor."],
	"service":["Kite is close but approaching fast. What should the crew do before using the arm?","Extend it now","Match velocity",1,"Small distance is only half of rendezvous. High relative speed can damage both craft."],
	"supply":["After unloading 210 kg of cargo, how does the same thrust change our speed?","More slowly","More quickly",1,"With less mass, the same force gives more acceleration. Check the ship mass before and after transfer."],
	"rescue":["With two more people aboard and the same canopies, how will the capsule descend?","Faster","Slower",0,"More weight needs more drag to balance it. With the same canopy area, that happens at a higher speed."],
	"oru":["We are flying past Oru. How do we stay in orbit?","Speed up near Oru","Brake near Oru",1,"Remove orbital energy at closest approach. Check that the far point stays inside Oru’s gravity region."],
	"land":["How do we slow down just above Oru’s surface?","Fire the engine","Open parachutes",0,"A canopy needs moving air. Only thrust can arrest the fall here, so set aside fuel for descent and ascent."],
	"scout":["The same rover drives over a crest with a heavier load. What changes in free fall?","It falls faster","Same acceleration",1,"Oru pulls harder on more mass, but it takes more force to accelerate that mass. The effects cancel in free fall."],
	"platform":["Which motion keeps Waystation above Oru after release?","Orbital speed","A constant hover",0,"The platform inherits the carrier’s sideways speed. The separation spring only moves it clear."],
	"grid":["The motors supply the same torque. What does adding a heavy drill do?","Slower start","Faster start",0,"Torque divided by wheel radius gives a force. The same force accelerates a greater mass more slowly."],
	"habitat":["Why start the grid before sealing a habitat?","Reduce gravity","Power the air loop",1,"Pumps and air scrubbers need continuous power, including when the solar panels are dark."],
	"crew":["The researchers stay behind. With the same fuel, what happens to Lark’s return delta-v?","It increases","It decreases",0,"The engine accelerates less dry mass. The same propellant can make a larger change in velocity."],
	"garden":["Which crop uses more water and electric light for a larger harvest?","Leaf greens","Dwarf beans",1,"A four-day bean crop produces about 5.4 kg. Check how much water and battery charge would remain."],
	"heavy":["You add a pallet without changing fuel or engines. Which figure falls?","Dry mass","Available Δv",1,"You accelerate more mass with the same propellant. Bigger tanks can help, but the lower stages have to lift that fuel too."],
	"depot":["What must match before the final approach to Waystation?","Speed and direction","Radio power",0,"An intercept gets you to the same point. Matching velocity keeps the station within reach of your small jets."],
	"truss":["You release a bus bar while drifting. Where does it go?","Stops at once","Drifts with you",1,"It keeps the velocity of your gloves at release. Brake before you let go, or recover the part with the line."],
	"pier":["The pump is heavier than a bus bar. How does your pack respond?","Slower to brake","Stops faster",0,"The jets give the same thrust. With more inertia, begin your braking burn earlier."],
	"ferry":["If a pallet waits at Waystation, where does its mass still cost fuel?","Ardin liftoff","Lark descent",1,"You picked it up in orbit. The descent engine has to slow the fully loaded lander."],
	"courier":["Why can the courier leave Lark at home?","No surface landing","No gravity in orbit",0,"The crew collect cases through the docking port. They save the mass of Lark and its propellant."],
	"fuel":["How much usable fuel reaches the base in two 156 kg canisters?","312 kg","240 kg",1,"Each canister has 36 kg of tank and plumbing. The lander still has to brake the full 312 kg."],
	"annex":["Why divide the lab into two shipments?","Lower peak mass","Higher gravity",0,"Each leg can use a smaller carrier. The first piece stays at the outpost while the crew flies for the second."],
	"returns":["What does a 32 kg sample case change on the return?","Ascent mass","Oru’s gravity",0,"The engine must accelerate the extra mass. You also bring it through the escape burn and under the parachutes."],
	"sustain":["How can a crew avoid running out before harvest?","Eat future crops","Keep a food reserve",1,"The outpost stores enough rations for the full shift. New food enters stores at harvest."],
}
var focus := ""
var quiz := false
var answer := -1
var hints := true


static func row_pitch(count: int) -> float:
	return minf(30.0,268.0/count)


static func checklist_footer(count: int) -> float:
	return 531.0 if count>=8 else 499.0


func task_list(c: UI, state: Dictionary) -> void:
	var s: Dictionary = state.vessel
	var id: String = state.assignment
	var spec: Dictionary = Program.FLIGHTS[id]
	var steps := Program.steps(s)
	var done := Program.marks(state.events,s)
	var missing := Program.remaining(s,state.events)
	var end: bool = s.impacted or s.recovery.phase=="splash"
	var x := c.size.x-410.0
	var y := 99.0
	var footer := y+checklist_footer(steps.size()) if not quiz else y+499.0
	c.panel(x,y,394,footer-y+53,spec.name)
	x += 17
	if quiz:
		predict(c,id,x,y)
		return
	var current: String = "" if missing.is_empty() else missing.front()
	c.label(x,y+78,"FLIGHT CHECKLIST" if not end else "FLIGHT RESULTS",13,UI.SKY,true)
	c.label(x,y+78,"%d / %d" % [steps.size()-missing.size(),steps.size()],14,UI.SEA,true,358,HORIZONTAL_ALIGNMENT_RIGHT)
	var pitch := row_pitch(steps.size())
	for i in range(steps.size()):
		var stage: String = steps[i]
		var at := y+87.0+i*pitch
		var field := Rect2(x-3,at,365,pitch-1.0)
		var hover := c.hot("explain:"+stage,field)
		var accent := UI.SEA if stage in done else (UI.RED if end else (UI.GOLD if stage==current else UI.MUTED))
		if stage==focus or hover or (focus=="" and stage==current):
			c.box(field,Color(accent,0.12),6)
		var p := Vector2(x+12,at+pitch*0.5)
		c.draw_circle(p,6,accent,stage in done,-1.0 if stage in done else 1.6,true)
		if stage in done:
			c.draw_polyline(PackedVector2Array([p+Vector2(-3,0),p+Vector2(-1,2),p+Vector2(3,-2)]),UI.BG,1.8,true)
		c.label(x+31,at+pitch*0.5+5,Program.cue(stage,s.expedition)[0],14 if pitch<26 else 15,accent,stage==current or hover)
	var top: float = y+98.0+steps.size()*pitch
	c.line(x,top,x+360,top)
	if end and focus=="":
		var won := missing.is_empty()
		c.label(x,top+24,"RECOVERED" if won else "TRY AGAIN",14,UI.SEA if won else UI.GOLD,true)
		var note := "Review your research options." if won else str(Program.STEPS[current][1])
		if won and ("trip" in s.expedition or id=="courier"):
			note = Program.feedback(state.events)
		if s.impacted:
			note = state.events.back().title+". "+note
		if won:
			var total := Program.Technology.balance(state.records,state.research)
			var receipt := Program.research_receipt(state.events)
			if receipt!="":
				if "trip" in s.expedition or id=="courier":
					note = receipt.split("   ")[0]+"    ·    "+note
				else: note = receipt+"    ·    Spend in Technology or save for later."
			if id not in Flight.TestRange.TARGETS and c.link.seat==1:
				# A long checklist leaves room for the shortcut in the header.
				c.button("review_tech",Rect2(x+144,top+4,214,29),"Technology    ·    %d RP    ›" % total,UI.FIELD,true,14,
					(receipt+"   ·   " if receipt!="" else "")+"Review the crew’s research options.")
			else:
				c.label(x,top+24,"%d RP available" % total,14,UI.GOLD,true,358,HORIZONTAL_ALIGNMENT_RIGHT)
		elif id in Program.SUBORBITAL:
			note = Workshop.diagnosis(s,state.events)
		if state.program_error!="": note = state.program_error
		c.paragraph(x,top+47,359,note,15,UI.PAPER,19)
		if won and id in Flight.TestRange.TARGETS and c.link.seat==1:
			c.button("review_tech",Rect2(x,footer-109,358,37),"Review technology    ›",UI.FIELD,true,15,"Return to the mission map and choose research with the crew.")
		if id in Program.SUBORBITAL:
			c.metric(x,footer-48,360,"Peak   /   From pad","%.2f km   /   %.1f km" % [s.training.peak/1000.0,s.training.range/1000.0])
		else:
			c.metric(x,footer-48,360,"From pad","%.1f km" % (s.training.range/1000.0))
		c.metric(x,footer-20,360,"Water contact","%.2f m/s" % s.recovery.speed if not s.impacted else "Not recovered")
	else:
		var key := focus if focus!="" else current
		var reason: String = spec.why if key=="" else Program.cue(key,s.expedition)[1]
		c.label(x,top+25,"WHY THIS STEP" if key!="" else "TAKEAWAY",13,UI.SKY,true)
		if focus!="": c.button("follow_step",Rect2(x+230,top+6,127,25),"Follow flight",UI.FIELD,true,13)
		var line := c.paragraph(x,top+47,359,reason,15,UI.PAPER,19)
		c.paragraph(x,line+7,359,spec.crew,14,UI.MUTED,18)
	if end:
		var lesson := id in Flight.TestRange.TARGETS
		var caption := "Missions" if missing.is_empty() else ("Refit & retry" if lesson else "Back to hangar")
		c.button("flight_program",Rect2(x,footer,193,38),caption,UI.GOLD,c.link.seat==1,15,"The host brings both players back.")
		if lesson and missing.is_empty():
			c.button("refit",Rect2(x+202,footer,157,38),"Refit & retry",UI.FIELD,c.link.seat==1,14,"Keep this rocket and mission for another launch.")
		else:
			c.button("log",Rect2(x+202,footer,157,38),"Flight log    L",UI.FIELD,true,14)
	else:
		c.button("predict",Rect2(x,footer,183,38),"Test a prediction",UI.FIELD,true,14)
		c.button("hints",Rect2(x+191,footer,168,38),"Tips   "+("On" if hints else "Off"),UI.SEA if hints else UI.FIELD,true,14)


func predict(c: UI, id: String, x: float, y: float) -> void:
	var q: Array = QUESTIONS[id]
	c.label(x,y+91,"MAKE A PREDICTION",14,UI.GOLD,true)
	var at := c.paragraph(x,y+133,359,q[0],19,UI.PAPER,28)
	for i in range(2):
		var color := UI.FIELD
		if answer!=-1:
			if i==q[3]: color = UI.SEA
			elif answer==i: color = UI.RED
		c.button("answer:"+str(i),Rect2(x,at+i*49,359,42),q[i+1],color,true,16)
	if answer!=-1:
		c.label(x,at+126,"That’s right." if answer==q[3] else "Try the other prediction.",16,UI.SEA if answer==q[3] else UI.GOLD,true)
		c.paragraph(x,at+153,359,q[4],16,UI.PAPER,21)
	c.label(x,y+471,"Local practice. Your crew’s flight keeps moving.",14,UI.MUTED)
	c.button("predict",Rect2(x,y+497,359,38),"Back to checklist",UI.FIELD,true,15)


func controls(c: UI, state: Dictionary, pilot: bool) -> void:
	var planner: bool = c.owns_systems()
	var s: Dictionary = state.vessel
	var o: Dictionary = s.ops
	var x := c.size.x-405.0
	var y := 99.0
	c.panel(x,y,389,548,"Operations")
	x += 17
	if not s.lander.is_empty():
		var l: Dictionary = s.lander
		var a := Orbit.metrics(s)
		var parked := Flight.Lander.orbiter(s,s.time)
		c.metric(x,y+83,354,"Lander fuel","%.1f kg" % l.fuel)
		c.metric(x,y+113,354,"Delta-v","%.0f m/s" % Flight.Lander.budget(l))
		c.metric(x,y+143,354,"Vertical speed","%+.2f m/s" % a.vr)
		c.metric(x,y+173,354,"Horizontal speed","%.1f m/s" % a.vt)
		var gear := "Extending" if l.gear and s.time-l.gear_at<2.0 else ("Locked" if l.gear else "Stowed")
		c.metric(x,y+203,354,"Landing gear",gear)
		var distance := Flight.Rendezvous.distance(parked,s)
		c.metric(x,y+233,354,"Orbiter range","%.1f m" % distance if distance<1000.0 else "%.2f km" % (distance*0.001))
		c.metric(x,y+263,354,"Surface sample","Secured" if l.sample else "Empty")
		c.metric(x,y+293,354,"Lunar touchdown","%.2f m/s" % l.touch if l.touch>0 else "Pending")
		if l.phase in ["berth","docking","handover"]:
			var moving: bool = l.phase=="docking"
			var by_hand: bool = moving and not l.approach.assisted
			var gap: float = Flight.Rendezvous.remaining(l.approach) if "approach" in l else l.gap-l.contact-Flight.Rendezvous.TRAVEL
			c.metric(x,y+328,354,"To contact","%.2f m" % maxf(0.0,gap))
			c.metric(x,y+358,354,"Closing speed","%.2f m/s" % maxf(0.0,l.closing))
			if l.phase=="berth" or by_hand:
				c.paragraph(x,y+402,350,"Pilot controls speed with W/S. Engineer steers with arrows, brakes with X and locks the clamps. R looks through the port.",14,UI.PAPER,20)
				if l.phase=="berth":
					c.button("fly_join",Rect2(x,y+480,173,39),"Fly approach",UI.SEA,pilot,15)
				c.button("rejoin",Rect2(x+181,y+480,173,39),"Auto dock",UI.FIELD,pilot,15)
			else:
				var what := "Clamps locked. The crew can transfer safely." if l.phase=="handover" else "Docking assist is steering. The spring ring absorbs the last few centimetres of motion."
				if l.remote and l.phase=="handover": what = "Clamps locked. The researchers stay on Oru."
				c.paragraph(x,y+406,348,what,15,UI.PAPER,21)
			return
		if l.phase=="surface" and "landed" in s.get("oru",{}):
			var region := Flight.Lander.Atlas.surface(s)
			var slope := Flight.Lander.Atlas.slope(region)
			var margin := Flight.Lander.surface_margin(s)
			var packed: bool = s.get("expedition",{}).get("phase")=="packed"
			c.metric(x,y+328,354,"Ground slope","%.1f°" % slope)
			c.metric(x,y+358,354,"Lark payload","%.0f kg" % l.cargo_kg)
			c.metric(x,y+388,354,"Margin after delivery" if packed else "Return margin","%+.0f m/s" % margin,UI.GOLD if margin<0 else UI.SEA)
			var note := "Steep ground needed a longer burn. " if slope>=3.0 else "A gentle slope saved landing fuel. "
			note += "The estimate covers liftoff and the turn back to the orbiter."
			if margin<0:
				note = "Little fuel for reunion. On the next try, lower the orbit or land nearer its track."
			c.paragraph(x,y+435,348,note,15,UI.MUTED,21)
			return
		if s.get("expedition",{}).is_empty():
			c.paragraph(x,y+348,348,Program.FLIGHTS.land.why,16,UI.PAPER)
		else:
			c.metric(x,y+328,354,"Lark payload","%.0f kg" % l.cargo_kg)
			c.metric(x,y+358,354,"Loaded mass","%.0f kg" % (Flight.Lander.dry(l)+l.fuel))
			c.metric(x,y+388,354,"Crew","Remote return" if l.remote else "2 researchers" if state.assignment=="crew" else "2 flight seats")
		c.paragraph(x,y+454,348,"M shows the return ship in its own orbit. Plan the reunion from low orbit after liftoff.",14,UI.MUTED)
		return
	var allow: bool = state.suits.is_empty() and not s.impacted and s.recovery.phase=="stowed" and s.mode=="manual" and Orbit.stable(s) and state.rate==1 and s.plan.is_empty() and not Flight.Payload.busy(s)
	var mass_label := "Ship mass" if o.passengers==0 else "Ship + %d passengers" % o.passengers
	c.metric(x,y+82,354,mass_label,"%.0f kg" % Flight.Vehicle.mass(s,state.stages))
	if "lander" in o.kits:
		var load: String = Assembly.MANIFEST[o.freight]
		if "manifest" in o:
			var racks := "2 racks" if Program.Cargo.wide(o.manifest) else "1 rack"
			load = "%s   ·   %.0f kg" % [racks,Program.Cargo.mass(Program.Cargo.loaded(o.manifest,o.exchanged))]
		if o.lander_gone:
			load = "%.0f kg returned" % (o.cases*Program.Cargo.CASE_KG) if o.get("cases",0)>0 else "Released"
		c.metric(x,y+109,354,"Lark stage",load,UI.SEA)
	elif "collect" in o:
		c.metric(x,y+109,354,"Samples aboard","%.0f / %.0f kg" % [o.cases*Program.Cargo.CASE_KG,o.collect*Program.Cargo.CASE_KG],UI.SEA)
	else:
		c.metric(x,y+109,354,"Passengers","%d / %d" % [o.passengers,2 if "cabin" in o.kits else 0])
	var cargo: String = Assembly.LOAD_NAMES[o.cargo] if "bay" in o.kits else "No bay"
	if o.delivered: cargo = "Delivered"
	if not o.deployed.is_empty(): cargo += "   ·   Deployed"
	c.metric(x,y+136,354,"Orbiter bay",cargo,UI.SEA)
	var keys := []
	if "solar" in o.kits: keys.append(["power","Solar wings out" if o.power else "Extend wings",not o.power])
	if "radio" in o.kits: keys.append(["link","Radio linked" if o.link else "Connect radio",o.power and not o.link])
	if "bay" in o.kits:
		keys.append(["close_bay" if o.open else "open_bay","Close bay" if o.open else "Open bay",o.state in ["","docked"] or (o.state=="capture" and o.target=="kite")])
		if o.cargo in ["relay","imager","platform"] and (o.cargo=="platform")==(s.body==Orbit.MOON):
			if o.deployed.is_empty(): keys.append(["deploy_sat","Release satellite",o.open and o.link])
			else: keys.append(["signal","Signal received" if o.signal else "Check signal",not o.signal])
	if s.body==Orbit.HOME and o.state=="":
		if "port" in o.kits: keys.append(["meet_harbor","Meet Harbor",planner and o.link])
		if "arm" in o.kits: keys.append(["meet_kite","Find Kite",planner and o.link])
		if s.training.id=="orbit":
			keys.append(["entry_lab","Entry chart",true])
		else:
			keys.append(["deorbit","Plan deorbit",planner])
		keys.append(["plan","Plan alignment" if Orbit.metrics(s).inclination>0.04 else "Plan transfer",planner])
	elif s.body==Orbit.MOON and ("manifest" in o or "collect" in o):
		var waiting := Flight.Payload.waiting(o)
		if o.state=="docked":
			if Flight.Payload.waiting_cases(o): keys.append(["transfer_cases","Load samples" if "collect" in o else "Store samples",true])
			elif "fit" in o:
				if o.fit.verified: keys.append(["commission","Deploy",true])
				else: keys.append(["eva","Leave pod",true])
			elif waiting: keys.append(["transfer_pallet","Transfer pallet",true])
			elif not "assembly_lab" in s.expedition: keys.append(["depart","Undock",pilot])
		elif o.state=="":
			if waiting: keys.append(["meet_waystation","Meet Waystation",planner and o.link])
			elif Program.Cargo.landing(o.get("manifest",{})) and not o.lander_gone:
				if not s.expedition.synced: keys.append(["sync_base","Sync site",o.link])
				else: keys.append(["detach","Separate Lark",pilot and Flight.lark_issue(state)==""])
			keys.append(["plan","Plan return",planner])
		elif o.state in ["hold","ready","approach","final","capture"]:
			keys.append(["breakaway","Back away",pilot])
	elif s.body==Orbit.MOON:
		if "lander" in o.kits and not o.lander_gone:
			if s.training.id in Program.Outpost.SURFACE and s.training.id!="scout" and not s.expedition.synced:
				keys.append(["sync_base","Sync site",o.link])
			else: keys.append(["detach","Separate Lark",pilot and Flight.lark_issue(state)==""])
		keys.append(["plan","Plan return",planner])
	elif o.state in ["hold","ready","approach","final","capture"]:
		keys.append(["breakaway","Back away",pilot])
	for j in range(keys.size()):
		var row: Array = keys[j]
		c.button(row[0],Rect2(x+(j%2)*181,y+157+floori(j/2.0)*43,173,36),row[1],UI.FIELD,allow and row[2] and c.allowed_action(row[0]),14)
	c.line(x,y+337,x+354,y+337)
	if not o.deployed.is_empty() and s.body==o.deployed.body:
		var sat := Flight.Payload.satellite(s)
		c.metric(x,y+368,354,"Distance","%.1f m" % Flight.Rendezvous.distance(s,sat))
		c.metric(x,y+396,354,"Satellite inclination","%.1f°" % rad_to_deg(Orbit.metrics(sat).inclination))
		if o.signal:
			c.metric(x,y+424,354,"Last signal","%.1f° lat   %.1f° lon" % [o.packet.lat,o.packet.lon],UI.SEA)
			c.metric(x,y+452,354,"Solar flux","%.1f W/m²" % o.packet.flux)
			c.label(x,y+503,"The satellite is moving on its own orbit.",14,UI.MUTED)
	elif o.target!="" and (s.body==Orbit.MOON)==(o.target=="waystation") and (o.state!="" or not "lander" in o.kits):
		var target := Flight.Rendezvous.at(s,o.target,s.time)
		c.metric(x,y+368,354,"Target",Flight.Rendezvous.TARGETS[o.target][2],UI.SEA)
		c.metric(x,y+396,354,"Range","%.1f m" % Flight.Rendezvous.distance(s,target))
		c.metric(x,y+424,354,"Relative speed","%.2f m/s" % Flight.Rendezvous.relative_speed(s,target))
		c.paragraph(x,y+466,348,"Follow the prompts below. Approach on small jets and let the velocity settle before capture.",15,UI.MUTED)
	elif "lander" in o.kits and not o.lander_gone:
		var hardware: Dictionary = state.design.lander
		var freight_kg := Flight.Lander.payload_kg(o)
		var stage := {"xl":Program.Cargo.wide(o.get("manifest",{})),"fuel":Assembly.fuel_kg(hardware),"cargo_kg":freight_kg}
		var landing: bool = not "manifest" in o or Program.Cargo.landing(o.manifest)
		c.metric(x,y+368,354,"Lark propellant","%.0f kg reserved" % stage.fuel,UI.SEA)
		if landing:
			c.metric(x,y+396,354,"Mass at separation","%.0f kg with crew" % (Flight.Lander.dry(stage)+stage.fuel))
			c.metric(x,y+424,354,"Lark Δv","%.0f m/s" % Flight.Lander.budget(stage))
			var instruction := "Leave the return ship in orbit to save fuel. Lark will climb back to meet it after landing."
			if s.body!=Orbit.MOON: instruction = "The carrier cannot burn this fuel. Keep Lark attached through capture at Oru."
			elif Flight.lark_issue(state)!="": instruction = Flight.lark_issue(state)
			c.paragraph(x,y+466,348,instruction,15,UI.MUTED,20)
		else:
			c.paragraph(x,y+410,348,"Orbital delivery. Transfer each pallet at Waystation. Keep Lark attached for the return burn.",15,UI.MUTED,21)
	elif s.body==Orbit.MOON and not o.get("spent",{}).is_empty():
		var spent := Orbit.after(o.spent,s.time-o.spent.time)
		var range_m := Flight.Rendezvous.distance(spent,s)
		c.metric(x,y+368,354,"Uncrewed Lark","%.1f m" % range_m if range_m<1000.0 else "%.2f km" % (range_m*0.001),UI.SEA)
		c.paragraph(x,y+412,348,"Lark is in its own orbit. Look for its path on M. The return ship burns less fuel without the lunar stage.",15,UI.MUTED,21)
	else:
		var roles := "Engineer runs payloads and plans burns. Pilot flies the approach and fires the engines." if state.assignment!="" and state.crew.size()==2 else "Either seat can operate the payload. The pilot flies the ship."
		c.paragraph(x,y+375,348,"Use the upper stage in stable orbit at 1×. "+roles,16,UI.PAPER,22)
		c.paragraph(x,y+486,348,"Fit a radio and solar wings for satellite or station operations. A docking collar lets you visit Harbor.",14,UI.MUTED,19)
