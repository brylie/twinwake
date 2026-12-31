# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A host-owned shelf, independent of flight checkpoints and program awards.
## The last airframe remains available even after a crash or a mission change.
const TestRange := preload("res://game/model/test_range.gd")
const Assembly := TestRange.Assembly
const Program := TestRange.Program
const SLOTS := ["A","B","C"]
const FORMAT := 1


static func empty() -> Dictionary:
	return {"format":FORMAT,"slots":{},"last":{}}


static func decode(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.get("format")!=FORMAT or not raw.get("slots") is Dictionary or not raw.get("last") is Dictionary: return {}
	var result := empty()
	for slot: Variant in raw.slots:
		if slot not in SLOTS: return {}
		var design := Assembly.decode(raw.slots[slot])
		if design.is_empty(): return {}
		result.slots[slot] = design
	var last: Dictionary = raw.last
	if last.is_empty(): return result
	var craft := Assembly.decode(last.get("design"))
	if craft.is_empty() or Assembly.check(craft,false)!="": return {}
	if last.get("id") not in Program.SUBORBITAL+["orbit"] or not last.get("guided") is bool: return {}
	if last.get("outcome") not in ["Recovered","Impact","Stopped","Incomplete"]: return {}
	for key: String in ["peak","range","time","cutoff"]:
		if not Assembly.number(last.get(key),0.0,1e14): return {}
	if last.cutoff>last.time: return {}
	var samples: Variant = last.get("samples",[])
	if not samples is Array or samples.size()>1+2*TestRange.MAX_SECONDS: return {}
	for sample: Variant in samples:
		if not Assembly.whole(sample,0,TestRange.CEILING): return {}
	result.last = {"design":craft,"id":last.id,"guided":last.guided,"outcome":last.outcome,
		"peak":last.peak,"range":last.range,"time":last.time,"cutoff":last.cutoff,"samples":samples}
	return result


static func log_attempt(d: Dictionary, s: Dictionary, events: Array, samples: Array) -> Dictionary:
	var outcome := "Stopped"
	if s.impacted: outcome = "Impact"
	elif s.recovery.phase=="splash": outcome = "Recovered" if Program.passed(s,events) else "Incomplete"
	var cutoff := 0.0
	for event: Dictionary in events:
		if event.id=="cutoff": cutoff = event.time-s.release_at
	return {"id":s.training.id,"design":d.duplicate(true),"guided":s.guided,"peak":s.training.peak,
		"range":s.training.range,"time":s.time,"cutoff":maxf(0,cutoff),"outcome":outcome,"samples":samples.duplicate()}


static func recorded(last: Dictionary) -> Dictionary:
	if last.get("samples",[]).size()<2: return {}
	var path := PackedVector2Array()
	var peak := 0.0
	for i in range(last.samples.size()):
		path.append(Vector2(0.5*i,last.samples[i]))
		peak = maxf(peak,last.samples[i])
	return {"samples":path,"peak":peak}


static func draft(shelf: Dictionary, slot: String) -> Dictionary:
	return shelf.last.get("design",{}) if slot=="last" else shelf.slots.get(slot,{})


static func refit(from: Dictionary, current: Dictionary) -> Dictionary:
	# A delayed edit for a previous rocket must never address a new part.
	var next := from.duplicate(true)
	next.next_id = current.next_id
	for part: Dictionary in next.parts+Assembly.fittings(next):
		part.id = next.next_id
		next.next_id += 1
	next.revision = current.revision
	Assembly.reconnect(next)
	return next


static func diagnosis(s: Dictionary, events: Array) -> String:
	var id: String = s.training.id
	var missing := Program.remaining(s,events)
	if (id=="hop" and "hop_alt" in missing) or (id in ["edge","arc"] and "clear_air" in missing):
		var short := "Missed by %d m. " % ceili(TestRange.goal(id)-s.training.peak)
		if "cutoff" in Program.marks(events,s):
			return short+"Try a longer burn and watch the predicted peak."
		return short+"Try a fuller tank or a more efficient engine in the workshop."
	if id=="arc" and ("tip" in missing or ("downrange" in missing and not s.impacted)):
		return "Turn east earlier to gain sideways speed. Keep enough thrust to clear 6.5 km."
	if "capsule" in missing:
		return "Cut thrust, then release the pod on descent while still above 1,200 m."
	if s.recovery.drogue<0.0: return "Open the drogue below 4 km to steady the pod before using the mains."
	if s.recovery.mains<0.0: return "Open the mains below 1,300 m and 155 m/s once the drogue is fully out."
	return "Give the mains more time to inflate. Aim to touch down below 12 m/s."
