# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Local instruments for the delivery crews. All readings come from the
## shared dock frame, so two different camera angles give the same callouts.
const UI := preload("res://game/ui/surface.gd")
const Yard := preload("res://game/model/yard.gd")
const Beam := Yard.Beam
const Motion := Beam.Motion
const Install := Yard.Install
const Walk := Yard.Walk


static func stage(b: Dictionary) -> String:
	return {"rack":"On rack","flight":"Pivot" if b.pin>=0 else "In flight","reel":"Recall",
		"lock":"Closing","bolts":"Bolting","fixed":"Secure"}[b.phase]


static func cue(title: String, detail: String, action: String="", caption: String="") -> Dictionary:
	return {"title":title,"detail":detail,"action":action,"caption":caption}


static func advise(f: Dictionary, suit: Dictionary, paired: bool, time: float) -> Dictionary:
	var i: int = suit.pad
	var side: String = Beam.SIDE[i]
	if suit.station=="beam": return flying(f.beam,suit,paired)
	var installing: bool = "install" in f
	var end: Dictionary = f.install.ends[i] if installing else f.beam.ends[i]
	var done: bool = end.step>=Install.count(f) if installing else end.done
	if done: return cue(side+" side secure","Your partner is finishing the other side. V boards the ship.","board","Board   V")
	var title: String = side+"   ·   "+(Install.PARTS[f.kind][end.step] if installing else "End bolt")
	if suit.auto: return cue(title,"Flying to the socket. X brakes. Thrust to take over.")
	if installing and Install.frame(f,time)<1.0: return cue("Raising the frame","F takes you to the first feed screw as the frame rises.","approach","Approach   F")
	if installing and not Install.ready(f,i):
		return cue(title,"Finish both halves below to support the next ring.","approach" if suit.range>0.20 else "","Approach   F")
	if not suit.ready: return cue(title,"Fly to the marked fastener with your driver.","approach","Approach   F")
	var target: float = Install.torque(f,i) if installing else Beam.TORQUE[i]
	title += "   ·   %d N·m" % target
	if end.driver:
		if installing and time-end.started<Install.remaining(f,i):
			return cue(title,"Keep holding through the feed. Torque builds at the stop.")
		return cue(title,"Release when the needle reaches green.")
	var text := "Hold F to seat the bolt. Release on green."
	if installing: text = "Hold F to feed this section. Release on green."
	if end.result=="early": text = "Released early. Hold to resume, then release on green."
	if end.result=="slip": text = "Clutch slipped. Let go, then try a shorter pull."
	if end.result=="interrupted": text = "Driver clear. Hold steady and try again."
	return cue(title,text,"drive","Hold F")


static func flying(b: Dictionary, suit: Dictionary, paired: bool) -> Dictionary:
	var i: int = suit.pad
	var own: Dictionary = b.ends[suit.end_id]
	var other: Dictionary = b.ends[1-suit.end_id]
	var side: String = Beam.SIDE[i]
	if b.phase=="reel": return cue("Recall","The retrieval line is drawing the beam back to the rack.")
	if b.phase=="lock": return cue("Both catches engaged","The shoes are pulling the beam in. Get your driver ready.")
	if suit.auto: return cue("Approaching the "+side.to_lower()+" grip","X brakes. Thrust to take over.")
	if not suit.coupled:
		if suit.ready: return cue(side+" grip   ·   84 kg","Grab your end. Match thrust to move, oppose it to turn.","grab","Grab   G")
		if b.phase=="flight" and not other.held and b.pin==-1:
			return cue("Free beam","F to intercept your grip. T recalls the whole beam.","approach","Approach   F")
		var duty := "Your partner takes the other end." if paired else "The powered sling mirrors your thrust."
		return cue("Crossbeam   ·   "+side+" grip","Fly to your handles. "+duty,"approach","Approach   F")
	if b.phase=="rack": return cue("Holding the "+side.to_lower()+" end","The rack opens when your partner takes the other end.")
	if b.pin==i: return cue(side+" catch engaged","Stay braked. Your partner can swing the free end into place.")
	if suit.ready: return cue(side+" shoe in reach","Catch this end before it drifts away.","seat","Catch   F")
	if paired and not other.held: return cue("Single grip","Call your partner back. One pack turns the beam.","brake","Brake   X")
	if not own.level and (suit.angle>0.08 or suit.range>1.0):
		return cue("Level the beam   ·   %.0f°" % rad_to_deg(suit.angle),"Z arms roll control. Match jets to move together.","index_unit","Level   Z")
	if own.level and paired and not other.level:
		return cue("Level assist armed","Your partner also presses Z to cancel the tilt.")
	var delta := Motion.target(i)-Motion.point(b.body,i)
	var v := Motion.velocity(b.body,i)
	var speed := v.length()
	# Watch the axis the crew is moving along, even after the remaining
	# depth error has become larger than the vertical error. Allow time
	# to call the burn off and for the second seat to brake.
	var stopping := Motion.runout(speed)+0.22*speed
	var axis := delta.abs().max_axis_index()
	var drift := v.abs().max_axis_index()
	var along := signf(v[drift])*delta[drift]
	if speed>0.14 and (delta.length()<stopping+0.06 or delta.dot(v)<0 or along<stopping*absf(v[drift])/speed+0.045):
		return cue("Brake together   ·   %.2f m/s" % speed,"X arrests drift. Keep each end below 0.22 m/s.","brake","Brake   X")
	if delta.length()<Beam.CAPTURE:
		if suit.angle>Beam.TILT: return cue("Align both shoes","Both press Z to cancel the tilt.","index_unit" if not own.level else "","Level   Z")
		return cue("Settle the beam","Brake until the catch turns green.","brake","Brake   X")
	var key: String = (["D right","Space up","S out"] if delta[axis]>0 else ["A left","Shift down","W in"])[axis]
	if b.pin>=0: return cue("Pivot   ·   "+key,"Use short pulses with Alt / Option to swing into the last shoe.")
	if delta.length()<1.2: return cue("Trim   ·   "+key,"Alt / Option for fine jets. X to brake, F to catch within 18 cm.")
	return cue("Match thrust   ·   "+key,"Call the burn together. Release to coast. X brakes.")


static func progress(f: Dictionary, i: int, time: float, paired: bool) -> String:
	if "install" in f:
		var step: int = f.install.ends[i].step
		if step==Install.count(f): return "Secure"
		var pct := roundi(100*(Install.progress(f,i,time)*Install.count(f)-step))
		return "%s   %d%%" % [Install.PARTS[f.kind][step],pct]
	var b: Dictionary = f.beam
	var end: Dictionary = b.ends[i]
	if end.done: return "Secure"
	if b.phase=="bolts": return "Driving" if end.driver else "%d N·m" % Beam.TORQUE[i]
	if b.phase=="lock" or b.pin==i: return "Caught"
	if i==1 and not paired: return "Powered sling"
	if not end.held: return "Open"
	if b.phase=="rack": return "Gripped"
	return ("Level   " if end.level else "")+("Brake" if end.brake else "%.2f m/s" % Motion.velocity(b.body,i).length())


static func overlay(c: UI, suit: Dictionary, f: Dictionary, paired: bool) -> void:
	var lift: bool = suit.station=="beam"
	var flying_now: bool = lift and suit.coupled and f.beam.phase=="flight"
	c.plate(Rect2(16,93,260,131 if flying_now else 97))
	c.label(30,119,"CROSSBEAM    /    "+stage(f.beam) if lift else "ASSEMBLY    /    "+Yard.Cargo.NAMES[f.kind],14,UI.SKY,true,238)
	for i in 2:
		var line := 146+i*25
		var own: bool = i==suit.pad
		c.label(30,line,Beam.SIDE[i]+("  ·  You" if own else ""),14,UI.GOLD if i==0 else UI.SEA,true)
		c.label(112,line,progress(f,i,c.s.time,paired),14,UI.PAPER,own,149,HORIZONTAL_ALIGNMENT_RIGHT)
	if not lift: return
	var y: float = c.size.y-134
	if flying_now:
		# Each offset is measured at this player's shoe. A banked beam can
		# show up at one end and down at the other despite zero centre error.
		var gap := Motion.target(suit.pad)-Motion.point(f.beam.body,suit.pad)
		c.line(29,183,262,183)
		for j in 3:
			var key: String = (["D","Space","S"] if gap[j]>0 else ["A","Shift","W"])[j]
			c.label(27+[0,70,170][j],208,"%s  %.0f cm" % [key,absf(gap[j])*100],12,UI.SEA if absf(gap[j])<0.1 else UI.PAPER,true)
		c.button("index_unit",Rect2(143,y,139,36),"Level   Z",UI.SEA if f.beam.ends[suit.end_id].level else UI.FIELD,true,14)
		c.button("yard_lens",Rect2(290,y,139,36),"Both ends   R" if c.scene.view_mode!="joint" else "Suit   R",UI.FIELD,true,14)
	if suit.coupled and f.beam.phase!="lock":
		c.button("grab",Rect2(16,y,119,36),"Release   G",UI.FIELD,true,14)
	elif f.beam.phase=="flight" and f.beam.pin<0 and not f.beam.ends[0].held and not f.beam.ends[1].held:
		c.button("recall",Rect2(16,y,146,36),"Recall   T",UI.FIELD,true,14)


static func guide(c: UI, f: Dictionary, x: float, y: float) -> void:
	var lift: bool = "beam" in f
	var title := "Two-ended lift" if lift else "Fit the sections"
	c.panel(x,y,766,382,"Waystation    /    "+title)
	c.label(x+20,y+79,"Crew",15,UI.SKY,true)
	c.label(x+102,y+79,"Host works left, guest works right. R frames both ends. V returns to the ship.",15)
	var left := ["Press F to fly to your pair of grips.",
		"G takes the end. Take both to free it.",
		"Both press Z to help level the beam.",
		"Space lifts, Shift lowers. A/D strafe.",
		"W moves toward the station, S away.",
		"Both packs use the same station axes."]
	var right := ["Matched thrust moves the beam.",
		"Opposed thrust turns it. Call X to brake.",
		"Alt / Option trims jets. Catch with F",
		"within 18 cm and under 0.22 m/s.",
		"First catch becomes a pivot. Swing in",
		"the free end. Press F there too."]
	if not lift:
		left = ["Press F to fly to your marked socket.",
			"Hold F to run the feed screw. A pawl",
			"keeps your progress if you stop.",
			"Each bank uses its own driver.",
			"For a habitat, secure both halves",
			"before adding a ring above them."]
		right = ["Keep holding when the section seats.",
			"The needle rises as the fastener loads.",
			"Release in the green band. Each kind",
			"of fitting needs a different torque.",
			"Too much torque trips the clutch.",
			"Release and try a shorter pull."]
	c.line(x+380,y+102,x+380,y+270)
	for col in 2:
		var at := x+20+col*381
		var headings := ["Grip and fly","Brake and catch"] if lift else ["Feed the parts","Torque each fitting"]
		c.label(at,y+119,headings[col],16,UI.GOLD if col==0 else UI.SEA,true,348)
		for row in 6: c.label(at,y+145+row*23,left[row] if col==0 else right[row],15,UI.PAPER,false,345)
	c.line(x+18,y+277,x+748,y+277)
	var notes := ["G releases your grip. Both let go for T to recall an unlatched beam.",
		"The powered sling mirrors your jets. Catch both ends, then fit both bolts.",
		"F to each bolt. Hold F, release on green. Board with V and deploy from inside."]
	if not lift:
		notes = ["Thrust or brake with X to take over a guided approach.",
			"Your suit marks the next available socket on alternating banks.",
			"Board with V after both sides are secure. Deploy from inside."]
	for j in 3:
		c.label(x+20,y+301+j*28,["Control","Solo","Finish"][j],15,UI.SKY,true)
		c.label(x+102,y+301+j*28,notes[j],15)
