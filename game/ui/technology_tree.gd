# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Browsing, selection and confirmation are local to each seat. Only the
## host can commit a purchase. A guest can send one revocable suggestion.
const UI := preload("res://game/ui/surface.gd")
const Art := UI.Art
const Technology := preload("res://game/model/technology.gd")
const Assembly := Technology.Assembly
const INK := Color("0a192b")
const LINE := Color("385976")
const MIST := Color("bdd1e4")
const CARD := Vector2(184,80)
var selected := "ibis"
var confirm := ""
var expires := 0.0


func select(id: String) -> void:
	confirm = ""
	if id in Technology.NODES: selected = id


func key(c: UI, code: Key) -> void:
	c.focus_id = ""
	if code==KEY_ENTER:
		for prefix in ["bench:research:","bench:prerequisite:"]:
			for action: String in c.regions:
				if action.begins_with(prefix):
					c.activate(action)
					return
		return
	var rows := Technology.BRANCHES.values()
	for i in range(rows.size()):
		var j: int = rows[i].find(selected)
		if j<0: continue
		var row := clampi(i+int(code==KEY_DOWN)-int(code==KEY_UP),0,rows.size()-1)
		var column := clampi(j+int(code==KEY_RIGHT)-int(code==KEY_LEFT),0,rows[row].size()-1)
		select(rows[row][column])
		return


func press(c: UI, key: String, id: String) -> void:
	var state := c.link.state
	c.focus_id = ""
	if key in ["node","prerequisite","proposal"]:
		select(id)
		return
	if key in ["withdraw","cancel"]:
		c.link.send({"op":"propose","node":"","revision":state.research.size()})
		return
	if id!=selected or Technology.issue(id,state.records,state.research)!="": return
	if c.link.seat==1 and (confirm!=id or c.clock>expires):
		confirm = id
		expires = c.clock+5.0
		return
	confirm = ""
	c.link.send({"op":"research" if c.link.seat==1 else "propose","node":id,"revision":state.research.size()})


func draw(c: UI) -> void:
	var state := c.link.state
	if c.clock>expires: confirm = ""
	var points := Technology.balance(state.records,state.research)
	Art.stars(c,Rect2(0,0,1280,742),276,947)
	Art.logo(c,Vector2(50,46),1.0)
	c.label(87,56,"Technology tree",30,UI.PAPER,true)
	c.box(Rect2(382,24,202,43),Color("173533"),10,Color("23615a"))
	c.centered(Rect2(382,24,202,43),"%d RP available" % points,18,UI.SEA)
	c.button("program",Rect2(683,24,184,43),"Mission map    P",UI.FIELD,true)
	c.button("bench:range",Rect2(876,24,183,43),"Test range    R",UI.FIELD,true)
	c.button("bench:close",Rect2(1068,24,184,43),"Back    Esc",UI.FIELD,true)
	c.line(29,85,1250,85)
	var row := 0
	for branch: String in Technology.BRANCHES:
		var y := 128.0+row*128.0
		c.label(34,y-12,branch.to_upper(),13,UI.SKY,true)
		var column := 0
		for id: String in Technology.BRANCHES[branch]:
			var tile := Rect2(Vector2(33+212*column,y),CARD)
			if column>0:
				var ready := Technology.available(Technology.NODES[id].needs[0],state.records,state.research)
				var tint := UI.SEA if ready else LINE
				var x := tile.position.x
				c.line(x-28,y+40,x-5,y+40,tint,2)
				c.line(x-12,y+34,x-5,y+40,tint,2)
				c.line(x-12,y+46,x-5,y+40,tint,2)
			card(c,state,id,tile)
			column += 1
		row += 1
	c.box(Rect2(33,620,820,108),UI.PANEL,13,UI.EDGE)
	c.label(55,650,"RESEARCH POINTS",13,UI.SKY,true)
	c.label(238,650,"1 start      + %d from missions      + %d from challenges      − %d spent" % [
		state.records.size()*Technology.PER_MILESTONE,Technology.bonuses(state.records),
		Technology.spent(state.records,state.research)],15,UI.PAPER,true)
	c.label(55,682,"Earn 2 RP per new milestone and 1 RP per optional challenge. Replays can earn missed bonuses.",15,MIST)
	c.label(55,709,"When a part becomes standard equipment, any points you spent on it return to the crew.",15,MIST)
	details(c,state)
	var hint := "Use arrows to browse and Enter to choose. Free flight lets you test every part before you spend."
	if state.program_error!="": hint = state.program_error
	c.footer(hint)


func card(c: UI, state: Dictionary, id: String, tile: Rect2) -> void:
	var node: Dictionary = Technology.NODES[id]
	var known := Technology.available(id,state.records,state.research)
	var ready := Technology.issue(id,state.records,state.research)==""
	var hover := c.hot("bench:node:"+id,tile,node.perk+". Select to see specifications and research requirements.")
	var picked := id==selected
	var edge := UI.SEA if known else (LINE if ready else UI.EDGE)
	var fill := Color("102f33") if known else (UI.PANEL if ready else INK)
	if picked: fill = Color("293344")
	if hover: fill = fill.lightened(0.06)
	if picked: c.box(tile.grow(2),UI.GOLD,12)
	c.box(tile,fill,10,UI.GOLD if picked else (UI.PAPER if hover else edge))
	var x := tile.position.x
	var y := tile.position.y
	icon(c,id,Vector2(x+26,y+40),0.95)
	var tone := UI.SEA if known else (UI.PAPER if ready else UI.MUTED)
	c.label(x+51,y+32,node.name,15,UI.GOLD if picked else tone,true)
	var status := "%d RP" % node.cost
	if known: status = "Standard" if Technology.standard(id,state.records) else "Researched"
	elif not node.needs.is_empty() and not Technology.available(node.needs[0],state.records,state.research):
		status += "   ·   Locked"
	elif not ready: status += "   ·   Save up"
	elif id==state.proposal: status += "   ·   Proposed"
	else: status += "   ·   Ready"
	c.label(x+51,y+58,status,13,UI.SEA if known else (UI.SKY if ready else UI.MUTED))
	if known:
		c.line(x+152,y+51,x+158,y+58,UI.SEA,2.4)
		c.line(x+158,y+58,x+170,y+44,UI.SEA,2.4)


func icon(c: UI, id: String, center: Vector2, factor: float) -> void:
	var kind: String = Technology.NODES[id].icon
	c.draw_set_transform(center,0.0,Vector2.ONE*factor)
	match kind:
		"engine":
			if id=="osprey":
				for i in range(4): Art.part(c,"engine",Rect2(-20+i*10,-10,10,21))
				c.draw_rect(Rect2(-19,-11,38,3),Art.SILVER)
			else:
				var w := 35 if id in ["heron","petrel"] else 24
				Art.part(c,"engine",Rect2(-w*0.5,-16,w,32))
				c.draw_rect(Rect2(-w*0.28,-17,w*0.56,3),UI.GOLD if id=="heron" else UI.SEA)
		"tank":
			var w := 18 if id=="stretch" else (24 if id=="wide" else 32)
			Art.part(c,"tank",Rect2(-w*0.5,-18,w,36),UI.SKY)
			if id=="composite":
				for h in [-8.0,0.0,8.0]: c.line(-16,h,16,h,LINE,4)
		"decoupler": Art.part(c,"decoupler",Rect2(-18,-6,36,12),UI.GOLD)
		_:
			Art.equipment(c,kind,Vector2.ZERO)
			if id=="crossfeed": c.line(-7,1,7,1,UI.SEA,4.0)
			elif id=="swath":
				for r in [16.0,20.0]: c.draw_arc(Vector2(0,-6),r,0.47,PI-0.47,18,UI.SEA,1.3,true)
			elif id=="pipit":
				for y in [-3.0,2.0]: c.line(-11,y,11,y,Art.INK,1.3)
	c.draw_set_transform(Vector2.ZERO)


func specs(id: String) -> String:
	if Assembly.fits_motor("engine",id):
		var motor: Dictionary = Assembly.MOTORS[id]
		return "%.0f kN    ·    %.0f kg    ·    %.0f m/s exhaust" % [motor.thrust/1000,motor.mass,motor.exhaust]
	if "size" in Technology.NODES[id]:
		var limit: Vector2 = Technology.NODES[id].size
		return "%.1f m long    ·    %.1f m diameter" % [limit.x,limit.y]
	match id:
		"pipit": return "29 kN    ·    7.2 s burn per metre"
		"radial": return "Two engines    ·    Adjustable fuel"
		"decoupler": return "65 kg    ·    One more engine stage"
		"sensors": return "12 kg gravimeter    ·    9 kg light sensor"
		"power": return "46 kg solar wings    ·    14 kg antenna"
		"mapper": return "18 kg    ·    Shared terrain survey"
		"crossfeed": return "+60 kg    ·    Feeds all three engines"
		"composite": return "Lighter shell    ·    90% fuel capacity"
		"swath": return "+24 kg    ·    50% wider ground track"
	return ""


func details(c: UI, state: Dictionary) -> void:
	var id := selected
	var node: Dictionary = Technology.NODES[id]
	var known := Technology.available(id,state.records,state.research)
	var reason := Technology.issue(id,state.records,state.research)
	var host := c.link.seat==1
	var x := 899.0
	c.box(Rect2(876,102,376,626),UI.PANEL,13,UI.EDGE)
	c.label(x,138,"CAPABILITY",13,UI.SKY,true)
	c.label(x,138,"Included" if known else "%d RP" % node.cost,15,UI.SEA if known else UI.GOLD,true,328,HORIZONTAL_ALIGNMENT_RIGHT)
	c.label(x,179,node.name,28,UI.PAPER,true)
	c.label(x,206,node.perk,16,MIST)
	c.box(Rect2(x,223,330,143),INK,8)
	var center := Vector2(x+165,293)
	for i in range(-7,8):
		c.line(center.x+i*21,229,center.x+i*21,360,Color("193450"))
	for i in range(-3,4):
		c.line(x+7,center.y+i*21,x+323,center.y+i*21,Color("193450"))
	c.draw_arc(center,58,0,TAU,92,LINE,1.5,true)
	icon(c,id,center,2.65)
	c.centered(Rect2(x,375,330,29),specs(id),15,UI.SEA)
	c.paragraph(x,431,328,node.detail,16,UI.PAPER,22)
	if state.proposal!="":
		var title: String = ("Crew suggests " if host else "Suggested ")+Technology.NODES[state.proposal].name
		c.button("bench:withdraw" if id==state.proposal else "bench:proposal:"+state.proposal,Rect2(x,537,330,34),
			title+("     ×" if id==state.proposal else "    ›"),UI.FIELD,true,14)
	c.line(x,589,x+330,589)
	var note := "No prerequisite."
	var need := "" if node.needs.is_empty() else str(node.needs[0])
	if need!="": note = "Requires "+Technology.NODES[need].name+"."
	if known:
		note = "Standard equipment." if Technology.standard(id,state.records) else "Researched by your crew."
	elif reason!="": note = reason
	elif confirm==id: note = "This spends the crew’s shared points."
	elif not host: note = "Only the host can spend points."
	c.label(x,620,note,15,UI.SEA if known else MIST,true)
	var action := "bench:research:"+id
	var title: String = ("Research " if host else "Suggest ")+node.name
	var enabled := reason==""
	if known:
		action = "bench:done"
		title = "Back    Esc"
		enabled = true
	elif need!="" and not Technology.available(need,state.records,state.research):
		action = "bench:prerequisite:"+need
		title = "View "+Technology.NODES[need].name+"    ›"
		enabled = true
	elif host and confirm==id: title = "Confirm   ·   Spend %d RP" % node.cost
	elif not host and state.proposal==id:
		action = "bench:cancel"
		title = "Withdraw suggestion"
	else: title += "   ·   %d RP" % node.cost
	c.button(action,Rect2(x,648,330,54),title,UI.FIELD if known else UI.GOLD,enabled,17)
