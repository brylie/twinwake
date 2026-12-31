# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A test astronaut with the same keys and reach as a player. The little
## route finder only reads telemetry. It never writes into the simulation.
const Session := preload("res://game/model/session.gd")
const Expedition := Session.Expedition
const Walk := Expedition.Walk
const Tools := Expedition.Tools
const Ground := Expedition.Ground
const Rover := Expedition.Rover
const Soil := Expedition.Soil
const CELL := 0.30


static func stride(dir: Vector2, fast: bool=false) -> Dictionary:
	return {"op":"stride","east":dir.x,"south":dir.y,"fast":fast}


static func go(host: Session, seat: int, goal: Vector2) -> bool:
	var e: Dictionary = host.flight.s.expedition
	var key := str(seat)
	if key not in e.walkers: return false
	var w: Dictionary = e.walkers[key]
	var origin := Walk.position(w)
	var end := Vector2i(((goal-origin)/CELL).round())
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO,Vector2i.ONE).expand(end).grow(15)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	var blocks := Expedition.obstacles(e)
	for x in range(grid.region.position.x,grid.region.end.x):
		for z in range(grid.region.position.y,grid.region.end.y):
			var cell := Vector2i(x,z)
			var margin := 0.22 if cell!=Vector2i.ZERO and cell!=end else 0.0
			if not Walk.clear(origin+Vector2(x,z)*CELL,e,key,blocks,margin):
				grid.set_point_solid(cell)
	var path := grid.get_id_path(Vector2i.ZERO,end,true)
	if path.is_empty(): return false
	var i := 0
	for tick in range(path.size()*10+44):
		var p := Walk.position(w)
		var d := p.distance_to(goal)
		if d<0.24 and w.grounded: break
		while i<path.size()-1 and p.distance_to(origin+Vector2(path[i])*CELL)<0.31: i += 1
		var point := origin+Vector2(path[i])*CELL if i<path.size()-1 else goal
		var v := (point-p).normalized()*minf(0.82 if d>1.45 else 0.43,d*1.7)
		if host.command(seat,stride(v))!="": return false
		host.advance(0.055)
	host.command(seat,stride(Vector2.ZERO))
	host.advance(0.28)
	if Walk.position(w).distance_to(goal)>0.48:
		print("Hike stopped at ",Walk.position(w)," heading to ",goal)
		return false
	return true


static func work(host: Session, seat: int, tool: String, index: int, seconds: float=-1.0) -> bool:
	var e: Dictionary = host.flight.s.expedition
	var w: Dictionary = e.walkers[str(seat)]
	if seconds<0:
		seconds = Tools.SECONDS[tool]+0.08
		if tool=="driver": seconds = 1.48
		if tool in Tools.TARGET: seconds = Tools.mark(tool,index)
		if tool=="sinter": seconds *= 93.0/Ground.site(e.site,e).sun
	for i in range(ceili(seconds*10)):
		var reason := host.command(seat,{"op":"use_tool","tool":tool,"index":index})
		if reason!="":
			print("Tool error ",tool," ",index," ",reason," at ",Walk.position(w))
			return false
		host.advance(0.1)
		if w.tool=="": break
	host.command(seat,{"op":"release_tool"})
	return w.result in ["Core sealed","Station online","Pad level","Anchor set","Case lifted","Section seated","Pack fitted",
		"Six blocks fired","Blocks lifted","Footings set"]+Tools.SEALED.values() and w.fade>0


static func board(host: Session, seat: int) -> bool:
	var e: Dictionary = host.flight.s.expedition
	var r: Dictionary = e.rover
	var side := Ground.forward(r.yaw).orthogonal()
	var side_sign := signf((Walk.position(e.walkers[str(seat)])-Rover.position(r)).dot(side))
	if side_sign==0.0: side_sign = 1.0
	for dir: float in [side_sign,-side_sign]:
		var there := Rover.position(r)+side*dir*2.15
		if not Walk.clear(there,e,str(seat),Expedition.obstacles(e)): continue
		if go(host,seat,there) and host.command(seat,{"op":"step_in"})=="": return true
	return false


static func stock(host: Session, seat: int, side: int) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if not go(host,seat,Tools.point(e,"take",side,true)) or not work(host,seat,"take",side): return false
	return go(host,seat,Tools.point(e,"mount",side,true))


static func gather(host: Session) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if Soil.need(e)<=0: return true
	var seat := host.pilot
	if str(seat) in e.walkers: seat = 3-seat
	if str(seat) in e.walkers or seat not in host.crew: return false
	var engineer := 3-seat if e.walkers.is_empty() and host.crew.size()==2 else seat
	var r: Dictionary = e.rover
	var start := Rover.position(r)
	if host.command(engineer,{"op":"lower_drum"})!="": return false
	var stop := {"op":"drive_rover","turn":0,"gas":0,"brake":true}
	for tick in 230:
		if not r.scoop: break
		if host.command(seat,{"op":"drive_rover","turn":0,"gas":-1,"brake":false})!="": return false
		host.advance(0.1)
	host.command(seat,stop)
	host.advance(1.3)
	if r.scoop or r.hopper<Soil.need(e):
		printerr("Mine at ",start," stopped at ",Rover.position(r)," ",r.blocked," hopper ",r.hopper)
		return false
	for tick in 200:
		var distance := (start-Rover.position(r)).dot(Ground.forward(r.yaw))
		if distance<0.24: break
		var brake: bool = Rover.braking_distance(r)>=distance-0.09 or r.speed>3.1
		host.command(seat,{"op":"drive_rover","turn":0,"gas":1,"brake":brake})
		host.advance(0.1)
	host.command(seat,stop)
	host.advance(1.3)
	var reason := host.command(engineer,{"op":"tip_hopper"})
	if reason!="": printerr("Transfer failed at ",Rover.position(r)," ",reason)
	host.advance(Soil.TIP+0.25)
	return reason=="" and Soil.need(e)<=0 and r.hopper==0


static func pave(host: Session, seat: int, side: int) -> bool:
	var e: Dictionary = host.flight.s.expedition
	for tool: String in ["sinter","lift","lay"]:
		if not go(host,seat,Tools.point(e,tool,side,true)) or not work(host,seat,tool,side): return false
	return true


static func steps(e: Dictionary) -> Array:
	var jobs := []
	if e.project!="annex":
		jobs.append(["level",0])
		for i in [1,0]:
			for tool in ["sinter","lift","lay"]: jobs.append([tool,i])
	jobs.append_array([["driver",0],["driver",1]])
	for i in [1,0]:
		jobs.append(["take",i])
		for step in Tools.STOPS: jobs.append(["mount",i])
		jobs.append([Tools.FINISH[e.project],i])
	return jobs


static func assemble(host: Session, seat: int=1, return_to_seat: bool=true) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if e.phase!="build": return false
	if not gather(host): return false
	if str(seat) not in e.walkers and host.command(seat,{"op":"step_out"})!="": return false
	for job: Array in steps(e):
		var target := Tools.point(e,job[0],job[1],true)
		if not go(host,seat,target) or not work(host,seat,job[0],job[1]): return false
	if e.build.stage!="ready": return false
	if Tools.needs_core(e):
		if host.command(seat,{"op":"test_kit"})=="": return false
		if not go(host,seat,Walk.rock(e.site,e)+Vector2.RIGHT*1.52) or not work(host,seat,"core",e.site): return false
	if return_to_seat and not board(host,seat): return false
	var reason := host.command(seat,{"op":"test_kit"})
	if reason!="": print("Test start refused ",reason)
	return reason==""
