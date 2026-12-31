# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Local views over a common program. A player can compare sites, inspect
## supply loads or review a crop without moving the other player's camera.
const UI := preload("res://game/ui/surface.gd")
const SiteBoard := preload("res://game/ui/site_board.gd")
var board := SiteBoard.new()
const Tracking := preload("res://game/world/tracking.gd")
var scope: Tracking
var tracking := false
var log_entries := []
var log_index := 0
var survey_view := {}
const Campus := preload("res://game/world/campus.gd")
const Program := preload("res://game/model/program.gd")
const Station := Program.Outpost
const Ground := Station.Ground
const Assembly := Station.Assembly
const DARK := Color("061422eb")
const RIM := Color("bad9f338")
var scene: Campus
var research := false
var crop := ""
var load_choice := "mixed"
var checking := false
var program_revision := -1


func open(c: UI, lab: bool=false) -> void:
	board.close()
	tracking = false
	if scope: scope.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not scene:
		scene = Campus.new()
		c.add_child(scene)
		scene.start()
	scene.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	research = lab
	checking = false
	program_revision = -1
	c.focus_id = ""


func close() -> void:
	board.close()
	tracking = false
	if scope: scope.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if scene: scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	research = false


func draw(c: UI) -> void:
	var state := c.link.state
	var o: Dictionary = state.outpost
	if tracking:
		feeds(c,o)
		if board.showing: board.draw(c)
		return
	if o.revision!=program_revision:
		crop = o.crop
		program_revision = o.revision
		checking = false
	var screen := Rect2(-c.position,c.get_parent_control().size)
	scene.update(state.design,c.clock,screen.size.aspect())
	c.draw_texture_rect(scene.get_texture(),screen,false)
	if research:
		c.draw_rect(screen,Color("031221b5"))
		lab_view(c,o)
		if board.showing: board.draw(c)
		return
	c.box(Rect2(24,22,1232,70),DARK,13,RIM)
	UI.Art.logo(c,Vector2(59,57),0.92)
	c.label(91,53,"Ardin Space Centre",22,UI.PAPER,true)
	c.label(92,75,"GSP   /   OPERATIONS CAMPUS",12,UI.SEA,true)
	c.line(335,37,335,77,UI.EDGE)
	c.label(356,53,"%d / %d  milestones" % [state.records.size(),Program.FLIGHTS.size()],16,UI.PAPER,true)
	c.label(356,75,"Oru   ·   "+(Ground.title(o.site,o) if o.site>=0 else "Awaiting survey"),14,UI.MUTED)
	c.label(566,53,"Crew   %d / 2   ·   %s" % [state.crew.size(),"Pilot" if c.link.seat==state.pilot else "Engineer"],15,UI.PAPER,true)
	c.label(566,75,c.link.address+"   ·   LAN "+str(UI.Link.PROTOCOL),13,UI.MUTED)
	var tech := "Technology   %d RP   T" % Program.Technology.balance(state.records,state.research)
	if state.proposal!="": tech = "Crew suggestion    T"
	c.button("bench:tech",Rect2(749,37,182,40),tech,UI.FIELD if state.proposal=="" else UI.GOLD,true,14,"Choose new equipment for the program.")
	c.button("pass",Rect2(941,37,169,40),"Pass pilot seat",UI.FIELD,state.crew.size()==2 and state.pilot==c.link.seat,15)
	c.button("leave",Rect2(1121,37,115,40),"Leave",UI.FIELD,true,15)
	building_sign(c,screen,"hangar_view",Campus.Port.BAY+Vector3(-10,22,6),"Vehicle assembly","VAB   ·   Edit rocket",UI.PAPER,-64)
	building_sign(c,screen,"program",Campus.Port.OPS+Vector3.UP*18.6,"Mission control","Mission map    P",UI.GOLD,-79)
	building_sign(c,screen,"research",Campus.Port.BIO+Vector3.UP*9.84,"Life support","Crops & supplies",UI.SEA,-65)
	building_sign(c,screen,"network",Campus.Port.DISH+Vector3.UP*8.46,"Tracking","Waystation & surveys",UI.SKY,39)
	if "practice" in state.practices:
		building_sign(c,screen,"rover_lab",Campus.Port.TEST+Vector3.UP*3.94,"Rover lab","Drive on Oru    R",UI.SEA,35)
	c.box(Rect2(24,694,1232,82),DARK,12,RIM)
	var active: String = state.assignment if state.assignment!="" else Program.next_flight(state.records)
	var next: Dictionary = Program.FLIGHTS[active]
	c.label(45,727,("Prepared    " if state.assignment!="" else "Suggested    ")+next.name,18,UI.GOLD,true)
	var msg: String = c.link.notice if c.link.notice!="" and Time.get_ticks_msec()-c.link.notice_at<5000 else c.tip
	if state.program_error!="": msg = state.program_error
	var end := 945
	if "builder" in state.practices:
		c.button("builder_lab",Rect2(end-168,715,168,41),"Resume build    B" if state.get("has_building",false) else "Build on Oru    B",UI.SEA,c.link.seat==1,15,"Collect regolith with Trail, fire blocks and build together. Your lab has its own save.")
		end -= 177
	if "loft" in state.practices:
		c.button("eva_lab",Rect2(end-127,715,127,41),"EVA lab    E",UI.FIELD,c.link.seat==1,15,"Practise working together at Waystation.")
		end -= 136
	if state.assignment=="" or "scout" in state.records or "platform" in state.records:
		c.button("logistics",Rect2(end-121,715,121,41),"Freight    J",UI.FIELD,true,15,"Plan repeat flights or stage pallets in orbit.")
		end -= 130
	c.label(45,753,next.goal if msg=="" else msg,14,UI.PAPER,false,end-55)
	c.button("assembly_now",Rect2(954,715,132,41),"Assembly    V",UI.FIELD,true,14)
	c.button("missions_now",Rect2(1095,715,142,41),"Missions    P",UI.GOLD,true,15)


func building_sign(c: UI, screen: Rect2, id: String, point: Vector3, name: String, sub: String, tint: Color, dy: float) -> void:
	var p := screen.position+scene.camera.unproject_position(point)*screen.size/Vector2(scene.size)
	var dx: float = {"hangar_view":-228.0,"program":-80.0,"research":0.0,"network":-86.0,"rover_lab":166.0}.get(id,0.0)
	var x := clampf(p.x-100+dx,29,1051)
	var y := clampf(p.y+dy-(55.0 if dy<0 else 0.0),108,622)
	if id=="program": y = maxf(120.0,p.y-96)
	if id=="network": y = p.y+88.0
	var rect := Rect2(x,y,200,58)
	var enabled := id!="rover_lab" or c.link.seat==1
	var hover := enabled and c.hot(id,rect)
	if not enabled and rect.has_point(c.get_local_mouse_position()): c.tip = "The host starts shared training for both seats."
	var end := Vector2(clampf(p.x,x+22,x+178),y+(58 if p.y>y else 0))
	c.draw_polyline(PackedVector2Array([p,Vector2(end.x,lerpf(p.y,end.y,0.4)),end]),tint,1.5,true)
	c.draw_circle(p,6.1,DARK,true,-1,true)
	c.draw_circle(p,3.8,tint,true,-1,true)
	c.box(rect,UI.FIELD if hover else DARK,9,tint if hover else RIM)
	c.box(Rect2(x+2,y+9,4,40),tint,2)
	c.label(x+17,y+24,name,16,UI.PAPER,true)
	c.label(x+17,y+45,sub if enabled else "Host starts practice",13,tint)
	c.label(x+178,y+35,"›",21,tint,true)


func lab_view(c: UI, o: Dictionary) -> void:
	var people := 2 if o.crew else 0
	var host := c.link.seat==1
	var known: bool = o.site>=0
	var site: Dictionary = Ground.site(o.site,o) if known else {}
	var projection := Station.forecast(o,crop)
	c.box(Rect2(26,23,1228,735),DARK,16,RIM)
	c.label(57,66,"Oru life support",29,UI.PAPER,true)
	c.label(379,64,"Day %d    /    %d residents    /    %d supply runs" % [o.days,people,o.runs],16,UI.SEA,true)
	c.button("program:oru",Rect2(903,37,156,40),"Oru missions",UI.FIELD,true,15)
	c.button("logistics:stock",Rect2(762,37,130,40),"Stores    J",UI.FIELD,true,15)
	c.button("campus",Rect2(1070,37,147,40),"Campus   K",UI.FIELD,true,15)
	c.line(55,97,1222,97)
	c.label(56,134,Ground.title(o.site,o) if known else "Site survey",23,UI.GOLD,true)
	c.label(58,161,"%.0f m driven    ·    %d cores    ·    %d sensors" % [o.metres,o.cores.size(),o.sensors.size()],13,UI.MUTED,true)
	for j in range(3):
		var place := Ground.site(j,o)
		var y := 178.0+79*j
		c.box(Rect2(56,y,346,70),UI.FIELD if o.site==j else UI.PANEL,8,UI.SEA if o.site==j else UI.EDGE)
		c.label(71,y+26,Ground.title(j,o) if known else "No field data",16,UI.PAPER,true)
		if j in o.samples:
			c.label(71,y+51,"Sun %d%%   ·   Ice %d%%   ·   Ore %d%%" % [place.sun,place.ice,place.ore],14,UI.SKY)
			if o.site==j: c.label(289,y+26,"BEACON",13,UI.SEA,true)
		else: c.label(71,y+51,"Awaiting survey",14,UI.MUTED)
	c.label(57,445,"Infrastructure",18,UI.PAPER,true)
	for j in range(5):
		var id: String = ["platform","grid","habitat","crew","garden"][j]
		var ready: bool = id in c.link.state.records
		var text: String = ["Waystation relay","Solar array and ice drill","Pressure habitat","Two resident researchers","Hydroponics"][j]
		var yy := 481+j*38
		c.draw_circle(Vector2(66,yy-5),4.5,UI.SEA if ready else UI.EDGE)
		c.label(82,yy,text,14,UI.PAPER if ready else UI.MUTED)
		c.button("brief:"+id,Rect2(290,yy-22,111,30),"Online" if ready else "View brief",UI.FIELD,true,13)
	if known:
		c.label(57,661,"Regolith    %.1f kg     ·     %d local pads" % [o.regolith.kg,o.regolith.pads.size()],14,UI.SEA,true,344)
	c.button("site_plan" if known else "brief:scout",Rect2(56,677,345,45),"Plan the outpost    B" if known else "How to survey a site",UI.FIELD,true,15)
	c.line(429,115,429,729)
	c.label(461,134,"Next four days",22,UI.PAPER,true)
	if o.crew:
		var span := Station.endurance(o,crop)
		c.label(710,134,"%d days in reserve   ·   %s runs low first" % [span.days,Station.LABELS[span.limit]],15,UI.GOLD if span.days<8 else UI.SEA,true,488,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(461,165,"Two people eat 6.4 kg per shift. Reserve it before harvest.",15,UI.MUTED)
	c.label(461,206,"STORES",13,UI.SKY,true)
	for i in range(3): c.label(793+147*i,206,["NOW","CHANGE","AFTER"][i],13,UI.SKY,true,109,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(4):
		var k: String = Station.RESOURCES[i]
		var y := 242+i*39
		var unit: String = Station.UNITS[k]
		var amount: float = o.stock[k]
		c.label(461,y,Station.LABELS[k],16,UI.PAPER,true)
		c.box(Rect2(559,y-10,187,7),UI.EDGE,3)
		if amount>0: c.box(Rect2(559,y-10,187*amount/Station.CAPACITY[k],7),UI.SEA if amount>Station.CAPACITY[k]*0.1 else UI.GOLD,3)
		c.label(793,y,"%.1f %s" % [amount,unit],15,UI.PAPER,false,109,HORIZONTAL_ALIGNMENT_RIGHT)
		if not projection.change.is_empty():
			var diff: float = projection.next[k]-amount
			c.label(940,y,"%+.2f" % diff,15,UI.GOLD if diff<0 else UI.SEA,true,109,HORIZONTAL_ALIGNMENT_RIGHT)
			c.label(1087,y,"%.1f %s" % [projection.next[k],unit],15,UI.PAPER,true,109,HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			c.label(940,y,"—",15,UI.MUTED,true,109,HORIZONTAL_ALIGNMENT_RIGHT)
			c.label(1087,y,"—",15,UI.MUTED,true,109,HORIZONTAL_ALIGNMENT_RIGHT)
	c.line(461,385,1202,385)
	c.label(461,417,"Crop experiment",18,UI.PAPER,true)
	c.label(797,417,"Total harvest   %.1f kg" % o.harvest,15,UI.SEA,true,397,HORIZONTAL_ALIGNMENT_RIGHT)
	for j in range(3):
		var id: String = Station.CROPS.keys()[j]
		c.button("crop:"+id,Rect2(461+j*164,432,156,38),Station.CROPS[id].name,UI.SEA if crop==id else UI.FIELD,o.crew and (id=="idle" or o.garden),14)
	var caption := "Confirm shift" if checking else "Run four days"
	c.button("run_shift",Rect2(961,432,237,38),caption,UI.GOLD,host and projection.short=="",15,"Only the host can advance research. A shift spends the resources shown above.")
	var text: String = projection.short
	if text=="":
		text = "Daily supply   %.1f L ice water   ·   %.1f kWh solar   ·   Shift harvest   %.1f kg" % [projection.ice,projection.sun,projection.harvest]
	c.label(461,499,text,15,UI.GOLD if projection.short!="" else UI.SKY,true)
	c.label(461,526,o.last if o.last!="" else "Life support reclaims 65% of water and scrubs 75% of oxygen demand.",14,UI.MUTED,false,755)
	c.line(461,545,1202,545)
	c.label(461,574,"Next shipment",18,UI.PAPER,true)
	if o.crew:
		var span := Station.endurance(o,o.crop,load_choice)
		var info := "%d days with delivery   ·   %s" % [span.days,Station.CROPS[o.crop].name]
		if span.full: info += "   ·   Storage capped"
		c.label(648,574,info,14,UI.SKY,true,550,HORIZONTAL_ALIGNMENT_RIGHT)
	for j in range(4):
		var key: String = Station.SUPPLIES.keys()[j]
		c.button("pack:"+key,Rect2(461+186*j,589,178,38),Assembly.MANIFEST[key],UI.SEA if load_choice==key else UI.FIELD,true,14)
	var pack: Dictionary = Station.SUPPLIES[load_choice]
	c.label(461,655,"%.0f kg freight    ·    %.0f kg food    ·    %.0f L water    ·    %.0f kg oxygen    ·    %.0f kWh" % [Assembly.CARGO_KG[load_choice],pack.food,pack.water,pack.air,pack.power],15,UI.PAPER)
	var deliver := Program.available("sustain",c.link.state.records)
	c.button("load_supply",Rect2(461,678,361,43),"Prepare supply flight" if deliver else "Requires residents",UI.GOLD,deliver and host,16)
	if has_landing(c): c.button("site_feed",Rect2(838,678,360,43),"View the landing site",UI.FIELD,true,15)
	else: c.label(854,705,"Land on Oru to open surface tracking.",15,UI.MUTED)
	var recent := c.link.notice!="" and Time.get_ticks_msec()-c.link.notice_at<5000
	c.label(53,787,c.link.notice if recent else (c.tip if c.tip!="" else "The host advances one shift at a time. Nothing is consumed between sessions."),15,UI.GOLD if recent else UI.PAPER)


func select(c: UI, id: String) -> void:
	var option := id.get_slice(":",1)
	match id.get_slice(":",0):
		"crop":
			crop = option
			checking = false
		"pack": load_choice = option
		"run_shift":
			if not checking:
				checking = true
				return
			c.link.send({"op":"shift","crop":crop,"revision":program_revision})
			checking = false


func has_landing(c: UI) -> bool:
	return (c.link.state.assignment!="" and c.link.state.outpost.site>=0) or not c.link.state.moon.places.is_empty()


func viewed_site(c: UI) -> Dictionary:
	return c.link.state.outpost if survey_view.is_empty() else survey_view


func landing_log(c: UI) -> void:
	# The home beacon owns the first page. A different landing never
	# inherits its residents, stores, buildings or measurements.
	var moon: Dictionary = c.link.state.moon
	var o: Dictionary = c.link.state.outpost
	log_entries.clear()
	log_index = 0
	var home: bool = c.link.state.assignment!="" and o.site>=0
	var known := 0
	if home:
		log_entries.append({})
		for i: int in o.samples: known |= 1<<i
	for i in range(moon.places.size()-1,-1,-1):
		var entry: Dictionary = moon.places[i]
		# A later scouting flight can file new measurements at home
		# without changing the registered outpost or its inventory.
		if home and "region" in o and (int(entry.mask)&~known)==0:
			if Ground.Atlas.same_field(o.region,Ground.Atlas.region(moon.seed,entry.point)): continue
		log_entries.append(entry)


func show_visit(c: UI, step: int=0) -> void:
	if log_entries.is_empty() or not tracking: return
	log_index = posmod(log_index+step,log_entries.size())
	var entry: Dictionary = log_entries[log_index]
	survey_view = {}
	if not entry.is_empty():
		survey_view = Station.initial()
		survey_view.region = Ground.Atlas.region(c.link.state.moon.seed,entry.point)
		survey_view.mapped = int(entry.mask)
		survey_view.inspection = -1
		for i in 3:
			if Ground.Atlas.charted(survey_view,i):
				survey_view.inspection = i
				break
	scope.open(viewed_site(c),false,c.clock)
	c.focus_id = ""


func inspect_sample(c: UI, i: int) -> void:
	if survey_view.is_empty() or scope.orbital or i<0 or i>2 or not Ground.Atlas.charted(survey_view,i): return
	survey_view.inspection = i
	scope.open(survey_view,false,c.clock)


func watch(c: UI, orbit: bool) -> void:
	if not orbit and not has_landing(c): return
	research = false
	tracking = true
	if not scope:
		scope = Tracking.new()
		c.add_child(scope)
	if orbit: scope.open(c.link.state.outpost,true,c.clock)
	else:
		landing_log(c)
		show_visit(c)
	if scene: scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c.focus_id = ""


func feeds(c: UI, o: Dictionary) -> void:
	if not scope.orbital: o = viewed_site(c)
	scope.monitor(c.clock,o)
	c.box(Rect2(24,22,1232,69),DARK,12,RIM)
	c.label(52,65,"Tracking",28,UI.PAPER,true)
	c.button("orbit_feed",Rect2(302,37,173,39),"Waystation",UI.SEA if scope.orbital else UI.FIELD,true,16)
	if has_landing(c): c.button("site_feed",Rect2(485,37,173,39),"Surface",UI.SEA if not scope.orbital else UI.FIELD,true,16)
	else: c.label(490,63,"Awaiting touchdown",14,UI.MUTED)
	c.button("site_plan",Rect2(670,37,168,39),"Site plan   B",UI.FIELD,o.site>=0,15,"Recover the survey flight to plan the outpost.")
	c.button("research",Rect2(850,37,181,39),"Life support",UI.FIELD,true,15)
	c.button("campus",Rect2(1043,37,183,39),"Campus    K",UI.FIELD,true,15)
	c.box(Tracking.FRAME.grow(2),UI.PANEL,3,UI.EDGE)
	c.draw_texture_rect(scope.get_texture(),Tracking.FRAME,false)
	c.box(Rect2(891,114,357,595),UI.PANEL,11,UI.EDGE)
	var x := 917.0
	var live: bool = not o.platform.is_empty() if scope.orbital else o.site>=0
	var kind := "DEPLOYED" if live else ("PROPOSED" if scope.orbital else "VISITED")
	c.label(x,157,kind+"   /   ORU",14,UI.SEA if live else UI.GOLD,true)
	var name := "Waystation" if scope.orbital else (Ground.Atlas.name_for(o.region) if o.site<0 else Ground.title(o.site,o))
	c.label(x,199,name,25,UI.PAPER,true,302)
	if not scope.orbital and log_entries.size()>1:
		c.button("visit:-1",Rect2(x+176,134,32,31),"‹",UI.FIELD,true,18,"Previous landing")
		c.centered(Rect2(x+207,134,64,31),"%d / %d" % [log_index+1,log_entries.size()],13,UI.PAPER)
		c.button("visit:1",Rect2(x+270,134,32,31),"›",UI.FIELD,true,18,"Next landing")
	var rows := []
	var detail := ""
	if scope.orbital:
		var orbit := scope.observation
		rows = [["Altitude","%.2f km" % (orbit.alt/1000)],["Orbital speed","%.1f m/s" % orbit.speed],
			["Period","%.1f min" % (orbit.period/60)],["Inclination","%.2f°" % rad_to_deg(orbit.inclination)],
			["Sunlight","%d%%" % (100*scope.sunlit)],["Launch mass","%.0f kg" % Assembly.LOAD_MASS.platform]]
		detail = "This view follows the saved orbit. The relay sends each lander the coordinates of the chosen field site." if live else "Preview the planned 15 km orbit. Fly Waystation core, deploy the relay and verify the link."
		if o.freight.depot:
			rows[5] = ["Stored freight","%.0f kg" % Station.Cargo.mass(o.freight.rack)]
			detail = "Orbital habitat online. %d of 4 berths hold pallets. Choose Orbit → site on the freight desk to take one down." % o.freight.rack.size()
			if o.freight.truss: detail = "Both solar wings are online. Add the ferry pier to refrigerate samples between flights."
			if o.freight.pier:
				detail = "%d of 4 berths in use. %d of 4 cold lockers filled. %d cases have returned to Ardin via the pier." % [o.freight.rack.size(),o.freight.cold,o.freight.relayed]
	elif not live:
		var grade := Ground.Atlas.slope(o.region)
		rows = [["Landing fix",Ground.Atlas.Course.coordinates(o.region.point)],["Slope","%.1f°" % grade]]
		detail = "No ground surveys yet. Return here with Trail in First tracks to measure sunlight, ice and minerals."
		for j in 3:
			var known := Ground.Atlas.charted(o,j)
			c.button("assay:"+str(j),Rect2(x,304+44*j,301,39),Ground.title(j,o) if known else "No sample",UI.SEA if j==o.inspection else UI.FIELD,known,15)
		if o.inspection>=0:
			var reading := Ground.site(o.inspection,o)
			c.label(x,487,"%s    ·    Ore %d%%" % [reading.rock,reading.ore],15,UI.SEA,true,301)
			c.label(x,510,"Sun %d%%   ·   Ice %d%%" % [reading.sun,reading.ice],15,UI.PAPER,true)
			detail = reading.note
	else:
		var site := Ground.site(o.site,o)
		rows = [["Sun exposure","%d%%" % site.sun],["Ice index","%d%%" % site.ice],
			["Array and drill","Online" if o.grid else "Planned"],["Pressure hull","Sealed" if o.habitat else "Planned"],
			["Residents","2" if o.crew else "0"],["Crop",Station.CROPS[o.crop].name if o.garden else "No beds"]]
		detail = site.note+"   "+("The life support loop is running." if o.crew else "Complete the next surface flight to expand the outpost.")
		if "region" in o:
			rows[2] = ["Landing fix",Ground.Atlas.Course.coordinates(o.region.point)]
			rows[3] = ["Ore index","%d%%" % site.ore]
		if o.freight.flights:
			detail = "%.0f kg in the surface tank. %d of 2 lab parts delivered. %d sealed cases ready for Ardin." % [o.freight.fuel,o.freight.parts.size(),o.freight.cases]
	for i in range(rows.size()):
		c.label(x,246+39*i,rows[i][0],15,UI.MUTED)
		c.label(x+103,246+39*i,rows[i][1],15,UI.PAPER,true,200,HORIZONTAL_ALIGNMENT_RIGHT)
	c.line(x,464,1218,464)
	if live and not scope.orbital:
		c.label(x,487,"Regolith    %.1f kg     ·     %d local pads" % [o.regolith.kg,o.regolith.pads.size()],14,UI.SEA,true,301)
		c.paragraph(x,512,301,detail,15,UI.PAPER,19)
	elif not scope.orbital: c.paragraph(x,535 if o.inspection>=0 else 495,301,detail,15,UI.PAPER,19)
	else: c.paragraph(x,495,301,detail,16,UI.PAPER,21)
	c.button("reset_feed",Rect2(x,584,301,40),"Reset camera    C",UI.FIELD,true,15)
	c.button("program:waystation" if scope.orbital else "program:oru",Rect2(x,638,144,44),"Station map" if scope.orbital else "Oru missions",UI.FIELD,true,15)
	c.button("logistics",Rect2(x+154,638,147,44),"Freight   J",UI.GOLD,true,15)
	var warning: String = c.link.state.get("moon_warning","")
	c.footer(warning if warning!="" else "Drag to look around. Scroll to zoom. Tracking never spends supplies.")
