# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A vertical hop doubles back on itself in a spatial map. Plot metres over
## seconds from clamp release, using measured heights and a separate coast
## estimate. No inputs or simulated propellant go back to either seat.
const TestRange := preload("res://game/model/test_range.gd")
const Vehicle := TestRange.Vehicle
const Orbit := Vehicle.Orbit
const Recovery := Vehicle.Recovery
const ACTUAL := Color("58ead4")
const FUTURE := Color("ffbf54")
const PAPER := Color("f6f7fc")
const SKY := Color("8fcaff")
const MUTED := Color("a6bdd5")
const GRID := Color("263d58")
var history := PackedVector2Array()
var forecast := PackedVector2Array()
var stages: Array
var current := Vector2.ZERO
var highest := Vector2.ZERO
var last_change := []
var forecast_at := -INF
var prediction := ""
var peak := Vector2.ZERO
var extent := Vector2.ZERO
var graph := Rect2()
var zero := Vector2.ZERO
var scale_px := Vector2.ONE


static func available(s: Dictionary) -> bool:
	return s.body==Orbit.HOME and s.plan.is_empty() and s.lander.is_empty() and s.training.id in Vehicle.Program.SUBORBITAL+["","orbit"] and s.time<TestRange.PROFILE_SECONDS and not Orbit.stable(s)


func observe(state: Dictionary) -> void:
	var s: Dictionary = state.vessel
	if not available(s): return
	stages = state.stages
	var elapsed: float = maxf(0,s.time-s.release_at) if s.release_at>=0 else 0.0
	if elapsed+0.001<current.x:
		history.clear()
		highest = Vector2.ZERO
		forecast_at = -INF
		extent = Vector2.ZERO
	current = Vector2(elapsed,maxf(0,Orbit.distance(s)-Orbit.R))
	# Import the same half-second readings as the hangar comparison, even
	# if this seat joined late. Keep observing while the map is closed.
	var readings: Array = state.get("profile",[])
	var start := 0 if history.is_empty() else 1+floori(history[-1].x*2.0)
	for i in range(start,readings.size()):
		history.append(Vector2(0.5*i,readings[i]))
		if readings[i]>highest.y: highest = history[-1]
	if history.is_empty() or current.x-history[-1].x>=0.5:
		history.append(current)
	if current.y>highest.y: highest = current


func predict(vessel: Dictionary) -> void:
	var key := [vessel.mode,vessel.stage,vessel.recovery.phase,vessel.recovery.auto,vessel.throttle>0,vessel.impacted]
	if key==last_change and vessel.time-forecast_at<0.24: return
	last_change = key
	forecast_at = vessel.time
	forecast.clear()
	peak = current
	prediction = ""
	if stages.is_empty() or vessel.mode in ["pad","spool"] or vessel.impacted or vessel.recovery.phase=="splash": return
	var s := vessel.duplicate()
	var solid: bool = Vehicle.Assembly.solid(stages[s.stage]) and s.throttle>0
	prediction = "After solid burnout" if solid else ("If cut now" if s.throttle>0 else "No further inputs")
	if not solid: s.throttle = 0.0
	s.fuel = vessel.fuel.duplicate()
	s.recovery = vessel.recovery.duplicate()
	forecast.append(current)
	# Limit work on exotic escape trajectories. A curve only reaches the
	# waterline if the simulated vehicle does. Respect automatic chutes.
	for i in range(800):
		var dt := 0.5
		if s.throttle>0:
			dt = minf(dt,s.fuel[s.stage]/Vehicle.flow(s,stages))
		if s.recovery.phase=="inbound" and s.body==Orbit.HOME and s.throttle==0:
			# Flight.encounter releases the pod at the air boundary even
			# with manual parachutes. Spend only the rest of the step in air.
			var entry := Orbit.crossing(s,"air",dt)
			var coast := minf(entry,dt)
			s.merge(Orbit.after(s,coast),true)
			if entry<=dt: Recovery.release_pod(s)
			dt -= coast
		if dt>0: s = flight_step(s,dt)
		if s.fuel[s.stage]<0.00001: s.throttle = 0.0
		var point := Vector2(s.time-s.release_at,Orbit.distance(s)-Orbit.R)
		if point.y<=0:
			var prev := forecast[-1]
			var hit := lerpf(prev.x,point.x,prev.y/maxf(0.00001,prev.y-point.y))
			forecast.append(Vector2(hit,0))
			break
		forecast.append(point)
		if point.y>peak.y: peak = point
		if point.y>60000: break


func flight_step(s: Dictionary, dt: float) -> Dictionary:
	if not Recovery.capsule(s): return Vehicle.integrate(s,stages,dt)
	if Recovery.auto_deploy(s): Recovery.deploy(s)
	Recovery.heat(s,dt)
	var next := Vehicle.integrate(s,stages,dt)
	if not Recovery.auto_deploy(next): return next
	# Opening the mains half a second late can move splashdown by several
	# seconds. Resolve just the two deployment intervals at the flight rate.
	while next.time-s.time>1e-10:
		if Recovery.auto_deploy(s): Recovery.deploy(s)
		s = Vehicle.integrate(s,stages,minf(Vehicle.STEP,next.time-s.time))
	return s


func draw(c) -> void:
	var s: Dictionary = c.vessel
	predict(s)
	graph = Rect2(85,191,c.size.x-160,c.size.y-382)
	var goal := TestRange.goal(s.training.id)
	var high := maxf(maxf(s.training.peak,highest.y),maxf(goal,peak.y))
	var duration := current.x if forecast.is_empty() else forecast[-1].x
	# Keep the time scale steady as the predicted landing moves. A camera
	# reset fits the current estimate again after a burn or chute change.
	var minimum := 90.0 if s.training.id=="hop" else 180.0
	var fitted := Vector2(maxf(minimum,ceilf(duration/15.0)*15.0),maxf(2500,ceilf(high*1.07/500.0)*500.0))
	if c.zoom==1.0 or extent.is_zero_approx(): extent = fitted
	var size: Vector2 = graph.size*c.zoom
	var limit := (size-graph.size*0.80)*0.5
	c.pan = c.pan.clamp(-limit,limit)
	scale_px = Vector2(size.x/extent.x,-size.y/extent.y)
	zero = graph.get_center()+c.pan+Vector2(-size.x,size.y)*0.5
	var ink := Color("091829")
	c.draw_rect(Rect2(0,116,c.size.x,c.size.y-236),ink)
	var top := graph.position.y-36
	label(c,Vector2(graph.position.x,top),"Flight profile",PAPER,21)
	label(c,Vector2(graph.position.x+153,top),"Height above Ardin   /   Time since liftoff",MUTED,14)
	label(c,Vector2(graph.end.x-282,top),"Flown",ACTUAL,15)
	label(c,Vector2(graph.end.x-185,top),prediction,FUTURE,15)
	var x_step := interval(extent.x/(7.0*c.zoom))
	var y_step := interval(extent.y/(5.0*c.zoom))
	var start_x := maxf(0,ceilf((graph.position.x-zero.x)/(x_step*scale_px.x))*x_step)
	var start_y := maxf(0,ceilf((graph.end.y-zero.y)/(y_step*scale_px.y))*y_step)
	for i in range(16):
		var t := start_x+i*x_step
		var x := zero.x+t*scale_px.x
		if x>graph.end.x+0.1: break
		c.draw_line(Vector2(x,graph.position.y),Vector2(x,graph.end.y),GRID)
		label(c,Vector2(x-8,graph.end.y+23),"%.1f s"%t if x_step==2.5 else "%d s"%roundi(t),MUTED)
	for i in range(12):
		var meters := start_y+i*y_step
		var y := zero.y+meters*scale_px.y
		if y<graph.position.y-0.1: break
		c.draw_line(Vector2(graph.position.x,y),Vector2(graph.end.x,y),GRID)
		label(c,Vector2(12,y+5),"%.2f km"%(meters*0.001),MUTED)
	var y_goal := zero.y+goal*scale_px.y
	if goal>0 and y_goal>=graph.position.y and y_goal<=graph.end.y:
		c.draw_dashed_line(Vector2(graph.position.x,y_goal),Vector2(graph.end.x,y_goal),Color(SKY,0.72),1.5,6.0)
		var title := "1.5 km goal" if s.training.id=="hop" else ("8 km goal" if s.training.id=="orbit" else "6.5 km air limit")
		label(c,Vector2(graph.end.x-110,y_goal-8),title,SKY)
	var measured := history.duplicate()
	measured.append(current)
	path(c,measured,ACTUAL)
	if not forecast.is_empty():
		forecast[0] = current
		path(c,forecast,FUTURE)
	var ahead := peak.y>maxf(s.training.peak,highest.y)+1.0
	var top_sample := peak if ahead else highest
	var top_pos := zero+top_sample*scale_px
	var ship := zero+current*scale_px
	if graph.has_point(top_pos) and absf(top_pos.x-ship.x)>128.0 and top_sample.y>0:
		var color := FUTURE if ahead else ACTUAL
		c.draw_circle(top_pos,4,color,true,-1,true)
		var marker := "Peak   %.2f km"%(top_sample.y*0.001)
		badge(c,top_pos+Vector2(-55,-13 if top_pos.y>graph.position.y+23 else 26),marker,color)
	if graph.grow(1).has_point(ship):
		c.draw_line(ship,Vector2(ship.x,graph.end.y),Color(ACTUAL,0.43),1.5)
		c.draw_circle(ship,10,Color(ACTUAL,0.20))
		c.draw_circle(ship,5,PAPER,true,-1,true)
		var left := Orbit.dot_rv(s)>0 and ship.x>graph.position.x+125
		if ship.x>graph.end.x-125: left = true
		var xy := ship+Vector2(-113 if left else 13,24 if ship.y<graph.position.y+35 else -14)
		badge(c,xy,"Now  %.2f km"%(current.y*0.001),PAPER)
	var name := "Peak ahead" if ahead else "Highest"
	var note := "%s   %.2f km    ·    Downrange   %.2f km"%[name,maxf(s.training.peak,top_sample.y)*0.001,s.training.range*0.001]
	var pointer: Vector2 = c.get_local_mouse_position()
	if graph.has_point(pointer):
		var t := (pointer.x-zero.x)/scale_px.x
		var data := measured if t<=current.x else forecast
		if data.size()>1 and t>=data[0].x and t<=data[-1].x:
			var j := clampi(data.bsearch(Vector2(t,0)),1,data.size()-1)
			var before := data[j-1]
			var h := lerpf(before.y,data[j].y,(t-before.x)/maxf(0.001,data[j].x-before.x))
			var y := zero.y+h*scale_px.y
			if y>=graph.position.y and y<=graph.end.y:
				var color := ACTUAL if t<=current.x else FUTURE
				c.draw_line(Vector2(pointer.x,graph.position.y),Vector2(pointer.x,graph.end.y),Color(color,0.34))
				c.draw_circle(Vector2(pointer.x,y),5,color,false,2,true)
				note = "%s   %.1f s    ·    %.2f km    ·    Downrange now   %.2f km"%["Flown" if t<=current.x else "Forecast",t,h*0.001,s.training.range*0.001]
	if s.mode in ["pad","spool"]: note = "The trace starts when the launch clamps release."
	label(c,Vector2(graph.position.x,graph.end.y+52),note,PAPER,15)
	label(c,Vector2(graph.end.x-306,graph.end.y+52),"Drag to pan    ·    Scroll to zoom    ·    C to fit",MUTED)


static func interval(width: float) -> float:
	var unit := pow(10.0,floor(log(maxf(width,1.0))/log(10.0)))
	for band: float in [1.0,2.0,2.5,5.0,10.0]:
		if unit*band>=width-0.00001: return unit*band
	return unit*10.0


func path(c, data: PackedVector2Array, tint: Color) -> void:
	if data.size()<2: return
	var line := PackedVector2Array()
	for sample: Vector2 in data:
		line.append(zero+sample*scale_px)
	var box := graph.grow(0.5)
	var clip := PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])
	for segment: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line,clip):
		if segment.size()>1: c.draw_polyline(segment,tint,2.6,true)


func badge(c, at: Vector2, text: String, tint: Color) -> void:
	var width: float = c.chart_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
	at.x = clampf(at.x,graph.position.x+4,graph.end.x-width-4)
	c.draw_rect(Rect2(at-Vector2(4,15),Vector2(width+8,21)),Color("091829ef"))
	label(c,at,text,tint,14)


static func label(c, at: Vector2, text: String, tint: Color, font_size: int=13) -> void:
	c.draw_string(c.chart_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
