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
	for i in range(ceili(seconds*10)):
		var reason := host.command(seat,{"op":"use_tool","tool":tool,"index":index})
		if reason!="":
			print("Tool error ",tool," ",index," ",reason," at ",Walk.position(w))
			return false
		host.advance(0.1)
		if w.tool=="": break
	host.command(seat,{"op":"release_tool"})
	return w.result in ["Core sealed","Station online","Pad level","Anchor set","Case lifted","Section seated","Pack fitted"]+Tools.SEALED.values() and w.fade>0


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


static func steps(e: Dictionary) -> Array:
	var jobs := [["driver",0],["driver",1]]
	if e.project!="annex": jobs.push_front(["level",0])
	for i in [1,0]:
		jobs.append(["take",i])
		for step in Tools.STOPS: jobs.append(["mount",i])
		jobs.append([Tools.FINISH[e.project],i])
	return jobs


static func assemble(host: Session, seat: int=1, return_to_seat: bool=true) -> bool:
	var e: Dictionary = host.flight.s.expedition
	if e.phase!="build": return false
	if str(seat) not in e.walkers and host.command(seat,{"op":"step_out"})!="": return false
	for job: Array in steps(e):
		var target := Tools.point(e,job[0],job[1],true)
		if not go(host,seat,target) or not work(host,seat,job[0],job[1]): return false
	if e.build.stage!="ready": return false
	if return_to_seat and not board(host,seat): return false
	var reason := host.command(seat,{"op":"test_kit"})
	if reason!="": print("Test start refused ",reason)
	return reason==""
