# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Local controls, camera-relative walking, and physical work stations.
const UI := preload("res://game/ui/surface.gd")
const Expedition := preload("res://game/model/expedition.gd")
const Tools := Expedition.Tools
const Walk := Expedition.Walk
const Ground := Expedition.Ground
const Plan := Expedition.Plan
const Rover := Expedition.Rover
const PANEL := Color("061225ed")
const Soil := Expedition.Soil
const STATE := {"plan":"Survey the pad","pave":"Lay the footings","anchor":"Secure both anchors","frame":"Finish both sides","ready":"Run the equipment test"}
var previous := {}
var last := 0.0
var next_move := 0.0
var next_work := 0.0
var held := false
var task := {}
var show_map := false
var route := -1
var help := false
var receiver := -1
var trace := PackedFloat32Array()
var last_reading := -INF


func reset() -> void:
	previous = {}
	task = {}
	held = false
	last = 0.0
	help = false
	show_map = false
	route = -1


func sample(e: Dictionary, time: float, seat: String) -> void:
	if e.sensors.is_empty(): return
	var p := Walk.position(e.walkers[seat]) if seat in e.walkers else Rover.position(e.rover)
	var site: int = e.sensors[0]
	for id: int in e.sensors:
		if p.distance_to(Walk.sensor(id,e))<p.distance_to(Walk.sensor(site,e)): site = id
	if receiver!=site or time<last_reading or time-last_reading>0.5:
		receiver = site
		trace.resize(80)
		trace.fill(0.0)
		last_reading = -INF
	if time-last_reading<0.064: return
	last_reading = time
	trace.remove_at(0)
	trace.append(Tools.vibration(e.rover,receiver,e))


func monitor(v, e: Dictionary, x: float, y: float) -> void:
	if receiver<0 or receiver not in e.sensors: return
	var r: Dictionary = e.rover
	var distance := Rover.position(r).distance_to(Walk.sensor(receiver,e))
	var last_signal := trace[-1]
	v.plate(Rect2(x,y,328,90))
	v.label(x+13,y+23,"S 0%d   ·   Ground vibration" % (receiver+1),14,UI.SEA,true)
	v.label(x+232,y+23,"%.0f / 100" % (last_signal*100),13,UI.PAPER,true,82,HORIZONTAL_ALIGNMENT_RIGHT)
	var curve := PackedVector2Array()
	for i in range(trace.size()):
		curve.append(Vector2(x+14+300.0*i/79,y+58.0-27.0*trace[i]))
	v.line(x+14,y+58,x+314,y+58,UI.EDGE,2)
	v.draw_polyline(curve,UI.GOLD,1.9,true)
	v.label(x+13,y+79,"Trail   %.1f m away" % distance,13,UI.MUTED)
	v.label(x+158,y+79,"5 s    ·    relative",13,UI.MUTED,false,156,HORIZONTAL_ALIGNMENT_RIGHT)


static func walking(v) -> bool:
	return str(v.link.seat) in v.s.expedition.walkers


static func turn(v, step: float) -> void:
	v.scene.view_mode = "free"
	v.scene.rotation_frame = (Basis(Vector3.UP,step)*v.scene.rotation_frame).orthonormalized()


func controls(v, enabled: bool) -> void:
	var e: Dictionary = v.s.expedition
	var who := str(v.link.seat)
	var w: Dictionary = e.walkers[who]
	var dt := clampf(v.clock-last,0.0,0.1) if last>0 else 0.0
	last = v.clock
	var aim := Vector2.ZERO
	if enabled:
		var angle := int(Input.is_key_pressed(KEY_Q))-int(Input.is_key_pressed(KEY_E))
		if angle: turn(v,dt*angle*1.94)
		var axis: Vector3 = v.scene.rotation_frame.x
		var right := Vector2(axis.x,axis.z).normalized()
		if right.length_squared()<0.5: right = Vector2.RIGHT
		var across := int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
		var forward := int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
		aim = (right*across+Vector2(right.y,-right.x)*forward).limit_length()
	var slow := enabled and Input.is_key_pressed(KEY_CTRL)
	if slow: aim *= 0.39
	var fast := enabled and not slow and Input.is_key_pressed(KEY_SHIFT)
	var cmd := {"op":"stride","east":aim.x,"south":aim.y,"fast":fast}
	if cmd!=previous or (aim!=Vector2.ZERO and v.clock>=next_move):
		v.link.send(cmd)
		previous = cmd
		next_move = v.clock+0.075
	var pressed: bool = enabled and (Input.is_key_pressed(KEY_F) or v.pressed_id=="field:tool")
	if pressed and not held and aim==Vector2.ZERO:
		var target := Tools.nearest(e,who)
		if not target.is_empty() and target.distance<=Tools.REACH and target.tool!="check":
			var problem := Tools.issue(e,who,target.tool,target.index)
			if problem=="":
				task = {"op":"use_tool","tool":target.tool,"index":target.index}
				if target.tool=="mount": task.course = e.build.courses[target.index]
				next_work = 0.0
			else: v.link.inform(problem)
	if not task.is_empty():
		if not pressed or aim!=Vector2.ZERO:
			v.link.send({"op":"release_tool","abort":not enabled or aim!=Vector2.ZERO})
			task = {}
		elif w.tool=="" and next_work>0 and w.fade>0 and v.clock>next_work:
			task = {}
		elif v.clock>=next_work or (task.tool in Tools.REVERSE and task.get("reverse",false)!=fast):
			if task.tool in Tools.REVERSE: task.reverse = fast
			v.link.send(task)
			next_work = v.clock+0.077
	held = pressed


static func tag(v, ground: Vector2, height: float, words: String, tint: Color, shift: float=0.0) -> void:
	var scene = v.scene
	var base = scene.operations.site
	if not base: return
	var world: Vector3 = base.to_global(base.ground.point(ground,height))
	if scene.camera.is_position_behind(world): return
	var pt: Vector2 = scene.camera.unproject_position(world)*v.size/Vector2(scene.size)
	var width := minf(215,20+v.heavy.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)
	if not Rect2(24+width/2,115,v.size.x-width-48,v.size.y-244).has_point(pt): return
	var rect := Rect2(pt.x-width/2,pt.y-48-shift,width,26)
	# Keep distant tags out of the instrument card, button strip and map.
	if rect.intersects(Rect2(10,10,334,172)): return
	if rect.intersects(Rect2(v.size.x-352,10,345,155)) and not v.s.expedition.sensors.is_empty(): return
	if v.field.boots.show_map and rect.end.x>v.size.x-410: return
	if v.field.boots.route>=0 and rect.intersects(Rect2(10,177,280,74)): return
	v.box(rect,PANEL,8,Color(tint,0.7))
	v.centered(rect,words,13,tint)
	v.draw_line(pt-Vector2(0,22+shift),pt-Vector2(0,6),tint,1.3,true)
	v.draw_circle(pt,4.0,UI.BG,true,-1,true)
	v.draw_arc(pt,4.5,0,TAU,24,tint,1.8,true)


# A map selection belongs to this display. It follows a moving crewmate
# without changing the mast target or reserving work on the other seat.
static func destination(e: Dictionary, who: String, id: int) -> Dictionary:
	if id==0: return {"name":"Trail","at":Rover.position(e.rover)}
	if id in [1,2,3,4]:
		var i := id-1
		var point := Walk.sensor(i,e) if i in e.cores else Walk.rock(i,e)
		return {"name":"Station 0%d" % id if i in e.cores else Walk.mineral(i,e),"at":point}
	if id==5 and maxi(e.site,e.chosen)>=0:
		var site := maxi(e.site,e.chosen)
		if e.phase=="build":
			if Tools.needs_core(e): return {"name":"Lab reference core","at":Walk.rock(e.site,e)}
			var job := Tools.nearest(e,who,true)
			if not job.is_empty() and job.tool not in ["core","sensor"]:
				return {"name":Plan.NAMES[e.project],"at":job.point}
		return {"name":Ground.title(site,e),"at":Ground.site_at(site,e)}
	if id==6:
		var other := "1" if who=="2" else "2"
		if other in e.walkers: return {"name":"Partner","at":Walk.position(e.walkers[other])}
	return {}


func navigate(v, id: int) -> void:
	if not walking(v) or destination(v.s.expedition,str(v.link.seat),id).is_empty(): return
	route = -1 if route==id else id
	show_map = false
	help = false


static func bearing(v, delta: Vector2) -> float:
	var camera: Vector3 = v.scene.rotation_frame.x
	var right := Vector2(camera.x,camera.z).normalized()
	return atan2(right.dot(delta),Vector2(right.y,-right.x).dot(delta))


static func home_beacon(v, p: Vector2) -> void:
	# The ring marks nominal radio coverage. This is a local navigation
	# aid, independent of the network connection and the active waypoint.
	var distance := p.length()
	if distance<Ground.RADIO_RANGE-9.0: return
	var weak := distance>Ground.RADIO_RANGE
	var tint := UI.GOLD if weak else UI.SEA
	var centre := Vector2(v.size.x/2.0,45)
	var needle := centre+Vector2(-74,0)
	var toward := Vector2.UP.rotated(bearing(v,-p))
	var side := toward.orthogonal()
	v.plate(Rect2(centre-Vector2(103,29),Vector2(206,58)))
	v.draw_arc(needle,18,0,TAU,32,UI.EDGE,1.3,true)
	v.draw_colored_polygon(PackedVector2Array([needle+toward*14,needle-toward*9+side*7,needle-toward*5,needle-toward*9-side*7]),tint)
	var range_text := "%.2f km" % (distance/1000.0) if distance>=1000 else "%.0f m" % distance
	v.label(centre.x-44,40,"Lark   "+range_text,15,UI.PAPER,true)
	v.label(centre.x-44,60,"Beyond base radio" if weak else "Radio fringe",13,tint,true)


func compass(v, e: Dictionary, who: String, p: Vector2) -> void:
	if route<0 or help: return
	var target := destination(e,who,route)
	if target.is_empty():
		route = -1
		return
	var diff: Vector2 = target.at-p
	var angle := bearing(v,diff)
	var colour := UI.SEA if diff.length()<Tools.REACH else UI.GOLD
	v.plate(Rect2(16,184,272,62))
	var needle := PackedVector2Array()
	for pt: Vector2 in [Vector2(0,-14),Vector2(10,11),Vector2(0,6),Vector2(-10,11)]:
		needle.append(Vector2(43,215)+pt.rotated(angle))
	v.draw_colored_polygon(needle,colour)
	v.label(68,209,target.name,15,colour,true,157)
	v.label(68,231,"%.1f m    ·    %d to clear" % [diff.length(),route],13,UI.PAPER)
	v.button("field:clear_bearing",Rect2(240,198,35,34),"×",UI.FIELD,true,18)


static func relative_line(v, e: Dictionary, who: String, p: Vector2) -> void:
	var other := "2" if who=="1" else "1"
	var r: Dictionary = e.rover
	var peer: bool = other in e.walkers
	var offline: bool = peer and int(other) not in v.link.state.crew
	var dest := Walk.position(e.walkers[other]) if peer else Rover.position(r)
	var color: Color = UI.SEA if other=="2" else UI.GOLD
	var name := ("Offline" if offline else "Partner") if peer else "Trail"
	var distance := p.distance_to(dest)
	if peer or who in e.walkers:
		v.plate(Rect2(16,96,272,34))
		var info := "Stopped" if Walk.stopped(r) else "%.1f m/s" % r.speed
		if peer:
			var partner: Dictionary = e.walkers[other]
			info = {"core":"Drilling","sensor":"Setting sensor","level":"Levelling","driver":"Tightening","welder":"Welding",
				"sinter":"Firing blocks","lift":"Lifting blocks","lay":"Laying blocks",
				"mount":"Fitting parts","take":"Collecting","pressure":"Testing seal","align":"Aligning","crimp":"Crimping"}.get(partner.tool,"On foot")
			if partner.bundle>=0 and partner.tool=="": info = ("Blocks " if e.build.stage=="pave" else "Case ")+("A" if partner.bundle==0 else "B")
			if not partner.grounded: info = "Airborne"
			if offline: info = "Esc to recall"
		v.label(30,119,"%s   %.1f m" % [name,distance],14,color,true)
		v.label(141,119,info,14,UI.PAPER,true,131,HORIZONTAL_ALIGNMENT_RIGHT)
		if peer: tag(v,dest,2.18,name+"   %.0f m" % distance,color)
		if who in e.walkers and (peer or distance>6):
			var metres := p.distance_to(Rover.position(r))
			tag(v,Rover.position(r),2.71,"Trail   %.0f m" % metres,UI.SKY)


static func phase_text(e: Dictionary) -> String:
	var name: String = Plan.NAMES[e.project]
	var part: String = STATE[e.build.stage]
	if e.build.stage=="pave":
		var count: int = Soil.BLOCKS*e.build.laid.size()
		for feed: float in e.build.feed: count += Tools.laid_count(feed)
		part = "Set blocks   %d/%d" % [count,2*Soil.BLOCKS]
	if e.build.stage=="anchor": part += "  %d/2" % e.build.anchors.size()
	if e.build.stage=="frame":
		var count: int = e.build.courses[0]+e.build.courses[1]
		if count<Tools.STOPS*2: part = "Install fittings  %d/%d" % [count,Tools.STOPS*2]
		else: part = "%s  %d/2" % [Tools.ACTION[Tools.FINISH[e.project]],e.build.seams.size()]
	return name+"   ·   "+part


static func side_text(e: Dictionary, i: int) -> String:
	var side := "A" if i==0 else "B"
	if i in e.build.seams: return side+"  done"
	var count: int = e.build.courses[i]
	if count==Tools.STOPS:
		return side+"  "+{"habitat":"weld","grid":"crimp","garden":"test","annex":"align"}[e.project]
	return "%s  %d/%d" % [side,count,Tools.STOPS]


static func sites(v, e: Dictionary, who: String) -> void:
	if e.phase!="build": return
	if Tools.needs_core(e):
		tag(v,Walk.rock(e.site,e),1.98,"Lab core   ·   "+Walk.mineral(e.site,e),UI.GOLD)
		return
	if e.build.stage=="pave":
		var here := Walk.position(e.walkers[who]) if who in e.walkers else Rover.position(e.rover)
		for i in 2:
			var action := Tools.next(e,who,i)
			if action=="" or Tools.reserved(e,who,action,i): continue
			if who in e.walkers and e.walkers[who].tool==action and e.walkers[who].index==i: continue
			var p := Tools.point(e,action,i)
			var dist := here.distance_to(p)
			var name: String = {"sinter":"Press","lift":"Blocks","lay":"Lay"}[action]+(" A" if i==0 else " B")
			var tint := UI.SEA if dist<=Tools.REACH else UI.GOLD
			if action=="sinter" and Tools.available_soil(e,i)<Soil.BATCH: tint = UI.MUTED
			tag(v,p,1.3 if action!="lay" else 0.79,name+"  %.1f m" % dist,tint,33*i)
		return
	if e.build.stage=="frame":
		for i in 2:
			if i in e.build.seams: continue
			var action := Tools.next(e,who,i)
			if action=="": continue
			var pack := Tools.point(e,action,i)
			var delta := Walk.position(e.walkers[who]).distance_to(pack) if who in e.walkers else Rover.position(e.rover).distance_to(pack)
			var here: bool = who in e.walkers and e.walkers[who].tool==action and e.walkers[who].index==i
			if here: continue
			var name: String = Tools.CASES[e.project][i] if action=="take" else Tools.ACTION[action]+(" A" if i==0 else " B")
			if action=="mount": name = Tools.fitting_name(e,i)
			var tint := UI.SEA if delta<=Tools.REACH else UI.GOLD
			tag(v,pack,0.84 if action=="take" else 1.26,name+"   %.1f m" % delta,tint,33*i)
		return
	var tool := Tools.material(e)
	if tool=="check":
		tag(v,Ground.site_at(e.site,e)+Plan.offset(e.layout,e.project),3.7,"Frame ready",UI.SEA)
		return
	var current := Tools.progress(e)
	var point := Walk.position(e.walkers[who]) if who in e.walkers else Rover.position(e.rover)
	var a := Tools.point(e,tool,0)
	var b := Tools.point(e,tool,1)
	if point.distance_to(a)>16 and point.distance_to(b)>16:
		tag(v,(a+b)*0.5,2.01,Plan.NAMES[e.project],UI.GOLD)
		return
	for i in range(2):
		if i in current: continue
		var p := a if i==0 else b
		var label := "A" if i==0 else "B"
		var dist := p.distance_to(point)
		var held := Tools.reserved(e,who,tool,i)
		if held: label += "   In use"
		else: label += "   %.1f m" % dist
		if who in e.walkers and e.walkers[who].tool==tool and e.walkers[who].index==i: continue
		tag(v,p,1.42 if tool=="welder" else 0.82,label,UI.MUTED if held else (UI.SEA if dist<=Tools.REACH else UI.GOLD),14*i)


static func task_text(tool: String) -> String:
	match tool:
		"level": return "Hold F outside the ring at A or B to survey the pad."
		"sinter": return "F heats the die. Release on teal. Shift + F cools it."
		"lift": return "Hold F to collect the stack. G sets it down."
		"lay": return "Hold F to feed the blocks onto the curved rails."
		"driver": return "Hold F at a bolt. Release inside the teal torque band."
		"welder": return "Hold F along the whole seam to seal the cabin."
		"take": return "Hold F to lift a case. Carry it to the matching mark."
		"mount": return "Hold F at each fitting. G sets the case down."
		"pressure": return "F fills the seal. Hold Shift with F to vent slowly."
		"align": return "F moves the sight. Shift + F backs up. Release at zero."
		"crimp": return "Squeeze the jaws with F. Release inside the teal band."
		"core": return "Stand by the rock. Hold F to drill a core."
		"sensor": return "Hold F at the new marker to install a seismometer."
		"check": return "Park Trail within 13 m. Press F beside the frame."
	return ""


func draw(v) -> void:
	var e: Dictionary = v.s.expedition
	var who := str(v.link.seat)
	var w: Dictionary = e.walkers[who]
	var p := Walk.position(w)
	var r: Dictionary = e.rover
	var width: float = v.size.x
	var height: float = v.size.y
	var dist := p.distance_to(Rover.position(r))
	var can_plan: bool = maxi(e.site,e.chosen)>=0
	var color: Color = UI.GOLD if who=="1" else UI.SEA
	var nearest := Tools.nearest(e,who)
	var tool: String = nearest.get("tool","")
	var busy: bool = w.tool!=""
	var ready: bool = not nearest.is_empty() and nearest.distance<=Tools.REACH
	v.plate(Rect2(16,16,321,74))
	v.label(31,43,"ORU    /    SUIT  0"+who,14,color,true)
	v.label(173,43,"%.1f m/s" % Vector2(w.vx,w.vz).length(),15,UI.PAPER,true,145,HORIZONTAL_ALIGNMENT_RIGHT)
	var cores := "1 core" if e.cores.size()==1 else "%d cores" % e.cores.size()
	var stations := "1 station" if e.sensors.size()==1 else "%d stations" % e.sensors.size()
	if e.phase=="build" and e.build.stage=="frame":
		for i in 2:
			v.label(31+98*i,71,side_text(e,i),15,UI.SEA if i in e.build.seams else UI.PAPER,true,93)
	elif e.phase=="build" and e.build.stage in ["plan","pave"]:
		v.label(31,71,"Stock   %.0f kg" % floorf(e.regolith.kg),14,UI.SEA,true,116)
		v.label(151,71,"Trail  %.0f" % floorf(r.hopper),14,UI.PAPER,true,82)
	else:
		v.label(31,71,cores+"    ·    "+stations,15,UI.PAPER,true)
	v.label(230,71,"%.0f m" % w.metres,14,UI.MUTED,true,88,HORIZONTAL_ALIGNMENT_RIGHT)
	v.plate(Rect2(width-350,16,334,42))
	v.button("field:aerial",Rect2(width-346,20,110,34),"Chase   T" if v.scene.view_mode=="aerial" else "Above   T",UI.FIELD,true,14)
	v.button("field:walk_map",Rect2(width-231,20,101,34),"Map   M",UI.SEA if show_map else UI.FIELD,true,14)
	v.button("menu",Rect2(width-125,20,105,34),"Menu  Esc",UI.FIELD,true,14)
	if v.drawer!="": return
	home_beacon(v,p)
	relative_line(v,e,who,p)
	v.button("field:walk_help",Rect2(16,140,123,35),"Controls   H",UI.SEA if help else UI.FIELD,true,14)
	if can_plan: v.button("field:layout",Rect2(146,140,132,35),"Site plan   B",UI.FIELD,true,14)
	compass(v,e,who,p)
	if route in [-1,5] or ready or busy: sites(v,e,who)
	if route in [1,2,3,4] and not busy and not ready:
		var dest := destination(e,who,route)
		tag(v,dest.at,0.78,"%s   %.1f m" % [dest.name,p.distance_to(dest.at)],UI.GOLD)
	elif tool in ["core","sensor"] and not busy and (route<0 or ready):
		var name := "Rock" if tool=="core" else "Sensor"
		tag(v,nearest.point,0.78,name+"   %.1f m" % nearest.distance,UI.SEA if ready else UI.GOLD)
	var hint := "WASD   lope   ·   Ctrl   step   ·   Shift   bound   ·   Space   jump"
	var title := "Field survey"
	var reason := ""
	if tool!="":
		title = phase_text(e) if tool not in ["core","sensor"] else Walk.mineral(nearest.index,e)
		hint = task_text(tool)
		if tool=="take":
			title = "%s   ·   %s" % [Plan.NAMES[e.project],Tools.CASES[e.project][nearest.index]]
		if tool in ["sinter","lift","lay"]:
			var letter := "A" if nearest.index==0 else "B"
			if tool=="sinter": title = "Solar press "+letter+"    ·    60 kg for six blocks"
			if tool=="lift": title = "Collect stack "+letter+"    ·    "+Plan.NAMES[e.project]
			if tool=="lay": title = "Lay side "+letter+"    ·    %d / 6 blocks" % Tools.laid_count(e.build.feed[nearest.index])
		if tool in Tools.SEALED:
			title = "%s   ·   %s   ·   Side %s" % [Plan.NAMES[e.project],Tools.ACTION[tool],"A" if nearest.index==0 else "B"]
		if tool=="mount":
			title = "%s   ·   %d left" % [Tools.fitting_name(e,nearest.index),Tools.STOPS-e.build.courses[nearest.index]]
			if e.build.feed[nearest.index]>0 and not busy:
				hint = "F   Resume at %d%%   ·   G   put down the case" % roundi(e.build.feed[nearest.index]*100)
		if tool=="welder" and e.build.feed[nearest.index]>0 and not busy:
			hint = "F   Continue welding from the cooled end of the seam."
		if tool!="check" and ready and w.grounded:
			reason = Tools.issue(e,who,tool,nearest.index)
			if reason!="": hint = reason
		if not ready and not busy:
			var arrow := bearing(v,nearest.point-p)
			var words := ["Ahead","Ahead right","Right","Back right","Behind","Back left","Left","Ahead left"]
			hint = "%s   %.1f m   ·   Move within 1.8 m" % [words[posmod(roundi(arrow/(PI/4)),8)],nearest.distance]
			if tool=="check": hint = task_text(tool)
			if tool=="mount": hint = "%s   %.1f m   ·   Install here   ·   G   put down" % [words[posmod(roundi(arrow/(PI/4)),8)],nearest.distance]
			if tool=="take": hint = "%s   %.1f m   ·   Collect parts at the case marker" % [words[posmod(roundi(arrow/(PI/4)),8)],nearest.distance]
			if tool=="lay": hint = "Carry the blocks %.1f m to the mark. G sets them down." % nearest.distance
		if tool=="sinter" and not busy and Tools.available_soil(e,nearest.index)<Soil.BATCH:
			var free := Tools.available_soil(e,nearest.index)
			title = "Press waiting for soil   ·   %.1f / 60 kg" % (floorf(free*10.0)/10.0)
			if e.regolith.kg>free: title = "Other die heating   ·   %.1f kg free" % (floorf(free*10.0)/10.0)
			hint = "0   Find Trail. Board with V and lower the drums with R."
			if r.hopper>=Soil.BATCH-free: hint = "Park Trail at the beacon. Press F aboard to unload."
			if r.unload>0: hint = "Soil on the way. Wait for the hopper to finish."
			if ready: reason = hint
	else:
		title = "Survey complete   ·   Return to Trail"
		hint = "Use M to find Trail. Walk within 3 m to board."
	if tool=="check":
		reason = Expedition.check_kit(e,who)
		if reason!="": hint = reason
	var following := false
	if not busy and not ready and route>=0 and (tool!="check" or route!=5):
		var dest := destination(e,who,route)
		if not dest.is_empty():
			following = true
			title = "Bearing   ·   "+dest.name
			hint = "Follow your arrow. Use M to pick another destination."
			if route==0: hint = "Wait for Trail to stop, walk within 3 m and press V."
			elif route==6: hint = "The arrow follows the other suit as it moves."
			elif route in [1,2,3,4] and route-1 in e.sensors: hint = "Station online. Watch the trace as Trail passes."
	if e.phase=="build" and not following and not ready and tool in ["","core","sensor"] and route<0:
		title = phase_text(e)
		hint = "Your partner has the last job. Press 6 to find them."
		if Tools.needs_core(e):
			title = "Calibrate the lab   ·   "+Walk.mineral(e.site,e)
			hint = "5   Find the reference rock. Stand beside it and hold F."
	if w.fade>0 and not busy:
		var result: String = w.result
		if result in ["Too loose","Too tight","Missed band"]: result += "   ·   Try again. Release inside the teal band."
		hint = result
	if e.job=="builder" and e.phase=="return" and not ready and not following and w.fade<=0:
		title = "Outpost online   ·   Three buildings complete"
		hint = "M   field survey    ·    Esc   return to campus"
	if p.length()>Ground.RADIO_RANGE and not following and not ready and not busy and w.fade<=0:
		title = "Exploring Oru"
		hint = "0   Find Trail     ·     M   Choose a bearing"
	var bottom := height-107
	v.plate(Rect2(16,bottom,654,91))
	v.label(33,bottom+33,title,17,UI.GOLD,true,432)
	v.label(33,bottom+64,hint,14,UI.PAPER,false,432)
	var text: String = Tools.ACTION.get(tool,"Survey complete")
	var available: bool = w.grounded and ready and reason==""
	if tool=="check":
		available = reason==""
	if tool!="": text += "   F"
	var button := Rect2(471,bottom+19,183,52)
	if following:
		v.button("field:stop_route",button,"Clear bearing   "+str(route),UI.FIELD,true,14)
	else:
		v.button("field:test_kit" if tool=="check" else "field:tool",button,text,UI.GOLD,available,14)
	var board := Walk.can_board(w,r)
	v.plate(Rect2(width-253,height-83,237,67))
	v.button("field:step_in",Rect2(width-243,height-73,217,47),"Board Trail   V" if board else "Trail    %.1f m   ·   V" % dist,UI.SEA,board,15)
	if busy: gauge(v,w,bottom)
	if show_map:
		field_map(v,e,who)
		monitor(v,e,width-344,595)
	elif not e.sensors.is_empty():
		monitor(v,e,width-344,68)
	if help: controls_box(v)


static func gauge(v, w: Dictionary, y: float) -> void:
	var amount: float = w.age/Tools.SECONDS[w.tool]
	var name: String = Tools.ACTION[w.tool]
	var measured: bool = w.tool=="driver" or w.tool in Tools.TARGET
	var good: bool = not measured or Tools.matched(w.tool,w.index,w.age)
	var past: bool = measured and w.age>Tools.limits(w.tool,w.index).y
	var color: Color = UI.SEA if good else (UI.RED if past else UI.GOLD)
	if w.tool=="mount":
		amount = (v.s.expedition.build.courses[w.index]+amount)/Tools.STOPS
		name = Tools.fitting_name(v.s.expedition,w.index)
	if w.tool=="lay":
		name = "Locking carrier" if w.age<Tools.INSERT else "Block  %d / 6" % mini(6,1+Tools.laid_count(amount))
		amount = Tools.block_feed(amount)
	var hint := "Hold F   ·   %d%%" % (amount*100)
	if measured: hint = "Release F now" if good else ("Release to retry" if past else "Keep holding F")
	if w.tool in Tools.TARGET:
		name = Tools.instrument(w.tool,w.index,w.age)+"   /   "+Tools.instrument(w.tool,w.index,Tools.mark(w.tool,w.index))
		if not good and w.tool in Tools.REVERSE:
			if past: hint = "Shift + F   back up"
			elif w.reverse: hint = "Let go of Shift"
	v.plate(Rect2(16,y-78,452,70))
	v.label(33,y-50,name,15,UI.PAPER,true)
	v.label(215,y-50,hint,15,color,true,234,HORIZONTAL_ALIGNMENT_RIGHT)
	v.box(Rect2(34,y-35,414,10),UI.EDGE,4)
	if measured:
		var dial := Tools.dial(w.tool,w.index,w.age)
		v.box(Rect2(34+414*dial.y,y-37,414*(dial.z-dial.y),14),UI.SEA,3)
		if w.tool=="align":
			v.line(241,y-43,241,y-18,UI.PAPER,2)
			v.draw_arc(Vector2(34+dial.x*414,y-30),10,0,TAU,24,color,3,true)
		else:
			v.draw_circle(Vector2(34+dial.x*414,y-30),7.0,UI.PAPER)
			v.draw_circle(Vector2(34+dial.x*414,y-30),3.5,UI.BG)
	else:
		v.box(Rect2(34,y-35,maxf(2,amount*414),10),color,4)
		if w.tool=="mount":
			for j in [1,2]: v.box(Rect2(33+138*j,y-35,3,10),UI.BG,0)
		if w.tool=="lay":
			for j in range(1,6): v.box(Rect2(33+69*j,y-35,3,10),UI.BG,0)


static func controls_box(v) -> void:
	v.plate(Rect2(16,183,332,335))
	for i in range(10):
		var keys: String = ["WASD / Ctrl","Shift / Space","Drag / Q E","F","Shift + F","G","V","B","0 / 1–4","5 / 6"][i]
		var desc: String = ["Lope / short steps","Bound / jump","Look around","Hold to work on a point","Back off / cool the die","Set down a stack or case","Board stopped Trail","Plan at a marked site","Find Trail / outcrops","Find project / partner"][i]
		v.label(31,211+31*i,keys,14,UI.SEA,true)
		v.label(141,211+31*i,desc,14,UI.PAPER)


static func supplies(v, e: Dictionary, centre: Vector2, ratio: float, labels: bool) -> void:
	# The pallet has its own nearby prompts. Keep a remote stack or case
	# visible on the chart even after both suits have returned to camp.
	for i in e.build.get("dropped",[]).size():
		var drop: Dictionary = e.build.dropped[i]
		if drop.is_empty(): continue
		var p := Vector2(drop.x,drop.z)
		if p.distance_to(Ground.site_at(e.site,e))<Plan.ZONE: continue
		var pos := centre+p*ratio
		v.box(Rect2(pos-Vector2(5,5),Vector2(10,10)),UI.GOLD,2,UI.BG)
		if labels:
			var title := "Blocks " if e.build.stage=="pave" else "Case "
			v.label(pos.x-23,pos.y+20 if pos.y<centre.y else pos.y-10,title+("A" if i==0 else "B"),12,UI.GOLD,true)


func field_map(v, e: Dictionary, who: String) -> void:
	var x: float = v.size.x-410
	var y := 70.0
	v.plate(Rect2(x,y,394,515))
	v.label(x+20,y+31,"Choose a bearing    ·    N ↑",17,UI.SEA,true)
	v.button("field:walk_close",Rect2(x+281,y+11,102,31),"Close   M",UI.FIELD,true,13)
	var centre := Vector2(x+194,y+189)
	var radius := Expedition.map_radius(e)
	var ratio := 135.0/radius
	v.draw_circle(centre,135,UI.FIELD,true,-1,true)
	v.field.relief.draw(v,centre,radius,135.0)
	v.draw_arc(centre,135,0,TAU,100,UI.EDGE,2,true)
	if radius>Ground.RADIO_RANGE:
		v.draw_arc(centre,Ground.RADIO_RANGE*ratio,0,TAU,80,UI.SEA,1.3,true)
		v.label(x+17,y+57,"Radius   %.0f m" % radius,12,UI.MUTED,true)
	for axis: Vector2 in [Vector2.RIGHT,Vector2.DOWN]:
		v.draw_line(centre-axis*135,centre+axis*135,UI.EDGE,1)
	if radius<=340:
		for rock: Vector3 in Ground.rocks_for(e): v.draw_circle(centre+Vector2(rock.x,rock.z)*ratio,rock.y*ratio,UI.MUTED)
	else:
		v.box(Rect2(centre-Vector2(4,4),Vector2(8,8)),UI.PAPER,2)
		v.label(centre.x+15,centre.y+9,"Lark",13,UI.PAPER,true)
	var site := maxi(e.site,e.chosen)
	if site>=0 and radius<=340:
		var base := centre+Ground.site_at(site,e)*ratio
		v.draw_arc(base,Plan.ZONE*ratio,0,TAU,32,Color(UI.SKY,0.65),1.2,true)
		for k: String in Plan.KINDS:
			var point := base+Plan.offset(e.layout,k)*ratio
			v.draw_circle(point,Plan.RADIUS[k]*ratio,UI.SKY,k in e.modules,-1.0 if k in e.modules else 1.0,true)
	var dest := destination(e,who,route)
	if not dest.is_empty():
		var marker: Vector2 = centre+dest.at*ratio
		v.draw_dashed_line(centre+Walk.position(e.walkers[who])*ratio,marker,UI.GOLD,1.7,6.0)
		v.draw_arc(marker,10,0,TAU,26,UI.GOLD,2.1,true)
	if radius<=340:
		for i in range(4):
			var spot := centre+Walk.rock(i,e)*ratio
			v.draw_circle(spot,5,UI.SEA if i in e.cores else UI.GOLD)
			v.label(spot.x-4,spot.y-13,str(i+1),13,UI.PAPER,true)
	supplies(v,e,centre,ratio,true)
	var car := centre+Rover.position(e.rover)*ratio
	v.box(Rect2(car-Vector2(5,5),Vector2(10,10)),UI.SKY,2)
	v.label(car.x+6,car.y+22 if car.y<centre.y+100 else car.y-11,"Trail",13,UI.SKY,true)
	for k: String in e.walkers:
		var actor := centre+Walk.position(e.walkers[k])*ratio
		v.draw_circle(actor,4.5,UI.PAPER)
		v.draw_arc(actor,9,0,TAU,24,UI.SEA if k=="2" else UI.GOLD,1.8,true)
		if who==k: v.label(actor.x-39,actor.y+5,"You",12,UI.PAPER,true)
	for i in range(3):
		var k: int = [0,5,6][i]
		var label: String = ["0   Trail","5   Outpost","6   Partner"][i]
		var available := not destination(e,who,k).is_empty()
		v.button("field:route_"+str(k),Rect2(x+13+i*124,y+333,120,31),label,UI.SEA if route==k else UI.FIELD,available,13)
	for i in range(4):
		var id: String = Ground.title(i,e) if i<3 else "Lark"
		var label := "Station live" if i in e.sensors else ("Collected" if i in e.cores else "Open")
		var at := y+371+34*i
		var row := Rect2(x+13,at,368,31)
		var hover: bool = v.hot("field:route_"+str(i+1),row)
		v.box(row,UI.FIELD.lightened(0.13) if hover else UI.FIELD,6,UI.SEA if route==i+1 else UI.EDGE)
		v.label(x+20,at+21,str(i+1)+"   "+id,13,UI.PAPER,true)
		v.label(x+157,at+21,Walk.mineral(i,e),13,UI.MUTED)
		v.label(x+284,at+21,label,13,UI.SEA if i in e.cores else UI.GOLD,true,89,HORIZONTAL_ALIGNMENT_RIGHT)
