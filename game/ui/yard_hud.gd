# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Local prompts for a shared assembly. The station frame and all limits
## come from the simulated hardware. Input only sends intent to the host.
const UI := preload("res://game/ui/surface.gd")
const Yard := preload("res://game/model/yard.gd")
const Team := preload("res://game/ui/team_lift.gd")
const Walk := Yard.Walk
const Cargo := Yard.Cargo
var driving := false


static func cue(title: String, detail: String, action: String="", caption: String="") -> Dictionary:
	return {"title":title,"detail":detail,"action":action,"caption":caption}


static func advise(state: Dictionary, seat: int) -> Dictionary:
	var s: Dictionary = state.vessel
	var f: Dictionary = s.ops.get("fit",{})
	var suit: Dictionary = state.suits.get(str(seat),{})
	if suit.is_empty():
		if f.is_empty() or f.verified: return cue("Crew outside","The arm waits for every astronaut to board.")
		if "beam" in f: return cue("Crew outside","Join the lift and fly your end of the crossbeam.","eva","Join EVA   V")
		if "install" in f: return cue("Crew outside","Fit the sections on your side of the module.","eva","Join EVA   V")
		var duty := "Bring the service unit to the station." if seat==state.pilot else "Fly to the upper bolt with the torque driver."
		return cue("Spacewalk in progress",duty,"eva","Join EVA   V")
	if suit.mode=="board": return cue("Returning to the hatch","Brake or use your jets to take over.")
	if suit.mode=="rescue": return cue("Safety burn","Your pack is braking at the end of the line.")
	if suit.station=="inspect":
		if f.is_empty(): return cue("Station inspection","Fly with WASD and Q/E. Brake with X and board with V.","board","Board   V")
		return cue(Yard.TESTED[f.kind]+"   ·   Joint secure","Return to the ship to deploy the module.","board","Board   V")
	if suit.station in ["beam","beam_bolt","install"]: return Team.advise(f,suit,state.crew.size()==2,s.time)
	var rig: bool = suit.station=="rig"
	var part: String = Yard.PART[f.kind]
	var carrying: bool = f.holder==seat
	var bolt := "Upper bolt" if f.bolts==0 else "Lower bolt"
	if suit.auto:
		if carrying: return cue("RCS approach   ·   "+part,"The pack will stop short. You fly the last half metre.")
		return cue("Flying to the "+(part if rig else bolt).to_lower(),"X brakes. Thrust in any direction to take over.")
	if rig:
		if f.checker:
			var progress := clampf((s.time-f.testing)/Yard.TEST_TIME,0,1)
			return cue(Yard.CHECK[f.kind]+"   ·   %d%%" % roundi(progress*100),"Stay at the connector while the instruments settle.")
		if f.item=="reeling": return cue("Retrieval line active","The tether is drawing the unit back to Lark.")
		if f.item=="loose":
			if suit.ready: return cue("Matched drift","Catch the handles before the unit moves away.","grab","Grab   G")
			return cue(part+" drifting","Fly to the handles or use T to reel it back to Lark.","approach","Approach   F")
		if f.item=="rack":
			if suit.ready: return cue(part+"   ·   %.0f kg" % Yard.MASS[f.kind],"The extra mass slows your pack. Use short jet pulses.","grab","Grab   G")
			return cue("Rigging   ·   "+part,"Fly to the marked rack on Lark. F guides your approach.","approach","Approach   F")
		if f.item=="fitted":
			if f.bolts<2:
				return cue("Unit latched   ·   %d / 2 bolts" % f.bolts,"Your partner torques the frame. Stay nearby to test the joint.","approach" if not suit.ready else "","Return   F")
			if not suit.ready: return cue("Ready to test","Fly back to the service connector.","approach","Approach   F")
			return cue(Yard.CHECK[f.kind],"Both bolts are seated. Verify the line before deployment.","test_joint","Run test   F")
		if not carrying: return cue("Your partner has the unit","Choose the driver to work on the frame.","switch_job","Swap job   B")
		if suit.ready: return cue("Centred   ·   Seat the unit","Lock the catches before you drift through the socket.","seat","Seat unit   F")
		var error := Walk.position(f.part)-Yard.socket(f.kind)
		if error.z>0.88 or absf(error.x)>0.13 or absf(error.y)>0.13:
			return cue("Carry the "+part.to_lower(),"Fly to the marked socket. The pack stops 52 cm out.","approach","Approach   F")
		if suit.angle>0.20 or Walk.angular(suit).length()>0.17:
			var direction := "comma" if suit.roll>0 else "period"
			return cue("Match the key   ·   %.0f°" % rad_to_deg(suit.angle),"Roll with "+direction+" or press Z for RCS alignment.","index_unit","Roll assist   Z")
		if Walk.velocity(suit).length()>Yard.MAX_RATE:
			return cue("Brake before contact","Slow below 0.24 m/s. Use one short pulse to close.","brake","Brake   X")
		if absf(suit.vz)<0.035:
			if error.z<0: return cue("Past the socket","Pulse out once. F seats the unit in the green zone.","pulse_out","Pulse out   K")
			return cue("Final approach   ·   RCS","Tap J once to drift in. Press F within 15 cm.","pulse_in","Pulse in   J")
		if error.z*suit.vz>0:
			return cue("Moving away","Brake and make a fresh approach.","brake","Brake   X")
		return cue("Coasting   ·   %.0f cm" % (100*absf(error.z)),"F seats the unit inside the green zone. X brakes.")
	if f.bolts>=2:
		return cue("Frame secure","Stay outside for assembly. Your partner tests the joint.")
	if f.driver==seat: return cue(bolt+"   ·   Driver engaged","Release in the green band at %.0f N·m." % Yard.requested(f))
	if f.driver: return cue("Driver in use","Pick up the other job on the opposite side.","switch_job","Swap job   B")
	if not suit.ready: return cue("Torque driver   ·   "+bolt,"Fly to the fastener on the other side of the frame.","approach","Approach   F")
	if f.bolts==1 and f.item!="fitted":
		return cue("Upper bolt secure","Wait for your partner to seat the unit before tightening.")
	var text := "Hold F or the driver button. Release in the green band."
	if f.result=="early": text = "Released early. Hold until the needle reaches green."
	if f.result=="slip": text = "Clutch slipped. Release F and try a shorter pull."
	if f.result=="interrupted": text = "Driver clear. Hold steady and try again."
	return cue(bolt+"   ·   %.0f N·m" % Yard.requested(f),text,"drive","Hold F")


func start(c: UI) -> void:
	if driving: return
	driving = true
	c.link.send({"op":"drive"})


func finish(c: UI) -> void:
	if not driving: return
	driving = false
	# A quick tap can end before a LAN snapshot arrives. Always send
	# the release for an active press, even if the pointer left the button.
	var f: Dictionary = c.link.state.get("vessel",{}).get("ops",{}).get("fit",{})
	if not f.is_empty() and (c.link.seat==2 or f.driver==c.link.seat or Yard.Beam.active(f) or Yard.Install.active(f)):
		c.link.send({"op":"release_driver"})


func key(c: UI, code: Key, echo: bool) -> bool:
	if not c.outside or c.drawer!="" or not Yard.docked(c.s.ops): return false
	if code not in [KEY_F,KEY_G,KEY_T,KEY_J,KEY_K,KEY_B,KEY_R,KEY_Z]: return false
	if echo: return true
	match code:
		KEY_F:
			var action: String = advise(c.link.state,c.link.seat).action
			if action in ["grab","seat","drive","approach","test_joint"]: c.activate(action)
		KEY_G: c.activate("grab")
		KEY_T: c.activate("recall")
		KEY_J: c.activate("pulse_in")
		KEY_K: c.activate("pulse_out")
		KEY_B: c.activate("switch_job")
		KEY_R: c.activate("yard_lens")
		KEY_Z: c.activate("index_unit")
	return true


static func marker(c: UI, suit: Dictionary, f: Dictionary) -> void:
	if suit.station=="inspect" or suit.mode=="board": return
	if suit.station=="bolt" and f.bolts>=2: return
	var scene = c.scene
	var camera: Camera3D = scene.camera
	var point: Vector3 = scene.craft.to_global(Vector3(suit.tx,suit.ty+scene.craft.height*0.5-Walk.HATCH,suit.tz))
	var screen: Vector2 = camera.unproject_position(point)*c.size/Vector2(scene.size)
	var bounds := Rect2(46,114,c.size.x-92,c.size.y-276)
	var tint: Color = UI.SEA if suit.ready else UI.GOLD
	if camera.is_position_behind(point) or not bounds.has_point(screen):
		var direction := bounds.get_center().direction_to(screen)
		if camera.is_position_behind(point): direction = -direction
		var p := bounds.get_center()+direction*minf(0.5*bounds.size.x/maxf(0.01,absf(direction.x)),0.5*bounds.size.y/maxf(0.01,absf(direction.y)))
		var side := direction.orthogonal()*6
		c.draw_colored_polygon(PackedVector2Array([p+direction*9,p-direction*6+side,p-direction*6-side]),tint)
		return
	var radius := 25.0 if suit.station=="rig" else 18.0
	for i in range(4):
		var angle := i*PI*0.5
		for width: float in [4.5,2.0]:
			c.draw_arc(screen,radius,angle+0.29,angle+1.28,12,Color("06152cad") if width>3 else tint,width,true)
	if c.hot("yard:target",Rect2(screen-Vector2.ONE*radius,Vector2.ONE*radius*2)):
		c.draw_circle(screen,radius-3,Color(tint,0.12))


static func gauge(c: UI, suit: Dictionary, f: Dictionary) -> void:
	var rig: bool = suit.station=="rig"
	var x: float = c.size.x-338
	var y: float = c.size.y-190
	c.plate(Rect2(x,y,322,93))
	var value: float
	var target: float
	var band: float
	var maximum: float
	var text: String
	var heading: String
	var driving_now: bool = f.driver!=0
	var feed := 0.0
	var indexing: bool = rig and (suit.angle>0.20 or Walk.angular(suit).length()>0.17)
	if indexing:
		maximum = 180.0
		target = 90.0
		band = 11.46
		value = target+rad_to_deg(suit.roll)
		heading = "Align the key"
		text = "%+.0f°" % (value-target)
	elif rig:
		value = (Walk.position(f.part)-Yard.socket(f.kind)).z
		maximum = 1.40
		target = maximum*0.5
		band = Yard.CAPTURE
		text = "%+.0f cm" % (value*100)
		heading = "Socket    /    ±15 cm"
		value += target
	else:
		if suit.station=="install":
			var end: Dictionary = f.install.ends[suit.pad]
			driving_now = end.driver!=0
			value = Yard.Install.load_at(f,suit.pad,c.s.time)
			target = Yard.Install.torque(f,suit.pad)
			feed = Yard.Install.remaining(f,suit.pad)
			if driving_now: feed -= maxf(0,c.s.time-end.started)
		elif suit.station=="beam_bolt":
			var end: Dictionary = f.beam.ends[suit.pad]
			driving_now = end.driver!=0
			value = Yard.Beam.torque(end,c.s.time)
			target = Yard.Beam.TORQUE[suit.pad]
		else:
			value = Yard.torque(f,c.s.time)
			target = Yard.requested(f)
		maximum = 44.0
		band = Yard.BAND
		text = "%.1f N·m" % value
		heading = "Driver    /    %.0f ± %.0f" % [target,band]
	var good := absf(value-target)<=band
	c.label(x+14,y+24,heading,14,UI.PAPER,true)
	c.label(x+189,y+24,text,14,UI.SEA if good else UI.GOLD,true,118,HORIZONTAL_ALIGNMENT_RIGHT)
	c.box(Rect2(x+16,y+40,290,9),UI.FIELD,3)
	c.box(Rect2(x+16+290*(target-band)/maximum,y+38,580*band/maximum,13),UI.SEA,3)
	var needle := x+16+290*clampf(value/maximum,0,1)
	c.line(needle,y+32,needle,y+57,UI.BG,5)
	c.line(needle,y+32,needle,y+57,UI.PAPER,2.5)
	if indexing:
		c.label(x+14,y+77,"Roll , / .    ·    Hold Shift for fine jets",14,UI.PAPER)
	elif rig:
		c.label(x+14,y+77,"Closing %+.2f m/s    ·    Limit 0.24" % (-suit.vz),14,UI.SEA if absf(suit.vz)<=Yard.MAX_RATE else UI.RED)
	else:
		var note := "Hold F, then release on green"
		if driving_now: note = "Release now" if good else "Keep holding"
		if feed>0: note = "Feed   ·   %.1f s left    /    Hold F" % feed
		c.label(x+14,y+77,note,14,UI.SEA if good else UI.PAPER,true)


static func overlay(c: UI) -> void:
	var state := c.link.state
	var f: Dictionary = c.s.ops.get("fit",{})
	var suit: Dictionary = state.suits[str(c.link.seat)]
	if c.drawer!="": return
	var paired: bool = state.crew.size()==2
	var carrying: bool = f.get("holder")==c.link.seat
	if not f.is_empty() and not f.verified:
		marker(c,suit,f)
		if suit.station in ["beam","beam_bolt","install"]:
			Team.overlay(c,suit,f,paired)
			if suit.station!="beam" and suit.ready: gauge(c,suit,f)
			return
		var title: String = "Rigger" if suit.station=="rig" else "Mechanic"
		var subtitle := "Solo   ·   Both jobs" if not paired else "Partner aboard"
		var other: Dictionary = state.suits.get(str(3-c.link.seat),{})
		if paired and not other.is_empty():
			subtitle = "Partner   ·   "+("Rigging" if other.station=="rig" else "Bolting")
		c.plate(Rect2(16,93,291,106 if paired else 73))
		c.label(30,118,title+"   /   "+Cargo.NAMES[f.kind],15,UI.SKY,true)
		c.label(30,143,subtitle,13,UI.PAPER)
		c.label(186,143,"%d / 2 bolts" % f.bolts,13,UI.SEA,true,106,HORIZONTAL_ALIGNMENT_RIGHT)
		if paired: c.button("switch_job",Rect2(29,154,264,32),"Change job    B",UI.FIELD,not carrying and f.driver!=c.link.seat,13)
		if (carrying and suit.range<1.6) or (suit.station=="bolt" and f.bolts<2 and suit.ready):
			gauge(c,suit,f)
		if carrying:
			var y: float = c.size.y-134
			c.button("grab",Rect2(16,y,119,36),"Release   G",UI.FIELD,true,14)
			c.button("pulse_in",Rect2(143,y,119,36),"Pulse in   J",UI.FIELD,not suit.auto,14)
			c.button("pulse_out",Rect2(270,y,126,36),"Pulse out   K",UI.FIELD,not suit.auto,14)
			c.button("approach",Rect2(404,y,133,36),"Re-align",UI.FIELD,not suit.auto,14)
		elif f.item=="loose":
			c.button("recall",Rect2(16,c.size.y-134,160,36),"Reel back    T",UI.FIELD,true,14)
		elif f.driver==c.link.seat:
			c.button("guide:drive",Rect2(16,c.size.y-134,160,36),"Release on green",UI.SEA,true,14)


static func guide(c: UI) -> void:
	var x := roundf((c.size.x-766)*0.5)
	var y := roundf((c.size.y-382)*0.5)
	var f: Dictionary = c.s.ops.get("fit",{})
	if "beam" in f or "install" in f:
		Team.guide(c,f,x,y)
		return
	var kind: String = f.get("kind","")
	var unit: String = Yard.PART.get(kind,"Service unit")
	var heading := "Assembly under way" if kind!="" else "Before you step outside"
	c.panel(x,y,766,382,"Waystation    /    "+heading)
	c.label(x+20,y+79,"Inside",15,UI.SKY,true)
	c.label(x+102,y+79,"Use the arm to support the module. Wait for the boom to stop, then V to exit.",15)
	c.line(x+380,y+102,x+380,y+270)
	for col in range(2):
		var left := x+20+col*381
		var title := "Rigger    /    "+unit if col==0 else "Mechanic    /    Torque driver"
		c.label(left,y+119,title,16,UI.GOLD if col==0 else UI.SEA,true,348)
		var rig := ["F to approach the rack. G to grip or let go.",
			"F again stops you 52 cm from the socket.",
			"Roll with , or . to line up the key. Z assists.",
			"Tap J once to coast in. K pulses back out.",
			"F within 15 cm to latch. T recalls a lost unit.",
			"After both bolts, press F to test. Stay still."]
		var bolt := ["F to approach the upper bolt while your",
			"partner moves the unit. Hold F at the bolt.",
			"Release in green to seat it. If the clutch",
			"slips, let go and try a shorter pull.",
			"Move to the lower bolt with F. Wait for the",
			"latch before you tighten this one."]
		for row in range(6):
			c.label(left,y+145+row*23,rig[row] if col==0 else bolt[row],15,UI.PAPER,false,345)
	c.line(x+18,y+277,x+748,y+277)
	c.label(x+20,y+301,"RCS",15,UI.SKY,true)
	c.label(x+102,y+301,"WASD and Q/E thrust. Arrows turn. Shift trims. Release to coast or X to brake.",15)
	c.label(x+20,y+329,"Crew",15,UI.SKY,true)
	c.label(x+102,y+329,"B changes jobs with hands free. R shows the joint. Solo suits switch tools for you.",15)
	c.label(x+20,y+357,"Finish",15,UI.SKY,true)
	c.label(x+102,y+357,"After the test, fit the module together. H explains the next tools.",15)
