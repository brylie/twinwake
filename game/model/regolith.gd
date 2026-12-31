# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## A host-owned mass balance. Each scoop cuts a shallow layer per metre
## of rolling contact. A load belongs to Trail until the tipper finishes.
## Only loose stock and the list of local pads survive a campaign flight.
const Plan := preload("res://game/model/site_plan.gd")
const Ground := Plan.Ground
const Assembly := Plan.Assembly
const Objectives := preload("res://game/model/objectives.gd")
const BLOCKS := 6
const BLOCK_KG := 8.0
const BATCH := 60.0
const PAD := 2.0*BATCH
const HOPPER := 3.0*BATCH
const KG_PER_M := 18.0
const CRAWL := 2.15
const SLEW := 0.72
const TIP := 2.65
const DROP := 3.65
const CLEAR := 5.0
const PIN := Vector3(0,0.047,1.329)
const ARM := 0.398
const STOWED := -0.48
const EXTENDED := 1.34
const SPACING := 0.293
const RADIUS := 0.174


static func initial() -> Dictionary:
	return {"kg":0.0,"pads":[]}


static func upgrade(e: Dictionary) -> void:
	# Leave existing imported foundations in place. Never give a saved
	# program material credit for work completed before the drum arrived.
	e.regolith = initial()
	if e.get("rover") is Dictionary and not e.rover.is_empty():
		e.rover.merge({"scoop":false,"depth":0.0,"hopper":0.0,"unload":0.0,"stopped_cut":0},true)


static func equipped(e: Dictionary) -> bool:
	return e.get("phase")=="build" and e.project in Plan.KINDS


static func need(e: Dictionary) -> float:
	if not equipped(e) or e.build.stage not in ["plan","pave"]: return 0.0
	return maxf(0.0,PAD-e.build.get("fired",[]).size()*BATCH-e.regolith.kg)


static func remaining(e: Dictionary) -> float:
	var capacity := 0.0
	for kind: String in Plan.KINDS:
		if kind not in e.modules: capacity += PAD
	if equipped(e):
		if e.build.stage in ["plan","pave"]: capacity -= e.build.get("fired",[]).size()*BATCH
		else: capacity -= PAD
	return capacity


static func capacity(e: Dictionary) -> float:
	return clampf(remaining(e)-e.regolith.kg,0.0,HOPPER)


static func deck(r: Dictionary) -> Transform3D:
	var orientation := Basis(Vector3.RIGHT,r.pitch)*Basis(Vector3.BACK,r.roll)
	return Transform3D(orientation,Vector3.UP*(Assembly.Size.DECK_HEIGHT+0.05-r.spring))


static func mount(r: Dictionary) -> Transform3D:
	var body := Transform3D(Basis(Vector3.UP,-r.yaw),Vector3(r.x,r.h,r.z))
	return (body*deck(r)).translated_local(PIN)


static func angle(ground: Ground, r: Dictionary, pin: Transform3D) -> float:
	# The depth follower has a fixed arm and a hard stop. Re-sample
	# under the moving axle as the fork swings across sloped terrain.
	if r.depth<=0: return STOWED
	var down := Vector2(pin.basis.y.y,-pin.basis.z.y)
	var length := maxf(0.001,ARM*down.length())
	var a := 1.04
	for _pass in 3:
		var axle := pin*(Basis(Vector3.RIGHT,a).z*ARM)
		var aim := ground.elevation(Vector2(axle.x,axle.z))+RADIUS-0.019
		a = asin(clampf((pin.origin.y-aim)/length,-1.0,1.0))-down.angle()
		a = clampf(a,STOWED,EXTENDED)
	return lerpf(STOWED,a,smoothstep(0.0,1.0,r.depth))


static func drums(ground: Ground, r: Dictionary) -> Transform3D:
	var pin := mount(r)
	return pin.rotated_local(Vector3.RIGHT,angle(ground,r,pin)).translated_local(Vector3.BACK*ARM)


static func yield_per_metre(e: Dictionary, ground: Ground, axle: Transform3D) -> float:
	# Evaluate each half independently. A tyre on the rim does not mean
	# that a bucket suspended over the other side can reach loose soil.
	var kg := 0.0
	for side: float in [-SPACING,SPACING]:
		var shaft := axle*(Vector3.RIGHT*side)
		var p := Vector2(shaft.x,shaft.z)
		if not loose(e,p): continue
		var bite := ground.elevation(p)+RADIUS-shaft.y
		kg += 0.5*KG_PER_M*ground.concentrate(p)*smoothstep(0.0,0.012,bite)
	return kg*Assembly.TrailKit.part(e,"drums").yield_ratio


static func loose(e: Dictionary, point: Vector2) -> bool:
	# The graded apron protects the transfer bin, geology targets, even
	# unbuilt footprints and the landing pad. The south haul lane is open.
	if point.length()<6.0: return false
	for i in Ground.SITES.size()+1:
		if point.distance_to(Ground.outcrop(i,e))<2.9: return false
	var p := point-Ground.site_at(e.site,e)
	if p.length()<CLEAR or p.distance_to(Ground.STORES)<2.0: return false
	if p.length()>Plan.ZONE+1.0: return true
	for k: String in Plan.KINDS:
		for body: Vector3 in Plan.bodies(e.layout,k):
			if p.distance_to(Vector2(body.x,body.z))<body.y+0.9: return false
	return true


static func near(e: Dictionary) -> bool:
	return Vector2(e.rover.x,e.rover.z).distance_to(Ground.site_at(e.site,e))<=DROP


static func in_bin(r: Dictionary) -> float:
	# Material in transit still belongs to the hopper until the transfer
	# finishes. The lamp bar and the powder surface share this reading.
	if r.unload<=0: return r.hopper
	return r.hopper*(1.0-smoothstep(0.31,0.74,1.0-r.unload/TIP))


static func issue(e: Dictionary, op: String) -> String:
	if not equipped(e) or e.rover.cargo!="empty": return "Unload a building kit to fit the collector."
	var r: Dictionary = e.rover
	if r.unload>0: return "Finish tipping the hopper first."
	if op=="raise_drum": return ""
	if op=="lower_drum":
		if r.hopper>=capacity(e): return "No more room. Return to the site."
		if not r.grounded or absf(r.speed)>CRAWL+0.2: return "Slow down before lowering the drums."
		return ""
	if op!="tip_hopper": return "Select a collector control."
	if r.hopper<=0: return "Collect loose regolith first."
	if not near(e): return "Return to the beacon to unload."
	if not r.grounded or absf(r.speed)>=0.12: return "Brake to a stop before unloading."
	return ""


static func command(e: Dictionary, op: String) -> String:
	var problem := issue(e,op)
	if problem!="": return problem
	var r: Dictionary = e.rover
	r.scoop = op=="lower_drum"
	if op=="tip_hopper":
		r.stopped_cut = 0
		r.speed = 0.0
		r.unload = TIP
		r.gas = 0.0
		r.turn = 0.0
		r.brake = true
	return ""


static func step(s: Dictionary, events: Array, ground: Ground, travelled: float, contact: bool, dt: float) -> void:
	var e: Dictionary = s.expedition
	var r: Dictionary = e.rover
	if not equipped(e): return
	if r.unload>0.0:
		r.unload = maxf(0.0,r.unload-dt)
		if r.unload==0.0:
			e.regolith.kg += r.hopper
			Objectives.record(events,s,"regolith","%.1f kg delivered to the solar press" % r.hopper)
			r.hopper = 0.0
		return
	if not r.scoop or r.depth<0.999 or not r.grounded or not contact or travelled<=0.0: return
	if absf(r.speed)>CRAWL+0.25: return
	var rate := yield_per_metre(e,ground,drums(ground,r))
	if rate<=0: return
	var limit := capacity(e)
	r.hopper = minf(limit,r.hopper+rate*travelled)
	if limit-r.hopper<0.00001:
		r.hopper = limit
		r.scoop = false
		# Retracting the drum also releases the crawl governor. Never
		# accelerate into a crater if the driver is still holding S.
		r.stopped_cut = int(signf(r.speed))
		r.brake = true
		r.gas = 0.0


static func valid_stock(stock: Variant, installed: Array) -> bool:
	if not stock is Dictionary or stock.size()!=2 or not stock.get("pads") is Array: return false
	if not Assembly.number(stock.get("kg"),0,PAD*Plan.KINDS.size()): return false
	var available := 0.0
	for id: String in Plan.KINDS:
		if id not in installed: available += PAD
	for id: Variant in stock.pads:
		if id not in Plan.KINDS or id not in installed or stock.pads.count(id)!=1: return false
	return stock.kg<=available+0.00001


static func valid(e: Dictionary) -> bool:
	var installed: Array = e.modules.duplicate()
	if equipped(e) and e.build.stage not in ["plan","pave"]: installed.append(e.project)
	if not valid_stock(e.get("regolith"),installed): return false
	if e.site<0 and (e.regolith.kg!=0 or not e.regolith.pads.is_empty()): return false
	var r: Dictionary = e.rover
	if r.is_empty(): return true
	if not r.get("scoop") is bool or not Assembly.number(r.get("depth"),0,1): return false
	if not Assembly.whole(r.get("stopped_cut"),-1,1): return false
	if not Assembly.number(r.get("hopper"),0,HOPPER) or not Assembly.number(r.get("unload"),0,TIP): return false
	if not equipped(e): return not r.scoop and r.hopper==0 and r.depth==0 and r.unload==0 and r.stopped_cut==0
	var reserved := []
	for w: Dictionary in e.walkers.values():
		if w.tool=="sinter":
			if w.index in reserved: return false
			reserved.append(w.index)
	if reserved.size()*BATCH>e.regolith.kg: return false
	if r.hopper+e.regolith.kg>remaining(e)+0.00001 or (r.scoop and r.hopper>=capacity(e)): return false
	if r.unload>0:
		if r.scoop or r.hopper<=0 or r.get("brake")!=true or r.get("grounded")!=true: return false
		if not Assembly.number(r.get("speed"),-0.12,0.12) or absf(r.speed)>=0.12: return false
		for axis in ["x","z"]:
			if not Assembly.number(r.get(axis),-Ground.MAX_COORDINATE,Ground.MAX_COORDINATE): return false
		if not near(e): return false
	return true
