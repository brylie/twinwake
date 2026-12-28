# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/outpost.gd"
## Portrait field demonstration. Two actual peers work from a fresh lab.
## Instrument strips use live measurements. The cuts skip walks and two
## repeated fitting passes, still performed by the ordinary tool controls.
const Soil := Tools.Soil


class DigOverlay extends FieldOverlay:
	var shot := ""

	func meter(box: Rect2, amount: float, tint: Color) -> void:
		draw_rect(box,Color("3b536d"))
		draw_rect(Rect2(box.position,Vector2(box.size.x*clampf(amount,0,1),box.size.y)),tint)


	func badge(y: float, info: String, tint: Color) -> void:
		plate(Rect2(34,y,655,69),INK)
		line(Vector2(60,y+48),info,36,tint,true,605)


	func _draw() -> void:
		super()
		if state.is_empty(): return
		var site: Dictionary = state.vessel.expedition
		var r: Dictionary = site.rover
		var y := HEADER+HERO-168
		if split:
			badge(HEADER+31,"01    TRAIL    /    %.1f m/s" % absf(r.speed),GOLD)
			var w: Dictionary = site.walkers["2"]
			var progress := minf(1.0,w.age/Tools.SECONDS.level) if site.build.stage=="plan" else 1.0
			badge(HEADER+PANE+MIDDLE+31,"02    SURVEY    /    %d%%" % roundi(100*progress),SEA)
		elif shot in ["cut","close","full","back","tip"]:
			plate(Rect2(36,y,1008,125),INK)
			var mass := Soil.in_bin(r)
			var tint := SEA if r.hopper>=Soil.PAD or shot=="tip" else GOLD
			line(Vector2(63,y+55),"Hopper    %.0f / %.0f kg" % [floorf(mass),Soil.HOPPER],38,CREAM,true,490)
			var note := "Trail    %.0f kg" % Rover.mass(r)
			if shot=="tip":
				note = "Transfer    %d%%" % floori(100*(1.0-r.unload/Soil.TIP)) if r.unload>0 else "At press    %.0f kg" % site.regolith.kg
			elif shot=="back": note = "Beacon    %.1f m" % Rover.position(r).distance_to(Ground.site_at(site.site))
			line(Vector2(552,y+55),note,38,tint,true,462,HORIZONTAL_ALIGNMENT_RIGHT)
			meter(Rect2(64,y+81,951,15),mass/Soil.HOPPER,tint)
			var x := 64+951*Soil.PAD/Soil.HOPPER
			draw_rect(Rect2(x-3,y+69,6,39),CREAM)
		elif shot in ["laying","rail","fixed"]:
			plate(Rect2(36,y,1008,125),INK)
			var b: Dictionary = site.build
			for i in 2:
				var portion: float = 1.0
				if b.stage=="pave" and i not in b.laid: portion = Tools.block_feed(b.feed[i])
				var x := 64.0+497*i
				var tint := GOLD if i==0 else SEA
				var letter := "A" if i==0 else "B"
				line(Vector2(x,y+53),"Side %s     %d / 6 blocks" % [letter,floori(portion*6)],38,tint,true,454)
				for j in 6:
					meter(Rect2(x+j*77,y+75,66,21),portion*6-j,tint)


func compose(tag: String, t: float, lens: Vector3, sweep: float, pair: bool) -> void:
	(slate as DigOverlay).shot = tag
	var r: Dictionary = e.rover
	if pair:
		for i in 2:
			var scene := views[i].scene
			scene.size = Vector2i(SIZE.x,PANE)
			scene.update_world(host.state if i==0 else guest.state,frame*STEP)
			var site := scene.operations.site
			if i==0:
				var target := Vector3(r.x,r.h+0.97,r.z+0.59)
				focus_on(scene,site,target,Vector3(1.12,0.27,5.57),-t*0.52)
			else:
				var p := Walk.position(e.walkers["2"]).lerp(Tools.point(e,"level",1),0.38)
				focus_on(scene,site,site.ground.point(p,0.86),Vector3(-1.04,0.22,4.14),0.41*t)
		slate.state = host.state
		slate.queue_redraw()
		return
	if tag in ["cut","close","full","back","tip"]:
		focus = Rover.position(r)+Vector2(0,0.61)
		alt = 0.94
		if tag=="close":
			focus += Vector2(0,0.69)
			alt = 0.43
		if tag=="back": focus.y -= 0.63
		if tag=="tip":
			focus += Vector2(0.82,0.12)
			alt = 0.88
	if tag=="rail":
		focus = Tools.point(e,"driver",0).lerp(centre+Plan.offset(e.layout,"habitat"),0.08)
		alt = 0.55
	super.compose(tag,t,lens,sweep,pair)


func controls(tag: String, tick: int) -> void:
	if tick%6: return
	if tag=="survey":
		if tick==0: do_work(1,"lower_drum")
		if tick>=12 and e.build.stage=="plan":
			input_to(2,{"op":"use_tool","tool":"level","index":1})
		if tick<18: return
	if tag in ["survey","cut","close","full"]:
		input_to(1,{"op":"drive_rover","turn":0,"gas":-1,"brake":false})
	elif tag=="back":
		input_to(1,Driver.steer(e.rover,centre,3.54))
	elif tag=="tip":
		if tick==0: do_work(1,"tip_hopper")
	elif tag in ["laying","rail","fixed"]:
		for i in 2:
			if e.build.stage!="pave" or i in e.build.laid: continue
			if i==1 and tag=="laying" and tick<12: continue
			input_to(i+1,{"op":"use_tool","tool":"lay","index":i})
	else:
		super.controls(tag,tick)


func collect() -> void:
	chapter("Dig and survey together")
	slate.module = "Sunrise Shelf"
	input_to(2,{"op":"plan_site","kind":"habitat","revision":0,"spec":[7.5,-3.0,-PI/4]})
	do_work(2,"step_out")
	check(Hiker.go(pilot.host,2,Tools.point(e,"level",1,true)),"Surveyor at the footprint")
	skip(0.36)
	await take("survey",108,1.0,"One rover, two jobs","Lower the drums while a partner levels the pad.")
	check(e.build.stage=="pave" and e.rover.hopper>0,"Separate jobs overlap")
	slate.module = "Trail   /   Oru"
	slate.model = "R    /    BUCKET DRUMS"
	await take("cut",72,0.80,"Reverse into loose regolith","The soil under the site stays undisturbed.",Vector3(0.61,0.32,6.45),-0.44)
	slate.model = "½ SPEED   /   CUTTING"
	await take("close",78,0.50,"Cut a shallow layer","The drums collect soil as the wheels roll.",Vector3(-0.2,0.127,3.17),0.70)
	slate.model = "FULL LOAD   /   180 kg"
	await take("full",69,1.0,"The drums lift when full","Extra mass increases the braking distance.",Vector3(0.57,0.395,6.29),0.66)
	check(e.rover.hopper==Soil.HOPPER and e.rover.speed==0,"Stowed with a full load")
	chapter("Bring the soil to the press")
	slate.model = "W    /    RETURN"
	await take("back",217,1.0,"Drive back to the beacon","Brake inside the unloading circle.",Vector3(1.64,0.51,9.78),-1.42)
	check(Soil.issue(e,"tip_hopper")=="","Reach the feeder "+Soil.issue(e,"tip_hopper"))
	slate.model = "F    /    UNLOAD"
	await take("tip",127,0.8,"Tip the hopper","The covered feeder takes soil to the press.",Vector3(1.41,0.36,8.52),-0.96)
	check(e.regolith.kg==180 and e.rover.hopper==0,"Unload once")
	do_work(1,"step_out")


func blocks() -> void:
	chapter("Solar firing")
	slate.module = "Solar press"
	hike("sinter")
	focus = centre+Ground.STORES+Vector2(0,0.41)
	alt = 1.06
	slate.model = "F    /    HEAT TO 1 050 °C"
	await fit("sinter","heating",132,"Fire two 60 kg charges","Each suit releases F in its own teal band.",Vector3(-0.26,0.218,8.55),0.49)
	check(e.regolith.kg==60 and e.build.fired.size()==2,"Exactly 120 kg fired")
	slate.model = "SIX BLOCKS   /   48 kg"
	focus.x -= 0.74
	alt = 0.92
	await fit("lift","carryout",84,"Lift a stack each","Screening leaves 12 kg of coarse rock per batch.",Vector3(0.40,0.26,5.5),-0.59)
	check(e.walkers["1"].bundle==0 and e.walkers["2"].bundle==1,"Two stacks in hand")
	slate.model = "G    /    SET DOWN"
	await take("carry",65,1.0,"Carry the stacks to the site","Set a stack down to hand it to your partner.",Vector3(-0.48,0.27,8.67),0.41)
	for seat in [1,2]: input_to(seat,Hiker.stride(Vector2.ZERO))
	skip(0.81)
	hike("lay")
	if failed: return
	chapter("Twelve local footings")
	slate.module = "Habitat"
	slate.model = "F    /    FEED THE RAILS"
	focus = centre+Plan.offset(e.layout,"habitat")
	alt = 0.65
	await take("laying",69,0.90,"Lay both sides together","The feed holds your place if you let go.",Vector3(-1.0,0.76,14.58),0.28)
	slate.model = "½ SPEED   /   SIDE A"
	await take("rail",128,0.50,"Seat each block","The guides carry each block to its own shoe.",Vector3(-1.01,0.31,3.98),-0.69)
	focus = centre+Plan.offset(e.layout,"habitat")
	alt = 0.56
	slate.model = "LOCAL FOOTINGS   /   96 kg"
	await take("fixed",113,1.0,"Finish the ring","The anchor sockets open when both sides hold.",Vector3(-0.49,1.036,14.36),-0.56)
	check(e.build.stage=="anchor" and e.regolith.pads==["habitat"],"Local habitat pad")


func imported() -> void:
	chapter("Install the hardware from Ardin")
	slate.model = "ANCHORS   /   A + B"
	await fit("driver","torque",62,"Tighten both anchors","Release each driver in the teal band.",Vector3(-1.05,0.39,13.89),0.32)
	check(e.build.stage=="frame","Anchors released the frame")
	alt = 1.56
	slate.model = "ARDIN   /   PRESSURE HULL"
	await take("ribs",116,1.0,"Raise the imported frame","Only the footings came from Oru.",Vector3(-0.73,0.42,14.75),0.56)
	hike("take")
	for i in 2: check(Hiker.work(pilot.host,i+1,"take",i),"Collect imported case")
	for j in Tools.STOPS:
		hike("mount")
		if j==0:
			slate.model = "ARDIN   /   EQUIPMENT"
			await fit("mount","hardware",133,"Fit the rails and guides","The pallet carries electronics and fittings.",Vector3(0.43,0.53,13.88),-0.92)
		else:
			for i in 2: check(Hiker.work(pilot.host,i+1,"mount",i),"Fit remaining hardware")
		check(e.build.courses==[j+1,j+1],"Finish the current fittings")
		if failed: return
	await complete("habitat")
	if failed: return
	check(e.regolith.kg==60 and e.project=="grid","Bank one batch for power and ice")
	slate.module = "Sunrise Shelf"
	slate.model = "AT THE PRESS   /   60 kg"
	focus = centre+Plan.offset(e.layout,"habitat")*0.76
	alt = 1.56
	await take("home",123,1.0,"One habitat, one load","60 kg stays at the site for the next build.",Vector3(-1.43,0.45,17.2),1.05)


func begin() -> void:
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output folder")
	film_name = "From regolith to a habitat on Oru"
	slate.free()
	slate = DigOverlay.new()
	layout()
	await simulator("builder")
	if not failed: await collect()
	if not failed: await blocks()
	if not failed: await imported()
	if failed: return
	await close_crew()
	if not stills: check(soundtrack.save(folder,frame),"Synchronized effects")
	metadata()
	print(frame," paired frames: ",int(failed)," failures")
	quit(1 if failed else 0)
