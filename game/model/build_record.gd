# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A small, separate slot for the construction lab. Save completed work,
## never live triggers, astronaut positions, fuel or training flights.
const Expedition := preload("res://game/model/expedition.gd")
const Plan := Expedition.Plan
const Tools := Expedition.Tools
const Assembly := Expedition.Assembly
const FORMAT := 2
const Soil := Expedition.Soil
const FIELDS := ["site","layout","plan_revision","modules","project","build","cores","sensors"]


static func capture(e: Dictionary) -> Dictionary:
	var record := {"format":FORMAT,"regolith":e.regolith.duplicate(true),"hopper":e.rover.hopper}
	for k: String in FIELDS: record[k] = e[k]
	# A dial test has to pass as a unit. A quit mid-test keeps the
	# finished sides but asks for fresh pressure or power readings.
	if e.phase=="commission":
		record.modules = e.modules.duplicate()
		record.modules.erase(e.project)
		record.build = {"stage":"ready","anchors":[0,1],"seams":[0,1]}
	if not record.build.is_empty():
		record.build = record.build.duplicate(true)
		Tools.upgrade(record.build)
		record.build.erase("raised_at")
		if "fired_at" in record.build: record.build.fired_at = [-1.0,-1.0]
	return record


static func valid(record: Dictionary) -> bool:
	if not Assembly.whole(record.get("format"),1,FORMAT): return false
	if record.size()!=FIELDS.size()+(1 if record.format==1 else 3): return false
	for k: String in FIELDS:
		if k not in record: return false
	if not Assembly.whole(record.site,0,Expedition.Ground.SITES.size()-1): return false
	if not record.modules is Array or record.modules.size()>3: return false
	for k: Variant in record.modules:
		if k not in Plan.KINDS or record.modules.count(k)!=1: return false
	var done: bool = record.modules.size()==3
	if done!=(record.project==""): return false
	var state := record.duplicate(true)
	if not state.build is Dictionary or (not state.build.is_empty() and not state.build.get("seams") is Array): return false
	Tools.upgrade(state.build)
	state.merge({"walkers":{},"rover":{},"phase":"return" if done else "build"})
	if not Tools.valid(state): return false
	if record.format==1: return state.build.get("stage")!="pave"
	if not Soil.valid(state) or not Assembly.number(record.get("hopper"),0,Soil.HOPPER): return false
	return state.regolith.kg+record.hopper<=Soil.remaining(state)+0.00001


static func restore(e: Dictionary, record: Dictionary, time: float) -> void:
	for k: String in FIELDS:
		var value: Variant = record[k]
		e[k] = value.duplicate(true) if value is Array or value is Dictionary else value
	Tools.upgrade(e.build)
	e.regolith = record.get("regolith",Soil.initial()).duplicate(true)
	if not e.rover.is_empty():
		e.rover.hopper = record.get("hopper",0.0)
		Expedition.Rover.settle(e.rover,e)
	Expedition.normalize(e)
	if "garden" in e.modules: e.crop = "greens"
	if e.project=="":
		e.phase = "return"
		e.placed = time
