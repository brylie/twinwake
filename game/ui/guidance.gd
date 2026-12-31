# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Pure, local flight director. Its recommendations never run commands.
const Orbit := preload("res://game/model/orbit.gd")
const Flight := preload("res://game/model/flight.gd")
const Recovery := preload("res://game/model/recovery.gd")
const Objectives := preload("res://game/model/objectives.gd")
const Spacewalk := preload("res://game/model/spacewalk.gd")
const Worksite := preload("res://game/ui/worksite.gd")
const YardHUD := preload("res://game/ui/yard_hud.gd")
const Coach := preload("res://game/ui/coach.gd")


static func card(title: String, detail: String, action: String = "", caption: String = "") -> Dictionary:
	return {"title": title, "detail": detail, "action": action, "caption": caption}


static func countdown(seconds: float) -> String:
	if seconds < 60.0:
		return "%.1f s" % maxf(0, seconds)
	return "%d min %02d s" % [floori(seconds / 60.0), floori(seconds) % 60]


static func suggest(state: Dictionary, seat: int) -> Dictionary:
	var s: Dictionary = state.vessel
	if Flight.Yard.docked(s.ops) and not state.suits.is_empty(): return YardHUD.advise(state,seat)
	var lesson := Coach.lesson(state,seat)
	if not lesson.is_empty():
		return lesson
	var a := Orbit.metrics(s)
	var stage: Dictionary = state.stages[s.stage]
	var done := Objectives.completed(state.events)
	if s.impacted:
		var cause: String = "Heat shield depleted" if state.events.back().id == "heat" else "Impact on " + s.body
		return card(cause, "Return to the hangar to reload a checkpoint or rebuild.", "menu", "Flight menu")
	if s.mode == "pad":
		var note := "Assist will climb, turn east and enter a 12 km orbit." if s.guided else "Manual ascent. Pitch east with A and stage with Space."
		if s.guided and (state.radar or s.course != 0):
			note = "Assist targets 12 km eastbound. G selects a survey orbit."
			if s.course != 0:
				note = "Assist targets a %d° survey orbit. G changes the flight path." % absi(s.course)
		return card("Ready on the pad", note, "ignite", "Ignite boosters" if stage.kind == "radial" else "Ignite engine")
	if s.mode == "spool":
		if Flight.Assembly.solid(stage):
			return card("Solid ignition in " + countdown(s.release_at-s.time),"You can cancel until the clamps release.","cut","Abort start")
		return card("Engine start   ·   Release in " + countdown(s.release_at - s.time),
			"Clamps holding while thrust builds. Release is automatic.", "cut", "Abort start")
	if str(seat) in state.suits:
		return Worksite.advise(state,seat)
	if not state.suits.is_empty():
		if s.panel=="fixed":
			return card("Crewmate outside", "M shows the orbit. V joins the spacewalk. Engines stay off during EVA.")
		var task := "Operate the controls at the pod." if s.work.operator==seat else "Work at the "+String(Flight.Maintenance.NAMES[s.work.kind]).to_lower()+"."
		return card("Crewmate outside", task+" Each suit flies independently.", "eva", "Join EVA")
	if s.mode == "ascent":
		var path := "east" if s.course == 0 else ("north" if s.course == 90 else ("northeast" if s.course > 0 else "southeast"))
		match s.ascent:
			"climb":
				return card("Assist   /   Vertical climb", "No input needed. The rocket will turn %s as it climbs." % path)
			"turn":
				var next := "Side boosters will release automatically." if stage.kind == "radial" else "Next comes engine cutoff and a coast."
				return card("Assist   /   Turning %s   ·   %.0f° pitch" % [path, rad_to_deg(s.pitch)], next + "  No input needed.")
			"coast":
				if s.insert_at < 0:
					return card("Assist   /   Engines off", "Climbing toward orbit. Time acceleration unlocks above 6.5 km.")
				var delay: float = maxf(0, s.insert_at - s.time)
				var tip := "Choose 10× to skip ahead. Time slows before the next burn." if delay > 6 and state.rate == 1 else "The engine will restart automatically to round out the orbit."
				return card("Assist   /   Orbit burn in %.1f s" % delay, tip)
			"insert":
				return card("Assist   /   Circularizing", "Building horizontal speed to %.0f m/s. Cutoff is automatic." % a.circular)
	if s.mode == "burn":
		var remaining: float = maxf(0, s.plan.start + s.plan.duration - s.time)
		return card(s.plan.kind.capitalize() + " burn   ·   %.1f s left" % remaining, "The engine cuts automatically at the planned velocity.", "cut", "Abort burn")
	if not s.plan.is_empty():
		return maneuver(state)
	if not state.watch.is_empty():
		var kind: String = state.watch.kind
		var remaining: float = state.watch.time - s.time
		var title: String = {"sunrise":"Sunrise", "storm":"Storm pass", "reefs":"Coral reefs",
			"aurora":"Southern aurora", "lightning":"Night storm"}[kind]
		title += "   ·   " + countdown(remaining) if remaining > 0 else "   ·   Now"
		var detail: String = {"sunrise":"J tracks Aster.", "storm":"B tracks the eye.", "reefs":"B faces the reefs.",
			"aurora":"B looks south.", "lightning":"B tracks the eye. F6 toggles flashes."}[kind]
		if remaining <= 5.1:
			detail += "  F2 hides the interface."
		elif state.rate > 1:
			detail += "  Time slows five seconds before the view."
		else:
			detail += "  Select 200× to coast to the view."
		return card(title, detail, "end_watch", "End watch")
	if Recovery.capsule(s):
		return recovery(state, a, done)
	if s.recovery.phase == "inbound" and s.body == Orbit.MOON:
		return coast(state, "Departing Oru", "Ardin takes over soon. Wait for the capsule release cue.")
	if s.recovery.phase == "inbound" and state.rate != 1:
		return card("Returning to Ardin", "Time slows before entry. The capsule can separate automatically.")
	if Recovery.can_release(s):
		return card("Inbound to Ardin", "Drop the engine to fly heat shield first into the atmosphere.", "release_pod", "Release capsule")
	if s.throttle > 0.0:
		if Flight.Assembly.solid(stage):
			return card("Pipit   ·   %.1f s to burnout" % (s.fuel[s.stage]/stage.flow),"Fixed thrust. Drop the boosters after burnout.")
		return card("Manual flight   ·   %.0f%% thrust" % (100.0 * s.throttle), "I for steering and throttle. Cut thrust to coast.", "cut", "Cut thrust")
	if s.time < s.cool_until:
		return card("Separating   ·   %.1f s" % (s.cool_until - s.time), "Let the spent stage drift clear before the next maneuver.")
	if s.body == Orbit.HOME and (a.ap > 160000.0 or not a.bound) and done >= 2:
		return coast(state, "Coasting toward Oru", "Wait for Oru’s gravity, then plan a braking burn.")
	if state.rate > 1:
		return card("Coasting at %d×" % state.rate, "Return to normal time to plan, stage or leave the pod.", "warp:1", "Normal time")
	if s.stage + 1 < state.stages.size() and (s.fuel[s.stage] <= 0.0 or Orbit.stable(s)):
		var side: bool = stage.kind == "radial"
		return card("Orbit established" if Orbit.stable(s) else "Stage empty", "Separate the spent stage to expose the next engine.", "stage", "Drop boosters" if side else "Drop core")
	if s.body == Orbit.MOON:
		if Orbit.stable(s):
			if not s.recovery.chutes or not s.recovery.shield:
				return card("Orbiting Oru", "Recovery needs parachutes and an ablative disk. Refit in the hangar.", "menu", "Flight menu")
			return card("Orbiting Oru   ·   " + state.record_status, "Preview the escape burn and your path back to Ardin.", "plan", "Plan return")
		if a.vr < 0:
			return card("Oru approach   ·   closest pass %.2f km" % (a.pe / 1000.0), "Plan a braking burn at the low point to stay in orbit.", "plan", "Plan capture")
		return card("Leaving Oru", "The capture window has passed. Reload a checkpoint to retry.", "menu", "Flight menu")
	if Orbit.stable(s):
		if a.inclination > Flight.Planner.MAX_INCLINATION:
			var tip := "Match Oru’s orbital plane before planning a transfer."
			if state.radar:
				tip = "G opens the radar. Align with the equator to fly to Oru."
			return card("Survey orbit   ·   %.1f° inclination" % rad_to_deg(a.inclination), tip, "plan", "Plan alignment")
		var detail := "Preview the transfer to Oru, then arm the burn."
		if s.panel != "fixed" and not state.instruments.is_empty():
			detail = "Optional EVA repairs the sensors. Plan when ready for Oru."
		if state.radar:
			detail = "G opens the radar map. Repair the other sensors on EVA." if s.panel != "fixed" else "G opens the radar map. Plan when ready for Oru."
		if "solar" in s.ops.kits and not s.work.begun and s.panel!="fixed":
			detail = "Press V for a spacewalk to repair the bent solar hinge." if s.ops.power else "For a solar repair, open O and extend the wings before EVA."
		return card("Orbiting Ardin   ·   %.2f km" % (a.alt / 1000.0), detail, "plan", "Plan transfer")
	return card("Manual flight", "I for controls. Build horizontal speed near apoapsis to stay in orbit.")


static func coast(state: Dictionary, title: String, upcoming: String) -> Dictionary:
	if state.rate > 1:
		return card(title + "   ·   %d×" % state.rate, "Automatic slowdown ahead. " + upcoming)
	if state.restriction != "":
		return card(title, upcoming)
	return card(title, "Select 200× to coast faster. Time slows automatically before arrival.")


static func maneuver(state: Dictionary) -> Dictionary:
	var s: Dictionary = state.vessel
	var p: Dictionary = s.plan
	var delay: float = maxf(0, p.start - s.time)
	var title: String = "%s   ·   T−%s" % [p.kind.capitalize(), countdown(delay)]
	if not p.armed:
		if delay < 5.5:
			return card("Window closing", "Too little time to turn. Cancel and plan another window.", "cancel", "Cancel")
		var aim := "Oru low point %.2f km" % (p.pe / 1000.0) if p.kind != "return" else "Ardin entry at 6.5 km"
		if p.kind == "align":
			aim = "Match Oru’s plane"
		elif p.kind=="deorbit":
			aim = "Ardin entry at 6.5 km"
		elif p.kind=="rendezvous":
			aim = "Meet "+Flight.Rendezvous.TARGETS[p.target][2]
		elif p.kind=="match":
			aim = "Cancel relative speed"
		return card(title, "%.1f m/s over %.2f s   ·   %s" % [p.dv, p.duration, aim], "arm", "Arm & align")
	var detail := "Select 200× to skip the wait. Ignition is automatic."
	if Flight.Attitude.turning(s):
		detail = "RCS turning %.0f° to the burn direction. Wait for alignment." % rad_to_deg(Flight.Attitude.error(s))
	elif delay < 6.0:
		detail = "Aligned. The flight computer will ignite at zero."
	elif state.rate > 1:
		detail = "Time slows five seconds before automatic ignition."
	return card(title + "   ·   Armed", detail, "cancel", "Disarm")


static func recovery(state: Dictionary, a: Dictionary, done: int) -> Dictionary:
	var s: Dictionary = state.vessel
	var rec: Dictionary = s.recovery
	if rec.phase == "splash":
		var title := "Mission complete" if done == Objectives.STEPS.size() else "Capsule recovered"
		return card(title + "   ·   Splashdown at %.1f m/s" % rec.speed, "%s   ·   %d worlds surveyed   ·   Open the log to review." % [state.record_status, s.science.size()], "log", "Mission log")
	if a.alt > Orbit.AIR:
		return coast(state, "Capsule free   ·   Heat shield forward", "Atmospheric entry at 6.5 km. The shield will absorb the heat.")
	if rec.phase == "mains":
		return card("Main parachutes   ·   %.0f m to sea level" % a.alt, "Settling under the canopies. Aim for less than 12 m/s at splashdown.")
	var title := "Drogue deployed" if rec.phase == "drogue" else "Atmospheric entry"
	title += "   ·   %.1f kg ablator" % rec.ablator
	if not rec.chutes:
		return card(title, "No parachutes installed. Return to the hangar to refit.")
	var next := "mains" if rec.phase == "drogue" else "drogue"
	var trigger := "510 m" if next == "mains" else "3.1 km"
	var detail := "Auto deploys the %s at %s once slow enough." % [next, trigger] if rec.auto else "Manual deployment. Wait for a safe altitude and speed."
	if Recovery.can_deploy(s):
		return card(title, detail if rec.auto else "Safe to deploy now. Release the " + next + ".", "deploy", "Deploy " + next)
	return card(title, detail)
