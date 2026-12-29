# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A shared instrument during Close the orbit, a local experiment on other
## Ardin coasts. Only the flight model can turn the result into an order.
const UI := preload("res://game/ui/surface.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Program := preload("res://game/model/program.gd")
const Planner := preload("res://game/model/planner.gd")


static func press(c, op: String) -> void:
	if not c.mapping or not c.chart.trial_allowed: return
	if op=="toggle":
		c.chart.local_trial = not c.chart.local_trial
		c.chart.local_change = 0
		c.chart.queue_redraw()
		return
	var step := int(op)
	var change := clampi(c.chart.change()+step,-Program.TRIAL_LIMIT,Program.TRIAL_LIMIT) if step else 0
	if c.s.training.id=="orbit":
		if c.owns_systems():
			c.link.send({"op":"trial","value":change})
	else:
		c.chart.local_change = change
		c.chart.queue_redraw()


static func km(height: float) -> String:
	return "%.2f" % (height*0.001)


static func draw_panel(c) -> void:
	if not c.chart.previewing():
		c.button("trial:toggle",Rect2(16,91,157,34),"Try a burn",UI.FIELD,true,14,"Experiment locally. The real ship keeps coasting.")
		return
	var shared: bool = c.s.training.id=="orbit"
	var control: bool = not shared or c.owns_systems()
	var dv: int = c.chart.change()
	var a := Orbit.metrics(Planner.trial(c.s,dv))
	var ready := Planner.in_corridor(a.pe)
	var x := 32.0
	var y := 130.0
	c.plate(Rect2(16,y,312,313),c.INK)
	c.label(x,y+29,"Entry chart" if shared else "Try a burn",18,UI.PAPER,true)
	if shared:
		var role := "Engineer" if control else "Pilot review"
		if c.link.state.crew.size()==1: role = "Solo"
		c.label(x+148,y+28,role,14,UI.SKY,true,132,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		c.button("trial:toggle",Rect2(x+208,y+9,72,29),"Close",UI.FIELD,true,13)
	c.line(x,y+42,x+280,y+42)
	c.label(x,y+68,"Retrograde" if dv<0 else ("Prograde" if dv>0 else "Coasting"),16,UI.GOLD,true)
	c.label(x+140,y+68,"%+d m/s" % dv if dv!=0 else "0 m/s",17,UI.GOLD,true,140,HORIZONTAL_ALIGNMENT_RIGHT)
	var steps := [-5,-1,0,1,5]
	for i in range(5):
		var step: int = steps[i]
		var title := "Reset" if not step else "%+d" % step
		var active: bool = control and absi(dv+step)<=Program.TRIAL_LIMIT
		c.button("trial:"+str(step),Rect2(x+57*i,y+81,52,36),title,UI.FIELD,active,14)
	c.label(x,y+143,"Height in km",13,UI.MUTED)
	c.label(x+116,y+143,"Now",13,UI.SEA,true,74,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x+206,y+143,"Trial",13,UI.GOLD,true,74,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(2):
		var y1 := y+167+i*23
		c.label(x,y1,"High point" if i==0 else "Low point",14,UI.PAPER)
		c.label(x+107,y1,km(c.a.ap if i==0 else c.a.pe),15,UI.SEA,true,83,HORIZONTAL_ALIGNMENT_RIGHT)
		var trial := ("Escape" if not a.bound else km(a.ap)) if i==0 else km(a.pe)
		c.label(x+197,y1,trial,15,UI.GOLD,true,83,HORIZONTAL_ALIGNMENT_RIGHT)
	c.line(x,y+203,x+280,y+203)
	var title := "Entry band   −3.5 to −0.5 km"
	var note := "Subtract speed to bring the low point below the sea. Air slows you first."
	if dv>0: note = "Adding speed raises the far side. Try a negative change to come home."
	elif ready:
		title = "Inside the entry band"
		note = "The projected path crosses the sea. Real drag starts at 6.5 km."
	elif a.pe<Planner.TRIAL_LOW:
		note = "Too steep for this lesson. Add a little speed back to lift the low point."
	elif a.pe<Orbit.AIR:
		note = "This path touches air. Slow a little more for the training entry."
	c.label(x,y+228,title,14,UI.SEA if ready else UI.SKY,true)
	c.paragraph(x,y+251,280,note,14,UI.PAPER,18)
	c.label(x,y+296,"Shared trial   ·   No fuel used" if shared and c.link.state.crew.size()==2 else "Preview only   ·   No fuel used",13,UI.MUTED)
