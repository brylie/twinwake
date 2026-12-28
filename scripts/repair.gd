# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## A single exterior shot of a real two-seat repair. The only override
## is the camera. Each action goes through its seat's normal commands.
const Pilot := preload("res://tests/pilot.gd")
const Space := preload("res://game/world/space.gd")
const Work := Pilot.Flight.Maintenance
const Effects := preload("res://game/ui/effects.gd")
const MovieAudio := preload("res://scripts/movie_audio.gd")
const FRAMES := 735
const STEP := 1.0/30
const STILLS := {15:"hatch",67:"flight",121:"approach",199:"carry",239:"engaged",
	300:"supported",357:"turn",420:"flush",449:"remove",473:"belt",552:"leave",724:"clear"}
var pilot := Pilot.new()
var space := Space.new()
var audio := Effects.new()
var soundtrack := MovieAudio.new()
var directory := ""
var stills := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass an output folder after --")
		quit(1)
		return
	directory = args[0]
	stills = "stills" in args
	preload("res://tests/offscreen.gd").setup(self)
	film.call_deferred()


func command(frame: int) -> void:
	var w: Dictionary = pilot.f.s.work
	match frame:
		24: pilot.act("approach",{},2)
		192: pilot.act("inspect",{},2)
		201: pilot.act("reserve_power")
		222: pilot.act("fit_tool",{},2)
		312: pilot.act("brace")
		434: pilot.act("remove_tool",{},2)
		476: pilot.act("restore_power")
		501: pilot.act("board")
		534: pilot.act("board",{},2)
	if frame>=244 and frame<=414 and not w.fastened:
		if frame%3==0: pilot.act("drive",Pilot.Tools.pulse(w))
		if frame>=319 and Work.error(w).length()<=Work.MAX_LOAD:
			var to := smoothstep(319,401,frame)
			pilot.act("turn_tool",{"value":minf(w.stroke+0.045,to)},2)


func photograph(frame: int) -> void:
	var hub := space.craft.equipment.hinge_lock.global_position
	var follow := smoothstep(72,191,frame)
	var close := smoothstep(173,262,frame)*(1-smoothstep(405,468,frame))
	var out := smoothstep(469,538,frame)
	var finish := smoothstep(624,734,frame)
	var center := Vector3(-1.48,0.93,0.86).lerp(Vector3(0.23,0.011,0.21),follow)
	center = center.lerp(Vector3(0.15,0.031,0.09),close).lerp(Vector3(-0.74,0.36,0.48),out)
	center = center.lerp(Vector3(-0.39,0.0,0.1),finish)
	var span := lerpf(5.78,2.78,follow)
	span = lerpf(lerpf(lerpf(span,1.36,close),5.45,out),2.71,finish)
	var yaw := lerpf(-0.15,-0.46,follow)+0.25*smoothstep(235,429,frame)
	yaw = lerpf(lerpf(yaw,0.58,out),0.17,finish)
	var pitch := lerpf(-0.22,-0.088,close)-0.07*finish
	var view := space.craft.basis*Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
	space.camera.basis = view
	space.camera.position = hub+space.craft.basis*center+view.z*span
	space.update_sky(pilot.f.s,true)


func film() -> void:
	pilot.check(DirAccess.make_dir_recursive_absolute(directory)==OK,"Frame folder")
	pilot.basics()
	pilot.launch("eva")
	pilot.act("power")
	pilot.host.advance(2.65)
	pilot.act("eva")
	pilot.act("eva",{},2)
	pilot.act("approach")
	pilot.host.advance(4.5)
	root.add_child(space)
	space.start(Vector2i(1280,720) if stills else Vector2i(1920,1080))
	var monitor := TextureRect.new()
	monitor.texture = space.get_texture()
	monitor.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	monitor.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(monitor)
	monitor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	space.local_seat = "2"
	audio.enabled = not stills
	root.add_child(audio)
	soundtrack.listen(audio)
	# Resolve sky and visor viewport textures before recording.
	for warm in range(4):
		space.update_world(pilot.host.snapshot(),(warm-4)*STEP)
		photograph(0)
		await process_frame
		await RenderingServer.frame_post_draw
	for frame in range(FRAMES):
		command(frame)
		if pilot.failures: break
		pilot.host.advance(STEP)
		if stills and frame%3!=0 and frame not in STILLS: continue
		var state := pilot.host.snapshot()
		space.update_world(state,frame*STEP)
		photograph(frame)
		if not stills: soundtrack.append(state)
		await process_frame
		await RenderingServer.frame_post_draw
		if frame not in STILLS and stills: continue
		var pixels := space.get_texture().get_image()
		if frame in STILLS:
			print(frame," ",STILLS[frame])
			pilot.check(pixels.save_png(directory.path_join(STILLS[frame]+".png"))==OK,"Save still")
		if not stills: pilot.check(pixels.save_jpg(directory.path_join("%05d.jpg" % frame),0.967)==OK,"Movie frame")
	pilot.check(pilot.f.eva.suits.is_empty() and pilot.f.s.work.tested,"Both crew aboard")
	pilot.check(is_zero_approx(space.craft.equipment.wings[5].rotation.z),"Wing flat")
	pilot.check(not space.walkers["2"].visible and not space.walkers["2"].gear.is_visible_in_tree(),"Bare hinge")
	if not stills: pilot.check(soundtrack.save(directory,FRAMES),"Synchronized effects")
	print(FRAMES," repair frames: ",pilot.failures," failures")
	quit(1 if pilot.failures else 0)
