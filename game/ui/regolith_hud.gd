# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The two seats see the same measured amount and the same return gate.
## Position on this inset is relative to the surveyed beacon, north up.
const UI := preload("res://game/ui/surface.gd")
const Work := preload("res://game/model/fieldwork.gd")
const Soil := Work.Soil
const Rover := Work.Rover
const Ground := Work.Ground
const Plan := Work.Plan


static func active(e: Dictionary) -> bool:
	return Soil.equipped(e) and (Soil.need(e)>0 or e.rover.scoop or e.rover.hopper>0)


static func action(e: Dictionary) -> String:
	if e.rover.hopper>0 and Soil.near(e) and Work.Walk.stopped(e.rover): return "tip_hopper"
	return "raise_drum" if e.rover.scoop else "lower_drum"


static func drive_keys(r: Dictionary, delta: Vector2) -> String:
	# A flight can leave the rover facing any direction. Choose the shorter
	# turn and reverse the steering cue as well when backing out.
	var turn := angle_difference(r.yaw,Ground.bearing(delta))
	var back := absf(turn)>PI/2
	if back: turn = -angle_difference(r.yaw+PI,Ground.bearing(delta))
	var key := "S" if back else "W"
	if absf(turn)>0.105: key += " + D" if turn>0 else " + A"
	return key


static func brake_now(r: Dictionary, local: Vector2) -> bool:
	if absf(r.speed)<0.12: return false
	var toward := Ground.forward(r.yaw)*signf(r.speed)
	var distance := -local.dot(toward)
	if distance<=0 or absf(local.cross(toward))>=Soil.DROP: return false
	# Leave room for a reaction and aim just inside the transfer gate.
	return Rover.braking_distance(r)+0.25*absf(r.speed)>=distance-0.5*Soil.DROP


static func panel(v, e: Dictionary, pilot: bool, engineer: bool) -> void:
	var r: Dictionary = e.rover
	var here := Rover.position(r)
	var local := here-Ground.site_at(e.site,e)
	var need := Soil.need(e)
	var limit := Soil.capacity(e)
	var tip: bool = r.unload>0
	var op := action(e)
	var full: bool = r.hopper>=limit
	var near := Soil.near(e)
	var beyond: bool = r.hopper>=need and r.hopper>0
	var south := drive_keys(r,Vector2.DOWN*16.0-local)
	var text := "R   Lower the drums. Follow the south lane with "+south+"."
	var title: String = "Regolith   ·   "+Plan.NAMES[e.project]
	var ground: Ground = v.scene.operations.site.ground
	var success: bool = beyond
	if not engineer: text = "Engineer lowers the drums. Drive south with "+south+"."
	elif not pilot: text = "Lower the drums with R. The pilot drives."
	if r.scoop:
		var axis := Soil.drums(ground,r)
		var rate := Soil.yield_per_metre(e,ground,axis)
		if not r.grounded: text = "Airborne. The drums need ground contact."
		elif r.depth<0.999: text = "Lowering drums. Follow the south lane with "+south+"."
		elif rate<=0 and not Soil.loose(e,Vector2(axis.origin.x,axis.origin.z)):
			text = south+"   Leave the protected circle to the south." if pilot else "The centre is protected. Guide the pilot south."
		elif rate<=0: text = "Drums clear of the surface. Steer onto level ground."
		elif absf(r.speed)>Soil.CRAWL+0.25: text = "Too fast for the drums. Brake gently with Space."
		elif absf(r.speed)<0.14: text = "Drums down. Drive with W or S to collect soil."
		else: text = "%.0f%% ore   ·   %.1f kg/s   ·   R raises the drums" % [ground.resources(Vector2(axis.origin.x,axis.origin.z)).x,rate*absf(r.speed)]
		if beyond and need>0 and rate>0 and r.grounded: text = "Enough for this pad. Keep collecting for the next one."
	elif r.hopper>0 and not near:
		var home := drive_keys(r,-local)
		text = "%s   Return %.1f m. Brake in the teal circle." % [home,local.length()]
		if not beyond: text = "R   Resume cutting or return %.1f m with %s." % [local.length(),home]
		if brake_now(r,local):
			text = "Space   Brake now to stop in the teal circle." if pilot else "Tell the pilot to brake now. Prepare to unload."
	if r.blocked!="": text = r.blocked+" nearby. Back away and turn."
	elif not r.scoop and r.hopper<=0 and absf(r.speed)>Soil.CRAWL+0.2:
		text = "Brake below 2.3 m/s to lower the drums."
	elif near and r.hopper>0:
		text = "Space   Brake by the beacon to unload."
		if Work.Walk.stopped(r): text = "F   Send soil to the solar press." if engineer else "The engineer tips the hopper with F."
	if tip:
		title = "Feeding the solar press"
		text = "Keep Trail parked until the hopper is empty."
	var bottom: float = v.size.y-128
	v.plate(Rect2(16,bottom,655,112))
	var tint := UI.SEA if success else UI.GOLD
	v.label(32,bottom+28,title,16,tint,true,277)
	v.label(305,bottom+28,"Hopper   %.0f / %.0f kg" % [floorf(Soil.in_bin(r)),ceilf(limit)],14,UI.PAPER,true,168,HORIZONTAL_ALIGNMENT_RIGHT)
	v.box(Rect2(32,bottom+41,440,8),UI.EDGE,4)
	var amount := Soil.in_bin(r)/maxf(limit,0.01)
	if amount>0: v.box(Rect2(32,bottom+41,maxf(3.0,amount*440),8),tint,4)
	if limit>0 and need>0:
		var at := 32+440*minf(1,need/limit)
		v.line(at,bottom+36,at,bottom+54,UI.PAPER,2)
	var goal := "Enough for this pad" if beyond else "%.1f kg to collect" % (ceilf((need-r.hopper)*10.0)/10.0)
	if need==0: goal = "Stock for later pads"
	v.label(32,bottom+71,"At site   %.1f kg" % e.regolith.kg,14,UI.MUTED,true,154)
	v.label(185,bottom+71,goal,14,tint,true,287,HORIZONTAL_ALIGNMENT_RIGHT)
	v.label(32,bottom+97,text,14,UI.PAPER,false,447)
	var issue := Soil.issue(e,op)
	var caption: String = {"lower_drum":"Lower   R","raise_drum":"Raise   R","tip_hopper":"Unload   F"}[op]
	if not engineer: caption = "Engineer"
	if full and not near: caption = "Return to site"
	if tip: caption = "Unloading"
	v.button("field:"+op,Rect2(488,bottom+12,166,45),caption,UI.GOLD,engineer and issue=="" and not tip,15,issue)
	v.button("field:layout",Rect2(488,bottom+64,166,36),"Site plan   B",UI.FIELD,true,14)


static func inset(v, e: Dictionary, centre: Vector2) -> void:
	var r: Dictionary = e.rover
	var here := Rover.position(r)-Ground.site_at(e.site,e)
	var span := maxf(18,here.length()+2.85)
	var ratio := 86.0/span
	v.plate(Rect2(centre-Vector2(103,103),Vector2(212,212)))
	v.draw_circle(centre,87,Color("3d3534"),true,-1,true)
	v.draw_arc(centre,87,0,TAU,92,UI.EDGE,1.3,true)
	v.draw_circle(centre,Soil.CLEAR*ratio,Color("172f42"),true,-1,true)
	v.draw_circle(centre,Soil.DROP*ratio,Color("206c67"),true,-1,true)
	v.draw_arc(centre,Soil.DROP*ratio,0,TAU,52,UI.SEA,1.3,true)
	v.label(centre.x-5,centre.y-89,"N",12,UI.MUTED,true)
	for k: String in Plan.KINDS:
		var p := centre+Plan.offset(e.layout,k)*ratio
		v.draw_circle(p,Plan.RADIUS[k]*ratio,UI.EDGE,k in e.modules,-1 if k in e.modules else 1.5,true)
		if k==e.project: v.draw_arc(p,Plan.RADIUS[k]*ratio+2,0,TAU,32,UI.PAPER,1.2,true)
	var press := centre+Ground.STORES*ratio
	v.box(Rect2(press-Vector2(4,4),Vector2(8,8)),UI.GOLD,2)
	v.draw_circle(centre+Ground.PROBE*ratio,4,UI.MUTED,true,-1,true)
	var eye := centre+here*ratio
	var out: bool = r.hopper<Soil.need(e)
	var target := centre+Vector2.DOWN*76 if out else centre
	v.draw_dashed_line(eye,target,UI.GOLD if out else UI.SEA,1.6,4)
	v.draw_arc(target,4,0,TAU,18,UI.PAPER,1.2,true)
	var nose := Ground.forward(r.yaw)
	var side := nose.orthogonal()
	v.draw_colored_polygon(PackedVector2Array([eye+nose*9,eye-nose*6+side*5,eye-nose*4,eye-nose*6-side*5]),UI.GOLD)
	if r.scoop:
		var blade := eye-nose*10
		var ground: Ground = v.scene.operations.site.ground
		var cutting: bool = r.grounded and Soil.yield_per_metre(e,ground,Soil.drums(ground,r))>0
		v.draw_line(blade-side*5,blade+side*5,UI.SEA if cutting else UI.RED,2.4,true)
	for w: Dictionary in e.walkers.values():
		var p := (Work.Walk.position(w)-Ground.site_at(e.site,e))*ratio
		if p.length()<86: v.draw_circle(centre+p,3,UI.PAPER,true,-1,true)
	v.centered(Rect2(centre+Vector2(-94,83),Vector2(188,24)),"Loose soil   ·   South" if out else "Unload   ·   %.1f m" % here.length(),13,UI.PAPER)
