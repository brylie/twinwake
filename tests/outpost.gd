# SPDX-License-Identifier: Apache-2.0
extends SceneTree
const Session := preload("res://game/model/session.gd")
const Outpost := Session.Outpost
const Orbit := Outpost.Orbit
const Ground := Outpost.Ground
const Link := preload("res://game/net/link.gd")
const Archive := Session.Archive
var checks := 0
var failures := 0
var awards := {}


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)


func established(site: int) -> Dictionary:
	var o := Outpost.initial()
	o.site = site
	o.samples = [0,1,2]
	var distance := Orbit.LUNAR_R+15000.0
	o.platform = {"time":4000.0,"body":Orbit.MOON,"x":distance,"y":0.0,"z":0.0,
		"vx":0.0,"vy":sqrt(Orbit.LUNAR_MU/distance),"vz":0.0}
	for id: String in ["grid","habitat","crew","garden"]: o[id] = true
	o.revision = 6
	o.stock = {"food":30.0,"water":70.0,"air":16.0,"power":71.0}
	return o


func duration(o: Dictionary, crop: String, freight: String) -> void:
	var start := o.duplicate(true)
	var report := Outpost.endurance(o,crop,freight)
	check(o==start,"Comparing shipments never changes the ledger")
	var base := o.duplicate(true)
	if freight!="": Outpost.receive(base,Outpost.SUPPLIES[freight])
	var before := base.duplicate(true)
	for i in range(500):
		before = base.duplicate(true)
		if Outpost.shift(base,crop)!="": break
	check(base==before and base.days==report.days,"Full shifts agree with forecast for %d/%s/%s" % [o.site,crop,freight])
	check(Outpost.valid(base,awards),"Ledger remains readable at shortage")
	check(Outpost.forecast(base,crop).short!="","Supply limit freezes the clock")
	check(Outpost.shift(base,crop)!="" and base==before,"No partial ration loss on a failed shift")
	var remedy := {"food":"food","water":"water","air":"mixed","power":"cells"}
	Outpost.receive(base,Outpost.SUPPLIES[remedy[report.limit]])
	check(Outpost.shift(base,crop)=="" and base.days==report.days+Outpost.DAYS,"Replenish and restart")
	check(Outpost.valid(base,awards),"Valid after replenishment")


func invalid_records() -> void:
	var base := established(2)
	for key: String in Outpost.RESOURCES:
		for value: Variant in [-0.01,Outpost.CAPACITY[key]+0.1,NAN,INF,null,"5.0"]:
			var variant := base.duplicate(true)
			variant.stock[key] = value
			check(not Outpost.valid(variant,awards),"Reject bad "+key)
	for change: Dictionary in [{"samples":[0,1]},{"samples":[2,2]},{"days":3},{"days":400},{"site":-1},
			{"crop":"unknown"},{"revision":-1},{"runs":1},{"harvest":4.0},{"grid":false},{"metres":NAN},{"platform":{}}]:
		var variant := base.duplicate(true)
		variant.merge(change,true)
		check(not Outpost.valid(variant,awards),"Reject "+str(change))
	var folder := OS.get_temp_dir().path_join("twinwake-outpost-%d" % OS.get_process_id())
	var saved := Archive.new(folder)
	var data := {"format":Session.Program.FORMAT,"records":awards,"research":[],"outpost":base}
	check(saved.write(Archive.PROGRAM,data)=="","Create isolated program")
	var host := Session.new(folder)
	host.join()
	check(not host.damaged_program and host.outpost.site is int and host.outpost.samples.front() is int,"Normalise loaded IDs")
	check(Link.valid_snapshot(JSON.parse_string(JSON.stringify(host.snapshot()))),"Replicated outpost")
	var cmd := {"op":"shift","crop":"beans","revision":base.revision}
	check(host.command(2,cmd)!="" and host.outpost.days==0,"Guest cannot consume supplies")
	check(host.command(1,cmd)=="" and host.outpost.days==4,"Commit a shift")
	check(host.command(1,cmd)!="" and Session.new(folder).outpost.days==4,"Ignore duplicate after reload")
	base.stock.food = -8
	saved.write(Archive.PROGRAM,data)
	host = Session.new(folder)
	host.store_program()
	check(host.damaged_program and not host.program_error.is_empty() and saved.read(Archive.PROGRAM).outpost.stock.food==-8,"Never overwrite a damaged ledger")


func _initialize() -> void:
	for id: String in Session.Program.FLIGHTS:
		if id not in ["sustain"]+Outpost.Cargo.PROJECTS: awards[id] = {"revision":1,"time":100,"peak":5000,"speed":7,"range":5000}
	check(Session.Program.valid_records(awards),"Fixture meets flight prerequisites")
	for i in range(Ground.SITES.size()):
		var o := established(i)
		check(Outpost.valid(o,awards),"Occupied site "+str(i))
		var beans := Outpost.forecast(o,"beans")
		var greens := Outpost.forecast(o,"greens")
		var idle := Outpost.forecast(o,"idle")
		check(beans.harvest>greens.harvest and greens.harvest>idle.harvest,"Beans grow more food")
		check(beans.change.power<greens.change.power and greens.change.water<idle.change.water,"Food needs water and power")
		check(is_equal_approx(beans.change.food,beans.harvest-6.4) and is_equal_approx(idle.change.air,-0.16),"Two researchers consume ration and oxygen")
		if i==0: check(beans.change.power>0 and beans.change.water<0,"Sunrise Shelf needs water")
		if i==1: check(beans.change.power<0 and beans.change.water>0,"Frost Hollow needs batteries")
		if i==2: check(beans.change.power>0 and beans.change.water>0,"Copper Ridge supplies light and water")
		for crop: String in Outpost.CROPS:
			for freight: String in [""]+Outpost.SUPPLIES.keys():
				duration(o,crop,freight)
		o.stock.food = 2.0
		check(Outpost.shift(o,"beans")!="" and o.days==0,"Reserve food through harvest")
		o.stock = Outpost.CAPACITY.duplicate()
		Outpost.receive(o,Outpost.SUPPLIES.water)
		check(o.stock==Outpost.CAPACITY and Outpost.endurance(o,"beans","mixed").full,"No overfilling storage")
	invalid_records()
	print(checks," outpost checks: ",failures," failures")
	quit(int(failures>0))
