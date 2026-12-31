# Twinwake 0.11.3

## Scope and assumptions

An original Apache-2.0 desktop space game for a parent and child. Standard
Godot 4.8 and typed GDScript run the same 3D mission in solo or two-seat
LAN play. The repository includes reproducible desktop exports, a
two-client flight test and a versioned release workflow.

One host owns the campaign. One pilot flies the shared ship at a time.
Players build together and control separate views and astronauts. The free-flight
starter can reach orbit, encounter Oru, capture into lunar orbit and
return to a safe ocean splashdown. The first stable Oru orbit remains a
separate checkpoint. Free flight makes every component available. The
[mission map](mission-series.md#pick-a-route) shows which flights to
complete next. A separate [technology tree](mission-series.md#research-and-equipment)
lets players spend points from those flights on equipment they choose.
After landing and returning a sample, the players choose a
research site, establish a two-person outpost and plan repeat supplies.
The flight crew operates one rocket at a time. Several projects may earn
credit on one recovery, and a multi-part project retains work across
returns. Practice drives and freight rehearsals leave the campaign alone.
The title page offers a program, Free flight and joining a crewmate.
Practice in either mode requires the host's corresponding mission record.

## Acceptance checks

| Area | Playable result | Verification |
| --- | --- | --- |
| Flight workshop | Choose a motor, nose and fuel load on the first assignment. Test stage order and cutoff against a predicted or recorded climb. A shortfall allows an actual attempt. A stack too heavy to lift stays in the hangar. | `tests/workshop.gd`, `tests/workshop_views.gd` |
| Experiment and refit | Choose a design from the host's three shared slots or retry the last attempt. Refit keeps the assignment and restores the design with new part IDs. Change the engine after a failed launch and use the rocket on the next flight. | `tests/workshop.gd`, `tests/workshop_views.gd` |
| Hand flight | First splash, Edge of space and Across the bay default to manual control. Either player can set a timing cue, the engineer calls cutoff and the pilot decides when to cut. Stage solids after burnout and start the core by hand. Turn north or east and queue insertion with or without Guidance. | `tests/workshop.gd`, `tests/partners.gd`, `tests/school.gd` |
| Mission map | Browse destinations, earlier missions, required equipment and the combined cost of missing research. Review purchases or revisit a completed flight to earn more RP. Begin with a single command pod, then adapt a recovered rocket or start again from one pod. | `tests/technology.gd`, `tests/program.gd`, `tests/school.gd` |
| Technology tree | Browse six hardware branches. Earn RP from new milestones, repeats and challenges. Mark requirements for the selected mission. Suggest as guest and confirm as host. Save purchases and preserve earlier programs. | `tests/technology.gd`, `tests/workshop.gd`, `tests/partners.gd` |
| Specialist parts | Compare composite capacity, Petrel mass, crossfeed burnout and wide radar coverage. Record a coasting gravity sample with the second seat. | `tests/technology.gd`, `tests/workshop_views.gd`, `tests/partners.gd` |
| Local materials | After delivery, drive the bucket drums across loose terrain. Carry up to 180 kg, tip at the site, heat two 60 kg charges in the solar press, carry and lay twelve blocks. Reserve charges separately, retain incomplete rows and credit any surplus on recovery. Keep the imported frame, electronics and fittings necessary. | `tests/regolith.gd`, `tests/boots.gd`, `tests/expeditions.gd`, `tests/freight_pilot.gd`, `tests/surface_link.gd` |
| Construction | Two players reserve different parts, snap or remove equipment, and resize tanks or a matched side pair. Mass and Δv change. A tank length edit leaves apparent width unchanged. | `tests/checks.gd`, `tests/hangar.gd`, `tests/views.gd` |
| Scale | At one metre per local unit, two 1.94 m suited crew fit the pod, Lark and Trail. Four fit the rescue cabin. The helmet clears the habitat hatch, and packs clear the rover pallet through steering. | `tests/fit.gd`, `tests/rover.gd` |
| Space centre | Enter Mission Control, Technology, Vehicle Assembly, Rover Lab, Life support or Tracking. Practice preserves the current build and progress. | `tests/campus_views.gd`, `tests/lab.gd` |
| Practice access | Hide shortcuts until recovery. Ignore debug launches in a release build. Preserve isolated developer saves. | `tests/logistics.gd`, `tests/freight_views.gd`, `scripts/test-macos` |
| Launch | The vehicle waits for ignition. Assisted ascent explains the turn, booster release, coast and insertion. Manual controls take over. Lateral and inline separations drop hardware. | `tests/ascent.gd`, `tests/views.gd` |
| Flight | Engines consume fuel, steering has acceleration and braking, both seats see the same orbit and the pilot can hand over. The map previews actual conics. | `tests/orbit.gd`, `tests/mission.gd`, `scripts/smoke` |
| Flight profile | Each seat can inspect height against time, the forecast peak and their own orbital camera without affecting the other player. Retain the measured descent across a save and a late join. Include automatic capsule separation and the selected chute mode in inbound forecasts. | `tests/school.gd`, `tests/partners.gd`, `tests/workshop.gd`, `tests/recovery.gd` |
| Detached stages | Both seats see discarded stages fall and finish their splash effects even after the flight ends. Drag accounts for the fitted Lark, fuel, extra rack and cargo still aboard. | `tests/recovery.gd`, `tests/lark.gd`, `tests/entry.gd` |
| Time | All connected seats must agree to a faster coast. Either can stop it. Burns, air, turning, staging, EVA and approaching events protect the clock. | `tests/checks.gd`, `tests/mission.gd` |
| Flight program | The map uses names and prerequisite paths for observation, operations, lunar flight, the surface base, freight and the orbital terminal. Progress can span branches and flights. Only a safe return with the current goals earns credit. | `tests/program.gd`, `tests/pilot.gd`, `tests/school.gd`, `tests/expeditions.gd` |
| Crew jobs | Pilot and engineer have complementary permissions. A player can review a burn set by the other. The signed entry exercise changes the actual finite burn. | `tests/operations.gd`, `tests/pilot.gd`, `tests/teamwork.gd` |
| Spacewalk | Thrust follows the suit through pitch, yaw and roll. Both players can look around, face the ship and board independently. Each has a separate line. Either player can drift away without steering the other. | `tests/attitude.gd`, `tests/eva_views.gd`, `tests/lines.gd`, `tests/crew.gd`, `scripts/smoke` |
| Repair | Balance the spring as the technician fits, turns and removes a portable crank. On Kite, position the arm, guide a cable through its clip with pliers, connect it, stow the tool and aim the dish. Solo works sequentially. | `tests/teamwork.gd`, `tests/views.gd`, `tests/operations.gd`, `tests/keyboard.gd` |
| Character motion | Hands grip the equipment and return each tool to the belt. Sleeves clear the chest units through the stroke and optional mutual fist bump. | `tests/gloves.gd`, `tests/handling.gd`, `tests/crew.gd`, `tests/operations.gd` |
| Survey | Six assisted headings, radar swaths, candidate sites, shared explored area and a plane change for the moon. | `tests/survey.gd`, `tests/survey_orbits.gd`, `tests/cartography.gd` |
| Equipment | Deploy solar wings about offset hinges with clearance throughout the sweep. Power a link, load the bay, launch a relay or polar imager and confirm separation and downlink. | `tests/pilot.gd`, `tests/school.gd`, `tests/operations.gd`, `tests/deployment.gd` |
| Proximity | Intercept and match velocity. Pilot controls closing speed while engineer steers on two axes. Recover from overspeed, soft capture, seat the six clamps, rescue two occupants and return. | `tests/pilot.gd`, `tests/operations.gd`, `tests/feedback.gd` |
| Cargo | Open both doors. Use two fixed links, short wrist slide and jaws to move supplies to the receiving rail or capture, service and release Kite. | `tests/robot.gd`, `tests/operations.gd` |
| Lunar stage | Fit Lark above the pod with or without a cargo bay. Edit each load from a different seat. Jettison only the cover at 6.5 km. Deploy a relay over Ardin and take Lark to Oru on the same flight. | `tests/lark.gd`, `tests/lark_views.gd` |
| Landing choice | Choose any coordinate from Oru orbit. Coast to timed plane changes and budget fuel for a return to the original orbit. | `tests/landing_course.gd`, `tests/landing_views.gd` |
| Discovery | Only successful landings appear in Tracking. Local slope changes fuel use. Surveyed deposits affect yield, recharge, food production and the calibration core. Log a trip without a beacon. | `tests/discovery.gd`, `tests/landing_views.gd`, `tests/program.gd` |
| Landing and reunion | Separate on command without a jump. Use jets to clear the moving orbiter before ignition. Extend legs, land at ≤ 2.5 m/s, sample Oru, ascend, save and resume a timed rendezvous, dock at the front collar and return to Ardin. | `tests/pilot.gd`, `tests/operations.gd`, `tests/lark.gd`, `tests/lark_views.gd` |
| Crew docking | At reunion pick manual control or docking assist. Use the port camera, steer, brake and recover from an overspeed hold. Rejoin during translation, switch to assist in motion or lock six clamps as the engineer. | `tests/lark_views.gd`, `tests/freight_link.gd`, `tests/feedback.gd` |
| Rover assembly | Fit five interchangeable assemblies on Lark. Test all 48 builds, transfer editing between seats, gauge braking under load and deploy the same machine. Its mass changes the launch and landing budgets. Subsequent shipments reuse the rover at the beacon. | `tests/rover_parts.gd`, `tests/rover_shop_views.gd`, `tests/program.gd` |
| Rover | Pilot drives and brakes. Engineer steers the scanner, compares sites, marks a beacon and operates cargo. Load changes acceleration, stopping distance and sag. Jump a rim and regain steering on contact. | `tests/rover.gd`, `tests/motion.gd`, `tests/field_views.gd`, `tests/rover_link.gd` |
| On foot | Leave a stationary rover independently. Plant each boot, coast between footfalls and jump under Oru gravity. Reboard nearby. A lone rider drives and scans while the other seat can take a core or place a seismometer. Reconnect in place. | `tests/motion.gd`, `tests/moonwalk.gd`, `tests/surface_link.gd`, `tests/boots.gd` |
| Surface exploration | Drive and walk past the 97 m radio ring. Keep a level horizon with either mouse button. Rejoin a partner a kilometre away and navigate home on a map that fits both players. | `tests/rover.gd`, `tests/field_views.gd`, `tests/surface_link.gd`, `tests/boots.gd` |
| Local materials | After delivery, drive the bucket drums across loose terrain. Carry up to 180 kg, tip at the site, heat two 60 kg charges in the solar press, carry and lay twelve blocks. Reserve charges separately, retain incomplete rows and credit any surplus on recovery. Keep the imported frame, electronics and fittings necessary. | `tests/regolith.gd`, `tests/boots.gd`, `tests/expeditions.gd`, `tests/freight_pilot.gd`, `tests/surface_link.gd` |
| Construction | Both seats can propose an offset and heading. Reject stale or obstructed plans. Level, torque, move and exchange two cases, fit six sets, finish both sides and commission. Weld a seam, crimp a lead, pressure test a seal or align optics. Keep partial installation progress. | `tests/program.gd`, `tests/moonwalk.gd`, `tests/surface_link.gd`, `tests/boots.gd` |
| Rigid deployment | Keep the dimensions of each wall, window, support and equipment unit. Raise the roof with fixed scissor links, support every pressure panel on the lift, close the shell in two halves and check intermediate poses. | `tests/deployment.gd`, `tests/yard_views.gd`, `tests/boots.gd` |
| Build lab | Start at a site with all three kits, restore a partial build from its own file and clear it explicitly without spending campaign resources. | `tests/moonwalk.gd`, `tests/boots.gd` |
| Free flight | Assemble Lark and its support equipment without unlocks. Land each of eight loads, finish its field task, recover and leave the program unchanged. | `tests/free_flight.gd`, `tests/campus_views.gd` |
| Outpost | Place Waystation in Oru orbit. Deliver and commission the grid and habitat. Settle two researchers, return remotely, plant crops and fly repeat supplies. | `tests/expeditions.gd`, `tests/lab.gd`, `tests/outpost_views.gd` |
| Station arm | Move a pallet from either Lark rack to any of four berths or lift each construction kit. Reverse the path for pickups. Check grip, joint travel and hull clearance. | `tests/loader.gd`, `tests/waystation_views.gd` |
| Orbital construction | Start docked in the EVA lab or visit the core. Carry a unit with RCS, recover, align, seat, torque two bolts and test. Feed three pairs of pressure panels or fit two berths and radiators. Switch jobs or finish alone after a disconnect. Check contact between hands, handles, probe and driver. | `tests/yard.gd`, `tests/yard_views.gd` |
| Team lift | Each player grips a different end of one rigid beam. Test matched and opposing thrust, release, recapture, one-pin pivot, clamp and two separately torqued bolts. Complete with two connected clients, after losing a seat and solo. | `tests/beam.gd`, `tests/beam_views.gd`, `tests/yard.gd` |
| Ferry and courier | Commission the habitat, truss and pier across flights. Ferry stored supplies down, return with a case, rendezvous again, refrigerate samples and recover them later without a lander. Validate capacity and prevent double credit. | `tests/terminal.gd`, `tests/freight_pilot.gd` |
| Life support | Forecast oxygen, water, food and energy by site, cargo and crop. Four-day shifts pause on shortage. Recovery commits a delivery once. The host can reopen the site between launches. | `tests/outpost.gd`, `tests/expeditions.gd`, `tests/campus_views.gd` |
| Exploration | Flight fills the window. Orbit and roll pass through the poles. Five shared stops reveal sunrise, reefs, aurora, daytime storms and local night flashes. Flash settings are local and acceleration suppresses lightning. | `tests/views.gd`, `tests/weather.gd`, `tests/observations.gd`, `tests/checks.gd` |
| Outbound | Finite departure and capture burns yield bounded, engines-off orbits. Ardin requires periapsis altitude ≥ 8 km and apoapsis radius < 395 km. Oru requires ≥ 2 km and < 85 km respectively. | `tests/transfer_windows.gd`, `tests/design_flights.gd`, `tests/mission.gd` |
| Return | Preview, arm and fly a finite escape burn. Release the pod, consume ablator and deploy the drogue and mains. Recovery requires mains and speed ≤ 12 m/s. | `tests/recovery.gd`, `tests/mission.gd`, `tests/design_flights.gd` |
| Continuity | Host saves retain design revision, flight, readings, work and log. Design formats 1–6, flight formats 1–8, program formats 1–6 and building format 1 upgrade. Survey and program survive rewinds. A returning guest gets a complete 1× refresh. Incompatible peers get an explanation. | `tests/archive.gd`, `tests/lark.gd`, `tests/hangar.gd`, `tests/teamwork.gd`, `tests/rover_link.gd`, `scripts/smoke` |
| Distribution | Versioned desktop and source ZIPs can be built locally or via the Desktop builds workflow. The extracted Mac game can host a guest editing Lark XL and can join a shared construction exercise. | `scripts/export all`, `scripts/test-macos` |

The end-to-end pass requires both processes to agree on the design, lunar
orbit record, restored crew state, returned science readings and all six
objectives through splashdown. The game has no account server, automatic
updater, host migration, public matchmaking or browser build. See
[architecture](architecture.md) for physics and rendering assumptions.
