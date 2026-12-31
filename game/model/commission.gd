# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## The two rover consoles operate independent drives. Set points persist
## after a key is released so a solo player can operate them in sequence.
const Outpost := preload("res://game/model/outpost.gd")
const Ground := Outpost.Ground
const Assembly := Outpost.Assembly
const Size := Assembly.Size
const JOBS := ["grid","habitat","garden","annex"]
const CONTROLS := ["set_primary","set_secondary"]
const SLEW := 0.335
const TIMEOUT := 0.31
const TOLERANCE := 0.048
const HOLD := 1.85
const BRIEFS := {
	"grid":["Power and ice","Tilt the array for local sunlight and lower the drill into the ice layer."],
	"habitat":["Cabin pressure test","Pressurise the cabin and circulate two cabin volumes per hour."],
	"garden":["First planting","Prime the leaf beds. Balance irrigation and lamp energy for one day."],
	"annex":["Calibrate the lab","Set the sample oven temperature and the spectrometer reference wavelength."],
}


static func instrument(name: String, units: String, limit: float, goal: float) -> Dictionary:
	return {"name":name,"units":units,"limit":limit,"goal":goal,"fraction":goal/limit}


static func dials(e: Dictionary) -> Array:
	var site: Dictionary = Ground.site(e.site,e)
	match e.get("project",e.job):
		"grid":
			return [instrument("Array tilt","°",90.0,site.tilt),instrument("Drill depth"," m",2.0,site.depth)]
		"habitat":
			return [instrument("Cabin"," kPa",100.0,72.0),instrument("Airflow"," m³/h",110.0,2.0*Size.HAB_VOLUME)]
		"garden":
			return [instrument("Water"," L",1.20,Outpost.CROPS.greens.water),instrument("Lights"," kWh",2.50,Outpost.CROPS.greens.power)]
		"annex":
			var temperature := roundf(86.0+site.ice*0.70) if "region" in e else 105.0
			return [instrument("Oven"," °C",300.0,temperature),instrument("Reference"," nm",900.0,589.0)]
	return []


static func initial() -> Dictionary:
	return {"setting":[0.0,0.0],"rates":[0.0,0.0],"ttl":[0.0,0.0],"steady":0.0}


static func interrupt(panel: Dictionary) -> void:
	if panel.is_empty(): return
	panel.rates.fill(0.0)
	panel.ttl.fill(0.0)
	panel.steady = 0.0


static func command(panel: Dictionary, cmd: Dictionary) -> String:
	if cmd.op not in CONTROLS or not Assembly.number(cmd.get("value"),-1.0,1.0):
		return "Check the two instrument controls."
	var i := CONTROLS.find(cmd.op)
	panel.rates[i] = float(cmd.value)
	panel.ttl[i] = TIMEOUT
	return ""


static func step(e: Dictionary, dt: float) -> bool:
	var panel: Dictionary = e.setup
	var targets := dials(e)
	var stable := true
	for i in range(2):
		panel.ttl[i] = maxf(0,panel.ttl[i]-dt)
		if panel.ttl[i]<=0: panel.rates[i] = 0.0
		panel.setting[i] = clampf(panel.setting[i]+dt*SLEW*panel.rates[i],0.0,1.0)
		if absf(panel.setting[i]-targets[i].fraction)>TOLERANCE or panel.rates[i]!=0:
			stable = false
	panel.steady = panel.steady+dt if stable else 0.0
	return panel.steady>=HOLD


static func valid(e: Dictionary) -> bool:
	var panel: Variant = e.get("setup")
	if not panel is Dictionary: return false
	if e.phase!="commission": return panel.is_empty()
	if e.project not in JOBS or e.project not in e.modules: return false
	if not Assembly.number(panel.get("steady"),0,HOLD): return false
	for k: String in ["setting","rates","ttl"]:
		if not panel.get(k) is Array or panel[k].size()!=2: return false
		for x: Variant in panel[k]:
			if not Assembly.number(x,-1 if k=="rates" else 0,TIMEOUT if k=="ttl" else 1.0): return false
	return true
