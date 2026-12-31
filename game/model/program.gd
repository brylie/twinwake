# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## One program belongs to the host. A flight is evaluated only from its own
## telemetry and event log. An older success never ticks a new flight's boxes.
const Assembly := preload("res://game/model/assembly.gd")
const Orbit := preload("res://game/model/orbit.gd")
const Payload := preload("res://game/model/payload.gd")
## In paired lessons, one seat programs maneuvers and runs equipment.
## The other actually flies, including arming or cancelling any plan.
const Outpost := preload("res://game/model/outpost.gd")
const Cargo := Assembly.Cargo
const Logistics := Outpost.Logistics
const Expedition := preload("res://game/model/expedition.gd")
const SLIDE := preload("res://game/model/rendezvous.gd").SIDE
const SYSTEMS := ["course","queue","call_cut","trial","deploy","auto_chutes","plan","deorbit","rendezvous",
	"meet_harbor","meet_kite","meet_waystation","dock","gear","sample_rock","plot_join","beam","aim_landing","clear_landing"]+Expedition.ENGINEER+Payload.ACTIONS+SLIDE
const Technology := preload("res://game/model/technology.gd")
const FORMAT := 8
const TRIAL_LIMIT := 60
const SUBORBITAL := ["hop", "edge", "arc"]
const STATION := ["station", "supply", "rescue"]
# Practice follows safe recovery. The open building lab includes all
# three structures, and the two-ended beam is part of the power truss.
const PRACTICE_MISSIONS := {
	"practice":"scout", "grid":"grid", "habitat":"habitat", "garden":"garden", "builder":"garden",
	"loft":"depot", "truss":"truss", "beam":"truss", "pier":"pier"
}
# Freight destinations depend on the manifest. A visit to Waystation
# may end in orbit or continue to the surface.
const LANDINGS := ["land"]+Outpost.SURFACE
const LUNAR := ["oru","platform"]+LANDINGS+Cargo.PROJECTS
const FIELD_KIT := ["chute","shield","radio","solar","port","lander"]
const HAUL := ["lunar_orbit","sync_base","detach","landed","sample_rock","deploy_rover","delivery","park_rover","ascend","rejoin","return_burn","safe"]
const POLAR := ["polar", "imager"]
const PAYLOAD := {"relay":"relay", "imager":"imager", "supply":"food","platform":"platform"}
const FLIGHTS := {
	"hop":{
		"name":"First splash", "needs":[], "hint":"Try a Swift with a partial fuel load.",
		"goal":"Start with one pod. Fit a nose, tank, engine and parachutes. Fly above 1.5 km and bring the crew home.",
		"why":"Test a cutoff in the workshop. Momentum carries you higher after you cut thrust. Aim for 2 km.",
		"crew":"Pilot releases the pod on descent. Engineer opens the drogue and then the main chutes.",
		"parts":["chute"], "steps":["liftoff","hop_alt","capsule","drogue","mains","safe"]},
	"edge":{
		"name":"Edge of space", "needs":["hop"], "hint":"Long tanks let one engine carry more fuel.",
		"goal":"Fit a shield. Carry enough fuel to pass 6.5 km, then return. Try a second tank for a research bonus.",
		"why":"Delta-v measures how much speed the engines can add. Gravity and drag use part of that budget on the way up.",
		"crew":"Engineer sets the fuel load and deploys chutes. Pilot controls thrust and pod separation.",
		"parts":["chute","shield"], "steps":["liftoff","clear_air","entry","capsule","safe"]},
	"arc":{
		"name":"Across the bay", "needs":["edge"], "hint":"Guidance can manage cutoff after the turn.",
		"goal":"Call the turn during ascent and recover at least 10 km away from the pad.",
		"why":"Sideways speed keeps carrying you east while gravity bends the flight path down. With enough speed you would miss the ground.",
		"crew":"Pilot times the turn to clear 10 km. Engineer handles both stages of the parachutes.",
		"parts":["chute","shield"], "steps":["liftoff","tip","clear_air","capsule","downrange","safe"]},
	"orbit":{
		"name":"Close the orbit", "needs":["arc"], "hint":"A stage ring lets you shed empty tanks.",
		"goal":"Queue a prograde burn at the high point. Orbit Ardin, then slow down for entry.",
		"why":"A prograde burn raises the far side of the orbit. A retrograde burn lowers it. Watch the low point cross the atmosphere line.",
		"crew":"Engineer queues circularization and sets the entry speed change in M. Pilot turns retrograde and arms the burn.",
		"parts":["chute","shield"], "steps":["liftoff","queue","home_orbit","retro","entry_plot","deorbit_burn","capsule","safe"]},
	"polar":{
		"name":"Pole to pole", "needs":["orbit"], "hint":"Wide radar covers more ground each pass.",
		"goal":"Launch north, map a polar pass and mark a site to revisit.",
		"why":"Inclination limits how far north or south you can see. A 90° track crosses both poles without a costly plane change.",
		"crew":"Engineer sets the course and radar in G. Pilot flies the launch and picks a site to revisit.",
		"parts":["chute","shield","mapper"], "steps":["polar_orbit","high_latitude","beam","site","deorbit_burn","safe"]},
	"relay":{
		"name":"First signal", "needs":["orbit"], "hint":"Try lighter tanks to offset Kite’s mass.",
		"goal":"Carry Kite into low orbit. Power up, deploy the relay and check its signal.",
		"why":"The satellite inherits the ship’s orbital velocity. A gentle push gives it clearance without throwing away that speed.",
		"crew":"Run the payload controls. Wait for separation before testing the radio.",
		"parts":["chute","shield","radio","solar","bay"], "steps":["home_orbit","power","link","bay_open","relay","signal","safe"]},
	"eva":{
		"name":"Outside the hatch", "needs":["orbit"], "hint":"Try an Ibis for an efficient upper stage.",
		"goal":"Deploy the wings. Repair a solar hinge and recover the first gravity reading.",
		"why":"With no air to slow you down, a short jet pulse keeps you drifting. Brake with an opposite pulse before you reach the hull.",
		"crew":"The operator balances the wing motor at the pod. The technician fits a crank, turns it as the load eases and takes it away.",
		"parts":["chute","shield","gravity","solar"], "steps":["home_orbit","power","walk","inspection","brace","fasten","clear_tool","repair","boarded","safe"]},
	"imager":{
		"name":"Eyes on Ardin", "needs":["polar","relay"], "hint":"A liquid pair can lift a heavier payload.",
		"goal":"Deploy Tern in a polar orbit and receive its first observation.",
		"why":"A northbound pass views latitudes an equatorial relay cannot reach. Plan the orbit before you choose a payload.",
		"crew":"Run the radio check. Compare Tern’s subpoint to your radar track.",
		"parts":["chute","shield","radio","solar","bay","mapper"], "steps":["polar_orbit","power","link","imager","signal","safe"]},
	"station":{
		"name":"Meet Harbor", "needs":["relay"], "hint":"Leave the collar clear for docking.",
		"goal":"Meet Harbor station, match velocity, dock and depart safely.",
		"why":"Lower orbits take less time. Start below Harbor to catch up, raise your far point, then match speed before closing the last metres.",
		"crew":"The pilot sets closing speed. The engineer steers up, down and sideways, brakes on the port axis and locks the collars.",
		"parts":["chute","shield","radio","solar","port"], "steps":["home_orbit","link","rendezvous_burn","matched","aligned_port","soft_capture","dock","depart","safe"]},
	"service":{
		"name":"Repair Kite", "needs":["eva","relay"], "hint":"An empty bay gives the arm room to move.",
		"goal":"Catch the drifting relay. Secure it with the arm and repair its antenna on EVA.",
		"why":"Two craft can share the same altitude and still collide at speed. Cancel their relative velocity before reaching with the arm.",
		"crew":"The operator moves Kite into reach and locks the arm. The technician routes the loose antenna lead with pliers and points the dish.",
		"parts":["chute","shield","radio","solar","bay","arm"], "steps":["link","matched","bay_open","grapple","inspection","brace","clip","fasten","clear_tool","repair","release_sat","safe"]},
	"supply":{
		"name":"Supply run", "needs":["station"], "hint":"Try a wider tank for a heavy shipment.",
		"goal":"Dock a loaded ship and transfer food or medical supplies to Harbor.",
		"why":"Cargo adds mass and reduces delta-v. After unloading, the same engine can change your speed more quickly.",
		"crew":"Open the bay after docking. Operate the arm and verify the mass change.",
		"parts":["chute","shield","radio","solar","port","bay","arm"], "steps":["link","matched","dock","bay_open","unload","depart","safe"]},
	"rescue":{
		"name":"Lifeboat", "needs":["supply"], "hint":"Budget for two more passengers on return.",
		"goal":"Harbor’s ferry has failed. Bring its two stranded crew home in spare seats.",
		"why":"A heavier pod needs more room to slow down. Check the extra seats, the shield and the parachutes before lift-off.",
		"crew":"Pilot approaches and undocks. Engineer locks the collars and boards the stranded crew.",
		"parts":["chute","shield","radio","solar","port","cabin"], "steps":["matched","dock","rescue","depart","capsule","safe"]},
	"oru":{
		"name":"Around Oru", "needs":["eva"], "hint":"Try Petrel to stretch the transfer budget.",
		"goal":"Time a transfer, brake into lunar orbit and bring the crew back to Ardin.",
		"why":"Aim for where the moon will be. At closest approach, braking turns a flyby into a bound orbit. Escaping Oru takes a separate burn.",
		"crew":"Engineer plots each transfer and capture. Pilot reviews and arms each burn. Both vote on warp.",
		"parts":["chute","shield","gravity","light"], "steps":["home_orbit","transfer_burn","encounter","capture_burn","lunar_orbit","return_burn","return","safe"]},
	"land":{
		"name":"Oru and back", "needs":["oru","station"], "hint":"Try a Heron to lift Lark and its fuel.",
		"goal":"Fit Lark above the pod. Pick a landing on Oru with G or follow your ground track. Land, sample and dock again.",
		"why":"Oru has no air. Burn against orbital motion first, then control vertical speed with thrust. Save fuel to reach the waiting orbiter.",
		"crew":"Engineer plots the landing, deploys legs, takes a sample and plans reunion. Pilot separates Lark and docks.",
		"parts":["chute","shield","radio","solar","port","lander"], "steps":["lunar_orbit","detach","landed","sample_rock","ascend","rejoin","return_burn","safe"]},
	"scout":{
		"name":"First tracks", "needs":["land"], "hint":"Test Trail’s brakes with a loaded rack.",
		"goal":"Land Trail, survey at least two sites, choose a home for the outpost and drive back.",
		"why":"Light powers the air loop. Ice supplies water. Measure both before committing to a site.",
		"crew":"Use the mast or step out with V to collect cores. Compare sites in M and place the beacon.",
		"parts":FIELD_KIT, "steps":["lunar_orbit","detach","landed","sample_rock","deploy_rover","survey_one","survey_two","claim_site","park_rover","ascend","rejoin","return_burn","safe"]},
	"platform":{
		"name":"Waystation core", "needs":["land","relay"], "hint":"Try liquid boosters for the loaded bay.",
		"goal":"Release the core in a low circular orbit around Oru. Check the link. You will build your terminal here.",
		"why":"A small sideways push separates the platform into its own orbit. It can relay instructions to the field crew.",
		"crew":"Pilot stabilises the orbit. Engineer opens the bay, releases Waystation and checks its radio.",
		"parts":["chute","shield","radio","solar","bay"], "steps":["lunar_orbit","link","bay_open","platform","signal","return_burn","safe"]},
	"grid":{
		"name":"Power and ice", "needs":["scout","platform"], "hint":"Use local soil for the heavy foundations.",
		"goal":"Deliver the array and drill. Turn local regolith into a foundation for the first power plant.",
		"why":"Sunlight fuses grains of soil into blocks. Making heavy footings on Oru leaves launch mass for electronics and tools.",
		"crew":"One drives the collector while the other surveys. Fire six blocks each, lay both halves, then fit the drill and array.",
		"parts":FIELD_KIT, "steps":HAUL},
	"habitat":{
		"name":"Room to breathe", "needs":["grid"], "hint":"Transport the hull in two packed halves.",
		"goal":"Transport a packed habitat, seal the air loop and leave a safe home for two.",
		"why":"Curved walls nest together for transport. The cabin holds air only once you close both halves and weld the seams.",
		"crew":"Fit a case on each side and share the welds. The pilot pressurises the cabin. The engineer sets airflow.",
		"parts":FIELD_KIT, "steps":HAUL},
	"crew":{
		"name":"First residents", "needs":["habitat"], "hint":"Budget for an empty return by radio.",
		"goal":"Move two researchers and their stores into the habitat. Bring the empty vehicles back by radio.",
		"why":"The crew stays on Oru. Less mass changes acceleration, available delta-v and descent under parachutes.",
		"crew":"Engineer moves the crew inside. Pilot drives the empty rover back and flies the remote return.",
		"parts":FIELD_KIT, "steps":HAUL},
	"garden":{
		"name":"Under glass", "needs":["crew"], "hint":"Pack extra power for the lamps.",
		"goal":"Assemble a hydroponic greenhouse and bring the flight crew home. Try a crop in Life support.",
		"why":"Growing food offsets shipments but draws water and power. Compare harvests for the same four days.",
		"crew":"Glaze the dome and check the seals. The pilot sets the water feed while the engineer tunes the lamps.",
		"parts":FIELD_KIT, "steps":HAUL},
	"sustain":{
		"name":"Supply line", "needs":["crew"], "hint":"Compare water, food and energy reserves.",
		"goal":"Choose supplies for the next shift. Deliver the load and return safely. Repeat whenever stocks run low.",
		"why":"Reserves cover scarce light or water. Every delivery attempts four research days after splashdown.",
		"crew":"Choose a load together. Engineer signs for delivery. Pilot parks Trail for the next launch.",
		"parts":FIELD_KIT, "steps":HAUL},
	"heavy":{
		"name":"Heavy lift", "needs":["scout","platform"], "hint":"Wide tanks can lift two pallets together.",
		"goal":"Launch two loaded racks from Ardin. Try taking the power plant and the habitat together.",
		"why":"A second load reduces delta-v with the same fuel. Compare upper stages and thrust at liftoff before trading a launch for a larger stack.",
		"crew":"Plan the two racks together. Each pallet gets its own rover trip. The second waits at Lark.",
		"parts":FIELD_KIT,"steps":HAUL},
	"depot":{
		"name":"Orbital harbour", "needs":["platform"], "hint":"Check the mass of cargo left on the rack.",
		"goal":"Dock at the core. Use the arm to lift the habitat. Go outside to connect the air system and secure its frame.",
		"why":"The arm supports the mass. Bolts carry the load once you release the arm. Fit the air manifold before pressurising.",
		"crew":"One suit carries the air manifold. The other sets two bolts. Close three rings together, then return to the cabin.",
		"parts":FIELD_KIT,"steps":["lunar_orbit","rendezvous_burn","matched","dock","exchange","depart","return_burn","safe"]},
	"fuel":{
		"name":"Fuel reserve", "needs":["grid"], "hint":"Carry propellant or split water on site.",
		"goal":"Build up a 240 kg reserve on Oru. Fly one canister at a time or combine two in Lark XL.",
		"why":"A 156 kg canister delivers 120 kg of fuel. Its shell costs thrust too. Pump stored fuel into Lark before ascent or run the fuel cell.",
		"crew":"Check tank room on the freight desk. Aim the rover at the beacon to unload each canister.",
		"parts":FIELD_KIT,"steps":HAUL},
	"annex":{
		"name":"Field laboratory", "needs":["crew"], "hint":"The hull and bench can fly separately.",
		"goal":"Deliver the lab hull and its instruments in either order. Fit the new laboratory to the inhabited base.",
		"why":"Shipping in sections keeps each landing light. The first piece stays crated until its partner arrives.",
		"crew":"Fit the oven and detector to the habitat. Align the sights and calibrate the lab together.",
		"parts":FIELD_KIT,"steps":HAUL},
	"returns":{
		"name":"Bring science home", "needs":["annex"], "hint":"Reserve fuel for the loaded ascent.",
		"goal":"Bring home 64 kg of research material over one or more flights. Carry provisions out and samples back.",
		"why":"Sample cases add mass to ascent, the escape burn and the capsule under its chutes. A lighter return leaves a larger margin.",
		"crew":"Prepare cases during research shifts. Load Trail at the base, return to Lark and dock to transfer the cases.",
		"parts":FIELD_KIT,"steps":HAUL},
	"truss":{
		"name":"Power truss","needs":["depot"],"hint":"Each crewmate steers one end of the truss.",
		"goal":"Fit a folding power truss to Waystation. Join the electrical bus on EVA and deploy both solar wings.",
		"why":"A large array catches sunlight but gives a small force a long lever. Lock the hinges before opening it.",
		"crew":"Fit the bus bar and tighten both bolts. Grip opposite ends of the beam and call the burns together.",
		"parts":FIELD_KIT,"steps":["lunar_orbit","dock","truss_fit","exchange","depart","return_burn","safe"]},
	"pier":{
		"name":"Ferry pier","needs":["truss"],"hint":"Chill samples before leaving them in orbit.",
		"goal":"Add a transfer dock and cold store. Fit the coolant pump outside, tighten the joints and run a test.",
		"why":"Samples must stay cold between launches. The pump moves waste heat to the radiators. The truss supplies power.",
		"crew":"Fit the pump and test the flow. Each crew member installs a cold berth and a radiator.",
		"parts":FIELD_KIT,"steps":["lunar_orbit","dock","pier_fit","exchange","depart","return_burn","safe"]},
	"ferry":{
		"name":"Surface ferry","needs":["pier","scout"],"hint":"Use cargo from an earlier flight.",
		"goal":"Use a pallet left at Waystation on an earlier launch. Fly it down in Lark, deliver it and return to Ardin.",
		"why":"A pallet waiting in orbit costs no fuel at liftoff. Lark still needs to brake that mass on the way down.",
		"crew":"Send a pallet to orbit first if the rack is empty. Dock on a later flight and take it down to the site.",
		"parts":FIELD_KIT,"steps":HAUL},
	"courier":{
		"name":"Sample courier","needs":["pier","annex"],"hint":"Leave Lark behind for this pickup.",
		"goal":"Leave cold cases at the pier on a surface flight. Return with a light orbiter to bring them home.",
		"why":"A courier skips descent. A lighter ship needs less propellant. Allow for the samples on the return burn.",
		"crew":"The pilot brings the bare orbiter to the port. The engineer seals the collar and takes the cases aboard.",
		"parts":["chute","shield","radio","solar","port"],"steps":["lunar_orbit","rendezvous_burn","matched","dock","collect_cold","depart","return_burn","safe"]},
}
# Each item pairs an observable success condition with the physical reason.
const STEPS := {
	"liftoff":["Clear the launch pad","Thrust must exceed weight. The clamps release after engine pressure builds."],
	"hop_alt":["Climb above 1.5 km","Cut thrust with X. Momentum carries you to the top of the arc."],
	"capsule":["Separate the capsule","Wait for descent. Leave the engine behind so the shield faces the airflow."],
	"drogue":["Open the drogue","The small canopy steadies the capsule before the big ones take the load."],
	"mains":["Inflate the main chutes","Below 1,300 m and 155 m/s, more area gives more drag and a gentler landing."],
	"safe":["Recover at 12 m/s or less","The crew must survive the return. Check touchdown speed in the debrief."],
	"clear_air":["Pass 6.5 km","Above this line the simulation stops applying air drag."],
	"entry":["Cross back into the air","The shield loses material as the air takes energy away from the capsule."],
	"tip":["Begin the eastward turn","Tip while climbing to spend some thrust on horizontal speed."],
	"downrange":["Recover 10 km downrange","Distance is measured along Ardin’s surface from the launch pad."],
	"queue":["Queue circularization","During the coast, authorize a prograde burn near the highest point."],
	"home_orbit":["Establish Ardin orbit","The lowest point must stay above 8 km after the engine stops."],
	"retro":["Turn retrograde","Turn against the direction of travel. Turning alone cannot change an orbit."],
	"entry_plot":["Set the entry burn in M","Try −5 m/s steps toward a low point near −2 km. The projected path ignores drag. Send the plan when the pilot is facing backward."],
	"deorbit_burn":["Lower the far side","Plan and arm a short retrograde burn. Drag takes over below 6.5 km."],
	"polar_orbit":["Enter a polar orbit","On the pad choose 90° north. Check inclination after cutoff."],
	"high_latitude":["Scan above 70° latitude","Coast toward a pole. The radar records a strip beneath the ship."],
	"beam":["Aim the radar off track","In G choose left or right. An angled beam maps a neighbouring strip."],
	"site":["Mark a surveyed site","Click revealed terrain in G and save a pin visible to both players."],
	"power":["Extend the solar wings","Unfold the cells in orbit. The bus can retain power through an eclipse."],
	"link":["Connect the radio","A working link lets the crew command a payload or request an approach."],
	"bay_open":["Open the cargo bay","Open the doors only after the atmosphere and the lower stages are clear."],
	"relay":["Deploy Kite","Release the relay gently so its path stays above the atmosphere."],
	"imager":["Deploy Tern","Release the camera in a polar orbit for coverage at high latitudes."],
	"signal":["Confirm the downlink","Wait for separation. A radio reply verifies that the satellite is operating."],
	"walk":["Leave the capsule","V opens the hatch in a steady orbit. Use small bursts of suit thrust."],
	"inspection":["Inspect the damage","Hover over the damaged part and click to inspect. The operator uses backup power to isolate it."],
	"brace":["Steady the mechanism","Move the white dot into the teal mark and let go. Let the motor stop before engaging the support."],
	"clip":["Route the antenna lead","Use the pliers to guide the plug through the cable clip. This keeps pulling forces off the connector."],
	"fasten":["Seat the connection","Turn the crank while the operator follows the load. On Kite, seat the plug once the arm locks."],
	"clear_tool":["Stow the tool","Remove your hand tool before restoring power or moving any part."],
	"repair":["Test the circuit","At the pod, test the repair. On Kite, wait for the technician to aim the dish at the beacon."],
	"science":["Obtain a gravity reading","The power test activates the sensor. Compare gravity here with 4 m/s² on the pad."],
	"boarded":["Bring everyone aboard","Return to the hatch before firing an engine or accelerating time."],
	"rendezvous_burn":["Fly the intercept","The target keeps moving. Time the burn so both craft arrive together."],
	"matched":["Match orbital velocity","Cancel the remaining speed difference before closing the gap."],
	"aligned_port":["Line up both axes","Use the arrow jets to move the white dot. Brake when the gold stop marker enters the green ring."],
	"soft_capture":["Make soft contact","The last 9 m are hand flown. Slow to 0.10 m/s before contact so the spring ring can absorb your motion."],
	"dock":["Lock the collars","Let the ring settle, then engage the clamps. The seal holds after the rings pull together."],
	"depart":["Undock and clear Harbor","Wait for the station to drift clear before using the main engine."],
	"grapple":["Secure Kite with the arm","Open the bay. Catch the relay only at low relative speed, then bring it within reach."],
	"release_sat":["Release the repaired relay","Check that both astronauts are inside before swinging the arm away."],
	"unload":["Transfer supplies","The arm lifts the pallet onto Harbor’s supply rail. Check the lighter ship’s mass."],
	"rescue":["Board the two survivors","Rescue seats carry two additional passengers through atmospheric entry."],
	"transfer_burn":["Depart for Oru","Use the predicted encounter to choose the burn time. Both seats agree to warp."],
	"encounter":["Enter Oru’s gravity","The reference frame changes. Read height and speed relative to Oru."],
	"capture_burn":["Brake at closest approach","Slowing down near the low point lowers the far side inside Oru’s gravity."],
	"lunar_orbit":["Orbit Oru safely","Keep the low point above 2 km. For a landing, aim for a circular orbit near 15 km."],
	"return_burn":["Escape toward Ardin","Time the burn to leave Oru moving against its motion around Ardin."],
	"return":["Reach Ardin again","Release the capsule before entry. The heat shield absorbs the energy."],
	"detach":["Separate Lark","At 1× in a circular orbit, power the radio. Press Space. The jets move Lark clear before braking."],
	"landed":["Touch down on Oru","Brake sideways first. Reduce the descent rate before the feet reach the surface."],
	"sample_rock":["Collect a surface sample","With the lander still, secure a rock for the return flight."],
	"ascend":["Lift off to rendezvous","Time launch to meet the orbiting ship. Climb and rebuild sideways speed."],
	"rejoin":["Dock with the orbiter","Match velocity before docking. Transfer the sample and leave the lander behind."],
	"platform":["Release the core","Open the bay in Oru orbit. Release Waystation’s relay and docking node."],
	"loft_fit":["Connect the habitat on EVA","Test the manifold. Fit the lower shell, window belt and roof collar from opposite sides."],
	"truss_fit":["Connect the truss on EVA","Test the bus bar, then fly the beam together. Catch each end and torque its bolt."],
	"pier_fit":["Connect the pier on EVA","Test the coolant pump, then fit the cold berths and radiators at both banks."],
	"cache_dock":["Dock again at Waystation","After meeting the orbiter, use its uncovered collar to dock at the pier."],
	"cache_cold":["Store the cold cases","Send the samples through the sealed tunnel. Fly Sample courier later to take them home."],
	"collect_cold":["Collect the cold cases","The pier kept your samples cold between flights. Load them before you undock."],
	"exchange":["Transfer the pallets","Lock the collars at Waystation. The engineer runs the station arm once per pallet. Check the ship mass before undocking."],
	"load_cases":["Load the return cases","Bring Trail to a stop by the site beacon. Press F to put the sealed cases on the rack. Reboard before driving back."],
	"sync_base":["Sync with Waystation","The relay holds the landing beacon coordinates. Download them before separating."],
	"deploy_rover":["Board Trail","Open the equipment pallet after taking a sample. Both suits ride on the same chassis."],
	"survey_one":["Measure one site","Aim the mast within 8 m or walk to the marked outcrop and hold F for a core."],
	"survey_two":["Compare a second site","Check how sunlight and buried ice change the amount of cargo needed from Ardin."],
	"claim_site":["Mark a surveyed site","Park by the chosen site. The beacon guides later cargo landings. Your choice persists after recovery."],
	"delivery":["Connect the shipment","Park within 3.65 m of the beacon. Aim at it and press F to unload."],
	"park_rover":["Park at Lark","Reboard with V and drive home. Brake within 3.4 m of the pad and press F."],
}


static func split_roles(s: Dictionary, seats: int) -> bool:
	# The manual reunion gives the other seat the translation jets and
	# collar even in free flight. Either job reverts to a lone pilot.
	return seats==2 and (s.training.id!="" or "approach" in s.lander or "assembly_lab" in s.get("expedition",{}))


static func available(id: String, records: Dictionary) -> bool:
	if id not in FLIGHTS:
		return false
	for prior: String in FLIGHTS[id].needs:
		if prior not in records:
			return false
	return true


static func unlock_hint(id: String, records: Dictionary) -> String:
	if id not in FLIGHTS: return "Choose a mission on the map."
	var needs := PackedStringArray()
	for prior: String in FLIGHTS[id].needs:
		if prior not in records: needs.append(FLIGHTS[prior].name)
	return "" if needs.is_empty() else "Complete "+" and ".join(needs)+" to unlock "+FLIGHTS[id].name+"."


static func next_flight(records: Dictionary, branch: String="") -> String:
	# After recovery, prefer the nearest open goal on the branch that
	# was just flown. A double delivery can clear several nodes at once.
	var queue := [branch] if branch in FLIGHTS else []
	var seen := {}
	while not queue.is_empty():
		var current: String = queue.pop_front()
		if current in seen: continue
		seen[current] = true
		if current not in records:
			if available(current,records): return current
			continue
		for id: String in FLIGHTS:
			if current in FLIGHTS[id].needs: queue.append(id)
	for id: String in FLIGHTS:
		if id not in records and available(id,records):
			return id
	return "sustain"


const BULLSEYE := Technology.BULLSEYE
const TOLERANCE := Technology.TOLERANCE


static func training_part(p: Dictionary, id: String) -> void:
	# Individual parts snap in at a size the crew can use in this lesson.
	if id not in SUBORBITAL: return
	if p.kind in ["tank","radial"]:
		p.length = 2.0 if id=="arc" and p.kind=="tank" else 1.0
		p.diameter = 1.6 if id=="arc" and p.kind=="tank" else 1.2
		p.fill = 50 if id=="arc" and p.kind=="tank" else 30
	if p.kind in ["engine","radial"]:
		p.motor = "kestrel" if id=="arc" and p.kind=="engine" else "swift"


# Reference designs for simulators, sandbox rehearsals and freight comparisons.
# Players build program vehicles from a command pod or their own existing design.
static func blueprint(id: String, first_id: int, base: Dictionary={}) -> Dictionary:
	if id == "":
		return Assembly.starter(true,first_id)
	var d := Assembly.empty(first_id)
	var stack := ["nose","command","tank","engine"]
	if id=="hop": stack.pop_back()
	if id not in SUBORBITAL:
		stack.append_array(["decoupler","tank","engine"])
	for kind: String in stack:
		Assembly.insert(d,d.parts.size(),kind)
	if id in SUBORBITAL:
		for p: Dictionary in d.parts: training_part(p,id)
	else:
		d.parts[5].length = 3.8
		d.parts[5].diameter = 2.0
		if id != "orbit":
			d.parts[2].diameter = 2.2
			d.parts[5].diameter = 2.4
			Assembly.attach(d,"radial")
	var omit: String = {"hop":"chute","edge":"shield","polar":"mapper","relay":"bay",
		"eva":"gravity","station":"port","service":"arm","rescue":"cabin","land":"lander"}.get(id,"")
	for kind: String in FLIGHTS[id].parts:
		if kind != omit:
			Assembly.attach(d,kind)
	if id in Outpost.SURFACE:
		Assembly.kit(d,"lander").payload = Outpost.FREIGHT[id]
	if id=="platform":
		Assembly.kit(d,"bay").payload = "platform"
	if (id in Cargo.PROJECTS and id!="courier") or (id in Cargo.BASE and not base.is_empty() and id in base.freight.rack):
		var manifest := Logistics.proposal(Outpost.initial() if base.is_empty() else base,id)
		Cargo.set_plan(Assembly.kit(d,"lander"),manifest)
		if Cargo.wide(manifest): fit_heavy(d)
	return d


static func freighter(first: int, p: Dictionary, stack: String) -> Dictionary:
	var d := blueprint("grid",first)
	Cargo.set_plan(Assembly.kit(d,"lander"),p)
	if stack=="heavy": fit_heavy(d)
	return d


static func fit_heavy(d: Dictionary) -> void:
	# All parts stay editable. Extra upper fuel is carried through both
	# lower stages, so resize their tanks and the two side boosters too.
	d.parts[2].length = 3.2
	d.parts[2].diameter = 2.4
	d.parts[5].length = 4.1
	d.parts[5].diameter = 2.8
	var pair := Assembly.kit(d,"radial")
	pair.length = 3.6
	pair.diameter = 1.5


# Mission dependencies and research stay separate. Derive research from
# the actual manifest and fittings so the map and pad cannot disagree.
static func required(id: String) -> Array:
	if id not in FLIGHTS: return []
	var nodes := []
	for kind: String in FLIGHTS[id].parts:
		var node := Technology.node_for(kind)
		if node in Technology.NODES and node not in nodes: nodes.append(node)
	if id=="scout": nodes.append("trail")
	return nodes


static func pending(id: String, research: Array) -> Array:
	return Technology.missing(required(id),research)


static func research_issue(id: String, research: Array) -> String:
	var unpaid := pending(id,research)
	if unpaid.is_empty(): return ""
	return "Research %s first. This mission needs %d RP for remaining equipment." % [Technology.NODES[unpaid[0]].name,Technology.cost(unpaid)]


static func ready(id: String, records: Dictionary, research: Array) -> bool:
	return available(id,records) and pending(id,research).is_empty()


static func hardware_issue(design: Dictionary, research: Array, order: Dictionary={}) -> String:
	# Check the carrier as it will fly. Only Lark's load changes. Keep
	# the sandbox rocket and saved designs intact while reviewing it.
	if not order.is_empty() and "lander" in design:
		design = design.duplicate()
		design.lander = design.lander.duplicate()
		Cargo.set_plan(design.lander,order)
	var size := Technology.limits(research)
	for part: Dictionary in design.parts+Assembly.fittings(design):
		if part.get("payload")=="scout" and not Technology.allowed("trail",research):
			return "Research Trail rover in Technology."
		if "option" in part and part.option not in research:
			return "Research "+Technology.NODES[part.option].name+" or remove this upgrade."
		if not Technology.allowed("pipit" if Assembly.solid(part) else part.kind,research):
			return Assembly.NAMES[part.kind]+" is locked in this program."
		if part.kind in ["engine","radial"] and not Technology.allowed(part.get("motor","heron"),research):
			return "Swap the locked "+Assembly.motor(part).name+" engine in the workshop."
		if part.kind in ["radial","tank"] and not Technology.fits(part.length,part.diameter,size):
			return "Use tanks up to %.1f × %.1f m in this program." % [size.x,size.y]
	return ""


static func preflight(id: String, design: Dictionary, records: Dictionary, base: Dictionary, research: Array) -> String:
	var manifest: Dictionary = Assembly.kit(design,"lander").get("manifest",{})
	if id == "":
		if not manifest.is_empty():
			for kind: String in FIELD_KIT:
				if Assembly.kit(design,kind).is_empty(): return "Fit "+Assembly.NAMES[kind]+" for this freight rehearsal."
			return Logistics.issue(Outpost.rehearsal(manifest),manifest)
		return ""
	if not available(id,records):
		return unlock_hint(id,records)
	var problem := research_issue(id,research)
	if problem!="": return problem
	problem = hardware_issue(design,research)
	if problem!="": return problem
	for kind: String in FLIGHTS[id].parts:
		if Assembly.kit(design,kind).is_empty():
			return "Fit " + Assembly.NAMES[kind] + (" in Modules." if kind in Assembly.MODULES else " in Equipment.")
	var cargo: String = Assembly.kit(design,"bay").get("payload","empty")
	var freight: String = Assembly.kit(design,"lander").get("payload","empty")
	if id=="courier":
		if not base.is_empty() and base.freight.cold<=0: return "Send a sample case to Waystation on a surface flight first."
		if not Assembly.kit(design,"lander").is_empty(): return "Remove Lark. Leave the orbiter’s forward port clear for the courier run."
		return ""
	if not manifest.is_empty():
		if id not in Cargo.DISPATCH: return "Use a freight project for this manifest."
		if not base.is_empty(): return Logistics.issue(base,manifest)
		return Cargo.capacity_issue(manifest)
	if id in Cargo.PROJECTS: return "Set a freight plan for Lark."
	if id in Cargo.BASE and not base.is_empty() and id in base.freight.rack:
		return "Use J to pick up the "+Cargo.NAMES[id].to_lower()+" already at Waystation."
	if id=="sustain" and freight not in Outpost.SUPPLIES:
		return "Load mixed supplies, water, rations or batteries in Lark."
	if id in Outpost.SURFACE and id!="sustain" and freight!=Outpost.FREIGHT[id]:
		return "Select Lark stage and load "+Assembly.MANIFEST[Outpost.FREIGHT[id]]+"."
	if id=="service" and cargo!="empty":
		return "Leave the bay empty so the arm can reach Kite."
	if id == "supply":
		if cargo not in ["food","medical"]:
			return "Select Cargo bay and load food or medical kits."
	elif id in PAYLOAD and cargo != PAYLOAD[id]:
		return "Select Cargo bay and load " + Assembly.LOAD_NAMES[PAYLOAD[id]] + "."
	return ""


static func initial(id: String = "") -> Dictionary:
	return {"id":id, "peak":0.0, "range":0.0, "turn":false, "insert":false,"trial":0}


static func receipt(o: Dictionary, earned: Array, p: Dictionary) -> String:
	var names := PackedStringArray()
	for id: String in earned: names.append(FLIGHTS[id].name)
	if p.get("cache",false):
		var cases: int = o.freight.cold
		return "%d %s at Waystation. Fly Sample courier to bring %s home." % [cases,"case" if cases==1 else "cases","it" if cases==1 else "them"]
	if not names.is_empty(): return "Earned   "+"  ·  ".join(names)
	var d: Dictionary = o.freight
	var loads := Cargo.ground(p)
	if d.parts.size()==1 and ("shell" in loads or "bench" in loads):
		return "One lab part stored. Bring the "+("instrument bench" if "shell" in d.parts else "lab hull")+" next."
	if "fuel" in loads: return "Tank now holds %.0f kg of propellant." % d.fuel
	if p.back>0: return "%.0f kg returned this flight   ·   %.0f kg of science home" % [p.back*Cargo.CASE_KG,d.returned*Cargo.CASE_KG]
	return "  ·  ".join(d.last).left(90)


static func research_receipt(events: Array) -> String:
	for event: Dictionary in events:
		if event.id=="research": return event.title
	return ""


static func feedback(events: Array) -> String:
	for event: Dictionary in events:
		if event.id=="receipt": return event.title
	return "Check surface stores and orbital cargo at the freight desk."


# Teach the physical step the current kit actually needs.
static func cue(key: String, e: Dictionary) -> Array:
	if "trip" in e:
		if key=="depart": return ["Undock from Waystation","Wait until both craft clear the station arm before using the main engine."]
		if key=="delivery" and Expedition.more(e): return ["Collect pallet B","Return to Lark and press F to put the second pallet on Trail."]
		if key=="rejoin" and e.trip.back>0:
			return ["Transfer the cases","Dock with the orbiter. The extra %.0f kg will leave less Δv for the escape burn." % (e.trip.back*Cargo.CASE_KG)]
		if key=="delivery" and e.phase=="haul":
			return ["Deliver "+Cargo.NAMES[e.cargo],"Stop within 3.65 m of the beacon. Aim at it and press F to unload Trail."]
		if key=="delivery" and e.project=="annex" and e.phase=="build" and e.build.stage=="anchor":
			return ["Mount the lab   %d / 2" % e.build.anchors.size(),"Leave Trail with V. Use F at the two habitat sockets. Release in the teal band."]
	if key!="delivery" or e.get("project","")=="": return STEPS[key]
	if e.phase=="build":
		if Expedition.Soil.need(e)>0:
			if e.rover.hopper>=Expedition.Soil.need(e):
				return ["Deliver regolith","Park within 3.65 m of the beacon. Press F to tip the load into the site bin."]
			return ["Collect regolith","R lowers the drums. Follow the south lane with W or S. A partner can survey the pad at A or B."]
		match e.build.stage:
			"plan": return ["Survey the footprint","B moves the footprint. Step out with V. Level the pad at A or B with F."]
			"pave": return ["Lay both halves","Fire six blocks per press at Cargo. Release F in the teal band. Carry each stack to its mark."]
			"anchor": return ["Tighten anchors   %d / 2" % e.build.anchors.size(),"Release F in the teal band. Too little torque lets the joint slip."]
			"frame":
				var finish: String = Expedition.Tools.FINISH[e.project]
				return ["Fit both sides   %d / 2" % e.build.seams.size(),"Carry the cases from the pallet. Use F at three sockets on each side, then "+Expedition.Tools.ACTION[finish].to_lower()+"."]
			"ready": return ["Start the test","Park Trail near the beacon for power. Press F beside the frame or aboard."]
	if e.phase=="commission":
		return [Expedition.Commission.BRIEFS[e.project][0],"Release both controls in their bands. A steady reading verifies the system."]
	if e.phase in ["return","done"]:
		return ["Commission "+Expedition.Plan.NAMES[e.project],"The field test passed. Recover on Ardin to keep the building."]
	return STEPS[key]


static func marks(events: Array, s: Dictionary) -> Dictionary:
	var done := {}
	for event: Dictionary in events:
		done[event.id] = true
	# Moving off station or a disconnection also withdraws a fitted tool.
	if s.work.packed: done.clear_tool = true
	if s.recovery.phase == "splash" and not s.impacted:
		done.safe = true
		if s.training.range >= 10000:
			done.downrange = true
	return done


static func steps(s: Dictionary) -> Array:
	if "manifest" not in s.ops: return FLIGHTS[s.training.id].steps
	var p: Dictionary = s.ops.manifest
	var result := ["lunar_orbit"]
	if not Cargo.transfers(p).is_empty():
		if not p.get("cache",false): result.append_array(["rendezvous_burn","matched"])
		result.append("dock")
		for line: Dictionary in p.slots:
			if line.kind in Cargo.HARDWARE: result.append(line.kind+"_fit")
		result.append_array(["exchange","depart"])
	if Cargo.landing(p):
		result.append_array(["sync_base","detach","landed","deploy_rover"])
		if not Cargo.ground(p).is_empty(): result.append("delivery")
		if p.back>0: result.append("load_cases")
		result.append_array(["park_rover","rejoin"])
	if p.get("cache",false): result.append_array(["cache_dock","cache_cold"])
	if result.size()>14: result.erase("rendezvous_burn")
	if result.size()>14: result.erase("matched")
	if result.size()>14: result.erase("sync_base")
	result.append_array(["return_burn","safe"])
	return result


static func remaining(s: Dictionary, events: Array) -> Array:
	var id: String = s.training.id
	if id == "":
		return []
	var done := marks(events,s)
	return steps(s).filter(func(step: String) -> bool: return step not in done)


static func passed(s: Dictionary, events: Array) -> bool:
	return s.training.id != "" and s.recovery.phase == "splash" and remaining(s,events).is_empty()


static func result(s: Dictionary) -> Dictionary:
	return {"time":s.time,"revision":s.revision,"speed":s.recovery.speed,
		"peak":s.training.peak,"range":s.training.range}


static func record_flight(s: Dictionary, design: Dictionary, events: Array, records: Dictionary) -> Dictionary:
	var r := result(s)
	var old: Dictionary = records.get(s.training.id,{})
	for key: String in ["prior_rp","replays"]:
		if key in old: r[key] = old[key]
	if s.training.id=="hop":
		r.leanest = minf(old.get("leanest",INF),Assembly.geometry(design).fuel)
		if "closest" in old: r.closest = old.closest
		if not s.guided and "cutoff" in marks(events,s):
			r.closest = minf(r.get("closest",INF),absf(r.peak-BULLSEYE))
	elif s.training.id=="edge":
		var count := 0
		for p: Dictionary in design.parts:
			if p.kind=="tank": count += 1
		r.tanks = maxi(old.get("tanks",0),count)
	elif s.training.id=="arc":
		r.survey = old.get("survey",false) or "coast_survey" in marks(events,s)
	return r


static func valid_records(records: Variant) -> bool:
	if not records is Dictionary or records.size()>FLIGHTS.size():
		return false
	for id: Variant in records:
		if not id is String or not available(id,records):
			return false
		var r: Variant = records[id]
		if not r is Dictionary or not Assembly.whole(r.get("revision"),1,2147483647):
			return false
		for k: String in ["time","peak","range","speed"]:
			if not Assembly.number(r.get(k),0.0,1e12):
				return false
		if r.speed>12.0 or r.range>PI*Orbit.R+0.001:
			return false
		if "prior_rp" in r and (id!="hop" or not Assembly.whole(r.prior_rp,1,Technology.cost(Technology.NODES.keys()))): return false
		if "replays" in r and not Assembly.whole(r.replays,1,2147483647): return false
		if "leanest" in r and (id!="hop" or not Assembly.number(r.leanest,1,1e6)): return false
		if "closest" in r and (id!="hop" or not Assembly.number(r.closest,0,1e12)): return false
		if "tanks" in r and (id!="edge" or not Assembly.whole(r.tanks,1,Assembly.MAX_PARTS-3)): return false
		if "survey" in r and (id!="arc" or not r.survey is bool): return false
	return true


static func valid_training(t: Variant) -> bool:
	if not t is Dictionary or (t.get("id")!="" and t.get("id") not in FLIGHTS):
		return false
	if "replay" in t and (t.id=="" or not Assembly.whole(t.replay,1,2147483647)):
		return false
	var limit := TRIAL_LIMIT if t.id=="orbit" else 0
	return Assembly.whole(t.get("trial"),-limit,limit) and t.get("turn") is bool and t.get("insert") is bool and Assembly.number(t.get("peak"),0,1e14) and Assembly.number(t.get("range"),0,PI*Orbit.R+0.001)
