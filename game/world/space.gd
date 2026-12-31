# SPDX-License-Identifier: Apache-2.0
extends "res://game/world/studio.gd"

const LaunchSite := preload("res://game/world/launch_site.gd")
const Suit := preload("res://game/world/suit.gd")
const Spacewalk := preload("res://game/model/spacewalk.gd")
const Yard := preload("res://game/model/yard.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Solar := preload("res://game/model/solar.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
const Recovery := preload("res://game/model/recovery.gd")
const RecoveryRig := preload("res://game/world/recovery_rig.gd")
const SkyShader := preload("res://game/world/sky.gdshader")
const CloudShader := preload("res://game/world/clouds.gdshader")
const Weather := preload("res://game/world/weather.gd")
const Wake := preload("res://game/world/wake.gd")
const Vehicle := preload("res://game/model/vehicle.gd")
const Operations := preload("res://game/world/operations.gd")
var operations := Operations.new()
var wake := Wake.new()

var sky_material := ShaderMaterial.new()
var cloud_material := ShaderMaterial.new()
var cloud_buffer := SubViewport.new()
var view_mode := "horizon"
var locker_pair := 0
var rotation_frame := Basis.IDENTITY
var level_orbit := false
var walkers := {}
var suit_chase := false
var mouse_flight := false
var visor_aim: Variant = null # Local attitude request, independent of the animated helmet.
var glance := Vector2.ZERO
const Cable := preload("res://game/world/umbilical.gd")
var lines := {}
var walking := false
var driving := false
var on_foot := false
var walk_start := true
var work_view := 0.0
var work_frame := Basis.IDENTITY
var work_eye := Vector3.ZERO
var reversing := false
var collector_view := 0.0
var plant_view := 0.0
var plant_target := Vector3.ZERO
var plant_angle := 0.0
var local_seat := ""
var pad: LaunchSite
var debris: Rig
var forward_debris: Rig
var discarded := {}
var impacts := {}
var landing: RecoveryRig
var time_seen := -1.0
var sun := Vector3.UP
var local_up := Basis.IDENTITY
var tracked_body := ""
var sunlit := 1.0
var last_target := Vector3.ZERO
var last_span := -1.0
var following_lark := false
var weather := true
var shake := true


func start(dimensions: Vector2i) -> void:
	setup(dimensions, false)
	add_child(wake)
	add_child(operations)
	transparent_bg = false
	camera.fov = 40
	camera.near = 0.033
	var sky := Sky.new()
	sky_material.shader = SkyShader
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	world_3d.environment.sky = sky
	world_3d.environment.background_mode = Environment.BG_SKY
	sky_material.set_shader_parameter("sun_radius", Solar.ANGLE)
	sky_material.set_shader_parameter("vapor", Weather.volume())
	# The cloud radiance and extinction vary much more slowly across the
	# image than stars or coastlines. Integrate them on a separate grid.
	cloud_buffer.disable_3d = true
	cloud_buffer.transparent_bg = true
	cloud_buffer.size = dimensions / 2
	cloud_buffer.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(cloud_buffer)
	cloud_material.shader = CloudShader
	cloud_material.set_shader_parameter("vapor", Weather.volume())
	var layer := ColorRect.new()
	layer.material = cloud_material
	cloud_buffer.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky_material.set_shader_parameter("weather_map", cloud_buffer.get_texture())


func orbit_drag(movement: Vector2) -> void:
	# Yaw around local gravity and rebuild a horizontal right axis.
	# A suit's camera is stored in hull coordinates. Level it in the
	# planet frame, except on the fixed work lens facing the fixture.
	var suit := walking and view_mode!="work"
	var frame := craft.basis*rotation_frame if suit and view_mode!="sun" else rotation_frame
	var yaw := atan2(frame.z.x,frame.z.z)
	if absf(frame.z.y)>0.999999: yaw = atan2(-frame.x.z,frame.x.x)
	var pitch := -asin(clampf(frame.z.y,-1.0,1.0))-movement.y*0.0065
	pitch = clampf(pitch,-1.49,0.68) if driving else clampf(pitch,-1.57,1.57)
	var level := Basis(Vector3.UP,yaw-movement.x*0.0065)*Basis(Vector3.RIGHT,pitch)
	rotation_frame = craft.basis.transposed()*level if suit else level
	level_orbit = true
	if view_mode!="work":
		view_mode = "surface" if view_mode in ["surface","storm"] and not driving else "free"


func free_drag(movement: Vector2) -> void:
	if driving:
		orbit_drag(movement)
		return
	level_orbit = false
	# Accumulate about the viewer's own axes. At either pole the camera's
	# previous up vector still defines the next drag unambiguously.
	if view_mode!="work":
		view_mode = "surface" if view_mode in ["surface", "storm"] else "free"
	rotation_frame = (rotation_frame * Basis(Vector3.UP, -movement.x * 0.0065)
		* Basis(Vector3.RIGHT, -movement.y * 0.0065)).orthonormalized()


func roll(angle: float) -> void:
	if driving: return
	level_orbit = false
	if view_mode!="work":
		view_mode = "surface" if view_mode in ["surface", "storm"] else "free"
	rotation_frame = (rotation_frame * Basis(Vector3.BACK, angle)).orthonormalized()


func magnify(factor: float) -> void:
	zoom = clampf(zoom * factor, 0.32, 3.2)


func center_suit() -> void:
	var distance := zoom
	center_camera()
	zoom = distance


static func free_pack(s: Dictionary, suit: Dictionary) -> bool:
	if suit.is_empty() or suit.auto or suit.meeting or suit.get("coupled",false): return false
	return not (suit.ready and (Yard.docked(s.ops) or s.panel!="fixed"))


func locker_camera(s: Dictionary) -> void:
	var stock: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
	if not Yard.docked(s.ops) or not stock.get("pier",false): return
	center_camera()
	view_mode = "lockers"
	# Follow the first case affected by the exchange, including when
	# previewing the destination while still waiting at the collar.
	var slot: int = stock.cold-1
	if Rig.Modules.Payload.waiting_cases(s.ops):
		if not "collect" in s.ops: slot += 1
	elif "collect" in s.ops:
		slot += s.ops.cases
	locker_pair = int(slot>=2)


func center_camera() -> void:
	level_orbit = false
	walk_start = true
	work_view = 0.0
	zoom = 1.0
	reversing = false
	collector_view = 0.0
	plant_view = 0.0
	view_mode = "horizon"
	rotation_frame = Basis(Vector3.UP, -0.22) * Basis(Vector3.RIGHT, -0.13)
	last_span = -1.0


func can_watch_work(state: Dictionary) -> bool:
	var suit: Dictionary = state.suits.get(local_seat,{})
	return suit.get("ready",false) and suit.station=="desk" and state.vessel.work.reserve


func watch_work(state: Dictionary) -> void:
	if view_mode=="work":
		center_camera()
	elif can_watch_work(state):
		center_camera()
		view_mode = "work"
		match state.vessel.work.kind:
			"kite": rotation_frame = Basis(Vector3.UP,PI-0.89)*Basis(Vector3.RIGHT,-0.26)
			"wing": rotation_frame = Basis(Vector3.UP,0.28)*Basis(Vector3.RIGHT,-0.34)
			"panel": rotation_frame = Basis(Vector3.UP,-0.51)*Basis(Vector3.RIGHT,0.12)


func sun_camera() -> void:
	if view_mode == "sun":
		center_camera()
	else:
		view_mode = "sun"
		zoom = 1.0


func surface_camera() -> void:
	if view_mode == "surface":
		center_camera()
		return
	view_mode = "surface"
	zoom = 0.43
	rotation_frame = Basis(Vector3.RIGHT, -1.07)


func track_watch(kind: String) -> void:
	match kind:
		"sunrise":
			view_mode = "sun"
			zoom = 1.0
		"storm", "lightning":
			view_mode = "storm"
			zoom = 0.51 if kind == "storm" else 0.41
		"reefs":
			view_mode = "surface"
			rotation_frame = Basis(Vector3.RIGHT, -0.75)
			zoom = 0.45
		"aurora":
			view_mode = "surface"
			rotation_frame = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.40)
			zoom = 0.91


func update_world(state: Dictionary, seconds: float) -> void:
	var s: Dictionary = state.vessel
	var dt := clampf(seconds - time_seen, 0.0001, 0.12)
	time_seen = seconds
	var capsule := Recovery.capsule(s)
	if capsule and not is_instance_valid(landing):
		craft.build_capsule(state.design)
		landing = RecoveryRig.new()
		add_child(landing)
		landing.setup(craft)
	elif not capsule:
		show_design(state.design, state.stages[s.stage].part_count, state.stages[s.stage].kind == "radial")
	craft.basis = Basis(Vector3.UP, s.heading) * Basis(Vector3.BACK, s.pitch - PI * 0.5)
	var m := Orbit.metrics(s)
	craft.fire(s.throttle if s.lander.is_empty() else 0.0, seconds, smoothstep(1500, Orbit.AIR, m.alt) if s.body == Orbit.HOME else 1.0)
	craft.animate_systems(s, seconds)
	var previous_up := local_up
	local_up = Orbit.horizon(s)
	if tracked_body != "" and tracked_body != s.body and view_mode == "free" and not level_orbit:
		rotation_frame = (local_up.transposed() * previous_up * rotation_frame).orthonormalized()
	tracked_body = s.body
	var star := Solar.star(s)
	sun = (local_up.transposed() * Vector3(star.x,star.y,star.z)).normalized()
	sunlit = star.visible
	key_light.basis = Basis.looking_at(-sun, Vector3.FORWARD if absf(sun.y) > 0.95 else Vector3.UP)
	key_light.light_energy = 1.34 * sunlit
	fill.light_energy = 0.62 + 0.075 * sunlit
	world_3d.environment.ambient_light_energy = 0.45 + 0.064 * sunlit
	operations.update_ship(s,craft,local_up,seconds,int(state.get("pilot",1)),local_seat)
	# Preserve the orbit camera's focal point when the simulation switches
	# between the carrier and lander origins, including free-look and zoom.
	if following_lark==s.lander.is_empty():
		following_lark = not s.lander.is_empty()
		if following_lark:
			last_target += operations.gap.limit_length(12.0)
		elif operations.module and operations.module.visible:
			last_target += operations.module.position.limit_length(12.0)
	if capsule:
		landing.update(craft, s, m.alt, sun, seconds)
	update_walk(state, seconds, dt)
	place_camera(state, m, dt)
	wake.update(state,craft,m.alt,local_up,camera.basis)
	stage_visuals(state, m.alt)
	update_sky(s, state.rate == 1)


func update_sky(s: Dictionary, normal_time: bool) -> void:
	# Subtract in the high-precision physics frame before projecting to
	# camera-relative units. A change of gravity must not move either body.
	var moon := Orbit.moon_at(s.time)
	var sign_change := 1.0 if s.body == Orbit.HOME else -1.0
	var axis := Vector3(moon.x * sign_change - s.x, moon.y * sign_change - s.y, -s.z)
	var remote := local_up.transposed() * axis
	var local := Vector3.DOWN * Orbit.distance(s)
	var home: Vector3 = (local if s.body == Orbit.HOME else remote) - camera.position
	var lunar: Vector3 = (remote if s.body == Orbit.HOME else local) - camera.position
	if home.length() <= Orbit.R:
		home = home.normalized() * (Orbit.R + 0.25)
	cloud_buffer.size = size / 2
	var centers := Skywatch.centers(s.time)
	var skies: Array[ShaderMaterial] = [sky_material, cloud_material]
	if craft.port_glass.shader:
		craft.port_glass.set_shader_parameter("moon",lunar/Orbit.LUNAR_R)
		craft.port_glass.set_shader_parameter("daylight",sunlit)
		skies.append(craft.port_glass)
	for model: Suit in walkers.values()+operations.ground_crew.values():
		if is_instance_valid(model) and model.visible:
			if model is Operations.SurfaceSuit:
				var other_id := "2" if model.layer==2 else "1"
				model.update_visor(operations.ground_crew.get(other_id),sunlit)
			model.visor_material.set_shader_parameter("moon", lunar / Orbit.LUNAR_R)
			skies.append(model.visor_material)
	for mat: ShaderMaterial in skies:
		mat.set_shader_parameter("lows", centers)
		mat.set_shader_parameter("to_space", local_up)
		mat.set_shader_parameter("home", home / Orbit.R)
		mat.set_shader_parameter("sunlight", sun)
		mat.set_shader_parameter("epoch", fmod(s.time, 500000.0))
	sky_material.set_shader_parameter("moon", lunar / Orbit.LUNAR_R)
	cloud_material.set_shader_parameter("storms", weather and normal_time)
	cloud_material.set_shader_parameter("view", camera.basis)
	cloud_material.set_shader_parameter("lens", Vector2(float(size.x) / size.y, -1.0) * 2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	sky_material.set_shader_parameter("atmosphere", 1.0 - smoothstep(0.0, Orbit.AIR, home.length() - Orbit.R))


func update_walk(state: Dictionary, seconds: float, dt: float) -> void:
	var celebration: float = state.vessel.time-state.greeting if state.get("greeting",-1.0)>=0.0 else -1.0
	var w: Dictionary = state.vessel.work
	var ops: Dictionary = state.vessel.ops
	var yard := Yard.docked(ops)
	var fit: Dictionary = ops.get("fit",{})
	var t: Dictionary = state.vessel.expedition.get("trip",state.vessel.expedition.get("stock",{}))
	for who: String in ["1", "2"]:
		if who in walkers and not is_instance_valid(walkers[who]):
			walkers.erase(who)
		if who not in state.suits:
			if who in walkers:
				walkers[who].visible = false
				walkers[who].initialized = false
				lines[who].visible = false
				lines[who].reset()
			continue
		if who not in walkers:
			var model := Suit.new()
			craft.add_child(model)
			model.build_suit(who == "1")
			walkers[who] = model
			var line := Cable.new()
			line.marker = model.stripe
			craft.add_child(line)
			lines[who] = line
		walkers[who].visible = true
		var other := "1" if who == "2" else "2"
		var partner := Vector3.ZERO
		if other in state.suits:
			partner = Spacewalk.position(state.suits[other])+Vector3.UP*(craft.height*0.5-Spacewalk.HATCH)
		var suit: Dictionary = state.suits[who]
		var contact: Vector3
		var task := w
		if yard:
			contact = Vector3(suit.tx,suit.ty+craft.height*0.5-Spacewalk.HATCH,suit.tz)
			task = {}
			if suit.station in ["bolt","beam_bolt","install"]:
				var done: bool = fit.bolts==2
				var revs: float
				if suit.station=="beam_bolt":
					var end: Dictionary = fit.beam.ends[suit.pad]
					done = end.done
					revs = Yard.Beam.torque(end,state.vessel.time)/Yard.Beam.TORQUE[suit.pad]
				elif suit.station=="install":
					done = fit.install.ends[suit.pad].step>=Yard.Install.count(fit)
					revs = Yard.Install.load_at(fit,suit.pad,state.vessel.time)/Yard.Install.torque(fit,suit.pad)
				else:
					revs = Yard.torque(fit,state.vessel.time)/Yard.requested(fit)
				task = {"kind":"driver","packed":done,"fitted":not done,"surveyed":true,"turns":revs}
				contact.z -= 0.023*revs
			elif suit.station=="rig" and fit.item=="fitted" and fit.bolts==2:
				var keyed := Yard.keyed(fit.kind)
				contact += keyed*Suit.Frame.TEST_PORT
				task = {"kind":"probe","packed":false,"fitted":fit.checker==int(who),"surveyed":true,"socket":keyed}
		else:
			contact = craft.work_point(suit,w)
		var model: Suit = walkers[who]
		model.pose(suit,craft.height,seconds,contact,partner,yard or state.vessel.panel!="fixed",celebration,dt,task)
		model.work_light(lerpf(1.47,0.28,sunlit) if yard or state.vessel.panel!="fixed" else 0.0)
		if fit.get("holder")==int(who) and operations.hub:
			operations.hub.terminal.frames[fit.kind].held_by(model)
		var line: Cable = lines[who]
		line.visible = true
		var reel := Spacewalk.anchor(who,suit.aft)+Vector3.UP*(craft.height*0.5-Spacewalk.HATCH)
		var end := model.transform*Suit.EYE
		var wing := INF
		if state.vessel.ops.power and craft.equipment:
			wing = craft.equipment.wings[0].position.y
		line.lark = craft.lander and craft.lander.visible
		line.freight = line.lark and craft.lander.rack!=null
		line.station_port = craft.docking_height() if yard else INF
		line.loft = t.get("depot",false) or ("install" in fit and fit.kind=="loft")
		line.truss = t.get("truss",false)
		line.pier = t.get("pier",false)
		line.work_y = Yard.LEVEL[fit.kind] if not fit.is_empty() else 0.0
		line.tether(reel,end,model.transform,dt,state.design.parts[2].diameter*0.5,craft.height*0.5,wing,maxf(Spacewalk.LINE_LENGTH,craft.height+6.0))
	for who: String in walkers:
		walkers[who].update_visor(walkers.get("1" if who == "2" else "2"),sunlit)
	# Another player leaving the hatch must never take over this lens.
	var active: bool = local_seat in state.suits
	if active != walking:
		walking = active
		center_camera()


func boot_camera(e: Dictionary, dt: float) -> void:
	var w: Dictionary = e.walkers[local_seat]
	var terrain := operations.site
	var origin := terrain.global_position
	var eye := Vector3(w.x,w.h+1.22,w.z)
	camera.fov = 49
	if view_mode=="aerial":
		rotation_frame = Basis(Vector3.RIGHT,-1.49)
	elif view_mode=="horizon" and walk_start:
		var yaw: float = w.yaw
		var next := Operations.Expedition.Tools.nearest(e,local_seat)
		if not next.is_empty() and (next.distance<12.0 or e.phase=="build"):
			yaw = Operations.Expedition.Ground.bearing(next.point-Vector2(w.x,w.z))
		rotation_frame = Basis(Vector3.UP,-yaw)*Basis(Vector3.RIGHT,-0.16)
	walk_start = false
	var frame := rotation_frame
	var desired := (19.8 if view_mode=="aerial" else 5.26)/zoom
	# On the standard follow camera, ease past the pack to see the hands.
	# A manual orbit always keeps the player's chosen angle.
	if view_mode!="horizon":
		work_view = 0.0
	elif w.tool!="":
		var point := Operations.Expedition.Tools.point(e,w.tool,w.index)
		var line := point-Vector2(w.x,w.z)
		var angle := Operations.Expedition.Ground.bearing(line)
		var centre := terrain.ground.point(point,0.84 if w.tool in ["welder","mount","crimp","pressure","align"] else 0.42)
		work_eye = eye.lerp(centre,0.47)
		work_frame = Basis(Vector3.UP,1.04-angle)*Basis(Vector3.RIGHT,-0.24)
		work_view = move_toward(work_view,1.0,dt*2.7)
	else:
		work_view = move_toward(work_view,0.0,dt*1.95)
	if work_view>0:
		var blend := smoothstep(0.0,1.0,work_view)
		frame = frame.slerp(work_frame,blend).orthonormalized()
		eye = eye.lerp(work_eye,blend)
		desired = lerpf(desired,3.54/zoom,blend)
	# Pull the camera in when the rover, lander or a building would hide
	# the astronaut. Changing pitch here used to tip the view overhead
	# every time the player walked past a wheel or a wall.
	var roofs := [Vector4(0,0,3.35,6.1),Vector4(e.rover.x,e.rover.z,1.66,e.rover.h+2.48)]
	if e.site>=0:
		for k: String in Operations.Expedition.Tools.locked(e):
			if k not in Operations.Expedition.Plan.KINDS: continue
			var centre := Operations.Expedition.Ground.site_at(e.site,e)+Operations.Expedition.Plan.offset(e.layout,k)
			roofs.append(Vector4(centre.x,centre.y,Operations.Expedition.Plan.RADIUS[k],terrain.ground.elevation(centre)+4.22))
	var across := Vector2(frame.z.x,frame.z.z)
	var clear_span := INF
	for roof: Vector4 in roofs:
		var delta := Vector2(roof.x-eye.x,roof.y-eye.z)
		var run := delta.dot(across.normalized())
		var chord := roof.z*roof.z-(delta.length_squared()-run*run)
		if run<=0 or chord<=0: continue
		var entry := maxf(0.0,run-sqrt(chord))/maxf(0.01,across.length())
		if eye.y+entry*frame.z.y<roof.w:
			clear_span = minf(clear_span,entry-0.18)
	desired = minf(desired,maxf(2.6,clear_span))
	if last_span>0 and desired>last_span:
		desired = lerpf(last_span,desired,1.0-exp(-dt*5.0))
	var candidate := eye+frame.z*desired
	candidate.y = maxf(candidate.y,terrain.ground.elevation(Vector2(candidate.x,candidate.z))+0.23)
	var axis := (eye-candidate).normalized()
	camera.basis = Basis.looking_at(axis,Vector3.UP)
	# Only cut away a wall inside the minimum following distance. On
	# open ground the normal near plane preserves the terrain by our feet.
	if clear_span<desired:
		camera.near = maxf(0.033,desired-maxf(clear_span,0.82))
	camera.position = candidate+origin
	last_target = eye+origin
	last_span = desired


func trail_camera(e: Dictionary, dt: float) -> void:
	var r: Dictionary = e.rover
	var rover := operations.rover
	var terrain := operations.site
	var pos := rover.global_position
	var eye := pos+Vector3.UP*1.42
	var offset := 7.07
	camera.fov = 49
	if view_mode=="horizon":
		# Keep the selected end in view through a stop. A correction at a
		# few centimetres per second should not flip the chase camera.
		var collecting: bool = r.scoop or r.depth>0 or r.hopper>0 or r.unload>0
		if collecting: reversing = false
		elif absf(r.speed)>0.62: reversing = r.speed<0.0
		var direction: float = r.yaw+(PI if reversing else 0.0)
		var heading := Basis(Vector3.UP,-direction)
		offset = 8.86
		var pitch := 0.235
		var pad_direction := Vector3(-pos.x,0,-pos.z)
		var shoulder := (1.0-smoothstep(8.7,15.5,pad_direction.length()))*smoothstep(0.26,0.88,heading.z.dot(pad_direction.normalized()))
		var goal := heading*Basis(Vector3.UP,0.86*shoulder)*Basis(Vector3.RIGHT,-pitch)
		eye -= heading.z*0.65
		# Watch the working end through the cut, the change of direction and
		# the tip. Looking down a little further keeps the near drum in view.
		collector_view = move_toward(collector_view,1.0 if collecting else 0.0,dt*1.52)
		if collector_view>0.0:
			var blend := smoothstep(0.0,1.0,collector_view)
			var aft := Basis(Vector3.UP,-r.yaw)
			var drum_frame := aft*Basis(Vector3.UP,0.91)*Basis(Vector3.RIGHT,-0.36)
			goal = goal.slerp(drum_frame,blend)
			eye = eye.lerp(pos+Vector3.UP*0.94+aft.z*0.54,blend)
			offset = lerpf(offset,5.92,blend)
		var setting: bool = e.phase=="commission"
		if setting:
			var site := Operations.Expedition.Ground.site_at(e.site,e)
			var center := Operations.Expedition.Plan.offset(e.layout,e.project)
			var mount: String = "habitat" if e.project=="annex" else e.project
			plant_target = terrain.to_global(terrain.ground.point(site+center,4.59 if e.project=="annex" else 1.61))
			plant_angle = e.layout[mount][2]+{"grid":0.74,"habitat":-0.305,"garden":0.186}[mount]
		plant_view = move_toward(plant_view,1.0 if setting else 0.0,dt*1.25)
		if plant_view>0:
			var t := smoothstep(0.0,1.0,plant_view)
			eye = eye.lerp(plant_target,t)
			var desk := Basis(Vector3.UP,plant_angle)*Basis(Vector3.RIGHT,-0.239)
			goal = goal.slerp(desk,t)
		var response := 1.0-exp(-5.0*dt)
		rotation_frame = goal if last_span<0 else rotation_frame.slerp(goal,response).orthonormalized()
	elif view_mode=="aerial":
		rotation_frame = Basis(Vector3.RIGHT,-1.47)
		offset = 24.0
	# Keep the horizon level through turns and jumps. Slide past Lark.
	var frame := rotation_frame
	var desired := offset/zoom
	var candidate := eye+frame.z*desired
	var pad := Vector2(candidate.x,candidate.z).length()
	if pad<3.12 and candidate.y<2.8:
		var clear := 1.0-smoothstep(1.28,3.12,pad)
		candidate += frame.x*3.37*clear
		candidate.y += (2.92-candidate.y)*clear*0.68
	var h := terrain.position.y+terrain.ground.elevation(Vector2(candidate.x,candidate.z))
	if candidate.y<h+0.32: candidate.y = h+0.32
	var axis := (eye-candidate).normalized()
	camera.basis = Basis.looking_at(axis,Vector3.UP)
	camera.position = candidate
	last_span = desired
	last_target = eye


func place_camera(state: Dictionary, m: Dictionary, dt: float) -> void:
	var s: Dictionary = state.vessel
	suit_chase = false
	camera.near = 0.033
	camera.fov = 40
	var active := Operations.Expedition.active(s)
	if active!=driving:
		driving = active
		center_camera()
	if driving and operations.rover:
		var walking_here: bool = local_seat in s.expedition.walkers and s.expedition.phase!="commission"
		if on_foot!=walking_here:
			on_foot = walking_here
			center_camera()
		if on_foot:
			boot_camera(s.expedition,dt)
			return
		trail_camera(s.expedition,dt)
		return
	if view_mode=="work" and not can_watch_work(state): center_camera()
	if view_mode=="joint" and (not walking or "fit" not in s.ops): center_camera()
	if view_mode=="lockers" and (walking or not Yard.docked(s.ops)): center_camera()
	if view_mode=="port":
		var dock := Operations.Rendezvous.controls(s)
		if dock.target in Operations.Rendezvous.COLLARS and dock.state in ["hold","ready","approach","final"]:
			# Use the pilot's active collar. On reunion the carrier is
			# the target, so look out through the top of Lark's cabin.
			var aboard: Node3D = operations.module if dock.target=="orbiter" else craft
			var tip := Rig.Size.PORT+Operations.Rendezvous.TRAVEL if dock.target=="orbiter" else craft.docking_height()
			var depth := 0.69
			# Clip Lark's own protruding fasteners in the close-up.
			camera.near = depth+0.019 if dock.target=="orbiter" else depth-0.004
			camera.position = aboard.position+aboard.basis.y*(tip-depth)
			camera.basis = Basis.looking_at(aboard.basis.y,-aboard.basis.x)
			var field := clampf(0.58+0.35*dock.gap,0.64,4.0)
			camera.fov = clampf(rad_to_deg(2.0*atan(field/((depth+dock.gap)*zoom))),2.6,100.0)
			return
		center_camera()
	if view_mode == "storm":
		if state.watch.get("kind") in ["storm", "lightning"]:
			var eye := Skywatch.storm(int(state.watch.sector), s.time) * Orbit.R
			var direction: Vector3 = local_up.transposed() * eye - Vector3.UP * m.r
			var horizon := Vector3.FORWARD if eye.z >= 0.0 else Vector3.BACK
			rotation_frame = Basis.looking_at(direction.normalized(), horizon)
		else:
			view_mode = "surface"
	if view_mode in ["surface", "storm"] and not walking and m.alt > 180:
		# A nadir-facing observation port clear of the hull. Move the lens
		# instead of the spacecraft when zooming toward a distant landscape.
		camera.basis = rotation_frame
		camera.position = rotation_frame * Vector3.FORWARD * (craft.height + craft.fore + 3.0)
		camera.fov = clampf(40 / zoom, 10.0, 100.0)
		return
	if view_mode in ["surface", "storm"]:
		center_camera()
	var target := craft.basis.y*(craft.fore*0.5)
	var span := maxf(4.4,(craft.height+craft.fore)*2.45)
	var pitch := acos(clampf(Orbit.radius(s.body) / m.r, 0.0, 1.0)) - 0.055
	var home_frame := Basis(Vector3.UP, -0.33) * Basis(Vector3.RIGHT, -maxf(pitch,0.12))
	if view_mode=="lockers":
		var pod: Node3D = operations.hub.terminal.modules[locker_pair]
		target = pod.to_global(Vector3(0,0.015,0.514))
		span = 2.09*maxf(1.0,1.10/size.aspect())
		rotation_frame = pod.global_basis*Basis(Vector3.UP,0.24 if locker_pair==1 else -0.24)*Basis(Vector3.RIGHT,-0.13)
	elif view_mode=="joint":
		var fit: Dictionary = s.ops.fit
		var joint := Yard.frame(fit.kind)+Vector3(0,0.06,0.32)
		span = 3.35*maxf(1.0,1.58/size.aspect())
		rotation_frame = Basis(Vector3.UP,0.24)*Basis(Vector3.RIGHT,-0.4)
		if "beam" in fit:
			var body := Spacewalk.position(fit.beam.body)
			var receivers := Yard.Beam.Motion.GOAL
			joint = body.lerp(receivers,0.41)+Vector3.BACK*0.31+Vector3.DOWN*0.15
			span = maxf(5.1+body.distance_to(receivers)*1.32,8.52/size.aspect())
			rotation_frame = Basis(Vector3.UP,0.12)*Basis(Vector3.RIGHT,-0.16)
		elif "install" in fit:
			var point: Dictionary = state.suits[local_seat]
			joint = Vector3(0,point.ty,point.tz+0.20)
			span = maxf(6.65,8.8/size.aspect())
			rotation_frame = Basis(Vector3.UP,0.18)*Basis(Vector3.RIGHT,-0.18)
		target = craft.basis*(joint+Vector3.UP*(craft.height*0.5-Spacewalk.HATCH))
	elif view_mode=="work":
		# Reference the fixed hull and bearing, never the second suit.
		# The operator sees their input move the load in this frame.
		match s.work.kind:
			"kite":
				target = craft.equipment.box.to_global(Vector3(-0.15,0.31,1.78))
				span = 4.84
			"wing":
				target = craft.equipment.hinge_lock.global_position+craft.basis*Vector3(-0.74,0.24,0.31)
				span = 4.45
			"panel":
				target = craft.latch.global_position+craft.basis.z*0.25
				span = 2.92
		span *= maxf(1.0,1.48/size.aspect())
	elif walking:
		var who := local_seat
		var at: Vector3 = walkers[who].position
		var suit: Dictionary = state.suits[who]
		var point := Vector3(suit.tx,suit.ty+craft.height*0.5-Spacewalk.HATCH,suit.tz)
		if suit.station=="site" and s.work.kind=="kite" and craft.equipment:
			point = craft.to_local(craft.equipment.relay.to_global(Vector3(0,-0.05,0.315)))
		var weight := smoothstep(0.12,1.92,suit.range)
		target = craft.basis*point.lerp(at,lerpf(0.42,1.0,weight))
		span = 4.38+0.97*weight
		var angle := 0.26 if suit.station=="desk" else -0.33
		if s.work.kind=="kite":
			angle += PI*smoothstep(-1.6,1.6,-at.z)
		if Yard.docked(s.ops):
			# Look across the work rather than into the back of a helmet.
			# Each astronaut can still roll and orbit the camera freely.
			var rig: bool = suit.station=="rig"
			angle = -0.97 if rig else -0.62
			if suit.station=="inspect": angle = -0.33
			if suit.station=="beam": angle = -0.56 if suit.pad==0 else 0.56
			span = (3.99+1.28*weight)*maxf(1.0,1.2/size.aspect())
			var wide := 1.0-smoothstep(0.42,0.84,zoom)
			if "fit" in s.ops:
				var work := Yard.frame(s.ops.fit.kind)+Vector3.UP*(craft.height*0.5-Spacewalk.HATCH)
				if suit.station in ["beam","beam_bolt","install"]: work = point
				target = target.lerp(craft.basis*work,wide*0.65)
			if suit.coupled:
				target = craft.basis*at.lerp(point,0.40)
				span = maxf(span,4.2+at.distance_to(point)*1.44)
		elif suit.station=="meet":
			target = craft.basis*point.lerp(at,0.19+weight*0.81)
			angle = -0.22
			span = 5.42
		elif at.length()<8.0:
			# Zooming out surveys a fixed area of the ship. A remote suit
			# can never pull the local player's lens or change its scale.
			var wide := (1.0-smoothstep(0.53,0.86,zoom))*(1.0-smoothstep(4.0,8.0,at.length()))
			var focus := Vector3(-0.2,-0.41,-0.39) if s.work.kind=="kite" else Vector3(0.50,0,0.65)
			target = target.lerp(craft.basis*focus,wide)
		home_frame = Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,-0.13)
		# Keep the purpose-built shot for a guided approach, a tool in
		# use or a shared load. In free flight, follow the local visor
		# through complete rolls. The animated helmet nod never steers.
		if view_mode=="horizon" and free_pack(s,suit):
			suit_chase = true
			home_frame = Spacewalk.visor_frame(visor_aim) if visor_aim is Quaternion else Spacewalk.flight_frame(suit)
			if not glance.is_zero_approx():
				home_frame *= Basis(Vector3.UP,glance.x)*Basis(Vector3.RIGHT,glance.y)
			var shoulder := Vector3(0.76,0.25,0) if mouse_flight else Vector3(0.67,0.16,0)
			shoulder /= maxf(1,zoom)
			target = craft.basis*(at+home_frame*shoulder)
			span = (4.12 if mouse_flight else 4.92)*maxf(1.0,1.10/size.aspect())
	elif not s.lander.is_empty():
		span = lerpf(12.55,14.4,smoothstep(3,60,m.alt))
		var gap := operations.gap
		if gap.length()<50.0:
			var follow := 1.0-smoothstep(25,50,gap.length())
			var view := rotation_frame if view_mode=="free" else home_frame
			# When the jets move Lark below the return ship the pair is
			# taller than it is wide. Fit the projected separation, even
			# on portrait displays, until the camera follows Lark alone.
			var extent := maxf(absf(gap.dot(view.y)),absf(gap.dot(view.x))/size.aspect())
			var room := (4.1+0.52*extent)/tan(deg_to_rad(camera.fov)*0.5)+0.48*absf(gap.dot(view.z))
			span = lerpf(span,maxf(span,maxf(room,10.2+1.14*gap.length())),follow)
			target = gap*0.52*follow
		target.y -= 0.20*(1.0-smoothstep(0.0,4.0,m.alt))
		var lunar_frame := Basis(Vector3.UP,0.34) * Basis(Vector3.RIGHT,-clampf(pitch,0.155,0.96))
		home_frame = home_frame.slerp(lunar_frame,smoothstep(0.0,5.5,s.time-s.lander.parked.time))
		if "release" in s.lander:
			var drift := smoothstep(0.0,3.8,s.time-s.lander.parked.time)
			span = lerpf((craft.height+Rig.Size.LARK_FORE)*2.45,span,drift)
			target = (gap+craft.basis.y*(Rig.Size.LARK_FORE*0.5)).lerp(target,drift)
	elif operations.module and operations.module.visible and "spent" in s.ops and not s.ops.spent.is_empty():
		var past: float = s.time-s.ops.spent.time
		var weight := 1.0-smoothstep(2.0,10.0,past)
		target = operations.module.position*(0.48*weight)
		span = lerpf(span,10.2+1.14*operations.module.position.length(),weight)
		home_frame = home_frame.slerp(Basis(Vector3.UP,0.34)*Basis(Vector3.RIGHT,-clampf(pitch,0.155,0.96)),weight)
	elif Recovery.capsule(s):
		var main := Recovery.inflation(s, "mains")
		var drogue := Recovery.inflation(s, "drogue")
		var fall := 0.0 if landing.splash_at < 0 else smoothstep(0.0,4.6,time_seen - landing.splash_at)
		var approach := 1.0-smoothstep(1.0,34.0,m.alt)
		var open := drogue*(1.0-fall)*(1.0-0.77*approach)
		var hot := smoothstep(0.004,0.12,s.recovery.heat)
		span = lerpf(9.7+hot*5.7,lerpf(22.0,42.0,main),open)
		target = craft.basis*Vector3.UP*(lerpf(4.6,9.7,main)*open+hot*1.52)
		if "lander" in s.ops.kits and not s.ops.lander_gone:
			# Keep both ends of a returning stack in view as the bare pod
			# slips out from between the lander and the service stage.
			span = lerpf(26.0,span,smoothstep(1.0,4.0,s.time-s.recovery.released))
		home_frame = Basis(Vector3.UP, -0.25) * Basis(Vector3.RIGHT, -maxf(pitch,0.14))
	elif s.mode == "pad" or m.alt < 150:
		home_frame = Basis(Vector3.UP, -0.44) * Basis(Vector3.RIGHT, -0.085)
		span = maxf(span, 20.0)
	elif s.mode == "ascent":
		span *= 1.04
	elif s.ops.state!="" and not operations.gap.is_zero_approx():
		var harbor: bool = s.ops.target in Operations.Rendezvous.PORTS
		var reach := operations.gap
		var wide := maxf(1.0,1.58/size.aspect())
		var bay_mix := 1.0-smoothstep(2.1,10.5,s.ops.gap) if not harbor else 0.0
		if harbor:
			# Move continuously from the station silhouette to the actual
			# gap. Leave both faces visible through spring compression.
			var near := 1.0-smoothstep(7.5,31.0,s.ops.gap)
			var tip := craft.basis.y*craft.docking_height()
			target = ((reach+Vector3.RIGHT*11.4)*0.438).lerp((reach+tip)*0.5,near)
			var span_wide := maxf(47.0,(reach.length()+20.0)*1.09)
			var span_dock := 3.18+1.34*(reach-tip).length()
			span = lerpf(span_wide,span_dock,near)*wide
			home_frame = Basis(Vector3.UP,lerpf(-0.47,-0.18,near))*Basis(Vector3.RIGHT,-0.22)
			if s.ops.target=="waystation" and s.ops.state in ["docked","releasing","backing"]:
				var stock: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
				var extension := 1.0 if stock.get("truss",false) else 0.0
				if s.ops.get("fit",{}).get("kind")=="truss" and s.ops.fit.stage=="deploy":
					extension = smoothstep(0.0,0.72,(s.time-s.ops.arm_at)/Yard.UNFOLD)
				var habitat := 1.0 if stock.get("depot",false) else 0.0
				if s.ops.get("fit",{}).get("kind")=="loft" and s.ops.fit.stage=="deploy":
					habitat = smoothstep(0.0,0.72,(s.time-s.ops.arm_at)/Yard.UNFOLD)
				var separation: float = s.ops.gap if s.ops.state=="backing" else 0.0
				var out := smoothstep(0.0,28.0,separation)
				target = reach*lerpf(0.62+habitat*0.14,0.5,out)+Vector3.FORWARD*0.38
				span = (17.6+habitat*1.3+extension*5.7+separation*1.28)*wide
				home_frame = Basis(Vector3.UP,2.77)*Basis(Vector3.RIGHT,-0.48)
			if s.ops.door_at>=0.0:
				var opening := smoothstep(0.0,Rig.Modules.Payload.DOOR_TIME,s.time-s.ops.door_at)
				bay_mix = opening if s.ops.open else 1.0-opening
		else:
			target = reach*0.38+Vector3.UP*0.65
			span = maxf(11.9,(reach.length()+4.0)*1.12)*wide
			home_frame = Basis(Vector3.UP,0.31)*Basis(Vector3.RIGHT,-0.45)
		if bay_mix>0 and craft.equipment.box:
			var bay := craft.equipment.box
			var transfer := 0.0
			if s.ops.operation=="unload":
				transfer = smoothstep(0.47,1.0,(s.time-s.ops.arm_at)/Rig.Modules.Payload.ARM_TIME)
			elif s.ops.delivered:
				transfer = 1.0
			span = lerpf(span,(6.36+1.38*transfer)*wide,bay_mix)+sin(PI*bay_mix)*5.8
			target = target.lerp(bay.to_global(Vector3(-0.15,0.89+transfer*2.37,1.15)),bay_mix)
			home_frame = home_frame.slerp(Basis(Vector3.UP,2.79)*Basis(Vector3.RIGHT,0.61),bay_mix)
	elif s.ops.open or (not operations.sat_offset.is_zero_approx() and operations.sat_offset.length()<16):
		var reach := operations.sat_offset.limit_length(16)
		target = reach*0.46
		span = 10.6+reach.length()*0.72
		home_frame = Basis(Vector3.UP,2.34)*Basis(Vector3.RIGHT,-0.43)
	# A human drag takes precedence through every stage and frame transition.
	if view_mode == "horizon":
		if suit_chase and (visor_aim is Quaternion or not glance.is_zero_approx()):
			# Mouse movement changes the lens this frame. Only the suit
			# has inertia. Keep the pack beside the sight during the slew.
			rotation_frame = home_frame
			last_target = target
		elif walking and last_span>0:
			var response := 1.0-exp(-dt*(19.0 if suit_chase else 10.0))
			rotation_frame = rotation_frame.slerp(home_frame,response).orthonormalized()
		else:
			rotation_frame = home_frame
	elif view_mode == "sun":
		# Aster stays close to the system's equatorial plane. Project its
		# pole onto the lens to carry roll continuously across local zenith.
		var north := local_up.transposed() * Vector3.BACK
		var right := -north.slide(sun).normalized()
		var solar_frame := Basis(right, (-sun).cross(right), -sun)
		rotation_frame = solar_frame * Basis(Vector3.UP, -0.228) * Basis(Vector3.RIGHT, -0.077)
	if last_span < 0.0:
		last_span = span
		last_target = target
	var weight := 1.0 - exp(-dt * 3.2)
	last_span = lerpf(last_span, span, weight)
	last_target = last_target.lerp(target, 1.0 - exp(-dt * (14.0 if walking else 7.0)))
	var frame := craft.basis * rotation_frame if walking and view_mode != "sun" else rotation_frame
	camera.basis = frame
	camera.position = last_target + frame.z * (last_span / zoom)
	if suit_chase:
		# Turning away from a nearby hull can put the camera behind it.
		# Leave room for the pack and its jets in front of the near plane.
		camera.near = maxf(0.033,last_span/zoom-(1.14 if mouse_flight else 0.64))
	if not s.lander.is_empty() and m.alt<42.0 and camera.position.y<-m.alt-1.10:
		camera.position.y = -m.alt-1.10
		camera.basis = Basis.looking_at(last_target-camera.position,frame.y)
	if shake and not walking and not s.impacted and state.rate == 1 and s.body == Orbit.HOME and m.alt < Orbit.AIR:
		buffet(s,m,frame)


func buffet(s: Dictionary, m: Dictionary, frame: Basis) -> void:
	# All disturbance is applied after framing. Neither player orientation
	# nor the vessel's attitude integrator ever receives camera noise.
	var level := 0.0
	if Recovery.capsule(s):
		level = smoothstep(0.024,0.17,s.recovery.heat)
		if landing.splash_at >= 0:
			level = 0.47*exp(-5.4*(time_seen-landing.splash_at))
	else:
		var pressure: float = Recovery.density(m.alt)*m.speed*m.speed*0.5
		level = 0.19*smoothstep(240,1390,pressure)+0.23*sqrt(s.throttle)*(1.0-smoothstep(0,43,m.alt))
	if level <= 0.0001:
		return
	var t := time_seen
	var pitch_noise := sin(t*37.4)+0.63*sin(t*58.81+1.79)+0.34*sin(t*14.15)
	var yaw_noise := cos(t*31.7)+0.49*sin(t*57.17)+0.41*cos(t*16.42)
	var roll_noise := sin(t*11.05+0.69*sin(t*5.0))+0.55*sin(t*18.6)
	camera.basis = frame*Basis.from_euler(Vector3(pitch_noise*0.0025,yaw_noise*0.0019,roll_noise*0.0058)*level)
	camera.position += frame*Vector3(0.009*yaw_noise,0.007*pitch_noise,0.026*roll_noise)*level


func stage_visuals(state: Dictionary, altitude: float) -> void:
	var s: Dictionary = state.vessel
	if (s.mode in ["pad","spool"] or s.time - s.get("release_at",-1.0) < 45.0) and altitude < 180.0 and s.stage == 0:
		if not is_instance_valid(pad):
			pad = LaunchSite.new()
			add_child(pad)
			var shape := Assembly.geometry(state.design)
			var pair := Assembly.kit(state.design, "radial")
			pad.assemble(craft.height,shape.offset,pair.get("diameter",0.0)*0.5)
		pad.position = Vector3(-s.y,-altitude-craft.height/2.0-0.18,s.z)
		var elapsed: float = 0.0 if s.mode == "pad" else s.time-s.get("release_at",0)+Vehicle.HOLD
		pad.update_site(elapsed,altitude,sun,time_seen,camera.basis)
	elif is_instance_valid(pad):
		pad.free()
	var pieces: Dictionary = state.get("detached",{})
	for key: String in discarded.keys():
		if key not in pieces:
			discarded[key].free()
			discarded.erase(key)
			if key in impacts:
				impacts[key].free()
				impacts.erase(key)
	for key: String in pieces:
		var p: Dictionary = pieces[key]
		if key not in discarded:
			discarded[key] = build_piece(state,p)
		var rig: Rig = discarded[key]
		var age: float = maxf(0.0,p.at-p.released)
		var position_m := local_up.transposed()*Vector3(p.x-s.x,p.y-s.y,p.z-s.z)
		var spin: float = {"left":0.19,"right":-0.19,"fore":-0.095}.get(p.kind,0.15)
		var axis := Basis(Vector3.UP,p.heading)*Basis(Vector3.BACK,p.pitch-PI*0.5)
		rig.basis = axis*Basis(Vector3.BACK,spin*age)*Basis(Vector3.UP,0.056*age)
		rig.position = position_m
		if p.impact<0.0: continue
		rig.visible = false
		if p.body!=Orbit.HOME: continue
		if key not in impacts:
			var splash := RecoveryRig.WaterImpact.new()
			add_child(splash)
			splash.scale = Vector3.ONE*clampf(Orbit.speed(p)/23.0,1.0,5.0)
			impacts[key] = splash
		impacts[key].position = position_m
		impacts[key].burst(maxf(0.0,p.at-p.impact))


func build_piece(state: Dictionary, p: Dictionary) -> Rig:
	var rig := Rig.new()
	add_child(rig)
	var design: Dictionary = state.design
	var stage := int(p.stage)
	if p.kind=="fore":
		forward_debris = rig
		rig.build(design,1,false)
		rig.animate_systems(state.vessel,time_seen)
		return rig
	debris = rig
	if p.kind in ["left","right"]:
		var booster := Assembly.kit(design,"radial")
		var unit := rig.side_unit(booster,-1 if p.kind=="left" else 1)
		unit.position.y = -0.5*(booster.length+1.15+1.08)
		return rig
	var first: int = 2 if p.kind=="service" else state.stages[stage+1].part_count
	var lower: Array = design.parts.slice(first,state.stages[stage].part_count)
	var released := {"parts":lower}
	if p.kind=="service": released.kits = design.kits
	rig.build(released,lower.size(),false)
	if rig.equipment: rig.equipment.animate(state.vessel)
	if p.kind=="core":
		var sleeve := Node3D.new()
		rig.add_child(sleeve)
		sleeve.position.y = rig.height*0.5+1.15
		rig.shroud(sleeve,1.15,lower[0].get("finish","Porcelain"),maxf(0.90,Assembly.width_m(design.parts[first-2])*0.5))
	return rig
