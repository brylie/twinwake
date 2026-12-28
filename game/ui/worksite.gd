# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Both crew see the same mechanical error. Only the local operator can
## move the servo. The technician sees a guide on the equipment itself.
const Tools := preload("res://game/ui/eva_tools.gd")
const Work := preload("res://game/model/maintenance.gd")
const Walk := preload("res://game/model/spacewalk.gd")
const UI := preload("res://game/ui/surface.gd")


static func cue(title: String, detail: String, action: String="", caption: String="") -> Dictionary:
	return {"title":title,"detail":detail,"action":action,"caption":caption}


static func task(suit: Dictionary, w: Dictionary) -> String:
	if suit.station=="meet": return "Meet point"
	return Work.CONTROLS[w.kind] if suit.station=="desk" else Work.NAMES[w.kind]


static func advise(state: Dictionary, seat: int) -> Dictionary:
	var s: Dictionary = state.vessel
	var suit: Dictionary = state.suits[str(seat)]
	var paired: bool = state.crew.size()==2
	var other: Dictionary = state.suits.get(str(3-seat),{})
	var w: Dictionary = s.work
	var here := task(suit,w)
	if suit.mode=="board":
		return cue("Returning to the hatch","Space brakes. Any thrust takes back control of your suit.")
	if suit.mode=="rescue":
		return cue("Safety burn","The pack is slowing your drift. Thrust to take over.")
	if suit.mode=="panel":
		return cue("Flying to "+here,"Only your suit is moving. Use Space to brake or thrust to take over.")
	if s.panel=="fixed":
		if suit.meeting and state.greeting<0.0:
			return cue("Ready for a fist bump","Your partner can join you or keep exploring.","board","Board pod")
		if other.get("meeting",false) and not suit.meeting and state.greeting<0.0:
			return cue("Crewmate invited you","Join them for a fist bump or use V to return independently.","meet","Meet up")
		var note := "Antenna tested. Board before releasing Kite." if w.kind=="kite" else "Power restored. Explore freely or return to the hatch."
		return cue("Repair complete",note,"board","Board pod")
	if not suit.ready:
		if suit.range<0.45 and Walk.velocity(suit).length()>0.32:
			return cue("Brake at "+here,"Use the opposite jets. Hold within 24 cm of the work position.","brake","Brake")
		if suit.range<0.24:
			return cue("Face "+here,"Turn toward the work or use F to stabilize here.","approach","Face work   F")
		var title := "Operator   ·   "+here if suit.station=="desk" else "Technician   ·   "+here
		return cue(title,"WASD + Q / E thrust. Arrows turn. Comma and period roll.","approach","Fly to work   F")
	var kite: bool = w.kind=="kite"
	if suit.station=="desk":
		if not w.reserve:
			return cue(here,"Isolate the work circuit. Backup power keeps the motor available.","reserve_power","Use backup")
		if not w.surveyed:
			return cue("Backup online","The technician’s inspection will mark the target on your scale.")
		if not w.braced:
			if Work.aligned(w):
				return cue("Hold the arm here" if kite else "Spring balanced","The mark is steady. Engage support so the technician can work.","brace","Lock arm" if kite else "Take load")
			if kite:
				return cue("Position Kite","Drag the white dot into the teal ring. Release and let the arm stop.")
			return cue("Take the spring load","Drag the white dot into the teal band. Let the motor stop.")
		if not w.fastened:
			if kite:
				return cue("Kite steady","Keep the arm locked while the technician routes the loose lead.")
			return cue("Follow the spring","Slide the white dot with the teal band as your partner turns.")
		if not w.packed:
			return cue("Keep power isolated","The technician needs to remove the "+Work.tool(w)+".")
		if not Work.aimed(w):
			return cue("Lead seated   ·   Signal %d%%" % Work.strength(w),"Wait for the technician to aim the dish at the beacon.")
		return cue("Signal acquired" if kite else "Tool clear","Reconnect the circuit and check the response.","restore_power","Test link" if kite else "Power test")
	if not w.surveyed:
		return cue("Find the loose lead" if kite else "Inspect "+here.to_lower(),"Point to the outlined hardware. Click to share the fault.","inspect","Inspect   F")
	if not w.reserve:
		return cue("Fault shared","Wait for the operator to isolate power at the pod.")
	if w.packed:
		if kite:
			if Work.aimed(w): return cue("Beacon acquired","Hold the dish steady for the operator’s radio test.")
			return cue("Aim the dish   ·   %d%%" % Work.strength(w),"Drag the gold ring toward the beacon. Let the white dot catch up.")
		return cue("Crank stowed","Stand clear. The operator can restore power now.")
	if not w.fitted:
		return cue("Pick up the cable" if kite else "Seat the socket","Click the loose lead with your pliers." if kite else "Click the exposed hex socket to fit your crank.","fit_tool","Grip lead   F" if kite else "Fit crank   F")
	if w.fastened:
		return cue("Lead seated" if kite else "Pin seated","Click the tool to return it to your belt.","remove_tool","Stow tool   F")
	if kite and not w.routed:
		return cue("Route the coax","Drag the plug through the clip. This keeps strain off the socket.")
	if not w.braced:
		return cue("Wait for arm lock" if kite else "Wait for support","The operator is moving the hardware to take the load.")
	if paired and not other.get("ready",false):
		return cue("Support unattended","Your partner needs to return to the controls.")
	if kite:
		return cue("Connect the dish","Drag the plug to the gold socket. Watch for a positive seat.")
	if paired and Work.error(w).length()>Work.MAX_LOAD:
		return cue("Pause   ·   Spring under load","The operator must bring the white dot back into the band.")
	return cue("Wind the crank   ·   %d%%" % roundi(w.stroke*100),"Drag the grip along the arc. Release and regrip at any time.")


static func marker(c, suit: Dictionary, w: Dictionary) -> void:
	if suit.ready or c.s.panel=="fixed" or c.drawer!="": return
	var camera: Camera3D = c.scene.camera
	var p: Vector3 = c.scene.craft.to_global(Vector3(suit.gx,suit.gy+c.scene.craft.height/2.0-Walk.HATCH,suit.gz))
	var offset: Vector2 = camera.unproject_position(p)*c.size/Vector2(c.scene.size)-c.size/2
	if camera.is_position_behind(p): offset = -offset
	var edge: Vector2 = c.size/2-Vector2(103,125)
	var scale := maxf(1.0,maxf(absf(offset.x)/edge.x,absf(offset.y)/edge.y))
	var screen: Vector2 = c.size/2+offset/scale
	var color := UI.SEA if suit.station=="site" else UI.GOLD
	c.draw_arc(screen,10,0,TAU,32,color,2,true)
	c.draw_circle(screen,3,color,true,-1,true)
	if scale>1.0:
		var v := offset.normalized()
		c.draw_colored_polygon(PackedVector2Array([screen+v*24,screen+v*13+v.orthogonal()*6,screen+v*13-v.orthogonal()*6]),color)
	c.box(Rect2(screen+Vector2(-78,-45),Vector2(156,27)),Color("041426d6"),5)
	c.label(screen.x-76,screen.y-26,task(suit,w)+"   %.1f m" % suit.range,13,color,true,152,HORIZONTAL_ALIGNMENT_CENTER)


static func overlay(c, state: Dictionary, seat: int) -> void:
	var w: Dictionary = state.vessel.work
	var suit: Dictionary = state.suits[str(seat)]
	var other: Dictionary = state.suits.get(str(3-seat),{})
	var paired: bool = state.crew.size()==2
	if c.drawer!="": return
	marker(c,suit,w)
	if state.vessel.panel=="fixed":
		if paired and not other.is_empty() and other.mode!="board" and not suit.meeting and suit.mode!="board" and state.greeting<0.0:
			c.button("meet",Rect2(c.size.x-206,57,190,33),"Invite to fist bump" if not other.get("meeting",false) else "Meet for fist bump",UI.FIELD,true,14,"Fly only your own suit. Your partner can choose to join.")
		return
	c.tools.draw(c,state,seat)
	var desk: bool = suit.station=="desk"
	var kite: bool = w.kind=="kite"
	var servo: bool = w.reserve and w.surveyed and not w.fastened
	var two: bool = servo and kite
	var h := 181 if two else (116 if servo else 83)
	var x: float = c.size.x-338
	var y: float = c.size.y-101-h
	c.plate(Rect2(x,y,322,h))
	x += 14
	var header := "OPERATOR" if desk else "TECHNICIAN"
	c.label(x,y+23,header,12,UI.GOLD if desk else UI.SEA,true)
	c.label(x+103,y+23,task(suit,w),14,UI.PAPER,true,190,HORIZONTAL_ALIGNMENT_RIGHT)
	var partner := "Partner aboard"
	if not paired:
		partner = "Solo   ·   The brake holds between jobs"
	elif not other.is_empty():
		partner = ("At " if other.ready else "%.1f m to " % other.range)+task(other,w).to_lower()
		partner = "Partner   ·   "+partner
	c.label(x,y+45,partner,13,UI.MUTED,false,294)
	if not servo:
		var info := "Click the outline   ·   F to interact" if suit.ready else "F  Approach   ·   V  Board"
		if w.fastened:
			info = "Tool clear" if w.packed else "Tool still attached"
			if kite and w.packed: info = "Signal %d%%   ·   Target %+.1f°" % [Work.strength(w),w.bearing*Work.DISH_LIMIT]
		elif w.surveyed or w.reserve:
			info = ("Fault located" if w.surveyed else "Awaiting inspection")+"   ·   "+("Backup on" if w.reserve else "Live")
		c.label(x,y+68,info,14,UI.SKY,true)
		return
	var rect := Tools.gauge(c,two)
	var goal := Work.goal(w)
	var scale := rect.size*Vector2(0.5,-0.5)
	var at := rect.get_center()+scale*Vector2(w.position,w.lift)
	var mark := rect.get_center()+scale*goal
	var on_mark: bool = Work.aligned(w) or (w.braced and Work.error(w).length()<=Work.MAX_LOAD)
	var color := UI.SEA if on_mark else UI.GOLD
	if two:
		c.box(rect,Color("071726"),6,UI.EDGE)
		for i in range(-4,5):
			var p := rect.get_center()+scale*(i/5.0)
			c.line(p.x,rect.position.y,p.x,rect.end.y,UI.FIELD,1)
			c.line(rect.position.x,p.y,rect.end.x,p.y,UI.FIELD,1)
		c.draw_circle(mark,10,Color(UI.SEA,0.2),true,-1,true)
		Tools.ring(c,mark,10,UI.SEA)
		c.draw_dashed_line(at,mark,UI.GOLD,1.7,4.0)
		var reading := "Arm locked" if w.braced else "Error   %.1f cm" % (Work.error(w).length()*Work.ARM_TRIM*100)
		c.label(x,y+h-5,reading,12,color,true)
		c.label(x+112,y+h-5,"Plug clipped" if w.routed else "Loose plug",12,UI.PAPER,false,183,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		var mid := rect.get_center().y
		var r := scale.x*(Work.MAX_LOAD if w.braced else Work.TOLERANCE)
		c.box(Rect2(rect.position.x,mid-6,rect.size.x,12),UI.FIELD,4)
		c.box(Rect2(mark.x-r,mid-6,r*2,12),Color("277f74"),4)
		for i in range(-10,11):
			var dx := rect.get_center().x+scale.x*(i/10.0)
			c.line(dx,mid-3,dx,mid+3,Color(UI.PAPER,0.28),1)
		c.line(mark.x,mid-10,mark.x,mid+10,UI.SEA,2.1)
		var part := "Wing" if w.kind=="wing" else "Latch"
		c.label(x,y+h-10,part+"   %.1f°" % absf(rad_to_deg(Work.deflection(w))),13,color,true)
		c.label(x+130,y+h-10,"Crank   %d%%" % roundi(w.stroke*100),13,UI.PAPER,false,164,HORIZONTAL_ALIGNMENT_RIGHT)
	c.draw_circle(at,8,UI.BG,true,-1,true)
	c.draw_circle(at,5.9,UI.PAPER,true,-1,true)
