# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Sample the rendered rigid parts throughout their sweeps. Passing at
## zero and full travel alone cannot rule out overlapping intermediate folds.
const Station := preload("res://game/world/waystation.gd")
const Ship := preload("res://game/world/equipment.gd")
const Site := preload("res://game/world/research_site.gd")
const Sequence := Site.Sequence
var checks := 0
var failures := 0
var minimum := INF


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		if failures<8: printerr("FAIL ",message)
		failures += 1


# Separating-axis test in metres. All leaves in a wing share a vertical
# hinge axis. Include the metal rim and backs along with the active cells.
static func separation(a: Transform3D, b: Transform3D, span: float, half_width: float, half_depth: float) -> float:
	var center := Vector3.RIGHT*span*0.5
	var delta := a*center-b*center
	var widest := -INF
	for axis: Vector3 in [a.basis.x,a.basis.z,b.basis.x,b.basis.z]:
		var radius := half_width*(absf(a.basis.x.dot(axis))+absf(b.basis.x.dot(axis)))
		radius += half_depth*(absf(a.basis.z.dot(axis))+absf(b.basis.z.dot(axis)))
		widest = maxf(widest,absf(delta.dot(axis))-radius)
	return widest


func leaves(parts: Array, span: float, pin: float, half_width: float, half_depth: float, where: String) -> void:
	for i in parts.size():
		var a: Transform3D = parts[i]
		check(absf(a.basis.determinant()-1.0)<0.00002,where+" fixed sheet size")
		if i>0:
			var at := Vector3.BACK*(pin if i==1 else -pin)
			var near: Vector3 = parts[i-1]*(Vector3.RIGHT*span+at)
			check(near.distance_to(a*at)<0.00003,where+" hinge centres coincide")
		for j in i:
			var gap := separation(a,parts[j],span,half_width,half_depth)
			minimum = minf(gap,minimum)
			check(gap>0.0001,where+" clearance "+str([i,j,gap]))


func check_arrays(hub: Station, site: Site) -> void:
	var ship := Ship.new()
	ship.solar(2.4)
	var sat := Ship.Asset.new()
	sat.build("imager")
	var platform := hub.relay
	for frame in range(241):
		var t := frame/240.0
		ship.unfold(t)
		sat.extend(t)
		platform.extend(t)
		hub.terminal.unfold(t,t)
		site.unfold(t,56.0)
		for j in 2:
			var side := -1.0 if j==0 else 1.0
			var rack := []
			var array := []
			for i in 3:
				rack.append(ship.wings[3*j+i].transform)
				array.append(hub.terminal.wings[3*j+i].transform)
			leaves(rack,side*0.91,0.057,0.443,0.023,"spacecraft")
			leaves(array,side*1.161,0.103,0.574,0.036,"power truss")
			var root := platform.wings[j].transform
			var middle := root*platform.folds[j*2].transform
			leaves([root,middle,middle*platform.folds[j*2+1].transform],side*0.746,0.024,0.363,0.012,"relay core")
			var wing := site.panels[j].transform
			leaves([wing,wing*site.outer[j].transform],side*0.984,0.071,0.472,0.032,"surface array")
			for d in [-1,1]:
				check(absf((root*Vector3(0,d*0.249,0)).x)>0.26,"clear folded relay drum")
				check(absf((sat.wings[j].transform*Vector3(0,d*0.284,0)).x)>0.35,"clear folded satellite antennas")
	sat.free()
	ship.free()


func check_parts(order: Sequence, label: String) -> void:
	var left := 0
	var right := 0
	for i in order.keys.size():
		if order.keys[i].channel==Sequence.LEFT: left += 1
		if order.keys[i].channel==Sequence.RIGHT: right += 1
	check(left>=3 and right>=3,label+" has independently installed fittings")
	for frame in range(101):
		var t := frame/100.0
		# Deliberately allow one side to finish while the other waits.
		var stages := Vector4(minf(1,5*t),smoothstep(0.2,0.5,t),smoothstep(0.52,0.91,t),smoothstep(0.91,1,t))
		order.show_at(stages)
		for i in order.parts.size():
			var node := order.parts[i]
			var key: Dictionary = order.keys[i]
			var target: Transform3D = key.target
			var age: float = stages[key.channel]
			var on_rail := "track" in key
			var up := 0.0 if "lift" in key else Sequence.RACK_UP
			var present: bool = stages.x>up if on_rail else age>key.start
			check(node.visible==present,label+" only show present parts")
			if not node.visible: continue
			check(node.basis.get_scale().is_equal_approx(target.basis.get_scale()),label+" no inflation")
			if on_rail and age<=key.start and stages.x>=1.0:
				if "lift" in key:
					check(absf(node.position.z)<0.0001 and absf(node.position.x)>0.08,label+" stowed to port or starboard")
				else:
					check(node.position.z<0 and absf(node.position.x)<0.26,label+" stowed at rear")
			elif age>=key.stop:
				check(node.transform.is_equal_approx(target),label+" fixed after install")
			elif key.travel==Vector3.ZERO:
				var hinge: Vector3 = key.pin
				check((node.transform*hinge).distance_to(target*hinge)<0.00002,label+" fixed bearing")
	order.show_at(Vector4(1,1,0,0))
	for i in order.parts.size():
		var channel: int = order.keys[i].channel
		if "track" in order.keys[i]:
			var target: Transform3D = order.keys[i].target
			check(order.parts[i].visible and order.parts[i].transform.is_equal_approx(target)==(channel==Sequence.LEFT),
				label+" one finished side, other panels still racked")
		else:
			check(order.parts[i].visible==(channel in [Sequence.LEFT,Sequence.FRAME]),label+" reconnect at a half-build")


func supported(hub: Station) -> void:
	var order := hub.build_order
	var kit := {"kind":"loft","install":Station.Yard.Install.initial(0.0)}
	for tick in range(1,121):
		hub.stocking(0,[],-1,kit,Station.Yard.Install.RAISE*tick/120.0)
		var count := 0
		for i in order.keys.size():
			var key: Dictionary = order.keys[i]
			if "lift" not in key: continue
			count += 1
			var band := roundi(key.start*3)
			var index: int = 2*band+key.channel-Sequence.LEFT
			var tray: Node3D = hub.trays[index]
			var shelf: Transform3D = tray.transform*hub.slides[2*index+1].transform
			var corner: Vector3 = order.parts[i].transform*Vector3(0,0.331+band*Station.RISE/3,1.255)
			var p := shelf.affine_inverse()*corner
			check(absf(p.y-0.048)<0.0001 and absf(p.x-1.404)<0.207 and absf(absf(p.z)-0.499)<0.084,
				"wall sector supported on lift guide at tick %d %s" % [tick,p])
		check(count==24,"all panels present during lift")
		for j in hub.slides.size():
			var travel: float = hub.slides[j].position.x
			if j%2: travel -= hub.slides[j-1].position.x
			check(absf(travel)<0.361,"captive guide stroke")


func foundation() -> void:
	var carrier := Site.Case.new()
	carrier.build()
	var layout := Site.Plan.default_layout()
	for kind: String in Site.Plan.KINDS:
		var site := Site.Build.new()
		site.make(kind)
		var e := {"project":kind,"phase":"build","layout":layout,"modules":[],"regolith":{"pads":[]},
			"build":{"stage":"pave","feed":[0.0,0.0],"anchors":[],"seams":[],"laid":[],"courses":[0,0]},"walkers":{}}
		var b: Dictionary = e.build
		for i in 2:
			for j in 133:
				var p := j/132.0
				b.feed[i] = p
				site.update(e,10.0)
				carrier.show_blocks(i,p)
				var total := 0
				for tile in carrier.bricks:
					if tile.visible: total += 1
				for index in 12:
					if (index<6)!=(i==1): continue
					var slab := site.slabs[index]
					if not slab.visible: continue
					total += 1
					check(slab.basis.get_scale().is_equal_approx(Vector3.ONE) and slab.position.y>=-0.00001,"Solid slab above the floor")
				check(total==6,"Each block belongs to either the carrier or the track")
				check(not site.flooring[0].visible,"Deck stays clear during placement")
			b.feed[i] = 0.0
			b.laid.append(i)
		e.regolith.pads.append(kind)
		e.build = Site.Build.Work.fresh()
		e.build.stage = "anchor"
		site.update(e,10.0)
		for index in 12:
			var slab := site.slabs[index]
			check(slab.visible and not site.imported[index].visible,"One load-bearing block per shoe")
			check(slab.position.length()<0.00001 and absf(angle_difference(slab.rotation.y,TAU*index/12))<0.00001,"Slab seated under its support")
		e.build.merge({"stage":"frame","anchors":[0,1],"raised_at":10.0},true)
		for j in 43:
			site.update(e,10.0+j/30.0)
			for index in 12:
				var sector := site.flooring[index]
				check(sector.visible and sector.basis.get_scale().is_equal_approx(Vector3.ONE),"Rigid deck")
				if j==42:
					check(sector.position.is_zero_approx() and absf(angle_difference(sector.rotation.y,TAU*index/12))<0.00001,"Final position of floor sector")
				# Adjacent bank sectors need vertical clearance throughout
				# rotation until their angular spans cease to overlap.
				if index==0: continue
				var previous := site.flooring[index-1]
				var angle := absf(angle_difference(sector.rotation.y,previous.rotation.y))
				check(angle>=TAU/12-0.002 or absf(sector.position.y-previous.position.y)>0.043,"No stacked floor intersection")
		e.regolith.pads.clear()
		site.update(e,12.0)
		check(site.imported[0].visible and not site.slabs[0].visible,"Legacy pad keeps the old metal shoes")
		site.free()
	carrier.free()


func clears(panel: Transform3D, leaf: AABB, rack: AABB) -> bool:
	# Both boxes share the X axis at full extension. Test both sets of
	# face normals. A world-space box fills the space under a tilted wing.
	var margin := rack.grow(0.02)
	return not margin.intersects(panel*leaf) or not leaf.intersects(panel.inverse()*margin)


func supply_deck(site: Site) -> void:
	# A common freight order leaves the fuel rack and one lab pallet
	# in place while the crew fires blocks for the greenhouse.
	site.camp = site
	var stage := {"regolith":{"kg":180.0},"phase":"build","placed":-1.0,
		"stock":{"parts":["bench"],"fuel":120.0},"modules":["grid","habitat","crew"]}
	site.show_bin(stage)
	site.field_stock(stage)
	check(site.bin_bars.filter(func(bar): return bar.visible).size()==3,"Three charges under the press")
	check(site.tank.get_parent()==site.energy and site.stores.get_parent()==site.energy,"Stock follows a rotated plant")
	var fuel := site.tank.transform*AABB(Vector3(-0.763,0,-0.448),Vector3(1.526,1.738,0.896))
	var spares := site.stores.transform*AABB(Vector3(-0.747,-0.404,-0.407),Vector3(1.494,0.76,0.814))
	check(not fuel.intersects(spares),"Fuel and freight have separate seats")
	for field: Dictionary in Site.Ground.SITES:
		site.unfold(1,field.tilt)
		for i in 2:
			var wing: Transform3D = site.panels[i].get_parent().transform*site.panels[i].transform
			var leaf := AABB(Vector3(-0.97 if i==0 else 0.012,-0.83,-0.1),Vector3(0.958,1.66,0.142))
			for tray: AABB in [fuel,spares]:
				check(clears(wing,leaf,tray) and clears(wing*site.outer[i].transform,leaf,tray),"Array clears the deck at "+field.name)
				for k in 8:
					var edge := tray.get_endpoint(k)
					check(Vector2(edge.x,edge.z).length()<=Site.Plan.RADIUS.grid,"Stored load within the planned footprint")
	stage.phase = "return"
	stage.regolith.kg = 60.0
	site.show_bin(stage)
	check(site.cargo_pad.visible and site.bin_bars[0].visible and not site.bin_bars[1].visible,"One sealed charge persists without a kit")
	stage.regolith.kg = 0.0
	site.show_bin(stage)
	check(not site.cargo_pad.visible,"Empty site releases the work area")


func _initialize() -> void:
	foundation()
	var site := Site.new()
	site.energy = site.utilities(site)
	site.habitat = site.quarters(site)
	site.laboratory()
	site.greenhouse = site.dome(site)
	var hub := Station.new()
	hub.construct()
	check_arrays(hub,site)
	supply_deck(site)
	check_parts(site.grid,"grid")
	check_parts(site.living,"quarters")
	check_parts(site.botany,"greenhouse")
	check_parts(site.science,"annex")
	check_parts(hub.build_order,"station")
	supported(hub)
	for i in 121:
		hub.stocking(i/120.0,[])
		check(hub.barrel.basis.get_scale().is_equal_approx(Vector3.ONE),"pressure barrel is never resized")
		for bar in hub.cage:
			var distance := (bar.transform*(Vector3.UP*hub.BAR*0.5)-bar.transform*(Vector3.DOWN*hub.BAR*0.5)).length()
			check(absf(distance-hub.BAR)<0.00001,"constant jack length")
	hub.free()
	site.free()
	print(checks," assembly and solar checks, minimum sheet gap %.2f mm: " % (minimum*1000),failures," failures")
	quit(int(failures>0))
