# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Equipment and payload ownership follow the current vehicle. Cargo,
## people and the detachable lander change the mass used by the integrator.
const Assembly := preload("res://game/model/assembly.gd")
const Cargo := Assembly.Cargo
const Yard := preload("res://game/model/yard.gd")
const CASE_TIME := 3.2
const Logistics := preload("res://game/model/logistics.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Solar := preload("res://game/model/solar.gd")
const Maintenance := preload("res://game/model/maintenance.gd")
const PASSENGER_KG := Assembly.Size.CREW_KG+Assembly.Size.SUIT_KG
const EARLIER_KG := 80.0
const DOOR_TIME := 1.75
const WING_TIME := 2.4
const Arm := preload("res://game/model/manipulator.gd")
const ARM_TIME := Arm.TIME
const ACTIONS := ["power","link","open_bay","close_bay","deploy_sat","signal",
	"unload","rescue","grapple","release_sat","transfer_pallet","transfer_cases","commission"]
const STATES := ["","hold","approach","ready","final","capture","locking","docked","releasing","grappled","backing"]


# The orbiter and Lark use separate controls for the same docking hardware.
# Maneuvering Lark must never change the parked ship's cargo or station.
static func proximity() -> Dictionary:
	return {
		"target":"","state":"","gap":0.0,"closing":0.0,
		"level":0.0,"slide":0.0,"demand":0.0,"centering":false,"translation":0.0,
		"cross":0.0,"drift":0.0,"lateral":0.0,"jet_side":0.0,"jet_ahead":0.0,
		"pace":0,"coupled_at":-1.0,"recheck":""}


static func valid_proximity(o: Dictionary, time: float, collar: bool) -> bool:
	if not Assembly.number(o.get("gap"),0,200) or not Assembly.number(o.get("closing"),-4,4):
		return false
	if not o.get("centering") is bool or o.get("recheck") not in ["","fast","aim"]:
		return false
	if not Assembly.whole(o.get("pace"),0,2 if o.state=="final" else 3) or not Assembly.number(o.get("coupled_at"),-1,time):
		return false
	for field: String in ["jet_side","jet_ahead","translation"]:
		if not Assembly.number(o.get(field),-1,1): return false
	for field: String in ["level","cross"]:
		if not Assembly.number(o.get(field),-5,5): return false
	for field: String in ["slide","demand","drift","lateral"]:
		if not Assembly.number(o.get(field),-0.25,0.25): return false
	if not collar or o.state not in ["approach","hold","ready","final","backing"]:
		if o.level!=0 or o.slide!=0 or o.demand!=0 or o.centering or o.cross!=0 or o.drift!=0 or o.lateral!=0:
			return false
	if o.state in ["locking","docked","releasing"] and (not collar or o.coupled_at<0 or o.gap>0.12):
		return false
	return true


static func initial(d: Dictionary) -> Dictionary:
	var kits := []
	for part: Dictionary in Assembly.fittings(d):
		if part.kind in Assembly.MODULES:
			kits.append(part.kind)
	var result := {"kits":kits,"cargo":Assembly.kit(d,"bay").get("payload","empty"),
		"freight":Assembly.kit(d,"lander").get("payload","empty"),"remote":false,
		"power":false,"link":false,"open":false,"deployed":{},"signal":false,"packet":{},
		"wing_at":-1.0,"door_at":-1.0,"arm_at":-1.0,"operation":"","delivered":false,
		"passengers":0,"lander_gone":false}
	result.merge(proximity())
	var kit := Assembly.kit(d,"lander")
	if "rover_kit" in kit: result.rover_kit = kit.rover_kit.duplicate()
	if not kit.is_empty():
		result.fairing_at = -1.0
		result.spent = {}
	if "manifest" in kit:
		result.merge({"manifest":kit.manifest.duplicate(true),"exchanged":0,"cases":0})
	return result


static func normalize(o: Dictionary) -> void:
	if "fit" in o:
		for k: String in ["driver","holder","checker","leg","bolts"]: o.fit[k] = int(o.fit[k])
		if "install" in o.fit:
			for end: Dictionary in o.fit.install.ends:
				end.driver = int(end.driver)
				end.step = int(end.step)
		if "beam" in o.fit:
			o.fit.beam.pin = int(o.fit.beam.pin)
			for end: Dictionary in o.fit.beam.ends: end.driver = int(end.driver)
	if "collect" in o:
		o.collect = int(o.collect)
		o.cases = int(o.cases)
	if "manifest" in o:
		o.manifest.back = int(o.manifest.back)
		o.exchanged = int(o.exchanged)
		o.cases = int(o.cases)


static func passenger_mass(o: Dictionary) -> float:
	# A version 3 crew already aboard must keep its planned burn mass.
	return o.get("passenger_kg",PASSENGER_KG)*o.passengers


static func lander_mass(o: Dictionary, exchanged: int) -> float:
	var wet: float = Assembly.LARK_DRY+Assembly.LARK_FUEL+Assembly.freight_kg(o.get("freight","empty"),o)
	if "manifest" in o: wet += Cargo.wet_extra(o.manifest,exchanged)
	return wet


static func mass_change(o: Dictionary) -> float:
	var difference := passenger_mass(o)
	if "collect" in o: difference += o.cases*Cargo.CASE_KG
	if o.get("fairing_at",-1.0)>=0.0:
		difference -= Assembly.FAIRING_KG
	if o.delivered or not o.deployed.is_empty():
		difference -= Assembly.LOAD_MASS[o.cargo]
	if o.lander_gone:
		# The original stage mass still includes the launch manifest.
		difference -= lander_mass(o,0)
		if "manifest" in o: difference += o.cases*Cargo.CASE_KG
	elif "manifest" in o:
		difference += Cargo.mass(Cargo.loaded(o.manifest,o.exchanged))-Cargo.mass(Cargo.loaded(o.manifest))
	if o.get("remote",false): difference -= Assembly.Size.CREW_PAIR
	return difference


static func busy(s: Dictionary) -> bool:
	return s.ops.operation!="" or (s.ops.door_at>=0.0 and s.time-s.ops.door_at<DOOR_TIME) or (s.ops.wing_at>=0.0 and s.time-s.ops.wing_at<WING_TIME)


static func waiting_pallet(o: Dictionary) -> bool:
	return "manifest" in o and o.exchanged<Cargo.transfers(o.manifest).size()


static func waiting_cases(o: Dictionary) -> bool:
	if "collect" in o: return o.cases==0
	return o.get("manifest",{}).get("cache",false) and o.lander_gone and o.cases>0


static func waiting(o: Dictionary) -> bool:
	return waiting_pallet(o) or waiting_cases(o)


static func satellite(s: Dictionary) -> Dictionary:
	var sat: Dictionary = s.ops.deployed
	return Orbit.after(sat,s.time-sat.time) if not sat.is_empty() else {}


static func command(s: Dictionary, events: Array, op: String) -> String:
	var o: Dictionary = s.ops
	if busy(s):
		return "Wait for the mechanism to finish moving."
	match op:
		"commission":
			if Yard.Install.active(o.get("fit",{})): return "Finish fitting the parts on both sides of the module."
			if Yard.Beam.active(o.get("fit",{})): return "Catch and torque both ends of the crossbeam first."
			if not Yard.docked(o) or not o.get("fit",{}).get("verified",false):
				return "Fit the unit, torque both bolts and test the connection on EVA."
			o.fit.stage = "deploy"
			o.operation = "transfer_pallet"
			o.arm_at = s.time
		"transfer_cases":
			if not Yard.docked(o) or not waiting_cases(o): return "Dock at Waystation with a scheduled sample transfer."
			var stock: Dictionary = s.expedition.get("trip",s.expedition.get("stock",{}))
			if not stock.get("pier",false): return "Commission the ferry pier first."
			if ("collect" in o and stock.cold<o.collect) or ("manifest" in o and stock.cold+o.cases>Cargo.COLD):
				return "Check the cold locker inventory."
			o.operation = "transfer_cases"
			o.arm_at = s.time
		"transfer_pallet":
			if o.state!="docked" or o.target!="waystation" or "manifest" not in o:
				return "Dock with Waystation before transferring a pallet."
			if o.exchanged>=Cargo.transfers(o.manifest).size(): return "All scheduled transfers are complete."
			if "fit" in o: return "Finish the spacewalk and commission the module first."
			var line: Dictionary = Cargo.transfers(o.manifest)[o.exchanged]
			if line.kind in Cargo.HARDWARE: o.fit = Yard.initial(line.kind)
			o.operation = "transfer_pallet"
			o.arm_at = s.time
		"power":
			if "solar" not in o.kits or o.power:
				return "Fit folded solar wings first."
			o.power = true
			o.wing_at = s.time
			Objectives.record(events,s,"power","Solar wings extended")
		"link":
			if "radio" not in o.kits or o.link:
				return "A stowed antenna is required."
			if not o.power:
				return "Extend the solar wings to power the radio."
			o.link = true
			Objectives.record(events,s,"link","Radio connected")
		"open_bay","close_bay":
			var opening := op == "open_bay"
			if "bay" not in o.kits or o.open == opening:
				return "Check the cargo doors."
			if o.state=="grappled":
				return "Release Kite and stow the arm before closing the doors."
			if opening and o.state!="" and not (o.state=="docked" or (o.state=="capture" and o.target=="kite")):
				return "Wait for contact before opening the doors."
			o.open = opening
			o.door_at = s.time
			if opening:
				Objectives.record(events,s,"bay_open","Cargo bay open")
		"deploy_sat":
			if not o.open or not o.link or o.cargo not in ["relay","imager","platform"] or not o.deployed.is_empty():
				return "Power the link and open a loaded satellite bay."
			var world := Orbit.MOON if o.cargo=="platform" else Orbit.HOME
			if o.state!="" or s.body!=world:
				return "Deploy Waystation above Oru." if world==Orbit.MOON else "Deploy clear of other craft in Ardin orbit."
			if o.cargo=="imager" and absf(Orbit.metrics(s).inclination-PI/2.0)>0.02:
				return "Tern needs a polar orbit."
			var sat := Orbit.after(s,0)
			# A spring ejects the payload out the back of the service bay,
			# perpendicular to the orbit. Keep its own position and velocity.
			var launch := {"x":s.y*s.vz-s.z*s.vy,"y":s.z*s.vx-s.x*s.vz,"z":s.x*s.vy-s.y*s.vx}
			var momentum := Orbit.norm(launch.x,launch.y,launch.z)
			for k: String in ["x","y","z"]:
				sat[k] += launch[k]/momentum*1.3
				sat["v"+k] += launch[k]/momentum*0.64
			if not Orbit.stable(sat):
				return "Move to a higher orbit for safe payload clearance."
			if o.cargo=="platform" and s.training.id=="platform" and not Logistics.serviceable(sat):
				return "Place Waystation in a circular equatorial orbit 5–25 km above Oru for future landings."
			o.deployed = sat
			Objectives.record(events,s,o.cargo,Assembly.LOAD_NAMES[o.cargo]+" deployed")
		"signal":
			if not o.link or o.deployed.is_empty() or o.signal or s.body!=o.deployed.body:
				return "Request the downlink in the same orbit as your satellite."
			var sat := satellite(s)
			var range_m := Orbit.norm(sat.x-s.x,sat.y-s.y,sat.z-s.z)
			if range_m<3.0:
				return "Let the satellite drift at least 3 m clear."
			var radius := Orbit.radius(s.body)
			var horizon := acos(radius/Orbit.distance(s))+acos(radius/Orbit.distance(sat))
			if (s.x*sat.x+s.y*sat.y+s.z*sat.z)/(Orbit.distance(s)*Orbit.distance(sat)) < cos(horizon):
				return "The horizon blocks the link. Wait for another pass."
			o.signal = true
			o.packet = {"time":s.time,"range":range_m,"lat":rad_to_deg(asin(sat.z/Orbit.distance(sat))),
				"lon":rad_to_deg(atan2(sat.y,sat.x)),"flux":Solar.star(sat).flux}
			Objectives.record(events,s,"signal","Downlink received from "+Assembly.LOAD_NAMES[o.cargo])
		"unload":
			if o.state!="docked" or o.target!="harbor" or not o.open or o.delivered or "arm" not in o.kits or o.cargo not in ["food","medical"]:
				return "Dock with Harbor and open a supply bay with a cargo arm."
			o.operation = "unload"
			o.arm_at = s.time
		"rescue":
			if o.state!="docked" or o.target!="harbor" or "cabin" not in o.kits or o.passengers!=0:
				return "Dock at Harbor with two empty rescue seats."
			o.passengers = 2
			Objectives.record(events,s,"rescue","Mira and Teo aboard · four occupied seats")
		"grapple":
			if o.state!="capture" or o.target!="kite" or "arm" not in o.kits:
				return "Match Kite and close to arm range first."
			if not o.open or (o.cargo!="empty" and not o.delivered and o.deployed.is_empty()):
				return "Open an empty payload bay before extending the arm."
			o.operation = "grapple"
			o.arm_at = s.time
		"release_sat":
			if o.state!="grappled" or s.panel!="fixed":
				return "Repair the antenna before releasing Kite."
			o.operation = "release_sat"
			o.arm_at = s.time
		_:
			return "Unknown payload command."
	return ""


static func update(s: Dictionary, events: Array) -> void:
	var o: Dictionary = s.ops
	if o.operation=="transfer_cases":
		if s.time-o.arm_at<CASE_TIME: return
		if "collect" in o:
			s.expedition.stock.cold -= o.collect
			o.cases = o.collect
			Objectives.record(events,s,"collect_cold","%.0f kg of samples aboard" % (Cargo.CASE_KG*o.cases))
		else:
			s.expedition.trip.cold += o.cases
			s.expedition.trip.cached = true
			Objectives.record(events,s,"cache_cold","%.0f kg refrigerated at Waystation" % (Cargo.CASE_KG*o.cases))
			o.cases = 0
		o.operation = ""
		return
	if o.operation=="transfer_pallet":
		if "fit" in o:
			if o.fit.stage=="lift":
				if s.time-o.arm_at>=Yard.LIFT:
					o.fit.stage = "work"
					o.operation = ""
					Objectives.record(events,s,"braced","Boom holding the pallet · clear for EVA")
				return
			if s.time-o.arm_at<Yard.UNFOLD: return
			Objectives.record(events,s,o.fit.kind+"_fit",Cargo.NAMES[o.fit.kind]+" tested and deployed")
			o.erase("fit")
		elif s.time-o.arm_at<Cargo.TRANSFER: return
		Logistics.exchange(s,events)
		o.operation = ""
		return
	if o.operation=="" or s.time-o.arm_at<ARM_TIME:
		return
	match o.operation:
		"unload":
			o.delivered = true
			Objectives.record(events,s,"unload",Assembly.LOAD_NAMES[o.cargo]+" transferred to Harbor")
		"grapple":
			o.state = "grappled"
			s.panel = "loose"
			s.work = Maintenance.initial()
			Objectives.record(events,s,"grapple","Kite held clear of the cargo bay")
		"release_sat":
			o.state = "backing"
			o.open = false
			o.door_at = s.time
			Objectives.record(events,s,"release_sat","Kite back in service")
	o.operation = ""


static func valid(o: Variant, time: float, d: Dictionary) -> bool:
	if not o is Dictionary or not o.get("kits") is Array:
		return false
	var fitted := initial(d)
	if o.get("freight")!=fitted.freight or not o.get("remote") is bool: return false
	if ("rover_kit" in o)!=("rover_kit" in fitted): return false
	if "rover_kit" in o and (not Assembly.TrailKit.valid(o.rover_kit) or o.rover_kit!=fitted.rover_kit): return false
	if o.kits!=fitted.kits or o.get("cargo")!=fitted.cargo:
		return false
	if "lander" in d:
		if o.get("fairing_at")!=-1.0 and not Assembly.number(o.get("fairing_at"),0,time): return false
		if not o.get("spent") is Dictionary: return false
		if not o.spent.is_empty():
			if o.get("lander_gone")!=true or o.spent.get("body")!=Orbit.MOON: return false
			if not Assembly.number(o.spent.get("time"),maxf(0,o.fairing_at),time): return false
			for key: String in ["x","y","z"]:
				if not Assembly.number(o.spent.get(key),-1e5,1e5) or not Assembly.number(o.spent.get("v"+key),-2000,2000): return false
			if Orbit.distance(o.spent)<Orbit.LUNAR_R or not Orbit.stable(o.spent): return false
	elif "fairing_at" in o or "spent" in o:
		return false
	if ("manifest" in o)!=("manifest" in fitted): return false
	if "manifest" in o:
		if "collect" in o or not Cargo.valid(o.manifest) or o.manifest.slots!=fitted.manifest.slots or o.manifest.back!=fitted.manifest.back or o.manifest.top_up!=fitted.manifest.top_up: return false
		if o.manifest.get("cache",false)!=fitted.manifest.get("cache",false): return false
		if not Assembly.whole(o.get("exchanged"),0,Cargo.transfers(o.manifest).size()): return false
		if not Assembly.whole(o.get("cases"),0,o.manifest.back) or (o.cases and not o.get("lander_gone")): return false
	elif "collect" in o:
		if "exchanged" in o or "lander" in d or not Assembly.whole(o.collect,1,2) or (o.get("cases")!=0 and o.get("cases")!=o.collect): return false
	elif "exchanged" in o or "cases" in o or o.get("target")=="waystation": return false
	if o.get("state") not in STATES or o.get("target") not in ["","harbor","kite","waystation"] or o.get("operation") not in ["","unload","grapple","release_sat","transfer_pallet","transfer_cases"]:
		return false
	for key: String in ["power","link","open","signal","delivered","lander_gone"]:
		if not o.get(key) is bool:
			return false
	for key: String in ["wing_at","door_at","arm_at"]:
		if not Assembly.number(o.get(key),-1,time):
			return false
	if not Assembly.whole(o.get("passengers"),0,2) or (o.passengers != 0 and ("cabin" not in o.kits or o.passengers!=2)):
		return false
	if "passenger_kg" in o and (o.passengers!=2 or o.passenger_kg!=EARLIER_KG): return false
	if not valid_proximity(o,time,o.target in ["harbor","waystation"]): return false
	if (o.target!="" and not o.link) or (o.state!="" and o.target==""):
		return false
	if (o.target in ["harbor","waystation"] and "port" not in o.kits) or (o.target=="kite" and "arm" not in o.kits):
		return false
	if o.state=="grappled" and o.target!="kite":
		return false
	if "fit" in o and (o.arm_at<0 or not Yard.valid(o,time)): return false
	if o.operation=="transfer_cases":
		if not Yard.docked(o) or o.arm_at<0 or not waiting_cases(o): return false
	elif o.operation=="transfer_pallet":
		if not Yard.docked(o) or o.arm_at<0 or not waiting_pallet(o): return false
		if (Cargo.transfers(o.manifest)[int(o.exchanged)].kind in Cargo.HARDWARE)!=("fit" in o): return false
	elif o.operation!="" and (o.arm_at<0.0 or "arm" not in o.kits):
		return false
	if o.operation=="unload" and (o.state!="docked" or not o.open or o.delivered or o.cargo not in ["food","medical"]):
		return false
	if o.operation=="grapple" and (o.state!="capture" or o.target!="kite"):
		return false
	if o.operation=="release_sat" and o.state!="grappled":
		return false
	if (o.operation=="grapple" or o.state=="grappled") and (not o.open or (o.cargo!="empty" and not o.delivered and o.deployed.is_empty())):
		return false
	if o.power!=(o.wing_at>=0.0) or (o.open and o.door_at<0.0):
		return false
	if (o.power and "solar" not in o.kits) or (o.link and (not o.power or "radio" not in o.kits)):
		return false
	if (o.open and "bay" not in o.kits) or (o.lander_gone and ("lander" not in o.kits or not o.link or "port" not in o.kits)):
		return false
	if o.delivered and (o.cargo not in ["food","medical"] or "arm" not in o.kits):
		return false
	var sat: Variant = o.get("deployed")
	if not sat is Dictionary or not o.get("packet") is Dictionary:
		return false
	if not sat.is_empty():
		if sat.get("body")!=(Orbit.MOON if o.cargo=="platform" else Orbit.HOME) or o.cargo not in ["relay","imager","platform"] or not o.link:
			return false
		if not Assembly.number(sat.get("time"),0,time):
			return false
		for k: String in ["x","y","z","vx","vy","vz"]:
			if not Assembly.number(sat.get(k),-1e7,1e7):
				return false
		if Orbit.distance(sat)<Orbit.radius(sat.body) or not Orbit.stable(sat):
			return false
	if o.signal:
		if sat.is_empty() or not Assembly.number(o.packet.get("time"),sat.time,time):
			return false
		if not Assembly.number(o.packet.get("range"),3.0,1e6) or not Assembly.number(o.packet.get("flux"),0,2000):
			return false
		if not Assembly.number(o.packet.get("lat"),-90,90) or not Assembly.number(o.packet.get("lon"),-180,180):
			return false
	elif not o.packet.is_empty():
		return false
	return true
