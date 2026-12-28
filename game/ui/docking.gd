# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The local reticle looks along the ship's nose. White shows the ship's
## offset, gold the result of a braking pulse, teal the capture zone.
const R := preload("res://game/model/rendezvous.gd")
const Attitude := preload("res://game/model/attitude.gd")
const UI := preload("res://game/ui/surface.gd")
const KEYS := {KEY_LEFT:"slide_left",KEY_RIGHT:"slide_right",KEY_UP:"slide_out",
	KEY_DOWN:"slide_in",KEY_X:"stop_slide",KEY_W:"faster",KEY_S:"slower",KEY_SPACE:"brake_close"}
const LOCAL := ["hold","approach","ready","final"]
const LOCK := ["capture","locking","docked","releasing"]


static func visible(o: Dictionary) -> bool:
	if o.get("assisted",false) and o.state in LOCAL: return false
	return o.state in LOCAL or (o.target in R.COLLARS and o.state in LOCK and not o.get("open",false))


static func instruction(o: Dictionary) -> String:
	if o.centering: return "Hold steady. The fine jets are centering both collars."
	var stop := R.stopping_point(o)
	if o.demand==0 and o.lateral==0:
		if o.slide!=0 or o.drift!=0: return "Counterthrust is slowing the drift."
		if absf(stop.x)<=0.09:
			var body := "Ardin" if o.target=="harbor" else "Oru"
			return "Move down toward "+body+"." if stop.y>0 else "Move up away from "+body+"."
		var way := "left" if stop.x>0 else "right"
		if absf(stop.y)>0.09: way = ("down and " if stop.y>0 else "up and ")+way
		return "Tap "+way+". Brake when the gold diamond reaches the ring."
	if stop.length()<=R.TOLERANCE:
		return "Brake now. The gold stop marker is inside the green ring."
	if stop.dot(Vector2(o.lateral,o.demand))>=0:
		return "Drifting past the port. Brake, then correct the remaining offset."
	return "Brake in the green ring. You can steer one axis at a time."


static func draw_panel(c, o: Dictionary) -> void:
	var x: float = c.size.x-341
	var y: float = c.size.y-101
	if o.state in LOCK:
		lock_panel(c,o,x,y)
		return
	var moving: bool = o.state in ["approach","final"]
	var harbor: bool = o.target in R.COLLARS
	var pilot: bool = c.pilot and not Attitude.turning(c.s)
	var danger: bool = harbor and o.state=="final" and R.setting(o)>R.SOFT_SPEED and R.remaining(o)<4.0
	var colour := UI.GOLD if danger else UI.SEA
	c.plate(Rect2(x,y,325,85))
	c.label(x+13,y+23,"CLOSING   ·   1×",12,UI.SKY,true)
	c.label(x+123,y+24,"%.2f m     %.2f m/s" % [R.remaining(o),maxf(0,o.closing)],15,colour,true,189,HORIZONTAL_ALIGNMENT_RIGHT)
	if moving and pilot:
		c.button("slower",Rect2(x+11,y+35,95,38),"Slower   S",UI.GOLD if danger else UI.FIELD,o.pace>0,14,"Lower the closing speed one step.")
		c.button("brake_close",Rect2(x+112,y+35,101,38),"Hold   Space",UI.FIELD,true,13,"Brake forward motion. Translation jets stay independent.")
		var faster: bool = o.pace<(2 if o.state=="final" else 3) and not (o.state=="final" and R.remaining(o)<1.4)
		c.button("faster",Rect2(x+219,y+35,95,38),"Faster   W",UI.FIELD,faster,14,"Raise the closing speed one step.")
	else:
		var message := "Pilot holds range" if not pilot else "Holding range"
		if moving: message = "Pilot set   %.2f m/s" % R.setting(o)
		elif o.closing>0.001: message = "Braking"
		c.label(x+14,y+60,message,14,UI.PAPER,true)
		var aim := "Contact   0.10 m/s" if o.state=="final" else "Hold   9.0 m"
		if o.state=="ready": aim = "Final approach"
		c.label(x+155,y+60,aim,13,UI.MUTED,false,156,HORIZONTAL_ALIGNMENT_RIGHT)
	if harbor:
		alignment(c,o,x,y)


static func alignment(c, o: Dictionary, x: float, y: float) -> void:
	var engineer: bool = c.allowed_action("stop_slide")
	var aligned := R.aligned(o)
	var ready: bool = engineer and not o.centering and not Attitude.turning(c.s)
	var camera: bool = c.scene.view_mode=="port"
	var height := 55 if aligned else 200
	y -= height+10
	c.plate(Rect2(x,y,325,height))
	var baseline := 33 if aligned else 25
	c.label(x+14,y+baseline,"ON AXIS" if aligned else "PORT ALIGNMENT",13,UI.SEA if aligned else UI.SKY,true)
	var at := y+11 if aligned else y+8
	c.button("port_lens",Rect2(x+191,at,123,31),"Exterior   R" if camera else "Port view   R",UI.SEA if camera else UI.FIELD,not Attitude.turning(c.s),13,"Your own camera looks along the docking axis.")
	if camera:
		var mid: Vector2 = c.size*0.5
		for i in range(4):
			var dir := Vector2.RIGHT.rotated(i*PI*0.5)
			c.draw_line(mid+dir*11,mid+dir*52,Color(UI.BG,0.64),4.0,true)
			c.draw_line(mid+dir*11,mid+dir*52,UI.SEA,1.3,true)
		c.draw_arc(mid,11,0,TAU,32,UI.SEA,1.3,true)
	if aligned: return
	var target := Vector2(x+82,y+118)
	var now := R.offset_xy(o)*Vector2(1,-1)
	var stop := R.stopping_point(o)*Vector2(1,-1)
	var good := stop.length()<=R.TOLERANCE
	var scale := 58.0/maxf(0.65,maxf(stop.length(),now.length()))
	var p := target+stop*scale
	var ship := target+now*scale
	c.draw_circle(target,68,Color("071626"),true,-1,true)
	for r: int in [34,67]:
		c.draw_arc(target,r,0,TAU,80,UI.EDGE,1,true)
	for i in range(4):
		var dir := Vector2.RIGHT.rotated(i*PI*0.5)
		c.draw_line(target+dir*6,target+dir*67,UI.EDGE,1,true)
	var radius := maxf(4,R.TOLERANCE*scale)
	c.draw_circle(target,radius,Color(UI.SEA,0.23),true,-1,true)
	c.draw_arc(target,radius,0,TAU,32,UI.SEA,1.6,true)
	var velocity := Vector2(o.drift,-o.slide)
	if velocity.length()>0.005:
		c.draw_line(ship,ship+velocity*110.0,UI.PAPER,1.5,true)
	c.draw_circle(ship,4.0,UI.PAPER,true,-1,true)
	var diamond := PackedVector2Array([p+Vector2.UP*8,p+Vector2.RIGHT*8,p+Vector2.DOWN*8,p+Vector2.LEFT*8,p+Vector2.UP*8])
	c.draw_polyline(diamond,UI.BG,4,true)
	c.draw_polyline(diamond,UI.GOLD,1.9,true)
	var u := x+155
	c.label(u,y+59,"Stop   %.2f m" % stop.length(),14,UI.SEA if good else UI.GOLD,true,159,HORIZONTAL_ALIGNMENT_CENTER)
	if engineer:
		var v := Vector2(u+78,y+123)
		for index in range(4):
			var id: String = ["slide_right","slide_in","slide_left","slide_out"][index]
			var dir := Vector2.RIGHT.rotated(index*PI*0.5)
			var pulse := Vector2(o.lateral,-o.demand).dot(dir)
			var centre := v+dir*Vector2(55,38)
			var rect := Rect2(centre-Vector2(24,16),Vector2(48,32))
			var label: String = ["Right","Down","Left","Up"][index]
			c.button(id,rect,"",UI.SKY if pulse>0.002 else UI.FIELD,ready and pulse<0.239,14,label+" arrow adds 0.08 m/s. Opposite thrust slows the drift.")
			var a := centre-dir*4
			c.draw_polyline(PackedVector2Array([a+dir.orthogonal()*7,centre+dir*4,a-dir.orthogonal()*7]),UI.BG if pulse>0.002 else UI.PAPER,2.1,true)
		c.button("stop_slide",Rect2(v-Vector2(23,16),Vector2(46,32)),"X",UI.GOLD if good else UI.FIELD,ready and (o.demand!=0 or o.lateral!=0),14,"Brake both side jets at the projected stop.")
		c.label(u,y+192,"X   Brake side jets",12,UI.MUTED,false,159,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		c.label(u+9,y+90,"Engineer steering",14,UI.PAPER,true)
		c.label(u+9,y+118,"Right   %+.2f m/s" % o.drift,13,UI.MUTED)
		c.label(u+9,y+141,"Up       %+.2f m/s" % o.slide,13,UI.MUTED)
		c.label(u+9,y+173,"%.2f m off axis" % now.length(),14,UI.PAPER,true)


static func lock_panel(c, o: Dictionary, x: float, y: float) -> void:
	var phase: String = {"capture":"SOFT CAPTURE","locking":"CLAMPS CLOSING","docked":"HARD DOCK","releasing":"UNLOCKING"}[o.state]
	var t := R.lock_fraction(c.s)
	c.plate(Rect2(x,y,325,85))
	c.label(x+14,y+26,phase,13,UI.SEA if o.state=="docked" else UI.GOLD,true)
	c.label(x+152,y+26,"Seal   %.0f mm" % (o.gap*1000),14,UI.PAPER,true,159,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(6):
		var amount := smoothstep(0.65+i*0.034,0.82+i*0.034,t)
		c.box(Rect2(x+15+i*49.7,y+44,44,21),UI.FIELD,3)
		if amount>0: c.box(Rect2(x+15+i*49.7,y+44,44*amount,21),UI.SEA,3)
