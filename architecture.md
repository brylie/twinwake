# How Twinwake works

## One authority

`Session` owns the two seats, assembly, reservations, flight and host saves.
Seat 1 also plays. The transport assigns seat 2 by connection. Both seats
send intentions through `Session.command`. Only the host advances `Flight`.
A client renders a snapshot, controls its own camera, and has no separate
physics simulation to reconcile.

`Link` uses protocol 12 on TCP 42821 for one guest on a trusted LAN. `Channel`
frames UTF-8 JSON with newlines, bounds each message to 64 KiB, buffers
partial reads and writes and times out silent peers after eight seconds.
Idle seats send a heartbeat every second of wall time. Each poll checks
for queued messages before the timeout, so slow frames can catch up.
The host sends full snapshots on changes and at 20 Hz in flight. If a
write stalls while a guest builds a scene, the current frame finishes
first. The next writable poll sends the latest snapshot. Controls,
notices and heartbeats keep their normal order. JSON uses full precision.
Integer identifiers are restored on receipt. Display motion
between successive snapshots uses a short interpolation, or an analytical
coast for accelerated time. The display never feeds the simulation.

Each seat can reserve one part. Resizing and removal require ownership.
Placement names the observed revision and socket. Another player's adjacent
reservation protects the connection. Disconnect releases the guest's locks,
boards their suit and returns the pilot seat to the host. A departing pilot's
manual thrust cuts. The computer retains automatic guidance. Crew changes
clear votes and reset the clock to 1×. Rejoining gets a complete snapshot.

## Program and seats

`Program.FLIGHTS` defines named milestones, each with prerequisites,
equipment, steps, a science question in `MissionPanel` and a reward.
`Session` starts the program with one command pod and an eligible mission
before the first snapshot. An empty assignment identifies the sandbox.
The host can carry a vehicle forward or start from one pod. The program
checks hardware on assignment, edit, refit, restore and preflight.
Successful recovery stores the player's launch design as the optional
`rocket` field in the program file. The next session validates that design
against the current unlocks and falls back to one pod if needed.
Switching to Free flight sets aside the program draft, assistance setting,
active cutoff cue and cargo order in memory. Returning via Program hangar
assigns fresh part IDs and binds the cue to the new revision. Closing the
session drops these drafts. The crew can explicitly save unfinished work.
Cargo orders can wait in `pending_freight` until the crew fits Lark.
Removing the stage or clearing the rocket retains a valid order.
Reference vehicles supply the comparison figures and Free flight rehearsals.
`Flight.measure` and the command handlers record real thresholds and
operations. `Program.remaining` checks this attempt's events and recovery.
After splashdown, `Session.award` binds any completed milestones to that
flight. A later electrolysis run can complete the propellant reserve,
using the qualifying sample return as its source flight.
The four map pages, checklists and predictions are local presentations
of that model. A mission's string key identifies it across pages, saves and
network messages. The `needs` edges determine eligibility. Directional
navigation searches the visible map by position.
Answers have no effect on access to later assignments.

Ardin Space Centre is the 3D entry point for the program. Mission Control,
Vehicle Assembly, Tracking, Life support and the technology tree all read
the same host state.
`Program.PRACTICE_MISSIONS` maps each exercise to a recovery. The host checks
starts and restarts in both modes. The menu and hotkeys share the resulting
list of allowed activities. Restart checks run before closing the current lab.
The Rover Lab borrows the current seats and starts a temporary flight
at the lunar surface. It uses the actual driving, work and commissioning
rules. Leaving it restores the prior design and assignment without
writing an award, flight save, orbital survey or delivery. Build on Oru
adds a dedicated lab slot for the plan, completed work and field science.

The pilot controls flight. In paired assignments `Program.SYSTEMS`
reserves navigation planning, equipment, chute deployment and port-height
correction for the other seat. Passing control exchanges these roles.
Free flight keeps equipment open to both players. EVA uses its own
station assignments, fixed at first exit. A lone operator can perform all
the commands. Gating runs at the same authority boundary in every mode.

## Metric construction

One local 3D unit is one metre. `game/model/dimensions.gd` defines the
physical reference points used by the rig, suit skeleton, cabin seats,
lander, rover and habitat. A standing suited crew member measures
1.9435 m from sole to helmet. The seat reference places the helmet crown
1.649 m above the floor. Adjacent seats are 0.86 m apart. The pod has a
2.54 m internal diameter and 1.84 m clear height. Rescue seats form a
second, rear-facing row. Lark offers two seats with a 2.23 m internal
diameter and 1.79 m clear height. Flight seats exclude the detachable
29 kg backpacks. The rover seats and habitat hatch accommodate them.

The VAB cutaways use the flight suit and its actual joints. `tests/fit.gd`
measures posed vertices against the floor, roof, wall, neighboring suit,
pallet and hatch. Its driving checks include both steering extremes.
The camera scale is independent of part length.

## Rocket and flight model

`Assembly` format 7 stores a revision, increasing part IDs, the next ID, up
to twelve carrier parts, equipment, finishes, nose profile, motor choice, tank load, upgrades, cargo and
explicit connections. Designs up to version 6 default to the ogive,
Heron engines and full tanks. Engine and tank fields are checked against
their part type and version before the host accepts an archive.
The optional `lander` owns its own ID, payload and freight plan. Its bottom
socket connects to the top of the nose adapter. The cargo bay mounts on
the first tank and has its own reservation. `Assembly.fittings` includes
Lark when enumerating selectable modules. Carrier burn order and part
indices stay unchanged.

The nose starts at zero. Each lower port adds the preceding length in metres.
The radial pair attaches to opposite sides of the last tank, sensors to the
first tank, and recovery gear to the pod. Connections are regenerated and
checked on load. `Rig` builds meshes at runtime. The hangar orthographic
camera keeps a fixed world scale across edits. The hangar projects each
booster from its base and nose, then registers the far booster, core and
near booster in depth order. Both targets reserve one pair. Carrier height and diameter
set the engine positions, booster spacing and EVA anchors. The launch
envelope adds the fairing to height and accounts for booster span. While
the cover is fitted, drag uses its projected area plus the two side
boosters when present.

| Part | Length × diameter in metres | Dry kg |
| --- | --- | ---: |
| Nose | 1.70 × 2.62 | Dome 26, ogive 60, point 86 |
| Pod | 2.30 × 2.76 | 188 + two suited crew at 106 each |
| Engine | 1.15 × 1.65 | Per model below |
| Decoupler | 0.35 × 1.8 | 65 |
| Tank | 1–5.8 × 1.2–3.0 in 0.1 m steps | 40 + 10% of capacity, or 40 + 5.5% for composite |
| Crossfeed | Option on a liquid pair | 60 |
| Side pair | Two matched tanks, noses, engines and separators | 330 + both engines + 10% of combined capacity |
| Shield | Includes 36 kg of ablator | 72 |
| Parachutes | Drogue and three mains | 44 |
| Gravimeter and light sensor | Independently removable | 12 and 9 |
| Surface radar | On the upper tank | 18, or 42 with wide array |
| Radio and wings | Separate deployable parts | 14 and 46 |
| Cargo bay and arm | Empty bay, optional articulated arm | 92 and 55 |
| Cargo | Kite, Tern, food, medical kits or Waystation | 95, 126, 210, 142 or 318 |
| Collar and rescue seats | Two additional occupants add 212 kg | 66 and 114 |
| Lark | 4.019 m between seals, 2.42 m cabin diameter | 445 plus 775 propellant |
| Lark fairing | 7.26 m above nose, 3.98 m diameter or 4.82 m for freight | 68 |
| Surface hardware | Rover, grid, habitat or greenhouse | 226, 202, 285 or 168 |
| Resupply | Mixed, water, food or cells | 108, 142, 92 or 133 |
| Lark XL | Second freight rack and tank | 142 plus 280 propellant |
| Waystation habitat | Expansion hull, rack and guides | 298 |
| Power truss | Hinged solar wings and electrical bus | 188 |
| Ferry pier | Coolant pump, four cold lockers and radiators | 236 |
| Field laboratory | Pressure hull and bench | 252 and 184 |
| Surface propellant | One canister | 36 plus 120 propellant |
| Sample return | One or two sealed cases | 32 each |

Two 82 kg occupants each wear a 24 kg suit. Their mass transfers from
the orbiter to Lark for the descent. A single pallet leaves Lark each time Trail loads.
The residency mission leaves both astronauts and their packs on Oru.
The return lander loses 270 kg and the remote pod comes home 212 kg
lighter. Additional rescue passengers count from the time they board.

The liquid capacity in kg is 500 × π × (diameter / 2)² × length per
tank. A composite liner reduces usable capacity by 10%. Loading 5–100%
in steps of five changes the propellant mass. Tank dry mass uses
capacity regardless of the amount loaded. The two Pipit solid motors each
carry 120 kg per metre in a fixed 1.2 m diameter casing. They always
carry a full charge.

| Motor | Thrust (kN) | Exhaust speed (m/s) | Mass (kg) | Bells |
| --- | ---: | ---: | ---: | ---: |
| Swift | 12 | 1,350 | 86 | 1 |
| Kestrel | 28 | 1,000 | 146 | 2 |
| Ibis | 8 | 2,090 | 75 | 1 |
| Osprey | 73 | 1,480 | 185 | 4 |
| Heron | 220 | 1,650 | 200 | 1 |
| Petrel (inline only) | 52 | 2,550 | 245 | 1 |
| Pipit (side only) | 14.5 | 870 | 53 | 1 |

A motor's thrust counts all of its bells. Flow is thrust divided by
exhaust speed. One set of tanks supplies the active engines. By
default the side engines fire first, followed by the lower inline stage
if fitted and then the upper stage. With crossfeed enabled, the core
and side engines ignite together, all drawing from the side pair.
Add their thrusts and mass flows, then divide total thrust by total
flow for the effective exhaust speed. Stage the empty pair and relight
the full core. Changing the pair to solid motors removes the plumbing.

Separation drops residual fuel and hardware, including the
protective interstage sleeve. `Assembly.stages` works from the nose down
to count all carried mass and returns the stages in firing order. The
first stage must produce more thrust than the stack's weight at 4 m/s².

The carrier lifts a fully fuelled lunar stage. Its engines cannot consume
the lunar reserve. The assembly estimate for carrier Δv includes the
fairing throughout the calculation. In flight, crossing Ardin's 6.5 km
atmosphere releases two shell halves and subtracts 68 kg once. The
exposed lander has a transfer tunnel between two bells and a forward
collar for station visits. If a flight skips the surface, Lark remains
on the nose adapter until the capsule separates for reentry.
Ideal Δv sums exhaust speed × ln(loaded mass / burnout mass) over the
stages. The 1,300 m/s free-flight warning is a rough design aid.

`Orbit` stores position and velocity in six 64-bit scalar components, in SI
units. The craft starts on +X at 0.5 m altitude. East is +Y and north is +Z.
Pitch rises from the tangent. Heading turns from east toward north. The moon
travels in the XY plane.

| Quantity | Ardin | Oru |
| --- | ---: | ---: |
| Radius | 100,000 m | 14,000 m |
| Gravitational parameter in m³/s² | 4 × 10¹⁰ | 6 × 10⁸ |
| Minimum stable periapsis altitude | 8,000 m | 2,000 m |
| Exclusive stable apoapsis radius limit | 395,000 m | 85,000 m |

Stable orbits also require zero throttle and negative specific orbital energy.
Oru's circular orbit has radius 480,000 m and longitude 2.45 + n t radians,
where n = √(μ / radius³) using Ardin's μ. Its velocity is n times (−y, x, 0).
At 85,000 m from Oru's centre the active gravity changes. Entering subtracts
Oru's position and velocity at that epoch. Leaving adds both back. The two
inertial frames have parallel axes. The thrust direction is expressed in
the new local pitch and heading.

Powered motion and flight below 6,500 m on Ardin use explicit midpoint
integration in steps no longer than 1/60 s. Drag opposes velocity with force
½ ρ v² Cd A in a stationary atmosphere of density
ρ = 0.11 exp(−altitude / 1350) kg/m³. The carrier uses its widest
attached diameter. Constant Cd is 0.49 for the dome, 0.32 for the
ogive and 0.19 for the point. The side pair keeps its own 0.32 area
contribution. Lark's fairing covers the nose and uses 0.32 across
the launch envelope. Unpowered vacuum motion at every
rate uses a universal-variable Kepler solver with Stumpff functions and
Lagrange coefficients.

## Flight workshop

Each player can run `TestRange.rehearse` locally. It makes a new pad
state, holds the clamps, applies the launch ramp, slews at the selected
turn height and stages immediately on burnout. As in manual flight, burnout
ends a turn at the achieved attitude. It uses `Vehicle.integrate` at
the host's 60 Hz during the launch ramp and through a planned turn.
It otherwise steps by 0.05 s under
power or in air and up to 0.5 s while coasting in vacuum. The plot
ends at the apex, impact, 180 s or 40 km. Landing range, descent and
circularization lie outside this approximation. A predicted shortfall
leaves the launch control available for a flight-ready vehicle.

Only a timing cue crosses from the plot to the flight. Its revision
ties it to the shared rocket. Changes invalidate it. Climb time starts
at clamp release. The engineer can call cutoff while the pilot manages
thrust. `Flight.prediction` estimates an immediate unpowered climb,
integrating through drag before using the vacuum apoapsis. This estimate
is independent of the test plot and of any cue.

The host samples the first climb at half-second intervals within the
same limits. A checkpoint keeps the integer metre readings and whether
sampling is active. Resuming a climb continues at the next half second.
Earlier saves without telemetry leave the reference trace empty.
`Workshop` stores the attempt on impact, splash or return
to the hangar. Either seat can compare those heights with a new test
or simulate a saved variant under the same settings. Only the host
can overwrite shared slots. Refit assigns fresh IDs and regenerates
connections. A guest reservation blocks replacement.

## Mission and technology progression

`Program.FLIGHTS` defines the mission graph. Its edges are milestone
prerequisites. `Technology.NODES` defines the equipment graph with
costs and capability prerequisites. `ProgramMap` and `TechnologyTree`
keep independent local selections. Inspecting either graph leaves
the shared assignment, airframe and locks unchanged.

The program owns an ordered list of purchases. Both seats derive
the balance from one starting point, three per unique milestone, one
per successful repeat and one per challenge, plus any migration credit
and less the full cost of purchased nodes. The records hold each crew’s
best fuel load, hand cutoff accuracy, tank count and high-altitude
survey. These survive worse flights. Failed attempts, rehearsal and
Free flight earn no points. No mutable balance is sent or saved.

A new launch of a completed assignment carries the next repeat number
in `training.replay`. The coast save retains that number. The host pays
it only when the flight succeeds and the record is still one repeat
behind. A first flight and older coasts lack that number. Restoring an
already paid flight earns no further repeat points. Multi-project returns
pay for every new milestone, with no repeat bonus on top.

`Program.required` maps fittings to research and includes Trail on
First tracks. `Technology.missing` walks prerequisites in purchase order,
counting shared nodes once. The briefing, host assignment, restored
flights, preflight and peer checks use the same requirements. The
starter equipment can complete First splash. Every required purchase
along each shortest mission path fits its budget before challenge or
replay income. Guidance, larger tanks and staging remain optional.
`Session` validates the revision, prerequisites, balance and host seat
before committing a choice. A
guest can send a suggestion. The host never spends on its receipt.
Suggestions clear on disconnect, purchase or launch. Both peers validate
the ordered list against the same records. The host checks restrictions
when editing, recalling, reassigning, dispatching and launching a craft.

Suborbital flights can record tank-mounted readings at 1× while
coasting above 500 m. In a pair the engineer takes the reading. Orbital
science still requires the EVA power test. The wide radar option increases
footprint radius by 50% while preserving the original steering offset.
Even at the maximum offset the far edge stays inside the horizon.
The map, saved chart and survey calculations use the same footprint.

## Guidance and shared time

The pad waits for ignition. A liquid engine consumes propellant during
the 2.8 s hold. Release power depends on loaded weight. Available thrust
ramps up over another 6.5 s. Solids ignite at release after a cancellable
countdown. They run at full thrust until empty. Hand flight starts on
for the three suborbital lessons and stays available on all assignments.
Only crews that research Guidance can enable program ascent assist.
The manual turn follows the selected heading, including polar courses.
Manual staging separates the next
engine from the spent stage and waits for throttle input. Assisted
orbital launch follows the selected course, coasts to a predicted apex
and matches circular speed near 12 km. The introductory flights use
lower cutoffs, a commanded turn and a queued insertion. `Attitude`
accelerates and brakes toward a requested pitch and heading.
Normal limits are 1.65 rad/s² and 1.03 rad/s per axis. Launch adds thrust
vector authority. Actual orientation sets thrust. The jets use an abstract
supply. Arming starts alignment and requires at least 5.5 seconds of lead.

From an inclined orbit the planner first offers a finite plane change
near a node. Departure requires a low eastward orbit with apoapsis altitude ≤ 25 km,
eccentricity ≤ 0.035 and inclination ≤ 0.04 rad. `Planner` solves for 1.85 rad
of lunar lead, targets a transfer ellipse and previews a finite burn using
`Vehicle.integrate` on a copy. Capture targets circular speed at the inbound
radial-velocity zero. Return searches two synodic periods for a lunar escape
that aims back at Ardin, then refines a finite burn to a vacuum periapsis
2 km below sea level. The atmosphere intercepts this path. The live flight
always burns real fuel and resolves its own crossing times.

The entry exercise predicts a tangential speed change 28 seconds ahead.
It accepts a signed change of up to 60 m/s. A projected low altitude of
−3,500 to −500 m, retrograde alignment and adequate fuel are required
to send it for finite burn verification. The engineer's choice determines
the actual burn. In other flights a local trial curve spends no fuel.

Everyone must vote for the same higher rate. Either player can immediately
restore 1×. A conflicting proposal starts a new vote. Thrust, air, turning,
two seconds after staging, spacewalks and imminent events block acceleration.
The host searches the analytical coast through the requested interval plus
five seconds, tests for grazing passes and bisects crossings. It splits the
clock at the guard and consumes remaining wall time at 1×. Maneuvers, stage
exhaustion, atmospheric entry, impact and gravity changes split the step at
the event. Powered crossings use the powered integrator to refine the time.

## Payloads and rendezvous

The host stores deployment times, cargo, passengers and activity in
`s.ops`. Moving hardware blocks acceleration. Satellite ejection gives
the payload an independent epoch state with 0.64 m/s normal separation
velocity and charges the ship a recoil correction. A downlink tests
distance and mutual line of sight. Later assignments start with reference
orbits for Harbor and Kite, independent of any earlier launch time.

`Rendezvous` predicts the moving target, solves departure and matching
burns, then uses a local closing controller in the target frame. Harbor
and Kite orbit 16 and 14.8 km above Ardin respectively. Harbor approaches
start 1.2 m high, 1.6 m low or 2.4 m high depending on the assignment.
The port sits 0.96 m off the approach plane. Two independent lateral
velocity components control radial and cross-track offset. Engineer taps
change each demand by 0.08 m/s, up to 0.24 m/s per axis. The stop
prediction adds signed braking distance v²/(2a) using the controller's
0.16 m/s² per axis. Fine centering engages on braking inside a 0.17 m
circle. A 4 m drift guard protects the approach. The host charges for
translation and inhibits the main engine nearby.

The pilot controls closing speed, can hold at any range and stops at
9 m before final approach. A wide miss or an approach faster than 0.12 m/s
at contact triggers a recoverable hold. Harbor's 106 mm spring ring
compresses and rebounds over 0.68 s. The engineer then starts a 1.85 s
lock. Six clamp angles, the seal displays and the actual remaining gap
use the host's contact clock. Unlocking takes 1.04 s. The optional port
camera looks down the docking axis and preserves both real offsets.

The arm base travels 160 mm along a rail inside the payload bay.
Two 1.47 m rigid links rotate in the bay's longitudinal plane. The elbow
stays on the aft branch, with stops at 0.214 and 2.44 rad. Both arms
use `ArmJoint`. For link length L and internal angle θ the reachable
distance is 2 L sin(θ/2). The solver limits wrist travel to that range,
keeps the pin attached and reports clipped targets. A 46 mm wrist slide and
opposed jaws close on a grapple pin. The 6.8 s motion lifts the pallet
clear of the door frame before swinging toward Harbor's receiving rail.
For Kite, the approach accounts for tank width and bay height. The
free and captured relay use the same pickup transform. The operator
can trim the held relay by up to 145 mm on each axis. Release reverses
the path. Supply and rescue operations update the mass carried home.

### Meeting the deployed Waystation

`Outpost.at_launch` advances the saved deployment state by committed
expedition time and research shifts. The next flight starts at its own
zero. Replanning and failed attempts leave this epoch alone. The target
includes the small inclination caused by spring ejection.

`LunarMeet` targets the moving 68 m approach corridor. Equal orbital
periods can make waiting for a conventional transfer window ineffective.
The solver picks a meeting direction a quarter turn ahead, then finds a
passage of the station around four revolutions later. It solves the two
endpoint radius equations for the eccentricity components and adjusts
the semilatus rectum until the transit time fits. The initial estimate uses the mean of the parking and target radii. If
the first path is unsafe, a second attempt uses the next passage.
A numerical correction
using the real finite burn and Kepler coast reduces predicted miss to
under 35 mm. The pilot has to approve the intercept and the separate
velocity match. A residual over 1 m or 0.12 m/s prevents local capture.

Both ports use the same two-axis docking controls. During proximity
operations the offsets and velocities are expressed in the moving
station's radial, along-track and normal frame. Waystation meets the
forward port of Lark when attached and the orbiter collar otherwise.
The station boom has two rigid 2.21 m links and a 0.273 to 2.581 rad
elbow. Its shoulder rides 1.71 m below the collar. An additional 1.90 m
of rail arrives with the habitat. The wrist pulls a pallet along its
rack normal, clears the folded legs and turns into storage. Pickups
reverse the path. A storage operation takes 15.6 s, including gripping and
retraction. Undocking waits for every scheduled transfer. The
rack is limited to four berths and the first habitat stays on the relay.
A serviceable track has periapsis at least 5 km, apoapsis at most 25 km,
eccentricity at most 0.03 and inclination at most 0.12 radians. Fly
**Waystation core** again to replace an older relay outside this range.

### Orbital construction

`Yard` runs in the hard-docked frame. The arm lifts one orbital module,
then holds it clear of the ship. Only the transfer at the head of the
manifest can enter this state. Transfer, deployment, EVA and departure
interlocks prevent a second lift or a collision with moving hardware.
`Spacewalk` uses the hull, array, pier and work-frame clearances for suit
motion. The same geometry guides the safety lines and loose components.

Each suit can translate and rotate independently. A held unit contributes
14, 22 or 32 kg to the acceleration calculation. The transfer kit already
includes that mass. The release velocity at the handle is
`v + R(ω × r)`, where R rotates from pack axes to station axes and r
is the local grip offset. A loose unit integrates its velocity and spin.
Capture blends the two linear velocities by mass. The equipment line
reels it back via a clear lane on command, on loss of the carrying peer
or beyond 6 m from the rack.

The approach aid stops 0.52 m from the socket. Roll alignment uses the
same torque-limited pack controller as ordinary flight. A calibrated
pulse adds 0.18 m/s. Seating checks a 0.15 m capture radius, speed under
0.24 m/s, attitude error under 0.24 rad and angular speed under 0.17 rad/s.
The other suit can start the upper bolt immediately. The lower bolt
waits for the seat. The driver ramps at 16 N·m/s, with a ±4 N·m release
band. Both bolts and 1.8 s of steady contact complete the first test.
A crew change releases the tool. The EVA lab uses the same path in a
temporary docked flight.

The 12.48 s lift delivers the kit. Its service connection unlocks the
rest of the job. The engineer can only deploy after the crew finishes
the following work and boards.

- `StationBuild` keeps a separate feed position and driver for each
  side. A pawl retains movement on release or disconnect. A torque
  check secures the installed section. The habitat requires a closed
  lower course before either worker advances. Cold berths and radiators
  can progress independently on the pier.
- `BeamMotion` uses the mass of the 84 kg, 3.84 m crossbeam and each
  gripping astronaut. The truss already includes the beam's mass.
  At each grip 1.48 m from centre, a pack contributes force and moment
  about the current centre of mass. With one crew member the centre
  shifts. A scalar moment of inertia models the beam as a slender rod
  with point loads. A deliberate solo aid supplies the opposite forces
  with a powered sling. Matched thrust translates the beam. A difference
  produces torque. A level request needs both seats in a linked session.
- `Beam` checks each catch at less than 18 cm, 0.22 m/s, 0.22 rad
  misalignment and 0.18 rad/s. After the first pin, the pivot moves to
  that socket and the inertia changes by the parallel axis theorem.
  Closing both catches releases the hands. Each driver must reach
  its own target, 28 or 36 N·m. A completed bolt survives a disconnect.

The in-game arms take their inspiration from the articulated joints and
mobile base of [Canadarm2](https://www.asc-csa.gc.ca/eng/iss/canadarm2/data-sheet.asp).
Link lengths, speed limits and paths are specific to these craft.

`Logistics.exchange` updates the flight copy after deployment. A
surface shipment with `cache` set requires cold storage and a second
rendezvous after reunion with the orbiter. A courier has no lander or
pallet manifest. Its scheduled pickup comes from the launch inventory.
A case occupies one of four cold lockers until a successful pickup flight
returns. `Outpost.complete` checks the program revision and case counts
before a single recovery can update the persistent ledger.

## Lunar excursion

The pilot can separate Lark on the final carrier stage at 1× in a stable
Oru orbit with periapsis ≥ 4.6 km, apoapsis ≤ 26 km and eccentricity ≤ 0.04.
The radio link must be live. Shipments also check for unfinished orbital
transfers and a current landing fix. Both the HUD and host use these gates.
The pilot sends a distinct `detach` operation so a late carrier staging
command cannot start a descent.

At detachment `Lander` keeps the return ship on its original conic
and moves the active origin along its current axis to Lark's cabin.
The aft face sits 1.92 m behind that origin at the orbiter's 0.12 m
collar. A 1.28 m/s spring release opens the joint. Nine seconds of
relative guidance arrest the separation speed, translate radially by
18 m and remove the cross-track offset. RCS demand drives the jets
and consumes Lark fuel. The craft slews to retrograde while moving
clear. The camera follows the two origins through the change of frame.

A pin in `LandingCourse` is a pair of integer millidegrees on the
body-fixed sphere. The next node is the intersection of the current
plane and the closest plane containing the target. Bracket the time
on the Kepler ellipse. Rotate the transverse velocity there, retaining
the radial component, and charge Lark for the impulse. Brake 0.175 radians
before the pin and close the remaining distance with the engines.
Keep the parked ship on its original path. After ascent any reverse
plane change happens at an intersection before planning the rendezvous.
Even if the lander misses the pin, the crew logs the actual landing fix
and uses the two orbital planes to get home. Saving a direct descent
keeps the pin clear when the crew resumes the flight.

The chart uses a conservative estimate calibrated against the steepest
landings from 5–26 km. Apply the rocket equation to the loaded descent,
unload the pallet, add return cases and budget 353 m/s for ascent, the
second plane change, the first rendezvous burn and 75 m/s in reserve.
An estimate can warn the crew without ruling out a flight. The actual
trajectory and any refuelling use the regular physical model.

Assisted descent and ascent integrate thrust, fuel use and gravity.
The two engines produce up to 19 kN combined with 2,240 m/s exhaust velocity. Landing
requires deployed legs and speed ≤ 2.5 m/s. The drill takes 2.75 seconds.
Ascent targets a 3.1 km parking orbit. A phase search finds a transfer
to the moving orbiter. Two fuel-limited impulses at the timed endpoints
model this small craft's rendezvous. The usual coast guards apply.

The intercept targets a point 23 m aft and 0.84 m above the orbiter's
track. At arrival the actual offset sets the lateral controls. The
pilot can fly the approach with the engineer or select docking assist
at the hold or in motion. Both modes use the station translation and
closure model, with the control state on Lark. Only Lark expends fuel.
The host resolves the actual radial, transverse and normal offsets in
the moving return ship's orbital frame. The docking display meters the
distance to contact. The orbital range measures between ship origins.

The two forward collars meet nose first. Lark's forward seal is 2.099 m
from its origin. The spring ring extends 106 mm beyond the seal and
requires contact at 0.12 m/s or less. Six clamps draw it in. The ships
stay coupled for 3.2 s during transfer. Control returns to the original
orbiter with its remaining fuel. The empty lander departs on its own
conic and remains on the Oru chart. Both ships use the same clock.

## Oru field and research

Each host keeps a separate Oru seed for its program and sandbox.
`LunarAtlas` groups nearby fixes using the rounded unit vector scaled
by 240. This groups fixes on either side of the date line and near a
pole. A surface region is a seed and an actual landing fix. Both seats
derive the same terrain, inclined touchdown plane, three work areas,
rocks and mineral deposits. A gentler final approach on steep slopes
uses additional propellant. The landing chart estimates the two plane
changes, descent, climb and rendezvous. After landing, Operations uses
the measured fuel load and actual orbital planes to update the return
margin. Only scheduled deliveries can leave their outbound cargo on
the surface. A planned return load counts against the estimate.
The log records only successful landings
and the three-bit set of surveyed sites. Names come from the region and
survey index. Recording a discovery is independent of mission rewards.
The host retains up to 10,000 entries. The repeated LAN snapshot includes
the 96 most recently visited regions. A revisit brings its original
readings back into the shared log. The beacon and base remain in the
outpost record.
Crews with an earlier base retain their original terrain throughout the
old driving range. Between 100 and 142 m it blends into the new highlands.

The surface uses metres east and south of Lark. A 97 m circle marks
nominal radio coverage. Crossing it has no effect on motion, control
authority or the LAN connection. Beyond the three graded sites,
seeded relief produces continuous ridges and crater fields. The host
samples the same 1 m terrain triangles beneath the boots and tyres as
the renderer. A bounded corner cache serves the suspension. Gravity
is Oru's μ/R², about 3.06 m/s², for every load.

Each seat streams a terrain mesh around the local walker or rover.
`LunarPatch` keeps 1 m spacing within 64 m of the mesh centre and doubles
the spacing in four bands toward the horizon. Each 32 m shift reuses
overlapping rows and columns. The old mesh stays visible while new
samples and normals build in batches. A tow or long-distance join builds
the nearby mesh immediately. The shader bends the distant view beyond
80 m. The surface model uses a local vertical throughout a traverse.

Both field maps fit all actors and sample shaded relief from the same
deterministic terrain. A camera-relative arrow points back to Lark.
Mouse orbit uses lunar vertical for yaw and the camera's right axis for
pitch. The walking camera pulls in at obstructions and eases back out
after clearing them. The rover camera follows heading independently
of pitch and bank.

`RoverKit` stores five part IDs on Lark. A missing kit denotes the original
226 kg Trail. An explicit empty dictionary denotes the bare 90 kg chassis.
Partial kits survive design saves. Only complete kits fly. The host checks
the Lark reservation, revision, technology and socket when an edit arrives.
Both seats run local brake stands with the flight integrator on flat ground.
Only part IDs cross the wire. `Assembly` and `Payload` calculate the actual
launch and descent mass from those IDs. Unloading transfers that mass off
Lark once. The outpost retains the kit after recovery. Later deliveries,
tows and unlocked surface practice all use it. A survey elsewhere cannot
replace a rover at the original beacon.

Trail's wheelbase is 2.08 m and its track is 1.80 m. Each of four motors
provides up to 57, 75 or 101 N·m at a tyre radius of 0.365 m. Tractive force divided
by vehicle mass gives acceleration, limited by available grip and
adjusted for slope and rolling resistance. Steering curvature uses
tan(angle) / wheelbase and a lateral grip limit. Braking deceleration
on level ground is the smaller of 1,280 N / mass and 0.88 g times
the tyre grip coefficient. Cleats multiply grip by 1.22 and rolling drag
by 1.34. Each 7,600 N/m spring carries a quarter of the static load. The stock 496 kg
crewed rover settles 50 mm. The habitat adds 285 kg, increasing sag to
79 mm. The HUD estimates stopping distance from speed, load and grade.
Motor and collector work drain a 2.4 or 4.2 MJ battery. The optional
sieve multiplies collector power by 1.48 and yield by 1.26. The 12 m
telephoto mast extends the 8 m survey radius. Placing the beacon still
requires the crew to approach within 8 m.
The delivery chart samples ground height every 0.5 m out to 256 m
and caps longer profiles at 512 intervals. A continuous path check
locates the first solid obstruction independently of chart resolution.
The rover slows on approach to a solid object or crew member. Glancing
contacts slide along a boulder's tangent. Low outcrops add up to 22 cm
at the individual tyre contacts. A beacon or seismometer has a collision
footprint only after installation. Level braking tests compare the
integrated distance to v²/(2a).
Four terrain samples drive separate spring and damping forces. Their
moments change deck pitch and roll. When the tyres unload at a crest,
vertical velocity carries the vehicle into free fall. Acceleration,
steering and braking need contact. The eroded rim ahead of Lark gives
an unloaded crew a short reproducible jump at speed.

With both seats occupied, the pilot drives and parks. The engineer
selects a site and pans a stabilized scanner. The host expires unattended
inputs after 0.31 s and brakes on disconnect. A scan needs 2.4 s at rest
within 8 m and 10° of aim. A delivery uses 3.65 m. Two different sites
measured with the mast or the corer qualify the crew to mark a site.

### Surface crew and instruments

`Moonwalk` uses the network seat as the suit identity. The rover's
occupancy mask removes 135 kg per departing crew member, including
the suit. The last rider has both controls. No one can drive from a
suit. Bringing the crew to the habitat, parking and towing all require
everyone back aboard. A guest who drops out leaves a stopped suit.
They may rejoin it or the host can explicitly recall it to a stopped
rover. Unattended tools release without setting a bolt.

The client maps movement onto camera-relative horizontal axes. The
host alternates support feet, changes horizontal velocity during
contact and integrates free flight between steps. The normal lope
pushes off at 0.81 m/s, a fast bound at 1.24 m/s and a deliberate jump
at 2.05 m/s. At the game's 3.06 m/s² those first two arcs take about
0.53 and 0.81 s on level ground. The planted sole stays fixed as the
body passes over it. Short steps provide fine control around tools.
The motion draws on the alternating lopes described in the
[Apollo Lunar Surface Journal](https://www.nasa.gov/wp-content/uploads/static/history/alsj/a11/a11.gaits.html).
Each suit collides
with Trail, the lander, its partner, rocks, deployed instruments and
building footprints. The renderer solves both legs against terrain and
both gloves against the hand tool. Footprints, camera motion and the
rolling signal plot are local. A station's relative signal uses wheel
contact, motion, load and attenuation with distance to the rover. The
model is a demonstration of these relationships, without calibrated
physical units or a simulated subsurface.

### Building and commissioning

`SitePlan` shares a site-relative horizontal offset and heading between
the editor, rendering, collision checks and tool targets. A proposal
changes one footprint and names its expected revision. The host
validates before and after rounding to 0.5 m and 15° increments.
It reserves the southern access lane, outcrop, instrument and unloading
pad, checks the rotated entrance and leaves room to stand at both
joints. Surveying a footprint locks the layout for that one project.

### Regolith and foundation blocks

The independent digging drums take inspiration from [NASA's IPEx excavator](https://ntrs.nasa.gov/citations/20240008162).
The reflector press draws on [ESA's experiments with concentrated sunlight and simulated lunar soil](https://www.esa.int/articles/printing-bricks-from-moondust-using-the-sun-s-heat).
Dimensions, rates, temperature settings and yields here are game parameters.

After a ground kit leaves the rack, `Regolith` makes the empty rover
available for collection. The engineer operates the attachment while the
pilot drives. A lone rider has both functions. Each side of the press
can run independently, so the second suit can survey, fire or lay blocks
while the driver makes another trip.

The host and renderer use the same sprung deck transform and 398 mm
fork. A depth follower samples the ground under the moving axle. Each
drum recovers a nominal 9 kg per metre of travel at full tooth penetration.
A distance-weighted ore index and local noise multiply the recovery
by 0.60–1.43. Local light controls solar recharge and press speed. This requires ground contact at both ends of the step and
clearance from the apron, geology sites, buildings and landing area.
There is a 2.15 m/s crawl setting. At capacity the drums lift, the brake
applies and a held throttle cannot run away. The 180 kg hopper adds
to mass, suspension load and stopping distance. Visual tracks persist
locally. A later pass may take another shallow cut from the same lane.

The return guide uses the same 3.65 m radius as the transfer gate.
The steering cue reverses with the direction of travel. The braking
cue accounts for slope, rover mass, approach speed and reaction time.
Parking inside the gate enables a 2.65 s transfer. The host
credits site stock only when the bed comes down. A disconnected peer
cannot duplicate a pending load. The site accepts at most the material
still useful to the three projects, accounting for charges already fired.
The rover and the pallet already include the collector and solar press
in their respective mass budgets. Flight masses are unchanged. A sealed
bin stays at the press site while it holds surplus. Fuel and stores use
separate mounts on the power plant, clear of the press and solar wings.

Each trigger reserves 60 kg until release, cancellation or loss of
contact. The local sunlight rating sets the heating rate. A release
within 85 °C of 1050 °C commits six 8 kg blocks. The sieve rejects
12 kg. A miss or timeout returns the entire charge to availability.
Firing has no dependency on the power plant. The field lab attaches
to an existing habitat and uses its pad.

One carrier per side feeds a clamped chute after 0.6 s, then places one
block per second. A physical block appears on the rail as the bottom
block leaves the carrier. Each row, including a partial feed, travels
in the host snapshot. The carrier may change hands. The two anchor
sockets become available after both halves seat, then the imported
floor panels fan out from two stacks. Only flight recovery commits
surplus material and completed pads to the program. The manifest
preview computes minimum collection from scheduled ground deliveries
and existing stock. Its estimate never credits speculative surplus.

### Frame and instrument work

`Fieldwork` verifies a stationary suit within 1.87 m of each point.
Each seat can hold one tool. Independent anchors and seams can progress
together. The footprint survey takes 1.35 s.
Anchor drivers need release between 1.06 and 1.96 s. Each kit supplies
two physical cases with three fitting sets apiece. A case belongs at
the pallet, at a recorded drop point or in one suit's hands. The next
socket depends on the side, completed sets, layout and obstacles. The
host checks the grip, current set, proximity and competing users. A
3.4 s feed stops on release and resumes at its former position. Welds
also retain progress. Crimpers use jaw width, valves use a pressure
curve and optical sights show signed error. The latter two can reverse
at half speed. Both sides must pass before testing the equipment.
The rover must stop within 13 m of the beacon.
Power, habitat and greenhouse commissioning each require two readings
stationary in tolerance for 1.85 s. Solo players adjust them in turn.
Hardware follows the accepted readings.

`AssemblySequence` evaluates rigid transforms from the frame, two
work counts and commissioning time. A late guest sees the same open
sectors. Nested wall and glazing panels follow curved rails, then move
inward onto the final seats. At Waystation, four scissor towers raise
the roof and six sliding trays carry the 24 sectors to their three
heights. Solar wings rotate about offset pins on alternating faces.
The deployment tests check support, part dimensions, pivots, final
poses and clearances at intermediate angles.

The staged frames in the [Space Engineers 2 developer diary](https://blog.marekrosa.org/2026/04/mareks-dev-diary-april-16-2026/)
and the [Stationeers steel frame update](https://store.steampowered.com/news/posts/?appgroupname=Stationeers&appids=544550&enddate=1771473410&feed=steam_community_announcements)
informed the decision to make unfinished structures legible. Twinwake
uses its own parts, instrument rules and two-person handoffs.

`Expedition` keeps work in the flight until recovery. The host commits
the layout, samples, instruments, orbit, modules and supplies to `Outpost`
only if the departing revision still matches. Loading the same checkpoint
twice cannot deliver a second pallet. The relay provides the location
fix for later landings. Tracking displays its orbit and the selected
site even between flights.

Time at the site advances in four-day shifts, confirmed in Life support or
attempted after a successful resupply. Two residents use 1.6 kg of food
per day. The water loop reclaims 65% of 6 L/day and oxygen recovery
reclaims 75% of 1.6 kg/day. Electrolysis consumes another 0.42 L/day and
returns 0.36 kg/day of oxygen. Sun and ice scores scale the array and
drill output. Lamps and irrigation add to base demand. Leaves and beans
yield 0.82 and 1.34 kg/day respectively, credited at harvest. The crew
must have rations through the entire shift. Forecasts enforce storage
limits and pause before a shortage. Closing the game uses no resources.

### Persistent freight and research

`Cargo` describes one Lark rack or an XL pair. Each slot contains a
pallet kind and one route. `direct` stays aboard until landing, `store`
leaves at the dock and `fetch` starts empty. Checks cover every intermediate
load, including the instant between transfers. `Payload.mass_change` accounts for each orbital
exchange, removes Lark on separation and adds sealed cases on reunion.
Cases on the orbiter contribute to capsule mass through entry unless
the crew transfers them to the pier first. Only the pallet
on Trail leaves Lark's mass budget during a surface traverse.

`FreightPlan` belongs to a seat. The host checks both the rocket revision
and the outpost revision at dispatch. A guest can replace an unlocked
manifest on the current assignment. The host can reuse a saved vehicle,
change projects or prepare a different stack. Career equipment and tank
limits apply again when importing a design from Free flight.
When both racks are in use, the desk also constructs two single-rack designs
to compare aggregate liftoff mass and the lower of their two Δv budgets.
Orbital pickups contribute to the descent mass. The ledger counts each
pallet only once, at launch from Ardin.

`Logistics.issue` checks ordered dependencies and availability against
the committed outpost. `Expedition.trip` holds private copies of the
orbital rack, tank and lab components, an ordered surface queue, completed
loads and the return request. After each delivery Trail goes back for
the next pallet. The final trip can collect cases and draw up to 120 kg
for ascent. Only a safe return reconciles this receipt with the original
inventory. The same calculation in `Outpost.settle` supplies the forecast
and the candidate ledger. The forecast assumes the largest possible
pump draw. Recovery uses the actual space in Lark's tank. The host checks
the entire candidate and its earned records before replacing the program.

The field laboratory fits to the habitat. Its first part waits in storage
and the second enables the oven and optics kits, sight alignment and
calibration at 105 °C and
589 nm. Commissioning prepares one case. A successful shift produces one
more up to a total of six in storage. Carrying supplies on two racks still
attempts only one shift. The reserve award records reaching 240 kg before
refuelling. Power generation and electrolysis use deliberately simplified
game recipes. Converting in both directions costs resources overall.

## EVA, science and recovery

`Spacewalk` integrates each suit's Cartesian displacement and velocity relative
to the hatch. The visor faces local +Z, with −X to the astronaut's right.
The over-shoulder view follows a local aim quaternion at render rate.
The client sends a normalized absolute target at most 30 times per second
and resolves the stick along those axes while the pack slews. Right-button
free look only changes the lens. With a visible pointer the host resolves
thrust from suit axes each physics step and a drag requests relative pitch
and yaw. Docking pulses and coupled beam controls use common station axes.
Menus, tools, boarding and focus loss release capture. Facing the ship requests an attitude
toward the capsule while preserving velocity. Pack acceleration is
1.85 m/s², braking is 2.8 m/s² and speed is limited to 3.2 m/s. A thrust
command expires in 0.24 s. Release leaves the suit drifting. The hull and
other astronaut provide collision clearance. Each pack integrates a unit quaternion and body-axis
angular velocity, limited to 1.53 rad/s with 4.8 rad/s² counterthrust.
Releasing a turn stabilizes the current attitude. No horizon is imposed.

Each reel connects a separate pod fitting to its wearer's backpack.
The host limits range to the greater of 26 m and hull length plus 6 m.
A rescue burn accounts for stopping distance near that limit. Inside
the limit the line exerts no force. A local damped Verlet chain renders
slack and checks clearance at 90 Hz. Boarding and station assistance
use braking distance and waypoints around the hull and deployed wings.
The two cameras remain independent. Either player can board first.

`Maintenance` assigns the pilot at first exit to the pod controls. It
seeds the load, arm target and antenna heading once per job. Inspection
shares marks with both seats. The host checks role, station, motion
and sequence on every action. Work requires a position within 0.24 m,
speed below 0.32 m/s, attitude error below 0.30 rad, spin below
0.17 rad/s and no autopilot. The operator's work camera is local.

The motor receives short velocity demands. The UI projects pointer input
onto the actual tool plane, including camera roll. The host accepts a
bounded sequence of turns or plug movements. It never trusts a pointer
or completion flag. The solar spring unloads as the pin advances, so the
operator must follow the mark to keep the crank free. A ratchet retains
progress. On Kite the lead goes under the clip before the technician
can plug it in. The arm must be locked for the final connection.
The dish slews toward the requested angle. The signal peaks at the
beacon heading. The operator tests power only after tool removal and,
for Kite, stable aim.

Thrust, spin, boarding or a crew change releases the tool without leaving
a mesh on the workpiece. A solo brake holds between visits. Repair leaves
both suits in place. A greeting needs two independent requests. Restoring
power enables fitted sensors. Measurements store altitude, time, local
gravity μ/r² and solar flux scaled by inverse square distance and
occultation by both bodies.

`Survey` maps stable Ardin coasts up to 45 km with surface radar. A
240 × 120 bit mask stores 1.5° cells. Integrating a spherical strip
between the cell's latitudes gives its fraction of total area. Side beams
use the orbital normal, including over the poles. The atlas and globe use
the same terrain functions. Up to six shared pins resolve to 0.1°.

The detached capsule discards propulsion and tracks retrograde. Heat load
is √(ρ / 0.11) × (speed / 800)³. Ablation consumes 2.25 times that load in
kg/s. Depleting the shield above 0.025 load ends flight. Drogue and main
deployment require altitude ≤ 4,000 m and speed < 760 m/s, then altitude
≤ 1,300 m and speed < 155 m/s. Automatic triggers are 3,100 m and 510 m.
The effective drag areas grow over 2.5 s and 4.5 s with line load limiting.
Sea contact with mains deployed at ≤ 12 m/s records recovery. Other
impacts end the flight. The model uses a spherical sea-level surface.

## Rendering and weather

The origin of the 3D world follows the ship. Local axes are east, up and
south. Normal orbit drags rebuild a horizontal camera right axis in this
frame. Option/Alt-drag uses viewer-relative axes for full rotations over
either pole. The flight viewport matches the window aspect, with the pixel
budget capped at 1920 × 1080. Overlays draw separately. The map projects
sampled 3D conics, contacts and the globe through one orthographic camera
per player. It can pivot at the ship. The close view shades just the
visible part of the globe. `Solar` places Ardin on an 84,000 km circular path about
Aster with a 1,600,000 s year. Aster drives sunlight, eclipses, measurements
and the system view. Flight uses the two local gravity frames.

`FlightProfile` plots height against time from clamp release. On the first
three flights the host records up to 900 seconds of half-second readings,
including descent. Snapshots carry this history to a joining seat. A
checkpoint saves the profile and its recording flag independently of the
shorter workshop climb. Older saves can supply the climb alone. Sampling
can resume only from a continuous series of readings.

Each seat forecasts on a copy of the vessel with its own fuel and recovery
state. The preview assumes an immediate liquid cutoff or solid burnout.
On an inbound coast it finds the atmospheric crossing, separates the
capsule there and applies the current chute settings. The preview stops
on contact, after 400 seconds or above 60 km.

`StageDrift` gives each discarded stage the carrier velocity plus a
separation impulse at its mount. Lark carries its fitted racks, fuel and
current pallet load. The host integrates gravity and drag without changing
the crewed trajectory. Each piece's `at` time follows the flight clock,
then continues at 1× after splashdown or impact. Both seats use that time
for spin and water spray. A piece leaves the live snapshot after a
three-second impact effect, a change of gravity frame or 6 km of separation.
These transient bodies are outside the saved flight.

The sky shader intersects camera rays with the two spheres. Ardin has
body-fixed relief normals, biome colors, a sea corridor, shelf depth,
trenches and shallow reefs. Oru has crater rims, basins and reflected planet
light. Optical path length, height and solar angle shape the atmospheric
limb. A tilted auroral oval emits on the night side. A local wave mesh,
wake and spray take over near the water.

A half-width, half-height viewport marches through a cloud shell from
400 to 3,500 m. Spacing grows with distance from the nearest possible
cloud. Near the deck, grazing rays use 60% of the usual spacing to
reduce shimmer without changing the eddy size. A 288-step limit covers
the longest chord through the layer. Clipping the final step leaves
the preceding samples in place across the horizon. A seeded 64³ noise texture,
moisture, shear and four moving lows set the cloud base, height, density,
eyewalls and rainbands. Samples concentrate near the camera inside a
cloud bank. The projected pixel size and ray step set the finest visible
eddies. Extinction, sunward samples and the same density
field on the ground produce self-shadow and ground shadow. Lightning
illuminates local cells only at 1×. This is a procedural visual model.
Weather does not exert forces or solve fluid or thermal dynamics.

`Skywatch` predicts a future point on the current conic for a sunrise,
coral shelf, aurora, sunlit cyclone or night flash. The host shares the
stop time, keeps time voting intact and never moves the craft to a target.
Local views and flashes remain independent.

`Rig` generates machined profiles, closed end caps, thermal blankets and
instanced fittings. The pressure suit uses blended skeletal weights and
continuous limbs. Glove shapes interpolate through relaxed, grip and
fist poses. A shoulder and elbow solver aligns the palm around the drive
stick, crank handle or pliers. A suit carries its own tools between belt,
glove and socket. Visors include an image of the nearby partner. Curved
pressure glass on the pod and helmet shares the sky's planet and weather
fields. Exhaust uses GPU particles and Godot 4.8 `Trail3D` paths. Airflow uses separate
advected wisps. Ablator fragments, droplet trajectories and camera shake
are visual effects with no influence on the host's trajectory.

`Effects` generates short mechanical noises locally. Ratchet clicks
follow host-accepted turns. A stalled handle produces no ticks. Pack
flow follows the wearer's jets. The side-by-side preview mixes both
packs and samples the same mechanical events once per recorded frame.
It reads no microphone, system audio or unrelated application data.

## Host archives

Developer shortcuts require a debug build and an explicit launch option.
`./scripts/godot -- --debug-start=beam` opens a loopback exercise with no
save directory. Other choices are `loft`, `truss`, `pier`, `practice`, `grid`,
`habitat`, `garden` and `builder`. A release export ignores these switches.
The legacy `--debug-start=lunar` checkpoint instead uses an isolated
`user://lunar-start/` root. The host chooses the root before reading any
slot. Both seats can see the chapter flag. Only the host picks a folder.
Without a program file, this chapter reads `game/lunar-start.json`, the
checkpoint from `SurveyPilot` after First tracks and Waystation core.
The normal program validator runs on both bundled and local files. A
damaged local chapter stops hosting and leaves the original bytes intact.
The first saved change creates a normal program in the chapter folder.

`Objectives.STEPS` defines the six ordered milestones. Events retain time
and design revision. `Archive` validates JSON before restoring and writes
a temporary file before renaming. Host slots are `design.json`, `campaign.json`,
`oru.json` and `recovery.json`. A safe flight checkpoint includes the design,
vessel, fuel, stage, attitude, readings, panel, recovery equipment, maneuver
and event history. Only clear 1× coasts qualify. The lunar and splashdown
records are automatic. Restores start at 1× with the host piloting and no
locks, votes, observation stops or suits outside. Version 1 upgrades add
equipment and recompute burn duration for changed dry mass. Unsafe old plans
are cleared with an event asking for a new plan. Format 9 imports versions
1 and 2 as free flight with default program, work and payload state. It
updates the collar clearance of version 3 landers. A rescue with two
passengers already aboard keeps its earlier 160 kg allowance through
recovery, including after saving again. Version 4 expeditions retain the
original building coordinates, with both crew seats accounted for and
no hand samples or field instruments added by migration. Format 5
keeps its existing surface work and single-pallet state. Flight format
6 retains its itineraries, transfers and return cases. The loader checks
the original design graph and equipment list before remapping a legacy
lander from its tank mount to the nose. Existing saves start with the
fairing already released, preserving mass, fuel, trajectory and burn
times. Version 7 saves keep the separate lander stage and departure
trajectory. Version 8 adds station inventories and the optional cold
transfer. Version 9 adds measured regolith, local pads and collector
state. Earlier expeditions keep installed supports and begin with no
loose material.

New saves retain the assignment, repair progress, expedition, lander
epoch and rendezvous when present. `ardin.json` and `program.json`
are separate host files. Program format 8 imports version 1 records
with a fresh outpost and version 2 with the prior site, buildings,
harvests and stores. Version 3 keeps the custom layout and science.
These versions start with empty freight inventories. Version 4 keeps
its existing habitat, pallets and sample ledger. It starts without the
truss, pier, cold storage or ferry credits. Version 5 keeps the complete
freight ledger. Versions 1–5 start with no regolith credit. Version 6
retains regolith and installed pads. Earlier flights have no inferred
challenge scores. Format 7 added research to records and outpost state.
`legacy_research.gd` checks earlier prices and standard equipment before
converting to a prerequisite-complete purchase list. It keeps existing
gear and adds migration credit on the first flight record if needed
to preserve the old spendable balance. Format 8 keeps that credit
and repeat counts when a record changes. Only the first write makes a
backup of a converted program. An unsuccessful backup blocks the write.
A malformed purchase list leaves the original program untouched and keeps
earned milestones readable in memory. `workshop.json` format 1 holds the last attempt and
three designs separately from the program, flight and named design.
An unreadable shelf is left intact and falls back to in-memory work.
Rewinding a flight preserves coverage, qualifications
and committed deliveries. Invalid charts or ledgers are left on disk and
the affected progress stays in memory with a warning.


`building-lab.json` holds one separate lab. `BuildRecord` captures the
site, plan, installed modules, completed anchors, fitting counts,
partial feed, dropped cases, completed joints, cores and sensors.
Format 2 also preserves the hopper, loose stock, fired charges, laid
rows and the identities of local pads. An interrupted tip resumes with
the load in the hopper. A moving cut checkpoints at 5 kg intervals.
Older format 1 seams imply all three fittings on the corresponding side.
A restart returns the crew to Trail and carried cases to the pallet.
Partial instrument tests resume at the sealed frame. Changes are written only
when the captured record differs. An unreadable file stays untouched.
