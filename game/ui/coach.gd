# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Teaching prompts are a read-only view of host telemetry. The same
## actions remain available through instruments, shortcuts and operations.
const Flight := preload("res://game/model/flight.gd")
const Orbit := Flight.Orbit
const Program := Flight.Program
const Payload := Flight.Payload
const Recovery := Flight.Recovery
const Lander := Flight.Lander
const Attitude := Flight.Attitude
const Docking := preload("res://game/ui/docking.gd")
const SHARED := ["gear","sample_rock","debrief","tasks","ops","atlas","log","menu","science","warp:1","warp:200","eva","end_watch","entry_lab"]+Payload.ACTIONS


static func cue(title: String, detail: String, op: String="", caption: String="") -> Dictionary:
	return {"title":title,"detail":detail,"action":op,"caption":caption}


static func separate_lark(state: Dictionary, title: String, detail: String) -> Dictionary:
	var issue := Flight.lark_issue(state)
	if issue!="": return cue("Lark still coupled",issue)
	var pin: Dictionary = state.vessel.get("oru",{}).get("target",{})
	var fixed := Lander.Course.follows_beacon(state.vessel)
	if not pin.is_empty():
		detail = "Landing   "+Lander.Course.coordinates(pin)+"   ·   Review with G."
		if Lander.margin(state.vessel,pin)<0.0:
			title = "Low return margin"
			detail = "Lower the orbit before descending to the beacon." if fixed else "Review G. Lower the orbit or pick a closer landing."
	elif fixed:
		detail = "Follow the outpost beacon. The orbiter keeps circling."
	else:
		detail = "Press G to pick a coordinate, or separate to brake on the current track."
	return cue(title,detail,"detach","Separate Lark")


static func climb(state: Dictionary, a: Dictionary, seat: int) -> Dictionary:
	var s: Dictionary = state.vessel
	var id: String = s.training.id
	var timing: Dictionary = state.get("timing",{})
	var elapsed: float = s.time-s.release_at
	var predicted: float = state.get("coast_peak",0.0)
	var profile := Flight.TestRange.profile(id)
	var bearing := "north" if id in Program.POLAR else "east"
	var target: float = Flight.TestRange.TARGETS[profile]/1000.0
	var engineer: bool = state.crew.size()==2 and state.pilot!=seat
	var stage: Dictionary = state.stages[s.stage]
	if s.throttle<=0.0:
		if s.fuel[s.stage]<=0.0 and s.stage+1<state.stages.size():
			return cue("Stage empty   ·   Still climbing","Drop dry mass, then light the next engine with Z.","stage","Stage   Space")
		if s.stage>0 and s.fuel[s.stage]>=stage.fuel-1e-6:
			return cue("Next engine ready   ·   "+Program.Assembly.motor(stage).name,"Ignite now to keep climbing. W / S adjusts thrust.","full","Full thrust   Z")
		if Flight.can_queue(s):
			return cue("Coast to the highest point","Burn forward near the peak to lift the low side of the orbit.","queue","Queue burn")
		if predicted<Flight.TestRange.goal(id) and s.fuel[s.stage]>0:
			return cue("Short of the target   ·   %.2f km" % (predicted/1000.0),"Another burst adds height. Cut again with X.","full","Relight   Z")
		if s.fuel[s.stage]<=0.0 and predicted<Flight.TestRange.goal(id):
			return cue("Out of fuel   ·   %.2f km peak" % (predicted/1000.0),"Try more fuel or a more efficient motor. Esc to refit.","menu","Flight menu")
		return {}
	var tip: bool = profile in ["arc","orbit"] and not s.training.turn
	var at := maxi(200,int(timing.get("turn",250)))
	if tip and a.alt<at:
		return cue("Vertical climb   ·   %.0f m" % a.alt,"Plan to turn %s at %d m. A / D trims pitch." % [bearing,at])
	var called := Flight.cutoff_called(s,state.events)
	if tip and not called and not engineer:
		return cue("Begin the turn   ·   %.0f m" % a.alt,"More sideways speed carries you farther. A / D trims pitch.","tip","Turn "+bearing)
	if Program.Assembly.solid(stage):
		return cue("Pipit   ·   %.1f s to burnout" % (s.fuel[s.stage]/stage.flow),"Fixed thrust. Drop both motors with Space when empty.")
	var peak := "%.2f km" % (predicted/1000.0) if predicted<100000 else "over 100 km"
	var headline := "Peak if cut now    "+peak
	var text := "Aim for %.1f km. W / S adjusts thrust." % target
	if not timing.is_empty() and not s.guided:
		var left: float = timing.seconds-elapsed
		text = ("Cue in %.1f s" % left if left>0 else "Cutoff cue reached")+"   ·   Aim for %.1f km" % target
	if engineer:
		if called: return cue("Cutoff called   ·   "+peak,"The pilot controls thrust. You deploy the chutes.")
		return cue(headline,text,"call_cut","Call cutoff")
	if called: text = "Engineer calls cutoff. X cuts the engine."
	return cue(headline,text,"cut","Cut thrust   X")


static func lesson(state: Dictionary, seat: int) -> Dictionary:
	var s: Dictionary = state.vessel
	var id: String = s.training.id
	if s.impacted or s.recovery.phase=="splash":
		if id=="":
			return {}
		var passed := Program.passed(s,state.events)
		var title: String = "Recovered   ·   %.1f m/s" % s.recovery.speed if not s.impacted else state.events.back().title
		var text := "Review the missed steps and retry with the same design."
		if passed:
			title = Program.FLIGHTS[id].name+" complete   ·   %.1f m/s" % s.recovery.speed
			var points := Program.research_receipt(state.events)
			text = points if points!="" else "Review the flight and choose your next mission."
			if "trip" in s.expedition:
				title = "Shipment recovered   ·   %.1f m/s" % s.recovery.speed
				text = Program.feedback(state.events)
				if state.program_error!="": text = state.program_error
		return cue(title,text,"debrief","Debrief")
	if not s.lander.is_empty():
		if s.lander.phase=="docking" and not s.lander.approach.assisted:
			return approach(s,state.crew.size()==2,seat==state.pilot)
		return lunar(state)
	if s.ops.get("fairing_at",-1.0)>=0 and s.time-s.ops.fairing_at<4.2 and s.mode=="ascent":
		return cue("Fairing clear   ·   Lark exposed","Above the air, shed the cover. Keep Lark for Oru.")
	if id!="" and s.mode=="pad":
		if id in Program.POLAR and s.course!=90:
			return cue("Launch toward the north pole","Set a 90° path on the radar map before ignition.","atlas","Set course")
		var title: String = Program.FLIGHTS[id].name
		var text: String = {
			"hop":"Ignite, then watch the climb speed. The engine cuts itself.",
			"edge":"Climb straight through the 6.5 km atmosphere.",
			"arc":"Wait for 200 m. Then call the turn toward the east.",
			"orbit":"After cutoff, queue a prograde burn at the high point."
		}.get(id,"Reach orbit first. Open P for the flight checklist.")
		if not s.guided:
			text = "Hand flight. Cut with X near a 2 km predicted peak." if id=="hop" else "Cut with X near an 8 km predicted peak."
			if id not in ["hop","edge"]: text = "Turn %s above 200 m. Cut with X near %d km." % ["north" if id in Program.POLAR else "east",8 if id=="arc" else 12]
			if not state.get("timing",{}).is_empty(): text = "Hand cutoff cue at %.1f s after release. Press X." % state.timing.seconds
			if state.crew.size()==2 and seat!=state.pilot: text = "Call cutoff during the climb. The pilot cuts power."
		if "lander" in s.ops.kits: text = "Lark rides above the pod. Its cover opens at 6.5 km."
		if Program.Assembly.solid(state.stages[0]): text = "Pipit lights at release. Full power until empty."
		return cue(title,text,"ignite","Ignite boosters" if state.stages[0].kind=="radial" else "Ignite engine")
	if s.mode in ["pad","spool","burn"] or not s.plan.is_empty() or not state.suits.is_empty() or not state.watch.is_empty():
		return {}
	var a := Orbit.metrics(s)
	if Flight.hand_climb(s):
		var guidance := climb(state,a,seat)
		if not guidance.is_empty(): return guidance
	if id in Program.SUBORBITAL and not Recovery.capsule(s):
		if s.mode=="ascent":
			if id=="arc" and not s.training.turn:
				if a.alt<200:
					return cue("Climb straight up","Wait for 200 m before tipping the rocket east.")
				return cue("Start the turn   ·   %.0f m" % a.alt,"Divert thrust sideways to travel farther from the pad.","tip","Turn east")
			if id=="arc":
				return cue("Arcing east   ·   %.0f m/s sideways" % a.vt,"After cutoff, gravity will bend this path back to the sea.")
			if id=="edge":
				return cue("Climbing   ·   %+.0f m/s" % a.vr,"The high point rises as the engine adds speed.")
			return cue("Liftoff   ·   %+.0f m/s" % a.vr,"Thrust exceeds weight. Watch the climb after cutoff.")
		if a.vr>0.0:
			if (state.crew.size()==1 or seat!=state.pilot) and not state.instruments.is_empty() and Flight.sample_issue(s,state.instruments,state.rate)=="":
				if id=="arc" and a.alt>=Orbit.AIR and "gravity" in state.instruments and "coast_survey" not in Program.marks(state.events,s):
					return cue("Above the atmosphere","Log gravity now for an extra research point on recovery.","science","Science   N")
				if s.science.is_empty():
					return cue("Coasting up   ·   %+.1f m/s" % a.vr,"Optional experiment. Record a reading before pod release.","science","Science   N")
			return cue("Coasting up   ·   %+.1f m/s" % a.vr,"The engine is off. Gravity is slowing the climb.")
		if Recovery.can_release(s):
			return cue("Descending   ·   %.0f m" % a.alt,"Leave the engine behind so the pod can slow down.","release_pod","Release pod")
		return cue("Missed the release height","Retry and release as soon as the climb turns negative.","menu","Flight menu")
	if Recovery.capsule(s):
		if id=="hop" and s.recovery.phase=="capsule" and Recovery.can_deploy(s):
			return cue("Falling   ·   %.1f m/s" % a.speed,"The small chute steadies you before the mains open.","deploy","Open drogue")
		if id=="hop" and s.recovery.phase=="drogue":
			if Recovery.can_deploy(s):
				return cue("Ready for the big canopies","More area means more drag. Aim for 12 m/s or less.","deploy","Open mains")
			return cue("Drogue out   ·   %.0f m" % a.alt,"Wait for inflation and a height below 1,300 m.")
		if id=="arc" and s.recovery.phase=="mains":
			return cue("Downrange   ·   %.1f / 10 km" % (s.training.range/1000.0),"Horizontal speed carried us away from the launch pad.")
		return {}
	if s.mode=="ascent":
		if id=="orbit" and s.ascent=="coast":
			if not s.training.insert:
				return cue("Coast to the highest point","Queue a forward burn now to lift the low point.","queue","Queue burn")
			return cue("Circularization queued","The engine restarts near the top. Watch the path in M.")
		return {}
	if s.recovery.phase=="inbound" and s.body==Orbit.HOME and state.rate==1 and not Recovery.can_release(s):
		return cue("Entry path set   ·   %.1f km" % (a.pe/1000.0),"Wait for descent. The low point now lies inside Ardin.")
	if s.ops.state!="":
		return approach(s,state.crew.size()==2 and state.assignment!="",seat==state.pilot)
	if s.recovery.phase!="stowed" or not Orbit.stable(s) or s.stage+1<state.stages.size() or s.time<s.cool_until:
		return {}
	if Payload.busy(s):
		return moving_part(s)
	if state.rate>1:
		if id=="polar" and "high_latitude" not in Program.marks(state.events,s):
			return cue("Mapping   ·   %d×" % state.rate,"Time returns to 1× when the ship reaches 70° latitude.","warp:1","Normal time")
		return {}
	if ("manifest" in s.ops or "collect" in s.ops) and s.body==Orbit.MOON:
		if not s.ops.link: return radio(s)
		if Payload.waiting_cases(s.ops):
			var cargo := "Collect cold cases" if "collect" in s.ops else "Store the samples"
			return cue(cargo,"Match Waystation and dock at the ferry pier.","meet_waystation","Meet station")
		if "collect" in s.ops:
			return cue("Samples aboard   ·   %.0f kg" % (s.ops.cases*Program.Cargo.CASE_KG),"Bring them to Ardin for analysis.","plan","Plan return")
		var manifest: Dictionary = s.ops.manifest
		if s.ops.exchanged<Program.Cargo.transfers(manifest).size():
			return cue("Waystation   ·   Match orbits","Fly a phasing orbit, then arm the second burn to match speed.","meet_waystation","Meet station")
		if not Program.Cargo.landing(manifest) or s.ops.lander_gone:
			return cue("Freight secured","Plan your escape from Oru. Recover on Ardin to credit the cargo.","plan","Plan return")
		if not s.expedition.synced:
			return cue("Download the beacon fix","Waystation transmits the coordinates of the surface site.","sync_base","Sync site")
		return separate_lark(state,"Lark ready   ·   %.0f kg freight" % Program.Cargo.mass(Program.Cargo.ground(manifest)),"Take the top stage down. The orbiter keeps circling.")
	if id=="":
		if s.body==Orbit.MOON and "lander" in s.ops.kits and not s.ops.lander_gone:
			if "solar" in s.ops.kits and "radio" in s.ops.kits and "port" in s.ops.kits:
				if not s.ops.link: return radio(s)
				return separate_lark(state,"Lark   ·   "+Program.Assembly.MANIFEST[s.ops.freight],"Descend here or use O to plan a return.")
			return cue("Lark needs more equipment","Fit solar wings, radio and a collar to land next time.","plan","Plan return")
		return {}
	var done := Program.marks(state.events,s)
	if id in Program.LANDINGS and s.body==Orbit.MOON and "rejoin" not in done:
		if not s.ops.link:
			return radio(s)
		if id in Program.Outpost.SURFACE and id!="scout" and not s.expedition.synced:
			return cue("Station in range","Get the latest landing fix from Waystation.","sync_base","Sync site")
		return separate_lark(state,"Oru orbit   ·   Return ship ready","Take the top stage down. The orbiter keeps circling.")
	if id=="platform" and s.body==Orbit.MOON:
		if not s.ops.link: return radio(s)
		if s.ops.deployed.is_empty():
			if not s.ops.open: return cue("Oru orbit   ·   Waystation","Check the orbit is stable. Open the payload doors.","open_bay","Open bay")
			return cue("Ready for deployment","A sideways spring releases the platform.","deploy_sat","Release")
		if not s.ops.signal:
			var range_m := Flight.Rendezvous.distance(s,Payload.satellite(s))
			if range_m<3.0: return cue("Waystation   ·   %.1f m" % range_m,"Wait for the platform to drift 3 m clear.")
			return cue("Solar blankets out","Confirm Waystation can relay a message.","signal","Check signal")
		if s.ops.open: return cue("Relay online","Secure the doors before leaving Oru.","close_bay","Close bay")
	if id in Program.LUNAR or s.body==Orbit.MOON:
		return {}
	if id=="polar":
		if "beam" not in done:
			return cue("Sweep beside the ground track","Choose Left or Right in G to look past the centre line.","atlas","Aim radar")
		if "high_latitude" not in done:
			return cue("Head for the pole   ·   %.1f°" % rad_to_deg(asin(s.z/a.r)),"Use 200× to reach high latitudes. Both seats agree.","warp:200","Coast 200×")
		if "site" not in done:
			return cue("Mark a landing candidate","Pick a revealed point in G and save a shared pin.","atlas","Choose site")
	if id=="eva" and "boarded" not in done:
		if not s.ops.power: return radio(s)
		return cue("Solar hinge jammed","One suit controls the motor. Take a crank to the far hinge.","eva","Leave pod")
	if id in ["relay","imager","station","supply","rescue","service"]:
		if not s.ops.link:
			return radio(s)
		if id in ["relay","imager"]:
			if s.ops.deployed.is_empty():
				if not s.ops.open:
					return cue("Prepare the satellite","Open the bay. The satellite already shares our speed.","open_bay","Open bay")
				return cue("Clear to release "+("Kite" if id=="relay" else "Tern"),"A small spring pushes the satellite into its own orbit.","deploy_sat","Deploy")
			if not s.ops.signal:
				var sat := Payload.satellite(s)
				var metres := Flight.Rendezvous.distance(s,sat)
				if metres<3.0:
					return cue("Separation   ·   %.1f m" % metres,"Wait for 3 m of clearance before calling the satellite.")
				return cue("Clear of the ship   ·   %.1f m" % metres,"Request a downlink to confirm the satellite is working.","signal","Check signal")
			if s.ops.open:
				return cue("Downlink confirmed","O shows the received data. Secure the doors for entry.","close_bay","Close bay")
		elif id=="service" and "release_sat" not in done:
			return cue("Kite’s antenna is offline","Meet the relay in its service orbit and match speed.","meet_kite","Find Kite")
		elif id in Program.STATION and "depart" not in done:
			return cue("Harbor is ahead and higher","Our lower orbit gains on the station. Time the intercept.","meet_harbor","Meet Harbor")
	if id=="orbit":
		var paired: bool = state.crew.size()==2
		if "retro" not in done and seat==state.pilot:
			if s.rcs.mode=="retrograde":
				return cue("RCS turning   ·   %.0f° to go" % rad_to_deg(Attitude.error(s)),"Turning changes the ship’s aim. The orbit stays the same.")
			return cue("Orbit closed   ·   %.2f km low point" % (a.pe/1000.0),"Face backward before slowing down for atmospheric entry.","retrograde","Retrograde")
		var low: float = Orbit.metrics(Flight.Planner.trial(s,s.training.trial)).pe
		if not Flight.Planner.in_corridor(low):
			if paired and seat==state.pilot:
				return cue("Review the engineer’s trial","Follow their speed choice on the chart. You arm the final burn.","entry_lab","Entry chart")
			return cue("Find an entry path","Test a speed change in M. Aim for a low point near −2 km.","entry_lab","Entry chart")
		if "retro" not in done:
			return cue("Entry path ready","The pilot must face retrograde before you can send this burn.")
		return cue("Entry path   ·   %.2f km low point" % (low/1000.0),"Calculate burn time using your chosen speed change.","deorbit","Send plan" if paired else "Plan deorbit")
	return cue("Plan the way home","A short retrograde burn lowers the far side into the air.","deorbit","Plan deorbit")


static func radio(s: Dictionary) -> Dictionary:
	if not s.ops.power:
		return cue("Power the payload","Unfold the solar wings to supply the radio and equipment.","power","Extend wings")
	return cue("Power available","Connect the antenna to exchange commands and data.","link","Connect radio")


static func moving_part(s: Dictionary) -> Dictionary:
	if s.ops.operation=="transfer_cases":
		return cue("Sample transfer","A sealed case moves through the pressurised tunnel.")
	if "fit" in s.ops:
		if s.ops.fit.stage=="deploy":
			return cue("Deploying   ·   "+Program.Cargo.NAMES[s.ops.fit.kind],"Stay clear until the hinges lock.")
		var wait := maxf(0,Flight.Yard.LIFT-(s.time-s.ops.arm_at))
		return cue("Moving the pallet   ·   %.1f s" % wait,"The arm travels along the rail and holds the load for EVA.")
	if s.ops.operation=="transfer_pallet":
		var remaining := maxf(0.0,Program.Cargo.TRANSFER-(s.time-s.ops.arm_at))
		return cue("Station arm   ·   %.1f s" % remaining,"The arm pulls the pallet clear before turning. Wait for the latch.")
	if s.ops.operation!="":
		return cue("Cargo arm in motion","The crew must stay inside until the arm is clear.")
	if s.ops.wing_at>=0.0 and s.time-s.ops.wing_at<Payload.WING_TIME:
		return cue("Deploying solar wings","Wait for both panels to lock in place.")
	return cue("Cargo doors moving","Wait for the hinges to reach their stops.")


static func approach(s: Dictionary, paired: bool, pilot: bool) -> Dictionary:
	var o := Flight.Rendezvous.controls(s)
	if Payload.busy(s):
		return moving_part(s)
	var title := "%s   ·   %.1f m   ·   %.2f m/s" % [Flight.Rendezvous.name_of(o.target),Flight.Rendezvous.remaining(o),maxf(0,o.closing)]
	var station: String = Flight.Rendezvous.name_of(o.target)
	if Attitude.turning(s):
		return cue(title,"RCS jets are aligning the ship with the approach corridor.")
	if o.target in Flight.Rendezvous.COLLARS and o.state in Docking.LOCAL and not Flight.Rendezvous.aligned(o):
		if paired and not pilot:
			return cue("Line up with "+station,Docking.instruction(o))
		if o.state=="ready" and not Flight.Rendezvous.in_corridor(o):
			return cue("Halted   ·   %.1f m to %s" % [o.gap,station],
				"Hold here while the engineer brings the port into line." if paired else Docking.instruction(o))
		if not paired and o.state=="approach":
			return cue(title,Docking.instruction(o),"brake_close","Stop closing")
	match o.state:
		"hold":
			return cue(title,"Close slowly. The approach will brake at 9 m.","close_target","Approach")
		"approach":
			return cue(title,"Speed set to %.2f m/s. W and S adjust it. Hold brakes." % Flight.Rendezvous.setting(o),"brake_close","Stop closing")
		"final":
			if o.target in Flight.Rendezvous.COLLARS:
				var pace := Flight.Rendezvous.setting(o)
				if pace>Flight.Rendezvous.SOFT_SPEED:
					if o.gap<4.2:
						return cue("Slow for contact   ·   %.2f m/s" % o.closing,"Step down to 0.10 m/s before the ring catches.","slower","Slower   S")
					return cue(title,"At 4 m, slow from %.2f to 0.10 m/s in steps." % pace,"brake_close","Stop closing")
				return cue(title,"Hold 0.10 m/s and let the soft ring absorb the motion.","brake_close","Stop closing")
			return cue(title,"Coast up beside Kite. Hold pauses the approach.","brake_close","Stop closing")
		"ready":
			if o.closing>0.001: return cue(title,"Braking to a hold. Wait until the relative speed reaches zero.")
			if o.recheck=="fast":
				return cue("Safety stop   ·   Too fast","Try again at 0.10 m/s. The collars are still aligned.","final","Retry slowly")
			if o.target in Flight.Rendezvous.COLLARS:
				return cue(title,"Enter the corridor. Slow to 0.10 m/s before contact.","final","Creep in")
			return cue(title,"Close the last metres beside Kite.","final","Creep in")
		"capture":
			if o.target=="kite":
				if not o.open:
					return cue(title,"Open the bay so the folded arm can reach the relay.","open_bay","Open bay")
				return cue(title,"Close the jaws around Kite’s rail and move it into reach.","grapple","Grapple Kite")
			if s.time-o.coupled_at<Flight.Rendezvous.SETTLE:
				return cue("Contact","The spring ring is absorbing the last bit of motion.")
			return cue("Soft capture","Engage the clamps and draw the docking seals together.","dock","Lock clamps")
		"locking":
			return cue("Clamps engaging","All six locks must seat before crew or cargo transfer.")
		"releasing":
			return cue("Releasing "+station,"The clamps open first. The springs push the collars apart.")
		"grappled":
			if s.panel!="fixed":
				return cue("Kite secured","One suit steers the arm. The other reconnects the antenna.","eva","Leave pod")
			return cue("Antenna repaired","Swing the arm away to put Kite back in service.","release_sat","Release Kite")
		"docked":
			if o.target=="waystation":
				if Payload.waiting_cases(o):
					if "collect" in o:
						return cue("Cold lockers   ·   %.0f kg" % (o.collect*Program.Cargo.CASE_KG),"Load the sample cases before releasing the collar.","transfer_cases","Load samples")
					return cue("Waystation   ·   Preserve samples","Store these cases for a later courier flight.","transfer_cases","Store samples")
				if "fit" in o:
					if o.fit.verified: return cue("Joint verified","Retract the boom and bring the new module online.","commission","Deploy")
					if "beam" in o.fit: return cue("Power truss   ·   Lift together","Take an end of the beam and fly it to the receivers.","eva","Leave pod   V")
					if "install" in o.fit: return cue("Frame supported","Fit the prefabricated sections from outside.","eva","Leave pod   V")
					var duty: String = "Bring the "+Flight.Yard.PART[o.fit.kind].to_lower()+" from Lark." if pilot else "Take the torque driver to the upper bolt."
					return cue("Boom secured   ·   EVA ready",duty,"eva","Leave pod   V")
				var transfers := Program.Cargo.transfers(o.get("manifest",{}))
				if o.get("exchanged",0)<transfers.size():
					var line: Dictionary = transfers[o.exchanged]
					var action := "Take aboard" if line.route=="fetch" else ("Lift module" if line.kind in Program.Cargo.HARDWARE else "Store")
					return cue("Transfer   %d / %d   ·   %s" % [o.exchanged+1,transfers.size(),Program.Cargo.NAMES[line.kind]],"Run the arm to move %.0f kg between the ship and station." % Program.Cargo.KG[line.kind],"transfer_pallet",action)
				if "assembly_lab" in s.expedition:
					return cue("EVA lab complete","Try another module in Esc or return to the hangar.","menu","Lab options")
				return cue("Waystation   ·   Load secured","Open the clamps and back away before firing the engines.","depart","Undock")
			if "cabin" in o.kits and o.passengers==0:
				return cue("Docked   ·   Two spare seats","Mira and Teo need a ride home. Check your return mass.","rescue","Board crew")
			if o.cargo in ["food","medical"] and not o.delivered:
				if not o.open:
					return cue("Docked   ·   Ready for supplies","Open the cargo doors to give the arm access.","open_bay","Open bay")
				return cue("Cargo in reach","Move the crates to Harbor. The ship gets lighter.","unload","Transfer")
			if o.open:
				return cue("Harbor resupplied","Secure the cargo doors before departure.","close_bay","Close bay")
			return cue("Docked   ·   %d seats occupied" % (2+o.passengers),"Release the collar and back away on small jets.","depart","Undock")
		"backing":
			return cue(title,"Back away before firing the main engine.")
	return {}


static func lunar(state: Dictionary) -> Dictionary:
	var s: Dictionary = state.vessel
	var l: Dictionary = s.lander
	var a := Orbit.metrics(s)
	match l.phase:
		"plane_out","brake_point","plane_home":
			var burn: String = {"plane_out":"Turn toward the site","brake_point":"Brake for landing","plane_home":"Match the orbiter’s plane"}[l.phase]
			var wait := maxf(0,l.date-s.time)
			if not l.gear and l.phase!="plane_home":
				return cue(burn+"   ·   T−%.1f s" % wait,"Extend the legs before braking over the selected site.","gear","Extend legs")
			return cue(burn+"   ·   T−%.1f s" % wait,"Both seats can vote for warp. The clock slows before the burn." if wait>6.0 else "Watch the crossing. Guidance will burn at zero.")
		"descent":
			if "release" in l:
				var remaining: float = Lander.RELEASE_TIME-(s.time-l.parked.time)
				var text := "Jets move us clear so the exhaust misses the orbiter."
				return cue("Lark free   ·   Clear in %.1f s" % remaining,text,"gear" if not l.gear else "","Extend legs" if not l.gear else "")
			if not l.gear:
				return cue("Lander free   ·   %.1f m/s sideways" % a.vt,"Extend the legs. Oru has no air to fill a parachute.","gear","Extend legs")
			if a.vt>1:
				return cue("Braking   ·   %.1f m/s sideways" % a.vt,"Cancel horizontal motion to keep the feet from sliding.")
			if s.throttle<0.01:
				return cue("Free fall   ·   %.1f m/s down" % -a.vr,"The landing computer waits to save fuel before braking.")
			if a.alt<115.0 and "seed" in s.get("oru",{}):
				var grade := Lander.Atlas.slope(Lander.Atlas.surface(s))
				return cue("Radar   ·   %.1f° slope   ·   %.2f m/s down" % [grade,-a.vr],
					"Sloped ground. A slower touchdown costs extra fuel." if grade>=3 else "Gentle ground. Watch the descent rate as the legs settle.")
			return cue("Powered descent   ·   %.2f m/s down" % -a.vr,"Thrust slows the fall. Touch down below 2.5 m/s.")
		"surface":
			if not l.sample and l.sample_at>=0.0:
				return cue("Sampling Oru","Wait for the drill to retract before lifting off.")
			if not l.sample:
				var where := Lander.Atlas.name_for(Lander.Atlas.surface(s)) if "landed" in s.get("oru",{}) else "On Oru"
				var tip := "Collect a rock while the parked ship continues around Oru."
				if "landed" in s.get("oru",{}):
					tip = "Collect a rock. Check O for slope and return margin."
				return cue(where+"   ·   %.2f m/s touchdown" % l.touch,tip,"sample_rock","Take sample")
			if s.get("expedition",{}).get("phase")=="packed":
				var load: String = Program.Assembly.MANIFEST[s.expedition.cargo]
				if "trip" in s.expedition and s.expedition.cargo=="empty": load = "Sample pickup"
				return cue("Lark   ·   "+load,"Move the crew and equipment onto the rover.","deploy_rover","Board Trail")
			if "trip" in s.expedition:
				var pickup: Dictionary = s.expedition.trip
				var msg := "%.0f kg in cases   ·   %.0f kg refuelled   ·   %.0f m/s Δv" % [pickup.back*Program.Cargo.CASE_KG,pickup.taken,Lander.budget(l)]
				return cue("Trail parked   ·   Ready for ascent",msg,"ascend","Lift off")
			if s.ops.remote: return cue("Researchers inside","Return Lark uncrewed using the relay.","ascend","Remote lift")
			if "log_only" in s.expedition:
				return cue("Readings logged   ·   No new beacon","Compare the landing log in Tracking before flying again.","ascend","Lift off")
			return cue("Sample aboard   ·   %.0f m/s reserve" % Lander.budget(l),"Launch into a lower orbit to catch up with the ship.","ascend","Lift off")
		"ascending":
			return cue("Climbing   ·   %.0f m/s sideways" % a.vt,"Build horizontal speed to stay in a 3.1 km parking orbit.")
		"parking":
			return cue("Low orbit   ·   %.2f km" % (a.alt/1000.0),"Choose a window that puts us just behind the orbiter.","plot_join","Plan reunion")
		"window","transfer":
			var title := "Intercept" if l.phase=="window" else "Velocity match"
			var seconds: float = maxf(0,l.date-s.time)
			var hint := "Both seats can agree to 200×. Time slows before ignition." if seconds>6 else "Automatic burn at zero. Watch the gap to the return ship."
			return cue(title+"   ·   T−%.1f s" % seconds,hint)
		"berth":
			var what := "Finish the approach together or use docking assist."
			if l.get("cargo_kg",0)>0 and "trip" in s.expedition:
				what = "Dock to transfer %.0f kg of samples to the capsule." % l.cargo_kg
			return cue("Matched   ·   Port %.1f m ahead" % (l.gap-l.contact-Flight.Rendezvous.TRAVEL),what,"rejoin","Auto dock")
		"docking":
			if l.approach.state=="locking": return cue("Docking assist   ·   Locking","Six clamps draw the collars together.")
			if l.approach.state=="capture": return cue("Docking assist   ·   Contact","Wait for the spring ring to settle.")
			return cue("Docking assist   ·   %.1f m" % Flight.Rendezvous.remaining(l.approach),"The jets cancel the sideways offset before contact.")
		"handover":
			var detail := "Crew and samples are crossing into the return pod."
			if l.remote: detail = "Robotic transfer in progress. The crew stays on Oru."
			return cue("Docked   ·   Transfer %.1f s" % (Lander.HANDOVER-s.time+l.latched_at),detail)
	return {}
