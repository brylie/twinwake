# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Exercise the same sky, observation camera and cloud buffer used in play.
## Requires a graphics device. Includes fixed atmospheric and orbital views.
const Space := preload("res://game/world/space.gd")
const Session := preload("res://game/model/session.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Solar := preload("res://game/model/solar.gd")
const Skywatch := preload("res://game/model/skywatch.gd")
var output := OS.get_temp_dir().path_join("weather-%d" % OS.get_process_id()) if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
var scene := Space.new()
var session := Session.new()
var state: Dictionary
var parking: Dictionary
var failures := 0


func _initialize() -> void:
	preload("res://tests/offscreen.gd").setup(self)
	exercise.call_deferred()


func view_at(seconds: float) -> void:
	state.vessel.merge(Orbit.after(parking, seconds),true)
	scene.update_world(state,Time.get_ticks_msec() / 1000.0)


func settle() -> void:
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw


func capture(label: String) -> Image:
	await settle()
	var image := scene.get_texture().get_image()
	if image.save_png(output.path_join(label + ".png")) != OK:
		failures += 1
	return image


func seek(longitude: float) -> float:
	var a := Orbit.metrics(parking)
	var seconds: float = fposmod(longitude - a.angle, TAU) * a.period / TAU
	for i in range(4):
		var next := Orbit.metrics(Orbit.after(parking, seconds))
		seconds -= angle_difference(longitude, next.angle) * a.period / TAU
	return seconds


func orbit(title: String, longitude: float, pitch: float, zoom: float, yaw: float = 0.0) -> void:
	var t := seek(longitude)
	scene.view_mode = "surface"
	scene.rotation_frame = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	scene.zoom = zoom
	view_at(t)
	await capture(title)
	print(title, "   T+", snappedf(state.vessel.time,0.1))


func check_motion() -> void:
	# Same instant on the coast. A subpixel camera nudge should move
	# these features smoothly. In particular a screen-space derivative
	# of the full terrain height used to light alternate pixel quads.
	var regions := [Rect2i(36,676,56,57),Rect2i(536,403,127,51),Rect2i(465,279,209,25)]
	var previous: Image
	var changes := [0.0,0.0,0.0]
	var t := seek(0.15)
	scene.view_mode = "surface"
	scene.zoom = 0.70
	for i in range(5):
		scene.rotation_frame = Basis(Vector3.UP,-0.44)*Basis(Vector3.RIGHT,-0.586+i*0.00013)
		view_at(t)
		var current := await capture("fine-motion-%d"%i)
		# The regions above are calibrated for this specific viewport.
		if current.get_size()!=Vector2i(1280,800):
			printerr("FAIL: Motion capture %d requires 1280×800, got %d×%d" % [i,current.get_width(),current.get_height()])
			failures += 1
			return
		if previous:
			for j in range(regions.size()):
				var rect: Rect2i = regions[j]
				var delta := 0.0
				for y in range(rect.position.y,rect.end.y):
					for x in range(rect.position.x,rect.end.x):
						delta += absf(current.get_pixel(x,y).get_luminance()-previous.get_pixel(x,y).get_luminance())
				changes[j] += 255.0*delta/(4.0*rect.get_area())
		previous = current
	print("Mean luma change across ridges and cloud rim ",changes)
	if changes[0]>0.85 or changes[1]>0.65 or changes[2]>1.30:
		printerr("FAIL: Terrain or cloud lighting flickers under slow camera motion")
		failures += 1


func measure_deck(label: String, region: Rect2i, image: Image, next: Image) -> void:
	# Measure the cloud pass before compositing with terrain, stars or plasma.
	# Average signed vertical second differences along 24-pixel runs. Random
	# fine detail cancels out, while coherent alternating light/dark rows add up.
	if image.get_size() != Vector2i(640, 400) or next.get_size() != image.get_size():
		printerr("FAIL: Expected a 640 × 400 cloud buffer for ", label)
		failures += 1
		return
	var sum := 0.0
	var squares := 0.0
	var stripes := 0.0
	var motion := 0.0
	for y in range(region.position.y, region.end.y):
		for start in range(region.position.x, region.end.x, 24):
			var run := 0.0
			for x in range(start, start + 24):
				var value := image.get_pixel(x, y).get_luminance()
				run += image.get_pixel(x, y-1).get_luminance() + image.get_pixel(x, y+1).get_luminance() - 2*value
				sum += value
				squares += value*value
				motion += absf(value - next.get_pixel(x, y).get_luminance())
			stripes += absf(run)
	var area := float(region.get_area())
	var contrast := 255.0 * sqrt(maxf(0.0, squares / area - pow(sum / area, 2)))
	stripes *= 255.0 / area
	motion *= 255.0 / area
	print(label, " cloud stripes ", stripes, ", contrast ", contrast, ", motion ", motion)
	# A blank or uniformly blurred layer must not pass by hiding the stripes.
	if contrast < 5.0 or stripes > 3.0 or motion == 0.0 or motion > 0.32:
		printerr("FAIL: Lost cloud detail, rippled rows or shimmer on ", label)
		failures += 1


func check_decks() -> void:
	var trial := Session.new()
	trial.command(1, {"op":"launch","guided":true,"revision":1})
	trial.command(1, {"op":"ignite"})
	trial.advance(130)
	state = trial.snapshot()
	# Look across a thin cloud bank at 3.5 km, then nudge the pitch by
	# less than a tenth of a cloud-buffer pixel without advancing the clock.
	var r := Orbit.R + 3500.0
	state.vessel.merge({"x":cos(0.008)*r,"y":sin(0.008)*r,"z":0.0,"time":30.0}, true)
	scene.view_mode = "surface"
	scene.zoom = 0.70
	var deck: Image
	for i in 2:
		scene.rotation_frame = Basis(Vector3.UP,-0.44) * Basis(Vector3.RIGHT,-0.34 + i*0.00013)
		scene.update_world(state, 30.0)
		await capture("ascent-horizon-%d" % i)
		var current := scene.cloud_buffer.get_texture().get_image()
		if deck: measure_deck("Ascent", Rect2i(149,149,144,18), deck, current)
		deck = current
	var f := trial.flight
	f.s.merge({"time":1500.0,"x":Orbit.R+6630.0,"y":0.0,"z":0.0,"vx":-162.0,"vy":748.0,"vz":0.0,"panel":"loose"}, true)
	f.s.recovery.phase = "inbound"
	f.control({"op":"retrograde"})
	f.control({"op":"release_pod"})
	for i in 24: f.advance(1.0)
	scene.center_camera()
	scene.shake = false
	var entry := trial.snapshot()
	scene.update_world(entry, f.s.time)
	await capture("entry-horizon")
	deck = scene.cloud_buffer.get_texture().get_image()
	# Release the chase camera before nudging it. Otherwise its automatic
	# horizon adjustment would restore the first angle every frame.
	scene.view_mode = "free"
	scene.rotation_frame *= Basis(Vector3.RIGHT, 0.00013)
	scene.update_world(entry, f.s.time)
	await capture("entry-horizon-nudge")
	measure_deck("Entry", Rect2i(200,212,120,14), deck, scene.cloud_buffer.get_texture().get_image())


func check_lightning() -> void:
	# Aim across a southern storm at night. Choose the top of a pulse,
	# then compare the exact same instant and position with flashes off.
	var sector := 3
	var azimuth := Skywatch.longitude(sector,0.0)
	var begin := seek(azimuth + 0.035)
	var t := begin
	for i in range(225):
		t = begin + i / 60.0
		var clock: float = parking.time + t
		var axis := Skywatch.storm(sector,clock)
		var phase := fposmod(clock*0.31 + axis.dot(Vector3(3.0,13.4,6.1)),1.0)
		if absf(phase-0.079) < 0.003:
			break
	scene.view_mode = "surface"
	scene.rotation_frame = Basis(Vector3.RIGHT, -2.14) * Basis(Vector3.BACK, PI)
	scene.zoom = 0.41
	view_at(t)
	var on := await capture("lightning")
	scene.weather = false
	view_at(t)
	var off := await capture("quiet")
	scene.weather = true
	state.rate = 200
	view_at(t)
	var fast := await capture("warp")
	state.rate = 1
	var bright := 0
	var mismatch := 0
	var peak := 0.0
	for y in range(0,on.get_height(),4):
		for x in range(0,on.get_width(),4):
			var diff := on.get_pixel(x,y).get_luminance() - off.get_pixel(x,y).get_luminance()
			if diff > 0.05:
				bright += 1
			peak = maxf(peak,diff)
			if absf(off.get_pixel(x,y).get_luminance()-fast.get_pixel(x,y).get_luminance()) > 0.01:
				mismatch += 1
	print("Storm T+", state.vessel.time, ", lit samples ", bright, ", peak ", peak, ", accelerated differences ", mismatch)
	if bright < 8 or bright > on.get_width()*on.get_height()/64 or mismatch > 0:
		printerr("Lightning should be local, visible, and suppressed during warp.")
		failures += 1


func exercise() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	print("Weather captures in ", output)
	root.add_child(scene)
	scene.start(root.size)
	var texture := TextureRect.new()
	texture.texture = scene.get_texture()
	texture.size = root.size
	root.add_child(texture)
	session.command(1, {"op":"launch","guided":true,"revision":1})
	session.command(1, {"op":"ignite"})
	session.advance(135)
	session.command(1, {"op":"stage"})
	session.advance(3)
	state = session.snapshot()
	parking = state.vessel.duplicate(true)
	view_at(0.0)
	await settle()
	var start := Time.get_ticks_msec()
	for i in range(75):
		view_at(i/60.0)
		await process_frame
	print("Orbit wall fps ", snappedf(75000.0 / (Time.get_ticks_msec()-start),0.1))
	await orbit("eye", 0.48, -1.07, 0.42)
	await orbit("shelves", 0.12, -0.75, 0.45)
	await orbit("islands", 1.01, -0.83, 0.60, -0.05)
	await orbit("highlands", 1.52, -0.87, 0.52, 0.86)
	await orbit("front", 1.78, -0.54, 0.75)
	await check_motion()
	await orbit("dusk", 2.88, -0.53, 0.73)
	await orbit("aurora", -2.44, -0.40, 0.91, PI)
	await orbit("curtains", -2.24, -0.46, 0.76, 2.98)
	await check_lightning()
	# A wider view later on the same mission, including the moving moon.
	var f := session.flight
	f.control({"op":"plan"})
	f.control({"op":"arm"})
	f.advance(6.0)
	f.vote(1,[1],200)
	f.advance(16.0)
	f.vote(1,[1],200)
	f.advance(4.0)
	state = session.snapshot()
	scene.view_mode = "surface"
	scene.rotation_frame = Basis(Vector3.RIGHT,-PI*0.5)
	scene.zoom = 0.93
	scene.update_world(state,Time.get_ticks_msec() / 1000.0)
	await capture("world")
	await check_decks()
	print("Volumetric weather: ", failures, " failures")
	quit(1 if failures else 0)
