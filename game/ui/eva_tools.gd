# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## View-local pointer capture. Project the tool onto its real work plane,
## even with the camera rolled. Never send a pixel coordinate to the host.
const Work := preload("res://game/model/maintenance.gd")
const Gear := preload("res://game/world/service_station.gd")
const UI := preload("res://game/ui/surface.gd")
const Outline := preload("res://game/world/work_outline.gdshader")
const MOTION := ["drive","turn_tool","route_lead","aim_dish"]
var selection: MeshInstance3D
var drag := ""
var pointer := Vector2(-1,-1)
var driver := false
var next := 0.0
var origin := Vector2.ZERO
var grip_offset := 0.0
var goal := 0.0
var angle := 0.0
var keys := Vector2.ZERO
var engaged := false


static func gauge(c, two: bool) -> Rect2:
	return Rect2(c.size.x-315,c.size.y-(228 if two else 161),276,106 if two else 36)


static func screen(c, world: Vector3) -> Vector2:
	return c.scene.camera.unproject_position(world)*c.size/Vector2(c.scene.size)


static func plane(c, suit: Dictionary, w: Dictionary) -> Transform3D:
	var craft = c.scene.craft
	if w.kind=="kite" and suit.station=="site":
		return craft.equipment.relay.global_transform
	return craft.global_transform*Transform3D(Basis.IDENTITY,craft.work_point(suit,w))


static func at(c, pos: Vector2, frame: Transform3D, z: float) -> Vector2:
	var cam: Camera3D = c.scene.camera
	var xy: Vector2 = pos*Vector2(c.scene.size)/c.size
	var from := frame.affine_inverse()*cam.project_ray_origin(xy)
	var ray := frame.basis.inverse()*cam.project_ray_normal(xy)
	if absf(ray.z)<0.075: return Vector2.INF
	var p := from+ray*((z-from.z)/ray.z)
	return Vector2(p.x,p.y)


static func handle(t: float) -> Vector3:
	return Basis(Vector3.BACK,Work.CRANK_START-Work.CRANK_ARC*t)*Gear.GRIP


static func aim_handle(t: float) -> Vector3:
	var d := deg_to_rad(t*Work.DISH_LIMIT)
	return Vector3(0.35*sin(d),-0.361-0.35*cos(d),0.199)


static func hit_point(c, suit: Dictionary, w: Dictionary) -> Vector2:
	var frame := plane(c,suit,w)
	if suit.station=="desk": return screen(c,frame.origin)
	if w.kind=="kite":
		return screen(c,frame*(aim_handle(w.aim) if w.packed else Work.connector(w)))
	return screen(c,frame*(handle(w.stroke) if w.fitted else Vector3.ZERO))


static func action(state: Dictionary, seat: int) -> String:
	var w: Dictionary = state.vessel.work
	var suit: Dictionary = state.suits[str(seat)]
	if not suit.ready or state.vessel.panel=="fixed": return ""
	if suit.station=="desk":
		if not w.reserve: return "reserve_power"
		if not w.surveyed: return ""
		if not w.braced:
			return "brace" if Work.aligned(w) else "drive"
		if w.packed and Work.aimed(w): return "restore_power"
		return "drive" if Work.moving(w) else ""
	if not w.surveyed: return "inspect"
	if not w.reserve: return ""
	if w.packed:
		return "aim_dish" if w.kind=="kite" else ""
	if not w.fitted: return "fit_tool"
	if w.fastened: return "remove_tool"
	if w.kind=="kite": return "route_lead"
	return "turn_tool" if w.braced else ""


static func extent(c, suit: Dictionary, w: Dictionary) -> Transform3D:
	var frame := plane(c,suit,w)
	var low := Vector3(-0.15,-0.119,-0.078)
	var hi := Vector3(0.15,0.12,-0.078)
	if suit.station=="desk":
		frame = c.scene.craft.switchboard.global_transform
		low.z = 0.055
		hi.z = 0.055
	else:
		match w.kind:
			"wing":
				frame = c.scene.craft.equipment.wings[5].global_transform
				low = Vector3(0.002,-0.481,0.04)
				hi = Vector3(0.91,0.481,0.04)
			"kite":
				low = Vector3(-0.214,-0.238,0.245)
				hi = Vector3(0.215,0.211,0.245)
			"panel":
				low = Vector3(-0.255,-0.223,-0.075)
				hi = Vector3(0.37,0.247,-0.075)
	var scale := Vector3(hi.x-low.x,hi.y-low.y,1.0)
	return frame*Transform3D(Basis.from_scale(scale),(low+hi)*0.5)


func highlight(c, suit: Dictionary, w: Dictionary, hot: bool, tint: Color) -> void:
	if not is_instance_valid(selection):
		selection = MeshInstance3D.new()
		selection.mesh = QuadMesh.new()
		selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var line := ShaderMaterial.new()
		line.shader = Outline
		selection.material_override = line
		c.scene.add_child(selection)
	selection.global_transform = extent(c,suit,w)
	selection.material_override.set_shader_parameter("tint",tint)
	selection.material_override.set_shader_parameter("hover",hot)
	selection.visible = true


static func facing(c, frame: Transform3D) -> bool:
	if c.scene.view_mode=="work": return false
	var camera: Camera3D = c.scene.camera
	return not camera.is_position_behind(frame.origin) and frame.basis.z.dot((camera.global_position-frame.origin).normalized())>=0.08


static func over(c, suit: Dictionary, w: Dictionary, pos: Vector2) -> bool:
	if not facing(c,plane(c,suit,w)): return false
	var point := hit_point(c,suit,w)
	if pos.distance_to(point)<30: return true
	if suit.station=="site" and w.fitted and not w.fastened: return false
	if w.kind=="kite" and w.packed and suit.station=="site":
		return pos.distance_to(screen(c,plane(c,suit,w)*Vector3(0,-0.42,0.087)))<75.0
	var xy := at(c,pos,extent(c,suit,w),0.0)
	return absf(xy.x)<=0.50 and absf(xy.y)<=0.50


func stop(c) -> void:
	if driver and c.outside and c.link.state.get("suits",{}).has(str(c.link.seat)) and Work.moving(c.s.work):
		c.link.send({"op":"drive","x":0.0,"y":0.0})
	driver = false
	drag = ""
	keys = Vector2.ZERO
	engaged = false
	next = 0


func pointer_event(c, event: InputEvent) -> bool:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton): return false
	if not c.link.state.get("suits",{}).has(str(c.link.seat)):
		stop(c)
		return false
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT: return false
	pointer = event.position
	if event is InputEventMouseMotion:
		if drag=="turn_tool":
			track_crank(c)
		return drag!=""
	var who := str(c.link.seat)
	if not event.pressed:
		if drag=="":
			return false
		var do_click := drag
		# A short drag can finish between two input pulses. Take the last
		# pointing sample before releasing the dish or ratchet.
		if do_click in ["aim_dish","turn_tool","route_lead"]:
			if drag=="turn_tool": track_crank(c)
			next = 0.0
			advance(c,0.0)
		stop(c)
		if do_click not in MOTION and do_click==action(c.link.state,c.link.seat) and pointer.distance_to(origin)<17.0:
			c.activate(do_click)
		return true
	if c.hit(pointer)!="" or not c.link.state.suits.has(who): return false
	var suit: Dictionary = c.link.state.suits[who]
	var w: Dictionary = c.s.work
	if not suit.ready or w.tested: return false
	var mode := action(c.link.state,c.link.seat)
	var desk: bool = suit.station=="desk"
	var track: bool = desk and Work.moving(w) and gauge(c,w.kind=="kite").grow(11).has_point(pointer)
	if not track and (c.over_ui(pointer) or not over(c,suit,w,pointer)): return false
	if mode=="" and not track: return false
	drag = "drive" if track else mode
	engaged = track
	origin = pointer
	next = 0.0
	if drag=="turn_tool":
		var xy := at(c,pointer,plane(c,suit,w),Gear.GRIP.z)
		angle = xy.angle()
		grip_offset = angle_difference(angle,Work.crank(w))
		goal = w.stroke
	if drag in MOTION: c.effects.click()
	return true


func track_crank(c) -> void:
	var suit: Dictionary = c.link.state.suits.get(str(c.link.seat),{})
	if not suit.get("ready",false): return
	var w: Dictionary = c.link.state.vessel.work
	var xy := at(c,pointer,plane(c,suit,w),Gear.GRIP.z)
	if xy.length()<0.074 or xy.length()>0.405: return
	# Measure the finger on the work plane, only on mouse movement. A
	# stalled motor can resume without losing the drag or winding itself
	# as the camera moves. A jump across the hub never turns the socket.
	if absf(angle_difference(angle,xy.angle()))>0.53: return
	angle = xy.angle()
	var arc := angle_difference(angle+grip_offset,Work.CRANK_START)
	goal = clampf(arc/Work.CRANK_ARC,w.stroke,1.0)
	if goal>0.982: goal = 1.0


func advance(c, _dt: float, focused: bool=true) -> void:
	if not c.outside or c.clean or c.drawer!="" or c.mapping or c.atlas.visible:
		if drag!="" or driver: stop(c)
		return
	var state: Dictionary = c.link.state
	var who := str(c.link.seat)
	var suit: Dictionary = state.suits[who]
	var w: Dictionary = state.vessel.work
	if not suit.ready or w.tested:
		if drag!="" or driver: stop(c)
		return
	var mode := action(state,c.link.seat)
	var keyboard := focused and Input.is_key_pressed(KEY_CTRL)
	keys = Vector2.ZERO
	if keyboard:
		keys = Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
			int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S)))
	var driving := not keys.is_zero_approx()
	if drag in MOTION and mode!=drag and not (drag=="drive" and Work.moving(w)):
		stop(c)
		return
	if not driving and drag=="":
		if driver: stop(c)
		return
	if driving and suit.station=="desk" and Work.moving(w):
		mode = "drive"
	elif drag!="": mode = drag
	if mode not in MOTION: return
	var frame := plane(c,suit,w)
	if c.clock<next: return
	next = c.clock+0.046
	var other: Dictionary = state.suits.get(str(3-c.link.seat),{})
	var paired: bool = state.crew.size()==2
	var supported: bool = not paired or other.get("ready",false)
	match mode:
		"drive":
			var axis := keys*0.71
			if not driving:
				if engaged:
					var rect := gauge(c,w.kind=="kite")
					var desired := (pointer-rect.get_center())*Vector2(2,-2)/rect.size
					var v := Vector2(w.vx,w.vy)
					var error := desired.clamp(Vector2(-1,-1),Vector2.ONE)-Vector2(w.position,w.lift)-v*(v.length()/6.5+0.044)
					axis = Vector2.ZERO if error.length()<0.017 else error*5.7
				else:
					axis = (pointer-origin)*Vector2(1,-1)/65.0
			if w.kind!="kite": axis.y = 0.0
			axis = axis.limit_length()
			if axis.length()<0.045: axis = Vector2.ZERO
			if not axis.is_zero_approx() or driver:
				c.link.send({"op":"drive","x":axis.x,"y":axis.y})
			driver = not axis.is_zero_approx()
		"turn_tool":
			if not supported or (paired and Work.error(w).length()>Work.MAX_LOAD):
				return
			if driving: goal = minf(1.0,w.stroke+maxf(0,keys.x)*0.041)
			if goal>w.stroke+0.0001:
				c.link.send({"op":"turn_tool","value":minf(goal,w.stroke+0.099)})
		"route_lead":
			var target := at(c,pointer,frame,0.378) if not driving else Work.plug(w)+keys*0.021
			if not target.is_finite(): return
			var to := target.clamp(Vector2(-0.179,-0.259),Vector2(0.219,0.149))
			if not w.routed: to = to.clamp(Vector2(0.043,-0.259),Vector2(0.219,0.021))
			var p := Work.plug(w).move_toward(to,0.043)
			if p.distance_to(Work.plug(w))<0.0001: return
			if w.routed and (not w.braced or not supported) and p.distance_to(Work.JACK)<Work.GUIDE: return
			c.link.send({"op":"route_lead","x":p.x,"y":p.y})
		"aim_dish":
			var p := at(c,pointer,frame,0.199)
			if not p.is_finite() and not driving: return
			var aim: float = w.aim+keys.x*0.048 if driving else asin(clampf(p.x/0.35,-1,1))/deg_to_rad(Work.DISH_LIMIT)
			if absf(w.aim-aim)>0.002: c.link.send({"op":"aim_dish","value":clampf(aim,-1,1)})


func draw(c, state: Dictionary, seat: int) -> void:
	var w: Dictionary = state.vessel.work
	var suit: Dictionary = state.suits[str(seat)]
	if not suit.ready or w.tested: return
	var op := action(state,seat)
	var frame := plane(c,suit,w)
	if not facing(c,frame): return
	var p := hit_point(c,suit,w)
	var hover: bool = over(c,suit,w,pointer) and not c.over_ui(pointer)
	var desk: bool = suit.station=="desk"
	var tint := UI.GOLD if desk else UI.SEA
	var hot: bool = hover or drag!=""
	if hover and op!="": c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not desk and w.fitted and not w.fastened:
		if w.kind=="kite":
			var to := Work.JACK if w.routed else Work.CLIP
			var target := screen(c,frame*Vector3(to.x,to.y,0.378))
			var label := "Seat plug" if w.routed else "Slip under clip"
			var ready: bool = not w.routed or w.braced
			var tone := UI.SEA if ready else UI.GOLD
			c.draw_dashed_line(p,target,Color(UI.PAPER,0.76),1.7,5)
			ring(c,p,13,UI.PAPER)
			ring(c,target,11,tone)
			hint(c,target,label if ready else "Hold for arm lock",tone,Vector2(-67,-44))
		else:
			var held: bool = w.braced and (state.crew.size()<2 or Work.error(w).length()<=Work.MAX_LOAD)
			var tone := UI.SEA if held else UI.GOLD
			var arc := PackedVector2Array()
			for i in range(41):
				arc.append(screen(c,frame*handle(i/40.0)))
			c.draw_polyline(arc,Color(UI.BG,0.74),5.0,true)
			c.draw_polyline(arc,Color(tone,0.79),2.0,true)
			var dv := (arc[-1]-arc[-4]).normalized()
			c.draw_colored_polygon(PackedVector2Array([arc[-1]+dv*3,arc[-1]-dv*9+dv.orthogonal()*6,arc[-1]-dv*9-dv.orthogonal()*6]),tone)
			ring(c,p,13,tone)
			var prompt := "Turn clockwise" if held else ("Ease load" if w.braced else "Wait for support")
			hint(c,p,prompt,tone,Vector2(-86,-42))
	elif not desk and op=="aim_dish":
		var arc := PackedVector2Array()
		for i in range(41): arc.append(screen(c,frame*aim_handle(i/20.0-1.0)))
		c.draw_polyline(arc,Color(UI.PAPER,0.7),2,true)
		var aim := screen(c,frame*aim_handle(w.bearing))
		var dish := screen(c,frame*aim_handle(w.tilt))
		ring(c,aim,11,UI.SEA)
		ring(c,p,8,UI.GOLD)
		c.draw_circle(dish,5,UI.PAPER,true,-1,true)
		hint(c,arc[0],"Signal   %d%%" % Work.strength(w),UI.SEA if Work.aimed(w) else UI.PAPER,Vector2(-30,32))
	elif op!="":
		highlight(c,suit,w,hot,tint)
		ring(c,p,10 if hot else 7,tint)
		var text: String = {"reserve_power":"Use backup","inspect":"Inspect","fit_tool":"Grip lead" if w.kind=="kite" else "Fit crank",
			"drive":"Drag to steer","brace":"Lock arm" if w.kind=="kite" else "Take load","remove_tool":"Stow "+Work.tool(w),
			"restore_power":"Send test" if w.kind=="kite" else "Restore power"}.get(op,"")
		if hot:
			var offset := Vector2(0,-54) if desk else Vector2(-84,-44)
			hint(c,p,text+("   F" if op!="drive" else ""),tint,offset)
		if drag=="drive" and not engaged:
			c.draw_line(origin,pointer,UI.GOLD,1.5,true)
			ring(c,origin,6,UI.PAPER)


static func hint(c, at_point: Vector2, text: String, tint: Color, delta: Vector2) -> void:
	var width: float = c.heavy.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+22
	var pt := (at_point+delta).clamp(Vector2(15+width*0.5,91),c.size-Vector2(15+width*0.5,114))
	var rect := Rect2(pt-Vector2(width/2,13),Vector2(width,26))
	c.box(rect,Color("071526ed"),6)
	c.centered(rect,text,13,tint)


static func ring(c, pos: Vector2, radius: float, color: Color) -> void:
	c.draw_arc(pos,radius,0,TAU,32,Color(UI.BG,0.76),4.3,true)
	c.draw_arc(pos,radius,0,TAU,32,color,2,true)
