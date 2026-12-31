# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Both seats see one route and instrument fix. A single rider operates
## both the drive and the scanner while a partner works on foot.
const UI := preload("res://game/ui/surface.gd")
const Expedition := preload("res://game/model/expedition.gd")
const Rover := Expedition.Rover
const Tools := Expedition.Tools
const Ground := Rover.Ground
const Assembly := Rover.Assembly
const Commission := Expedition.Commission
const MoonHUD := preload("res://game/ui/moonwalk_hud.gd")
const SiteBoard := preload("res://game/ui/site_board.gd")
const Materials := preload("res://game/ui/regolith_hud.gd")
const Soil := Expedition.Soil
const Relief := preload("res://game/ui/field_relief.gd")
var relief := Relief.new()
var board := SiteBoard.new()
var boots := MoonHUD.new()
var on_foot := false
const PITCH := ["A","B","C"]
const COLORS := [Color("ffcb66"),Color("94d9ff"),Color("6fe0cc")]
const PANEL := Color("061225ed")
var previous := {}
var last_pan := 0.0
var next_drive := 0.0
var next_pan := 0.0
var chart := false
var expanded := false
var section := {}
var mapped_ground: Ground
var last_trim := [0.0,0.0]
var next_trim := [0.0,0.0]


static func visible(s: Dictionary) -> bool:
	return Expedition.active(s) or Expedition.practice(s)


static func show_sites(e: Dictionary) -> bool:
	return Expedition.scouting(e) and not e.get("log_only",false)


static func systems(v) -> bool:
	return Expedition.seat_controls(v.s.expedition,v.link.seat,v.link.state.pilot,v.link.state.crew.size()==2,false)


static func driver(v) -> bool:
	return Expedition.seat_controls(v.s.expedition,v.link.seat,v.link.state.pilot,v.link.state.crew.size()==2,true)


static func down(v, key: Key, control: String) -> bool:
	return Input.is_key_pressed(key) or v.pressed_id=="field:"+control


func read_controls(v, focused: bool) -> void:
	var enabled: bool = focused and v.drawer=="" and Expedition.active(v.s) and not board.showing
	var current: bool = MoonHUD.walking(v) and v.s.expedition.phase!="commission"
	boots.sample(v.s.expedition,v.s.time,str(v.link.seat))
	if current!=on_foot:
		on_foot = current
		previous = {}
		last_pan = 0.0
		chart = false
		expanded = false
		boots.reset()
	if v.s.expedition.phase in ["commission","done"]: board.close()
	if current:
		boots.controls(v,enabled)
		return
	if v.s.expedition.phase=="commission":
		previous = {}
		last_pan = 0
		for i in range(2):
			var command: String = Commission.CONTROLS[i]
			var available: bool = v.pilot if i==0 else systems(v)
			if not available:
				last_trim[i] = 0
				continue
			var up := down(v,KEY_D if i==0 else KEY_E,command+"_up")
			var back := down(v,KEY_A if i==0 else KEY_Q,command+"_down")
			var value := (int(up)-int(back))*(0.25 if Input.is_key_pressed(KEY_SHIFT) else 1.0) if enabled else 0.0
			if value!=last_trim[i] or (value!=0 and v.clock>=next_trim[i]):
				v.link.send({"op":command,"value":value})
				last_trim[i] = value
				next_trim[i] = v.clock+0.07
		return
	last_trim.fill(0.0)
	if driver(v):
		var gas := int(down(v,KEY_W,"go"))-int(down(v,KEY_S,"reverse")) if enabled else 0
		var steer := int(down(v,KEY_D,"right"))-int(down(v,KEY_A,"left")) if enabled else 0
		var brake := not enabled or down(v,KEY_SPACE,"brake") or (gas==0 and steer==0 and absf(v.s.expedition.rover.speed)<0.35)
		var cmd := {"op":"drive_rover","gas":gas,"turn":steer,"brake":brake}
		var held: bool = gas!=0 or steer!=0 or not brake or absf(v.s.expedition.rover.speed)>0.01
		if Expedition.active(v.s) and (cmd!=previous or (held and v.clock>=next_drive)):
			v.link.send(cmd)
			previous = cmd
			next_drive = v.clock+0.075
	else:
		previous = {}
	if systems(v) and Expedition.active(v.s):
		var pan := int(down(v,KEY_E,"cw"))-int(down(v,KEY_Q,"ccw")) if enabled else 0
		var speed := pan*(0.25 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		if speed!=last_pan or (pan!=0 and v.clock>=next_pan):
			v.link.send({"op":"pan","value":speed})
			last_pan = speed
			next_pan = v.clock+0.065
	else:
		last_pan = 0


static func action(e: Dictionary) -> String:
	if e.phase=="return": return "park_rover"
	if e.phase=="survey" and e.samples.size()>=2 and Expedition.nearest(Rover.position(e.rover),[],e) in e.samples:
		return "claim_site"
	return "field_work"


func press(v, op: String) -> void:
	match op:
		"walk_map","walk_close": boots.show_map = not boots.show_map
		"clear_bearing","stop_route": boots.route = -1
		"walk_help": boots.help = not boots.help
		"layout":
			if v.drawer!="": v.toggle_drawer("")
			if not v.clean and v.s.expedition.phase not in ["done","commission"]: board.open(v,true)
		"step_in","step_out","hop","test_kit","recover_seat":
			v.link.send({"op":op})
			if op=="recover_seat": v.toggle_drawer("")
		"chart": chart = not chart
		"finish_survey":
			if v.confirm!="finish_survey" or v.clock-v.confirm_at>5:
				v.confirm = "finish_survey"
				v.confirm_at = v.clock
				return
			v.confirm = ""
			v.link.send({"op":op})
			chart = false
		"controls": expanded = not expanded
		"aerial":
			if v.scene.view_mode=="aerial": v.scene.center_camera()
			else:
				v.scene.center_camera()
				v.scene.view_mode = "aerial"
		"restart_lab","exit":
			var fresh: bool = op=="restart_lab" and v.s.expedition.job=="builder"
			if fresh and v.confirm!="reset_lab":
				v.confirm = "reset_lab"
				v.confirm_at = v.clock
				return
			v.link.show_campus = op=="exit"
			v.link.send({"op":"hangar" if op=="exit" else "restart_lab","fresh":fresh})
			v.toggle_drawer("")
			v.scene.center_camera()
		"park_rover","field_work","claim_site","tow","lower_drum","raise_drum","tip_hopper":
			v.link.send({"op":op})
			if op=="tow": v.toggle_drawer("")
		_:
			if op.begins_with("route_"):
				boots.navigate(v,int(op.trim_prefix("route_")))
				return
			if op.begins_with("lab_"):
				v.link.send({"op":"restart_lab","exercise":op.trim_prefix("lab_")})
				return
			if op.begins_with("site_") and systems(v):
				var i := int(op.trim_prefix("site_"))
				v.link.send({"op":"waypoint","index":i})
				chart = false


func key(v, code: Key) -> void:
	if v.drawer!="": return
	if code==KEY_B:
		press(v,"layout")
		return
	var e: Dictionary = v.s.expedition
	if e.phase not in ["commission","done"]:
		if code==KEY_V:
			press(v,"step_in" if MoonHUD.walking(v) else "step_out")
			return
		if not MoonHUD.walking(v) and Soil.equipped(e):
			if code==KEY_R:
				press(v,"raise_drum" if e.rover.scoop else "lower_drum")
				return
			if code==KEY_F and e.rover.hopper>0:
				press(v,"tip_hopper")
				return
		if code==KEY_F and e.phase=="build" and e.build.stage=="ready":
			# A geologist can keep working elsewhere until the crew is ready.
			if not MoonHUD.walking(v) or Expedition.Tools.nearest(e,str(v.link.seat)).get("tool")=="check":
				press(v,"test_kit")
				return
		if MoonHUD.walking(v):
			if code>=KEY_0 and code<=KEY_6:
				boots.navigate(v,code-KEY_0)
				return
			match code:
				KEY_H: press(v,"walk_help")
				KEY_T: press(v,"aerial")
				KEY_C: v.scene.center_camera()
				KEY_SPACE: press(v,"hop")
				KEY_G: v.link.send({"op":"put_down"})
				KEY_M: press(v,"walk_map")
				KEY_P:
					if v.s.training.id!="": v.press("tasks")
			return
		if (e.phase=="build" or e.job=="builder") and code==KEY_F: return
	if v.s.expedition.phase=="commission" and code in [KEY_F,KEY_H]: return
	match code:
		KEY_M: chart = not chart
		KEY_C: v.scene.center_camera()
		KEY_T: press(v,"aerial")
		KEY_H: expanded = not expanded
		KEY_P:
			if v.s.training.id!="": v.press("tasks")
		KEY_F:
			var op := action(v.s.expedition)
			if v.clean and Expedition.active(v.s):
				if (driver(v) if op=="park_rover" else systems(v)): press(v,op)
			elif ("field:"+op) in v.regions: v.activate("field:"+op)
		KEY_1,KEY_2,KEY_3:
			if v.s.expedition.phase=="survey": press(v,"site_"+str(code-KEY_1))


static func driving_alert(e: Dictionary) -> String:
	var r: Dictionary = e.rover
	var p := Rover.position(r)
	var direction := signf(r.speed if absf(r.speed)>0.05 else r.gas)
	var stop := Rover.braking_distance(r)
	if r.blocked!="":
		return r.blocked+"   ·   Steer clear"
	if direction!=0:
		var hit := Rover.path(p,Ground.forward(r.yaw)*direction,Expedition.obstacles(e),e.walkers,Ground.rocks_for(e))
		if hit.label!="" and not hit.glance and hit.gap<=stop+maxf(1.0,absf(r.speed)):
			return "%s   ·   %.1f m" % [hit.label,hit.gap]
	return ""


func draw(v) -> void:
	var e: Dictionary = v.s.expedition
	var r: Dictionary = e.rover
	if v.scene.operations.site and mapped_ground!=v.scene.operations.site.ground:
		mapped_ground = v.scene.operations.site.ground
		section = {}
		relief = Relief.new()
	if board.showing:
		board.draw(v)
		return
	if MoonHUD.walking(v) and e.phase!="commission":
		boots.draw(v)
		return
	var lab := Expedition.practice(v.s)
	var pilot := driver(v)
	var engineer := systems(v)
	var job := "Solo" if pilot and engineer else ("Pilot" if pilot else "Engineer")
	if not e.walkers.is_empty() and e.phase!="commission": job = "At wheel"
	if r.remote: job = "Remote"
	var h: float = v.size.y
	var w: float = v.size.x
	v.plate(Rect2(16,16,329,72))
	var mode := "ROVER LAB" if lab else ("FREE FLIGHT" if v.s.training.id=="" else "ORU")
	v.label(31,43,"TRAIL   /   "+mode,14,UI.SEA,true)
	v.label(31,70,"%+.1f m/s" % r.speed,19,UI.PAPER,true)
	v.label(151,70,"%s   ·   %d kg" % [job,Rover.mass(r)],14,UI.MUTED,true)
	v.label(199,43,"%.0f m   ·   %d%%" % [r.odometer,r.charge*100],14,UI.PAPER,true,130,HORIZONTAL_ALIGNMENT_RIGHT)
	if not r.grounded or absf(r.speed)>0.25:
		v.plate(Rect2(16,93,329,32))
		var motion := "Airborne" if not r.grounded else "Braking distance   %.1f m" % Rover.braking_distance(r)
		v.label(31,115,motion,14,UI.GOLD,true)
		v.label(215,115,"Slope  %+.1f°" % rad_to_deg(r.grade),14,UI.PAPER,true,113,HORIZONTAL_ALIGNMENT_RIGHT)
	var alert := driving_alert(e)
	if alert!="" and v.drawer=="":
		v.plate(Rect2(w/2-106,16,212,42))
		v.label(w/2-104,42,alert,14,UI.GOLD,true,208,HORIZONTAL_ALIGNMENT_CENTER)
	elif v.drawer=="": MoonHUD.home_beacon(v,Rover.position(r))
	v.plate(Rect2(w-339,16,323,42))
	v.button("field:aerial",Rect2(w-335,20,105,34),"Chase   T" if v.scene.view_mode=="aerial" else "Above   T",UI.FIELD,true,14)
	v.button("field:chart",Rect2(w-225,20,99,34),"Sites   M" if show_sites(e) else "Route   M",UI.SEA if chart else UI.FIELD,true,14)
	v.button("menu",Rect2(w-121,20,101,34),"Menu  Esc",UI.FIELD,true,14)
	if e.phase=="done":
		v.plate(Rect2(16,h-100,564,84))
		v.label(33,h-68,"Exercise complete   ·   %.0f m travelled" % r.odometer,17,UI.SEA,true)
		v.label(33,h-42,"Practice keeps the flight program unchanged.",14,UI.PAPER)
		if v.link.seat==1: v.button("field:exit",Rect2(417,h-81,144,46),"Campus",UI.GOLD)
		return
	if v.drawer!="": return
	if e.phase=="commission":
		if chart: report(v,e,w-402,68,engineer)
		commission_panel(v,e,pilot,engineer)
		return
	if not r.remote:
		v.button("field:step_out",Rect2(153,137,123,31),"Step out   V",UI.SEA,Expedition.stopped(r) and e.working<0 and r.unload<=0,13,"Stop and finish the transfer first.")
	if Soil.equipped(e) and not Materials.active(e) and Soil.capacity(e)>0:
		v.button("field:lower_drum",Rect2(283,137,118,31),"Collect   R",UI.FIELD,engineer and Soil.issue(e,"lower_drum")=="",13,"Collect spare soil for the next pad.")
	if maxi(e.site,e.chosen)>=0 and e.phase!="build":
		v.button("field:layout",Rect2(283,137,121,31),"Site plan   B",UI.FIELD,true,13)
	if e.phase=="build" or e.job=="builder":
		if e.phase=="build":
			build_panel(v,e)
		else:
			v.plate(Rect2(16,h-100,566,84))
			v.label(33,h-68,"Outpost online   ·   Three buildings complete",17,UI.SEA,true)
			v.label(33,h-42,"Keep exploring or return to campus with Esc.",14,UI.PAPER)
		site_controls(v,e)
		return
	var target := Expedition.target(e)
	var p := Rover.position(r)
	var destination := Ground.site_at(target,e)
	var dist := p.distance_to(destination)
	var title: String = Ground.title(target,e) if target>=0 else "Lark"
	var radius := Expedition.PARK_M if target<0 else (Expedition.scan_range(e) if e.phase=="survey" else Expedition.WORK_M)
	var near := dist<=radius
	var here := Expedition.nearest(p,[],e)
	var aligned := near and absf(Expedition.error_angle(r,target,e))<=Expedition.ALIGN
	var relative := angle_difference(r.yaw,Ground.bearing(destination-p))
	var bearing := "%d° %s" % [roundi(absf(rad_to_deg(relative))),"right" if relative>0 else "left"]
	if absf(relative)<0.055: bearing = "Ahead"
	var hint := "W/S  drive   ·   A/D  steer   ·   Space  brake"
	var op := action(e)
	var caption := "Scan   F" if e.phase=="survey" else "Unload   F"
	if e.phase=="return": caption = "Reload   F" if Expedition.more(e) else "Park   F"
	elif e.phase=="collect": caption = "Load   F"
	var available := false
	if r.blocked!="":
		hint = r.blocked+" nearby. Back away and turn."
	elif not near:
		if e.phase=="survey" and not pilot: hint = "Pick a site with 1–3. Q/E turns the scanner."
		if e.phase=="haul": hint = "Enter from the south along the teal line. Brake inside %.2f m." % radius
		if e.phase=="return": hint = "Leave Trail at the landing pad for the next flight."
		if e.get("log_only",false): hint = "Survey saved. Park Trail beside Lark."
		if Expedition.more(e): hint = "Return to Lark for "+Assembly.MANIFEST[e.trip.queue[1]]+"."
		elif e.phase=="collect": hint = "Drive to the beacon to load sample cases."
		elif e.phase=="return" and r.cargo in ["case","cases"]: hint = "Bring the cases to Lark for the ascent."
		if e.phase=="survey" and e.samples.size()==1 and here in e.samples:
			hint = "One scan saved. Drive to a second site."
	elif not Expedition.stopped(r): hint = "Hold Space to stop and steady the instrument."
	elif e.phase=="return":
		hint = "Ready to park. The rover stays on Oru."
		caption = "Park   F"
		if Expedition.more(e):
			caption = "Reload   F"
			hint = "The next pallet is waiting on Lark."
		elif "trip" in e and e.trip.top_up: hint = "Park to connect Lark to the fuel reserve."
		available = pilot and e.walkers.is_empty()
		if not e.walkers.is_empty(): hint = "Wait for your partner to board Trail."
	elif e.working>=0:
		hint = "Keep the mast steady   ·   %d%%" % (100*e.work/Expedition.WORK_TIME)
		caption = "Scanning" if e.phase=="survey" else "Unloading"
		if e.phase=="collect": caption = "Loading"
	elif e.phase=="collect":
		hint = "Ready to load %.0f kg of science cases." % (e.trip.back*Assembly.Cargo.CASE_KG)
		caption = "Load   F"
		available = engineer
	elif e.phase=="haul" and not Expedition.clear_drop(e):
		hint = "Clear the equipment. Move closer to the site centre."
	elif op=="claim_site":
		hint = "M compares sites. Mark this one or drive to another."
		caption = "Mark site   F"
		available = engineer and (e.site<0 or here==e.site) and p.distance_to(Ground.site_at(here,e))<=Expedition.SURVEY_M
		if not available: hint = "Move within 8 m of the site to place a beacon."
		if e.site>=0 and here!=e.site: hint = "Return to the first beacon at "+Ground.title(e.site,e)+"."
	elif here in e.samples:
		hint = "This site is charted. Select another with 1–3."
	elif not aligned:
		var error := Expedition.error_angle(r,target,e)
		hint = "Turn mast %d° %s   ·   Shift for fine aim" % [roundi(absf(rad_to_deg(error))),"right  E" if error>0 else "left  Q"]
	else:
		available = engineer
		hint = "In range. Keep the vehicle and mast steady."
		if e.phase=="haul" and e.job=="crew": caption = "Move in   F"
	if e.job=="crew" and not e.walkers.is_empty():
		available = false
		hint = "Both researchers must board Trail to move in."
	if not pilot and op=="park_rover": caption = "Pilot reloads" if Expedition.more(e) else "Pilot parks"
	if not engineer and op!="park_rover": caption = "Engineer"
	var y := h-96.0
	v.plate(Rect2(16,y,567,80))
	v.label(32,y+30,"%s   ·   %.1f m   ·   %s" % [title,dist,("At site" if near else bearing)],17,UI.GOLD,true,395)
	v.label(32,y+58,hint,14,UI.PAPER,false,400)
	v.button("field:"+op,Rect2(437,y+16,131,48),caption,UI.GOLD,available,15)
	if e.working>=0: v.box(Rect2(32,y+69,378*e.work/Expedition.WORK_TIME,3),UI.SEA,1)
	if chart:
		report(v,e,w-402,68,engineer)
	else:
		inset(v,e,target,Vector2(w-125,h-125))
		marker(v,target,align_target(e,near,aligned),dist)
	if not e.walkers.is_empty(): partner(v,e)
	if chart: boots.monitor(v,e,w-344,435)
	if target>=0 and e.phase not in ["return","collect"] and dist<16 and op=="field_work" and here not in e.samples:
		meter(v,e,target,engineer,y-64)
	if e.phase=="survey" and e.samples.size()>0 and not chart:
		var recent: int = e.samples[-1]
		var item: Dictionary = Ground.site(recent,e)
		v.plate(Rect2(w-339,65,323,59))
		v.label(w-324,89,"Last scan    "+Ground.title(recent,e),14,UI.SEA,true)
		v.label(w-324,111,"Sun %d%%    ·    Ice %d%%    ·    Ore %d%%" % [item.sun,item.ice,item.ore],14,UI.PAPER)
	if expanded: manual(v,pilot,engineer)
	else:
		v.plate(Rect2(16,134,126,37))
		v.button("field:controls",Rect2(19,137,120,31),"Controls   H",UI.FIELD,true,13)


func partner(v, e: Dictionary) -> void:
	var who := str(3-v.link.seat)
	if who not in e.walkers: return
	var other: Dictionary = e.walkers[who]
	var p := Expedition.Walk.position(other)
	var dist := p.distance_to(Rover.position(e.rover))
	var status: String = Expedition.Tools.ACTION.get(other.tool,"On foot")
	if int(who) not in v.link.state.crew: status = "Offline   ·   Esc to recall"
	v.plate(Rect2(16,177,315,38))
	v.label(31,201,"Partner  %.1f m" % dist,14,UI.SEA,true)
	v.label(144,201,status,14,UI.PAPER,true,172,HORIZONTAL_ALIGNMENT_RIGHT)
	MoonHUD.tag(v,p,2.1,"Partner   %.0f m" % dist,UI.SEA)


func build_panel(v, e: Dictionary) -> void:
	if Materials.active(e):
		Materials.panel(v,e,driver(v),systems(v))
		return
	var y: float = v.size.y-105
	var ready: bool = e.build.stage=="ready"
	var issue := Expedition.check_kit(e,str(v.link.seat)) if ready else ""
	var text := "Choose a footprint with B, then step out with V."
	if e.build.stage!="plan": text = "Step out to work on the two marked joints."
	if e.build.stage=="pave": text = "Step out with V. Fire the blocks at the solar press."
	if e.build.stage=="frame":
		text = "Take a case to each side. Fit the three sets in order."
		if e.build.courses.min()==Tools.STOPS: text = MoonHUD.task_text(Tools.FINISH[e.project])
	if ready: text = issue if issue!="" else "F starts both checks. Hold both readings in the bands."
	if e.build.stage=="plan": text = "Soil ready. V   Step out, then survey at A or B with F."
	v.plate(Rect2(16,y,655,89))
	v.label(32,y+33,MoonHUD.phase_text(e),17,UI.GOLD,true,458)
	v.label(32,y+62,text,14,UI.PAPER,false,452)
	if ready:
		v.button("field:test_kit",Rect2(491,y+18,163,50),"Test kit   F",UI.GOLD,issue=="",15)
	else:
		v.button("field:layout",Rect2(491,y+18,163,50),"Site plan   B",UI.FIELD,true,15)


func site_controls(v, e: Dictionary) -> void:
	if chart:
		report(v,e,v.size.x-402,68,systems(v))
		boots.monitor(v,e,v.size.x-344,435)
	elif Materials.active(e) and Rover.position(e.rover).length()<=Ground.RADIO_RANGE:
		Materials.inset(v,e,Vector2(v.size.x-125,v.size.y-125))
		if e.rover.hopper>0 and not e.rover.scoop and not Soil.near(e):
			var gate := Ground.site_at(e.site,e)
			MoonHUD.tag(v,gate,0.36,"Unload    %.1f m" % Rover.position(e.rover).distance_to(gate),UI.SEA)
	else:
		if e.phase=="build": MoonHUD.sites(v,e,str(v.link.seat))
		inset(v,e,e.site,Vector2(v.size.x-125,v.size.y-125))
	partner(v,e)
	if expanded: manual(v,driver(v),systems(v))
	else:
		v.button("field:controls",Rect2(19,137,120,31),"Controls   H",UI.FIELD,true,13)


func align_target(e: Dictionary, near: bool, aligned: bool) -> int:
	if e.phase=="return" or not near: return 0
	return 2 if aligned else 1


func commission_panel(v, e: Dictionary, pilot: bool, engineer: bool) -> void:
	var y: float = v.size.y-207
	var kit: Array = Commission.BRIEFS[e.project]
	var controls := Commission.dials(e)
	var panel: Dictionary = e.setup
	v.plate(Rect2(16,y,602,191))
	v.label(33,y+28,kit[0],17,UI.GOLD,true)
	v.label(309,y+28,"Trail parked   ·   Equipment check",14,UI.SEA,true,292,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(33,y+51,kit[1],14,UI.PAPER)
	for i in range(2):
		var active := pilot if i==0 else engineer
		var command: String = Commission.CONTROLS[i]
		var dial: Dictionary = controls[i]
		var current: float = panel.setting[i]
		var colour: Color = UI.SEA if absf(current-dial.fraction)<=Commission.TOLERANCE else UI.GOLD
		var row := y+62+43*i
		var units: String = dial.units
		var precision := "%.1f" if dial.limit>=10 else "%.2f"
		var text: String = (precision+" / "+precision+"%s") % [current*dial.limit,dial.goal,units]
		v.label(33,row+15,("Pilot" if i==0 else "Engineer")+"   ·   "+dial.name,14,UI.PAPER,true)
		v.label(33,row+33,text,14,colour)
		v.button("field:"+command+"_down",Rect2(234,row,59,36),"A  −" if i==0 else "Q  −",UI.FIELD,active,15)
		v.button("field:"+command+"_up",Rect2(541,row,59,36),"D  +" if i==0 else "E  +",UI.FIELD,active,15)
		v.line(309,row+18,525,row+18,UI.EDGE,4)
		v.box(Rect2(309+216*(dial.fraction-Commission.TOLERANCE),row+11,432*Commission.TOLERANCE,14),Color("217065"),3)
		v.draw_circle(Vector2(309+current*216,row+18),5.5,colour,true,-1,true)
	if panel.steady>0:
		v.label(33,y+174,"Testing both instruments…",14,UI.SEA,true)
		v.box(Rect2(266,y+164,334,7),UI.EDGE,3)
		v.box(Rect2(266,y+164,334*panel.steady/Commission.HOLD,7),UI.SEA,3)
	else:
		v.label(33,y+174,"Release both controls in the teal bands. Hold Shift for fine adjustment.",14,UI.MUTED)


func marker(v, target: int, state: int, distance: float) -> void:
	var scene = v.scene
	if not scene.operations.site: return
	var spot := Ground.site_at(target,v.s.expedition)+(Ground.PROBE if state>0 else Vector2.ZERO)
	var site = scene.operations.site
	var world: Vector3 = site.to_global(site.ground.point(spot,1.66 if state else 2.71))
	if scene.camera.is_position_behind(world): return
	var pt: Vector2 = scene.camera.unproject_position(world)*v.size/Vector2(scene.size)
	if not Rect2(36,126,v.size.x-72,v.size.y-276).has_point(pt): return
	var color: Color = UI.SEA if state==2 else UI.GOLD
	var text: String = ("Lark" if target<0 else PITCH[target])+"   %.0f m" % distance
	v.box(Rect2(pt-Vector2(45,34),Vector2(90,25)),PANEL,8)
	v.centered(Rect2(pt-Vector2(45,34),Vector2(90,25)),text,13,color)
	v.draw_polyline(PackedVector2Array([pt+Vector2(-7,-3),pt+Vector2(0,3),pt+Vector2(7,-3)]),color,2.4,true)


func meter(v, e: Dictionary, i: int, engineer: bool, y: float) -> void:
	var error := Expedition.error_angle(e.rover,i,e)
	v.plate(Rect2(16,y,415,56))
	v.button("field:ccw",Rect2(24,y+9,57,38),"‹   Q",UI.FIELD,engineer,16)
	v.button("field:cw",Rect2(364,y+9,58,38),"E   ›",UI.FIELD,engineer,16)
	v.label(91,y+20,"Mast   ·   %+.0f°" % rad_to_deg(error),13,UI.PAPER,true)
	v.label(219,y+20,"Centre the dot",13,UI.MUTED,false,133,HORIZONTAL_ALIGNMENT_RIGHT)
	v.line(95,y+36,353,y+36,UI.EDGE,4)
	v.box(Rect2(207,y+30,34,12),Color("217065"),4)
	var x := 224.0+clampf(error*96.0,-126,126)
	v.draw_circle(Vector2(x,y+36),5,UI.SEA if absf(error)<=Expedition.ALIGN else UI.GOLD,true,-1,true)


func report(v, e: Dictionary, x: float, y: float, engineer: bool) -> void:
	if not show_sites(e):
		route(v,e,x,y)
		return
	v.panel(x,y,386,355,"Survey sites")
	for i in range(3):
		var a: Dictionary = Ground.site(i,e)
		var top := y+61+i*84
		var known: bool = Ground.Atlas.charted(e,i)
		v.label(x+17,top+18,PITCH[i]+"   "+Ground.title(i,e),15,COLORS[i],true,245)
		v.label(x+17,top+42,"Sun %d%%   ·   Ice %d%%   ·   Ore %d%%" % [a.sun,a.ice,a.ore] if known else "No sample",14,UI.PAPER)
		if known:
			var net: Dictionary = Expedition.Outpost.production(a,"greens").change
			v.label(x+17,top+64,"4 days of greens",13,UI.MUTED)
			v.label(x+140,top+64,"%+.1f L" % net.water,13,UI.GOLD if net.water<0 else UI.SEA,true)
			v.label(x+213,top+64,"%+.1f kWh" % net.power,13,UI.GOLD if net.power<0 else UI.SEA,true)
		else: v.label(x+17,top+64,"Stop inside %.0f m and aim at the rock." % Expedition.scan_range(e),13,UI.MUTED)
		if e.phase=="survey":
			v.button("field:site_"+str(i),Rect2(x+268,top,100,34),"Route   "+str(i+1),UI.FIELD,engineer,14)
		v.line(x+17,top+75,x+369,top+75)
	if e.job=="scout" and e.phase=="survey" and not e.samples.is_empty():
		var confirm: bool = v.confirm=="finish_survey" and v.clock-v.confirm_at<=5
		var msg := "No mission credit" if confirm else "Keep exploring or"
		v.label(x+17,y+337,msg,14,UI.GOLD if confirm else UI.MUTED)
		v.button("field:finish_survey",Rect2(x+151,y+316,218,32),"Confirm return" if confirm else "Return without beacon",
			UI.GOLD if confirm else UI.FIELD,engineer and e.working<0 and Expedition.stopped(e.rover),14,"Save these readings and come back on another flight.")
	else: v.label(x+17,y+337,"Sun powers the press. Rich ore fills Trail faster.",14,UI.PAPER)


func route(v, e: Dictionary, x: float, y: float) -> void:
	var r: Dictionary = e.rover
	var dest := Expedition.target(e)
	var end := Ground.title(dest,e)
	var here := Rover.position(r)
	var distance := here.distance_to(Ground.site_at(dest,e))
	v.panel(x,y,386,355,"Route to "+end)
	if not v.scene.operations.site: return
	# On long trips only redraw after a visible change to the profile.
	if section.is_empty() or section.destination!=dest or here.distance_to(section.origin)>maxf(0.25,distance/512.0):
		section = Expedition.profile(v.scene.operations.site.ground,e,dest)
	var samples: PackedFloat32Array = section.heights
	var low := floorf(samples[0])
	var high := ceilf(samples[0])
	for h: float in samples:
		low = minf(low,floorf(h))
		high = maxf(high,ceilf(h))
	high = maxf(high,low+1.0)
	var points := PackedVector2Array()
	for i in range(samples.size()):
		points.append(Vector2(x+64+297.0*i/(samples.size()-1),y+170.0-68*(samples[i]-low)/(high-low)))
	v.label(x+17,y+78,"Direct path   ·   %.1f m" % distance,15,UI.PAPER,true)
	v.label(x+170,y+78,"Elevation   %+.1f m" % (samples[-1]-samples[0]),14,UI.SEA,true,199,HORIZONTAL_ALIGNMENT_RIGHT)
	for z: float in [0.0,1.0]:
		var row := y+170-68*z
		v.label(x+14,row+5,"%.0f m" % lerpf(low,high,z),12,UI.MUTED,false,41,HORIZONTAL_ALIGNMENT_RIGHT)
		v.line(x+64,row,x+361,row,UI.EDGE,1)
	var polygon := points.duplicate()
	polygon.append(Vector2(x+361,y+173))
	polygon.append(Vector2(x+64,y+173))
	v.draw_colored_polygon(polygon,Color("163c4c"))
	v.draw_polyline(points,UI.SEA,1.8,true)
	v.draw_circle(points[0],4,UI.PAPER,true,-1,true)
	v.draw_circle(points[-1],4,UI.GOLD,true,-1,true)
	if section.first>=0:
		var at: Vector2 = points[section.first]
		v.line(at.x,y+97,at.x,y+174,UI.RED,1.5)
		v.draw_circle(at,4,UI.RED,true,-1,true)
		var metres: float = section.metres*section.first/(samples.size()-1)
		var advice := "Use the south lane" if section.reason=="Station" else "Steer around it"
		v.label(x+17,y+202,"%s in %.1f m   ·   %s" % [section.reason,metres,advice],14,UI.RED,true)
	elif e.site>=0:
		var depot := Ground.site(e.site,e)
		v.label(x+17,y+202,"Clear line   ·   Sun %d%%   ·   Ice %d%%" % [depot.sun,depot.ice],14,UI.SEA,true)
	else:
		v.label(x+17,y+202,"Clear line   ·   Return to Lark",14,UI.SEA,true)
	v.line(x+17,y+217,x+369,y+217)
	var mass := Rover.mass(r)
	var load_name: String = Assembly.MANIFEST[r.cargo] if r.cargo!="empty" else "Empty rack"
	if r.hopper>0: load_name = "%.1f kg of regolith" % r.hopper
	v.label(x+17,y+244,load_name,15,UI.PAPER,true)
	v.label(x+191,y+244,"%.0f kg   ·   %.0f N" % [mass,mass*Ground.G],14,UI.GOLD,true,178,HORIZONTAL_ALIGNMENT_RIGHT)
	var stop := "%.1f m" % Rover.braking_distance(r) if r.grounded else "Airborne"
	v.label(x+17,y+277,"Braking distance   ·   %+.1f°" % rad_to_deg(r.grade),14,UI.MUTED)
	v.label(x+232,y+277,stop,14,UI.PAPER,true,137,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(x+17,y+303,"From 6 m/s on level ground",14,UI.MUTED)
	v.label(x+232,y+303,"%.1f m" % (36.0/(2*Rover.decel(r))),14,UI.PAPER,true,137,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(x+17,y+334,"Weight = mass × %.2f m/s² on Oru" % Ground.G,14,UI.SEA)


func manual(v, pilot: bool, engineer: bool) -> void:
	var y := 223 if not v.s.expedition.walkers.is_empty() else 177
	v.plate(Rect2(16,y,288,208))
	v.button("field:controls",Rect2(24,y+7,272,31),"Hide controls   H",UI.FIELD,true,13)
	for i in range(5):
		var name: String = ["go","reverse","left","right","brake"][i]
		var label: String = ["W","S","A","D","Brake"][i]
		v.button("field:"+name,Rect2(25+i*54,y+45,51,36),label,UI.FIELD,pilot,13)
	v.label(30,y+105,"Drive, reverse, steer and brake",14,UI.MUTED)
	var tip := "R   drums     ·     F   unload soil" if Soil.equipped(v.s.expedition) else "Q / E   aim mast     ·     F   use tool"
	v.label(30,y+131,tip,14,UI.PAPER)
	v.label(30,y+156,"Drag   orbit     ·     Scroll   zoom",14,UI.PAPER)
	v.label(30,y+181,"C   chase camera     ·     M   details",14,UI.PAPER)
	if not engineer: v.label(30,y+201,"Your partner runs the equipment.",12,UI.SEA)


func inset(v, e: Dictionary, target: int, center: Vector2) -> void:
	var r: Dictionary = e.rover
	var p := Rover.position(r)
	var radius := Expedition.map_radius(e)
	var ratio := 88.0/radius
	v.plate(Rect2(center-Vector2(103,103),Vector2(212,212)))
	v.draw_circle(center,88,Color("19374c"),true,-1,true)
	relief.draw(v,center,radius,88.0)
	v.draw_arc(center,88,0,TAU,92,UI.EDGE,1.4,true)
	if radius>Ground.RADIO_RANGE:
		v.draw_arc(center,Ground.RADIO_RANGE*ratio,0,TAU,72,UI.SEA,1.2,true)
	else: v.draw_arc(center,44,0,TAU,62,UI.EDGE,1.0,true)
	for axis: Vector2 in [Vector2.RIGHT,Vector2.DOWN]:
		v.draw_line(center-88*axis,center+88*axis,UI.EDGE,1,true)
	v.label(center.x-5,center.y-89,"N",12,UI.MUTED,true)
	if radius<280:
		for rock: Vector3 in Ground.rocks_for(e): v.draw_circle(center+Vector2(rock.x,rock.z)*ratio,1.8,UI.MUTED)
	var eye := center+p*ratio
	var endpoint := center+Ground.site_at(target,e)*ratio
	var origin := eye
	if e.site>=0 and not Expedition.scouting(e):
		var gate := Expedition.approach(e)
		var pass_through := center+gate*ratio
		var base := Ground.site_at(e.site,e)
		var via := (target>=0 and p.distance_to(base)>18.0) or (target<0 and p.distance_to(base)<16.0)
		v.draw_line(pass_through,center+base*ratio,UI.SEA,2,true)
		v.draw_circle(pass_through,3,UI.SEA,true,-1,true)
		if via:
			v.draw_dashed_line(eye,pass_through,UI.GOLD,1.3,4)
			origin = pass_through
	if origin.distance_to(endpoint)>0.1: v.draw_dashed_line(origin,endpoint,UI.GOLD,1.3,4)
	for i in range(-1,3):
		if i>=0 and (radius>340 or (radius>200 and i!=target)): continue
		var spot := center+Ground.site_at(i,e)*ratio
		var tint: Color = UI.PAPER if i<0 else COLORS[i]
		var known: bool = Ground.Atlas.charted(e,i)
		if i==target and radius<=340: v.draw_arc(spot,11,0,TAU,40,UI.GOLD,1.8,true)
		if i<0: v.box(Rect2(spot-Vector2(4,4),Vector2(8,8)),tint,2)
		else: v.draw_circle(spot,5,tint,known,-1.0 if known else 1.8,true)
		v.label(spot.x-4 if i>=0 else spot.x+10,spot.y-13 if i>=0 else spot.y+15,PITCH[i] if i>=0 else "Lark",12,tint,true)
	MoonHUD.supplies(v,e,center,ratio,false)
	var nose := Ground.forward(r.yaw)
	var right := nose.orthogonal()
	v.draw_line(eye,eye+Ground.forward(r.angle)*18.0,UI.SEA,2,true)
	v.draw_colored_polygon(PackedVector2Array([eye+nose*9,eye-nose*6+right*5,eye-nose*3,eye-nose*6-right*5]),UI.GOLD)
	for who: String in e.walkers:
		var dot := center+Expedition.Walk.position(e.walkers[who])*ratio
		v.draw_circle(dot,4,UI.PAPER,true,-1,true)
		v.draw_arc(dot,7,0,TAU,24,UI.SEA if who=="2" else UI.GOLD,1.7,true)
	var metres := 50.0*pow(2.0,floor(log(radius/Ground.RADIO_RANGE)/log(2.0)))
	var scale_text := "%.0f m" % metres if metres<1000 else "%.1f km" % (metres/1000)
	v.label(center.x-91,center.y+93,scale_text,12,UI.MUTED)
	v.line(center.x-44,center.y+89,center.x-44+metres*ratio,center.y+89,UI.MUTED,1.5)
	v.label(center.x+11,center.y+93,"M   sites" if Expedition.scouting(e) else "M   route",12,UI.PAPER,true)
