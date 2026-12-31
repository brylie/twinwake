# Twinwake 0.11.3

A 3D space program for one or two people. Design a rocket, map Ardin,
service a satellite, dock at Harbor and fly to Oru. Choose a research
site together, build a lunar outpost and plan the next supply flight.
Fly missions from the first short hop or start in Free flight to
experiment with every part. Both modes launch from the ground.

**New in 0.11.3** · Start with a command pod, build your rocket and
adapt it for the next mission. Choose [where to land on Oru](#choose-a-landing-on-oru)
and [build a rover](#build-trail) to explore it.
Each program has its own terrain and discoveries. Drive or walk beyond the base radio circle.
Follow the arrow to Lark and use the shaded map to find your partner.
On a spacewalk, drag to aim your suit, fly forward with **W** and turn
toward the ship with **Y**. Both players need this build.

[Build your first rocket](#first-splash), test two
versions side by side and fly the one you like. A failed launch leaves
a climb trace you can use on the next attempt. Pick a flight on the
**mission map** and spend its rewards in a separate
[technology tree](#choose-your-technology). You can also [build on Oru](#build-a-base-together)
with locally fired blocks or [lift a crossbeam](#lift-a-crossbeam)
in lunar orbit.

## Connect

For a desktop build, extract the entire ZIP on each computer. Keep the
Windows PCK beside the executable.

To play from source, clone this repository or extract the source ZIP.
Open `project.godot` with standard Godot 4.8 stable and press F5.
From a terminal, `./scripts/godot` finds `godot4`,
`godot` or the macOS app. Set `GODOT` to override its executable path.

1. Choose **Host a program** or **Free flight**.
   You can fly alone.
2. On the second computer choose **Join** with the host's LAN address.
   Use the Wi-Fi or Ethernet IPv4 address if the hangar suggests a VPN.
   Both computers need the same build. This version uses protocol 12.
3. Keep the host running. Rejoin it after a disconnect for a fresh
   snapshot at 1×. The host keeps the design, program, chart and saves.

Use a trusted private network. Twinwake listens on TCP 42821 without
authentication or encryption. It has no accounts, relay or public lobby.
For two local windows, run one command in each terminal. These start in
the hangar. Press **K** for the campus or **P** for missions. Use
`--host` for LAN hosting.

```sh
./scripts/godot -- --host-local
./scripts/godot -- --join=127.0.0.1
```

## Start at Ardin Space Centre

**Host a program** opens the campus. Click a building's sign to enter.
Each player can look around independently. The host chooses the flight.
You can go straight to Vehicle Assembly with **V**. A new program
begins with one command pod and only the hardware you’ve unlocked.
**Free flight** opens a sandbox with all parts and a sample rocket.
Sandbox flights earn no mission awards. To experiment during a build,
choose **P → Free flight**, then **P → Program hangar** to pick up
where you left off. This keeps both designs for the current session.
Save unfinished work before you quit.

Practice opens after the crew brings the corresponding mission home.
The host can revisit an unlocked activity from campus in either mode.
**First tracks** opens driving, **Orbital harbour** opens assembly and
**Power truss** adds the beam lift. Each completed surface delivery opens
its own exercise. **Under glass** also opens the full building lab.

| Destination | What to try |
| --- | --- |
| Mission Control · P | Follow the mission map, check prerequisites and prepare the rocket. |
| Technology · T | Choose hardware to research with the crew’s shared points. |
| Vehicle assembly · V | Edit the rocket. Press **R** to test, **T** for technology or **Y** for saved designs. |
| Rover Lab · R | Practise surveying and hauling with either one or two players. |
| EVA lab · E | Practise orbital construction from either seat, already docked at Oru. |
| Build on Oru · B | Plan and build a working base in a separate lab save. |
| Tracking | Follow Waystation's saved orbit or inspect the surface site. Drag and scroll to look around. |
| Life support | Compare crops, check days of supplies left and prepare a delivery. |
| Lunar freight · J | Plan one or two loads, choose the rocket, check the orbital rack and review the return. |

In the hangar press **U** for **Crew Fit**, then **T** to look down. Compare the two-seat capsule, the four-seat rescue cabin,
Lark, Trail and the expanded habitat. Each uses the same metre and the
same 1.94 m suited astronaut. Try adding the habitat to the rover.
Watch the deck drop as the load compresses the suspension.

## Build Trail

Bring the crew home from **Oru and back**. Open **First tracks** and
research **Trail rover** for 2 RP. Fit the Lark lunar stage above your
capsule and select it. Choose **Load Trail frame → Build Trail**.
In Free flight, use the arrows on Lark to choose the rover. The sandbox
starts with a complete example that you can strip to the 90 kg frame.

Click a part or press **1–5** to cycle a row. **Delete** removes the
last selected part. Drag to turn the model, scroll to zoom and press **C**
to reset the view. Each player can inspect Trail. **R** releases or
reserves Lark so you can take turns editing. Switch pallets on the same
stage to compare payload mass without losing your edits. Save the rocket
with Trail loaded to keep the rover after quitting.

| Choose | What changes on Oru |
| --- | --- |
| Drive | Hauler pulls harder with cargo. Scout is light and fast on the flat. Traverse balances both. |
| Wheels | Cleats improve grip when cornering or climbing. Wire mesh rolls more easily. |
| Battery | The 4.2 MJ pack stores more energy than the 2.4 MJ pack and adds 16 kg to every burn on the way out. |
| Survey mast | Telephoto reads from 12 m. Stereo saves 6 kg and works within 8 m. |
| Collector | The rotary sieve gathers 26% more per metre and draws 48% more collector power than the twin drums. |

Fit all five parts, then press **B** to brake from 5 m/s in Oru gravity.
Add a 285 kg habitat with **G**, test again and compare the distances.
Only your local test stand carries the extra weight. Each player can test
independently. **Esc** returns to the rocket. The build weighs 219–276 kg
before the crew boards. Watch the carrier’s Δv change as you fit parts.

After you claim the site and recover, the next shipment uses the rover
you left there. To replace it, fly **First tracks** back to that beacon
with another build. Surveying elsewhere leaves the original rover in place.

## Choose a landing on Oru

With Lark attached in a stable Oru orbit, open **Landing** with **G**.
The blue line shows the ground track. Click anywhere on the chart, including
the poles, to preview a gold approach path. The arrows move the pin by 1°.
Hold **Alt/Option** for 0.05° or **Shift** for 0.001°. In a two-player
program the engineer commits the pin with **Set course** or **Enter**.
**Fly direct** removes it. The pilot separates Lark with **Space**.

For the first trip, try a pin on the blue line. A distant pin costs fuel
twice. Lark has to turn into the landing plane and turn back after liftoff.
The estimated return margin includes both turns, the payload and a
steep approach. If it goes negative, try a lower orbit or a point closer
to the blue track. The estimate assumes no refuelling on the ground.
Extend the legs and agree on time warp for any long coasts. Watch the final
radar reading. Steeper slopes need a slower, longer powered approach.
After touchdown, open **Operations** with **O**. Compare the measured slope
and remaining fuel with the return estimate you saw in orbit. Before unloading,
the estimate assumes you finish the delivery and take the planned cases back.

A safe touchdown names the area. Visit **Campus → Tracking → Surface**
to page through the landing log. Fly **First tracks** to measure the local
resources. Only measured outcrops have names and readings. The crew keeps
these observations even after an unsuccessful return. To compare locations
across flights, stop after a scan and choose **M → Return without beacon**.
Confirm and press **M** for the route back to Lark. Park Trail and fly
home. This leaves First tracks open. If you survey a new deposit at an
existing base, Tracking keeps those readings on a separate survey page.

To settle, survey two sites on one trip, mark a site and recover on Ardin.
The beacon fixes the outpost location. Later deliveries use **Sync with
Waystation** to return there. Replay a survey or fly a sample mission to
explore elsewhere. Existing bases keep their terrain and equipment.

## Drive on Oru

1. Fly **First tracks** or return to **Rover Lab**. The pilot drives with **W/S**,
   steers with **A/D** and brakes with **Space**. Start with the nearest signal
   on the field map. **T** switches between chase and overhead. **H** shows
   mouse controls. **C** resets the camera.
2. The engineer picks a route with **1–3**, turns the scanner with
   **Q/E** and holds **Shift** for fine aim. Park within 8 m with stereo
   optics or 12 m with telephoto. Centre the
   dot, press **F** and hold still for the scan. Use **M** to compare
   readings. For each scan the report estimates the water and energy
   balance for four days of growing greens. Gold deficits mean more
   supplies from Ardin. Solo, operate both seats.
3. Measure a second site. Stop within 8 m of a surveyed site,
   mark it with **F**, drive back to
   Lark and park with **F**. For a stuck vehicle, stop and choose
   **Esc → Tow to Lark**.
4. In the lab, use **Esc** to revisit a completed cargo delivery.
   Choose **Power**, **Habitat** or **Crops** to try a loaded trip.
   Open **M** for terrain and braking distance. Park inside the delivery
   circle, aim the mast and press **F** to unload. Build the module
   on foot, then run its instrument checks. Use **Esc → Campus** to leave.

Practice preserves the original rocket, fuel, records and supplies. To
keep a site in the program, fly **First tracks** and recover on Ardin.
For a short jump, try an unloaded Trail. Accelerate straight ahead from
Lark over the first crater lip. The tyres can only steer and brake while
they touch the soil. Come at the rim slowly to keep more steering control.

### Explore beyond the base

Try a trip north in **Rover Lab**. Hold **W** past the survey area and keep
going over the ridges. The **braking distance** display estimates how far
Trail will roll if you brake now. Shallow sample outcrops lift the tyres.
Trail can brush past the side of a boulder and slows on a direct approach
to solid obstacles. Back away before steering around one.

The teal circle marks Lark's nominal 97 m radio range. Cross it freely,
including with one player back at camp. The arrow at the top points toward
Lark relative to your view. Your controls and multiplayer link keep working.
Both maps zoom out to keep the rover and crew in view. You can stop, get out,
explore on foot and reboard kilometres away. The three research sites and
the construction area stay in their original locations.

## Leave the rover

Stop Trail and press **V**. Walk with **WASD** relative to the camera.
**Shift** lengthens the bound and **Space** jumps from a planted foot.
Once you push off, momentum carries you through the arc. Steer or brake
on the next footfall. Hold **Ctrl** for short steps near tools. Rotate with **Q/E**
or drag with either mouse button. The horizon stays level on foot and
while driving. Scroll to zoom. **T** looks down, **C** recentres
and **M** shows both crew and the rover. Pick a destination on the map
for a personal direction arrow. **0** follows Trail, **1–4** select an
outcrop or its instrument, **5** leads to the current project and **6**
follows the other suit. Tap the same key again to clear the arrow.

Each player can step out. If one stays aboard, that seat takes both
the wheel and the scanner. Drive past a colleague sampling the ground,
or park and work at two different places. Return within 3 m of stopped
Trail and press **V** to climb back in. Everyone must board to park or tow.

Try this in **Rover Lab**. Walk to the marked basalt near the landing
pad. Stand still and hold **F** to drill a core. Move to the new marker
and hold **F** again to install a seismometer. Have the other player
drive past and brake. Compare the trace with a slower run or a more
distant pass. The scale is relative. Hand samples at the three candidate
sites also count towards the survey.

## Build a base together

After **Under glass**, choose **Build on Oru** or press **B** on campus.
You start at the site with the kits supplied. Either player can plan
the base. One player can also complete every step alone.

1. Press **B** for the site plan. Choose a kit with **1–3**. Drag its
   footprint or move it half a metre at a time with the arrows. Turn
   it in 15° steps with **Q/E**. Leave room for the steps, rover,
   cargo and tools. **Enter** applies one change to the shared plan.
   In the lab this also selects which kit to build next.
2. Collect soil and survey in either order. One suit can step out with
   **V**, stand at A or B and hold **F** to level the site while the
   other drives. The survey locks the footprint. With both aboard,
   the pilot drives and the engineer controls the drums and hopper.
   A lone rider has both controls.
3. In Trail, lower the drums with **R**. From the lab start, reverse
   south with **S** beyond the inner circle. Watch the hopper and white
   target mark. Only rolling contact with loose soil earns material.
   **R** raises the drums early. A full hopper stops automatically.
   The return cue adapts to your heading. Drive back with **W** from
   the lab's starting route. Follow the **Space** cue to brake inside
   the teal unloading circle with inward arrows. Press **F** to unload
   and wait until the hopper returns upright.
4. With the survey complete, press **V** to step out if needed. Press
   **5** to find the solar press at Cargo. Hold **F** to heat a die.
   Release in the teal band around 1050 °C. Above the band, keep **F**
   down and hold **Shift** to cool. A miss costs time. Each successful
   charge takes 60 kg and produces six 8 kg blocks after screening.
5. Hold **F** again to lift the stack. Follow **5** to its matching
   socket and hold **F** to feed blocks onto the rails. You can stop,
   set the carrier down with **G** and let a partner finish that side.
   Open **B** for the material ledger. Both sides work independently.
   In solo play return to Cargo for the second batch.
6. At each anchor hold **F** and release **inside the teal band**.
   If a bolt is loose or overtight, try it again. The second anchor
   releases the hinges. Watch the ribs rise from the foundation.
7. Visit the **Cargo** pallet. Stand still and hold **F** to lift a case.
   Take different cases to work in parallel. **5** guides you to your
   next socket. **G** sets the case down for a partner to pick up.
   Open **B** for the shared parts list. Squares show cases and circles
   show work points. **I** switches between the list and the site plan.
8. Hold **F** to install one set of parts, release, then walk to the
   next marker. Work from front to back on your half. Each case holds
   three sets of fittings. The top left shows both counts. If you stop
   halfway through a fitting, the feed screw holds it for either player.
9. Finish both sides with the tool for this building. Hold the welder
   steady on the habitat. For the other tools, release in the marked
   band. The two sides can have different targets. Read the jaw width
   in millimetres, seal pressure in kPa or sight error in degrees.
   If you overshoot a pressure or sight reading, keep **F** held and add
   **Shift** to back up at half speed. A weld can resume partway along.
10. Stop Trail within 13 m of the beacon. Stand by the frame or board
   Trail, then press **F** to test. Pilot uses **A/D** and engineer uses
   **Q/E**. Hold **Shift** for fine adjustment. Release both controls
   in their target bands and wait for the test to finish.
11. Add the other two buildings. Try placing the greenhouse where you
   can see it from the habitat steps. Leave with **Esc → Campus**.
   **Resume build** restores the plan, completed work and instruments.
   **Start over** asks for confirmation before replacing the lab.

Each new foundation turns 120 kg of soil into 96 kg of blocks. The sieve
removes 24 kg of coarse rock. A full 180 kg hopper leaves 60 kg in the
bin for the next project. Two full loads can supply all three pads.
The drums stop when you have enough soil for all remaining foundations.
Mineral-rich ground fills the hopper faster. Watch the ore index and
collection rate while driving. A site with less sun recharges Trail
and heats the dies more slowly. The press uses its own
reflectors, so the first power plant can be built from a cold start.

| Project | Fit and finish | Test together |
| --- | --- | --- |
| Habitat | Fit the hatch rails, windows and insulation, then weld the seams. | Set cabin pressure and airflow. |
| Power and ice | Wire the array drive and drill, then crimp the terminals. | Aim the array and set drill depth. |
| Greenhouse | Clip in the glazing, then check each seal under pressure. | Supply water and light to the nursery beds. |
| Field laboratory · campaign | Fit the oven and detector kits, then align the optics. | Take a core at the beacon outcrop, or use one recovered earlier. Set the oven temperature and reference wavelength. |

The lab is separate from the flight program. In the program, choose
your site in **First tracks** and deploy **Waystation core**. Plan from Life support
or Tracking, then take one or two kits per flight. Bring the crew home
safely to keep the new work and spare soil. The pallet supplies the
press, frame, electronics and fittings. The field laboratory mounts
on an existing habitat and shares its foundation.

## Assemble Waystation

After **Orbital harbour**, choose **EVA lab** on campus to practise.
Join a crewmate as usual or fly alone. The engineer selects **Lift
module**. When the boom stops, both players can press **V**. Press
**P** for the guide. **Esc** starts another exercise or takes you back.

- **Rigger** — Reach the rack with **F**. Grip the part with **G**. Press
  **F** to stop short of the receiver. Roll to fit the key, tap **J** once
  to coast in and press **F** within 15 cm to latch it. If you drop a
  spinning part, either player can reel it back with **T**.
- **Mechanic** — Fly to the upper bolt with **F** while the rigger is
  moving. Hold **F** or the driver button and release inside the green
  torque band. Wait for the latch before tightening the lower bolt.
- The rigger tests the connection with **F**. During this service job
  you can switch roles with **B** when your hands are free.
- **Habitat and pier** — The host works on the left and the guest on
  the right. **F** flies to the next feed screw. Hold **F** while it
  draws the part into place. Keep holding until the driver picks up
  the load, then release on green. A pawl holds partial travel.
  Close both halves of each habitat ring before starting the next one.
  The pier has a separate cold berth and radiator on each side.
  Solo, your suit guides you between the two banks.
- **Power truss** — [Bring the crossbeam up together](#lift-a-crossbeam).
  Once all work is complete, both board with **V**. The engineer can
  now deploy the module from inside.

**In the campaign**, open **P → Waystation**. Place the core, add the
habitat, wire the solar truss and fit the refrigerated pier. You can
take each module separately or combine two loads on Lark XL. Return
safely to keep your work. The [station guide](mission-series.md#build-waystation)
explains how to send supplies down to a surveyed site and return
samples on a later flight without a lander. While docked at the finished
pier, press **R** to inspect the cold lockers. An amber bar moves as the
case travels through the tunnel. A steady mint bar marks a stored case.

### Lift a crossbeam

After **Power truss**, choose **EVA lab → Esc → Beam lift**. Both
players press **V** to go outside, **F** to approach and **G** to take
their grips. The rack opens when both ends are held. Press **P** for
the lab guide (**H** in flight) and **R** for a view of both ends.

1. Both tap **Z** to level the beam. Call the burn together. Equal
   thrust translates it. Unequal thrust turns it. The controls refer
   to the station while you hold on, even if your cameras differ.
2. Use **Space** to lift, **X** on both packs to brake, then **W** to
   close the last metre. **Shift** lowers, **A/D** move sideways and
   **S** backs out. Releasing thrust leaves you coasting. Hold **Option**
   (**Alt**) for small corrections. Watch your own offsets in centimetres.
3. Press **F** when your end is level, within 18 cm and moving below
   0.22 m/s. The first catch becomes a pivot. The other player can
   swing their end in and press **F** too. The clamps pull both ends
   home and release your gloves.
4. Press **F** to reach your bolt. Hold **F** and let go on green.
   The left bolt takes 28 N·m and the right takes 36 N·m.

**G** lets go. Before either catch seats, both can release and either
can press **T** to reel the beam back. Solo, a powered sling mirrors
the other end. Engage both catches with **F** and visit both bolts.

## Plan a lunar shipment

**Play across several launches.** Recover **First tracks** and
**Waystation core**. Choose **Heavy lift → Plan a shipment** to take the
power plant and habitat together. Pick **Waystation → Orbital harbour**
to start with the station. For a single delivery, select **Oru outpost →
Power and ice**. Choose **Host a program** to continue between sessions.

**Rehearse just one trip.** Press **J** on campus or in assembly.
Open **Stores and projects → Rehearse in Free flight**. The temporary
site lets you fly the route without spending supplies or earning awards.

1. Select the array on Lark's rack A and the habitat on rack B. Open
   **Flight review**. Compare the same 487 kg load on Standard and Heavy.
   Switch between them and
   watch launch mass, thrust to weight and available Δv change.
2. Choose **Open in Free flight**, or **Prepare in assembly** if you
   are already in the sandbox. Adjust the rocket, save the design
   if you like, and go to the pad. You still ignite the engines, fly the
   stages and arm the transfer and capture burns.
3. At Oru, power the radio, sync the site and separate Lark. Land,
   collect a rock and board Trail. Install the power plant, return to
   Lark and press **F** to load the habitat. Make a second rover trip.
   Bring the crew home in the orbiter.
4. For a different rehearsal, choose an **Orbital habitat** in A and
   **Propellant** in B. Set both routes to **Ardin → orbit**. Dock at
   Waystation, install the habitat on EVA, store the fuel and return directly from orbit.

**In the program**, choose **P → Lunar freight**. The orbital
branch opens after **Waystation core**. Your program keeps multiple projects in progress
while the crew flies one ship at a time. Store cargo at Waystation,
bring provisions and fuel to the surface or collect research cases.
**Plan resupply** suggests a pallet based on current research needs.
Choose **Use our rocket** or **Start with one pod**. You can plan
cargo before building. Fit a nose cone, then add **Lark stage** in
**Modules** to load the order. A valid order stays on the freight desk
when you remove Lark, clear the rocket or start with a new pod.
The standard and heavy carriers in **Flight review** give you designs
to compare. To reuse your rocket
after a restart, **Load design**, press **J**, choose an unlocked
project under **Stores and projects**, then select **Use our rocket**.

See [the freight flight guide](mission-series.md#lunar-freight)
for orbital transfers, fuel, sample returns and example routes.

## First splash

1. Choose **Host a program → Vehicle Assembly**. Start with the command
   pod. Click **Nose cone** and the **+** above the pod. Add a **Fuel
   tank** below the pod. Teal marks the suggested socket. You can use
   any socket and see the result. Press **Esc** to release the part.
   Choose **Swift** for a gentler climb or **Kestrel** for more thrust
   and faster fuel use. Add **Parachutes** under **Equipment** or from
   the checklist. Later missions show their required equipment once
   the core parts are in place. Select a row to fit that part and
   **Release** it to see what the crew still needs.
2. Select the tank to change its size and fuel load. Select the nose to
   try a lighter dome or a lower-drag point. Press **R** and click the
   graph to choose when to cut thrust. The gold path is powered flight.
   The green path shows how much higher momentum will carry you.
3. Aim above **1.5 km**. Pick **Set cutoff cue for both seats** if you
   want a reminder. Press **Esc**, then **Go to launch pad**. Open **P**
   for the checklist. The pilot ignites the engine. Timing starts when
   the clamps release, 2.8 seconds later.
4. Watch **Peak if cut now**. Press **M** to see how height changes over
   time. Teal shows the flight so far. Gold shows what happens if you
   cut thrust now, or keep coasting after cutoff. Solid motors keep
   burning until empty. Hover for a reading. Press **M** to return to
   the ship. The engineer can call cutoff. The pilot
   presses **X** to stop thrust. Try to peak near **2 km**. If the
   prediction is low and there's fuel left, press **Z** for another burst.
5. On descent, release the pod while still above **1,200 m**. The
   engineer opens the drogue, waits for inflation and opens the mains
   below **1,300 m** and **155 m/s**. Fly both jobs solo. Splash down at
   **12 m/s or less** and check the debrief.
6. Choose **Refit & retry** to keep the design. Compare your recorded
   climb with the new prediction in **R**. Choose **Missions** to move on.
   Open **Edge of space → Review Heat shield**. Spend 1 RP on the shield
   in Technology, then return to the briefing. Select **Use our rocket**
   to adapt your design, or start with one pod. Fit the shield before
   launch. Your last successful program design survives a restart.

The first three missions start in hand flight. Research **Guidance**
for 1 RP to enable **Ascent assist** in the hangar. You can fly by hand
all the way to orbit. **Esc → Pass the pilot
seat** swaps flight jobs. During a repair the astronauts keep their
workstations.

### Try a different design

| In the hangar | What to try |
| --- | --- |
| **Clear rocket** | The host clicks **Clear rocket**, then **Clear all**. Either player can place the first part. Saved designs and progress stay intact. **New pod** starts again with a command pod. |
| **F · Fit** | Fit a taller rocket in the window. Scroll to zoom, drag to orbit or right-drag to move the view up and down. Changing tank length preserves the zoom. |
| **Side boosters ×2** | Click either booster on the rocket or the pair label. Choose **Remove pair** or press **Delete**. The center stack stays in place. |
| **Y · My designs** | Save three shared variations. **Compare** tests a saved stack under your current settings. **Trace** overlays the last actual climb. The host can **Refit** from any of the four cards. |
| **R · Test range** | Use ← / → to change cutoff in half-second steps. Check fuel, full-power burn time and thrust divided by weight for each stage. The first stage needs more thrust than the rocket weighs. |
| **T · Technology** | Select a part to inspect its mass, performance or prerequisites. Spend a point on a stage ring to add a stage before the first launch. |
| **Equipment → Pipit solids** | Research the stage ring and Pipit. Set burn time by changing the length. In hand flight let the pair burn out, drop it with **Space** and start the core with **Z**. |
| **Tank → Copy tank** | Fly Edge of space with two inline tanks and return safely for a research bonus. Compare that design with one longer tank. |
| **R → Lower stage** | Add a decoupler, tank and engine. Swap the two inline stages and compare the lift and ideal Δv. |

The [flight guide](mission-series.md#learn-to-leave-and-return) includes
example flights and explains the physics. A prediction can be wrong if
you turn, throttle or stage differently. The range uses no program fuel
and awards no mission credit.

## Choose your technology

Press **P** to choose a mission or **T** to research equipment from
campus or the hangar. Browsing either screen keeps the current rocket
and assignment. The mission map shows the flights needed to reach a
destination. The technology tree shows which parts lead to other parts.

Each program starts with **1 research point (RP)**. Try Ibis for an
efficient engine, a stage ring for a second stage, long tanks for extra
fuel, or a science kit to measure gravity and sunlight. Save the point if
you want to try the basic kit first. Both players can inspect parts.
The guest can **Suggest** one, and the host confirms each purchase.

- Earn **3 RP** per new milestone on a safe recovery. Each optional
  challenge pays **1 RP** once. Re-fly a completed mission and recover
  successfully for **1 RP** plus any new challenge bonuses.
- **Required equipment** lists what to fit, the research still needed
  and its combined cost. Follow **Review** to see those choices marked
  with gold dots. A warning before you confirm an optional purchase
  tells you if it would leave you short. You can spend the points anyway.
  If short, choose **Replay First splash** or revisit a completed flight.
- Try **Swift** with the starter tank at 25% and cut by hand near 2 km
  for both **First splash** bonuses. Save the starting point and you can
  finish with **6 RP**. The first shield costs 1 RP. **Stage ring**,
  **Long tanks** and **Guidance** cost 1 RP each and are optional.
  Try any part in **Free flight** before buying.

See the [technology guide](mission-series.md#research-and-equipment)
for all six branches, bonus flights and advanced equipment.

## Work together outside

To try this immediately, host **Free flight** and use the starter. Leave
ascent assist on. Ignite at the pad, follow the climb and coast prompts,
then **Drop core** after orbital cutoff. For a solar hinge repair, add
**Solar wings** in **Modules** before launch and extend them in **O**
after staging. Otherwise the starter has a loose sensor latch.

- At 1× in a stable orbit, press **V** on each computer. Each astronaut
  has a thruster pack, a separate line to the hull and a local camera.
  Tap **S** to back away. Release it and watch the ship recede. Move
  the mouse to aim over your shoulder. The ring turns amber while the
  suit jets turn you toward the sight. **W** fires toward the sight
  even during a turn. Your previous drift continues until you brake with **X**.
- **Y** faces the capsule without starting a flight back to it. Try
  **W** for a short approach, then brake. Hold the right button to look
  around without steering. Release to return to the sight. **Tab** frees
  the pointer for clicks and tools. **C** resumes mouse flight. **I** opens
  all twelve jet controls. **F** flies to work and frees the pointer.
- The pilot at first exit becomes the **operator** at the pod controls.
  Put the circuit on backup power. The **technician** inspects the bent
  wing. Both players see the alignment mark once the fault is identified.
- **Operator** · Drag the white dot into the teal band. Let go, wait for
  the motor to stop and choose **Take load**. Press **R** to watch the
  wing while steering. As your partner turns, follow the moving band.
- **Technician** · Click the hinge to fit the crank from your suit. When
  the operator has taken the load, drag the grip clockwise around the arc.
  Click again to stow it. The panel keeps only its original socket.
- The operator tests the circuit. Fitted sensors can now take readings.
  In [Repair Kite](mission-series.md) the
  operator moves a two-joint cargo arm while the technician routes an
  antenna cable with insulated pliers, seats it and aims the dish.
- Explore or board with **V** independently. A fist bump needs both
  invitations. The ship stays at 1× with its engines off until everyone
  boards. Solo, change stations as directed. The brake holds the load.

## Build and fly freely

Choose a part and a **+** socket. Build from the nose down through one pod,
tanks and an engine. Add a decoupler, tanks and another engine for a second
inline stage. The protective sleeve leaves with the core. Side boosters
detach together. **Modules** adds a radio, solar wings, cargo bay, arm,
docking collar, rescue seats and the Lark stage.

Click to reserve one part. Gold and teal identify the two builders. Both
can edit different parts. **Release** or Esc frees yours. Delete removes
it. Length edits keep the camera scale fixed. Drag to turn, Shift-drag
to pan, scroll to zoom, **F** to fit. Ideal Δv is the change in speed
available before drag and gravity losses. Extra fuel also adds mass.

For a quick lunar trip keep the free flight starter, launch east and
drop the core. **Plan transfer**, inspect the gold path and **Arm & align**.
Let the jets settle. Both seats select **200×**. Time slows before burns,
atmospheric entry and changes of gravity. After departure, coast again.
Approaching Oru, plan and arm capture. From lunar orbit plan and arm the
return. Release the capsule on the inbound leg. The shield wears away
during entry. Automatic chutes deploy when safe. The six milestones
in **L** include lunar orbit and recovery. Free flight leaves the
mission unlocks unchanged.

### Fly Lark to Oru

1. In **Free flight**, keep the starter. Open **Modules** and add
   **Docking collar**, **Solar wings**, **Radio antenna** and **Lark stage**.
   Lark connects above the nose. **Show fairing** previews the launch
   cover. **Expose Lark** lets you inspect the stage. Both views launch
   with the cover fitted.
2. Leave Lark empty for a sample run or select **Trail rover** to explore.
   Building kits, including the habitat, ride on Lark's freight racks.
   You can also fit a **Cargo bay** on the orbiter and load a **Kite relay**.
   Check **Fuel · Ship / Lark**. The second tank is reserved for the lunar trip.
3. Ignite on the pad and follow the ascent prompts. The cover splits
   automatically above Ardin's 6.5 km atmosphere. Lark stays attached.
   In orbit, drop any remaining lower stage. At 1× open **O**, extend the
   wings and connect the radio. If you brought Kite, open the bay, release
   it, check the signal and close the doors.
4. Fly the transfer and capture as above. In a nearly circular Oru orbit
   around 15 km, settle at 1×. Choose a landing with **G**. The pilot presses **Space** or chooses
   **Separate Lark**. The orbiter keeps circling. Small jets move Lark
   clear before its two engines brake. Choose **Extend legs** before
   touchdown. Use **O** to watch the remaining fuel and vertical speed.
5. **Take sample**. If you brought equipment, board Trail, finish the
   field work and park at Lark. **Lift off** in the same lander and
   **Plan reunion** from low orbit. Agree on fast coasts between burns.
6. Once the ships match speeds, choose **Fly approach** or **Auto dock**.
   To fly it yourself, press **R** for the port camera. The pilot chooses
   **Approach** and the engineer taps **↓** to bring Lark down to the
   port. Press **X** when the gold diamond reaches the green circle.
   From the 9 m hold, select **Creep in**. At 4 m, tap **S** twice to
   slow to 0.10 m/s. After contact the engineer selects **Lock clamps**.
   The pilot can switch to **O → Auto dock** during the approach.
7. Wait for the crew and samples to transfer. Check **M** to see the
   empty Lark drift away. Plan the return from the orbiter and recover
   the pod on Ardin.

Solo players operate both seats. See [Oru and back](mission-series.md#leave-ardin)
for the crew roles. Free flight uses its own site. Only assigned missions
change the outpost and its stores.

## Controls

| In flight | Keys and gestures |
| --- | --- |
| Ship camera | Drag with either button to orbit with the horizon level. Option/Alt-drag for unrestricted rotation over either pole. `[` / `]` rolls the camera. Scroll or pinch to zoom. C resets. |
| Overlays | P checklist, O operations, I instruments, N science, L log, Esc menu. Flight continues in menus. |
| Maps | M flight map. H switches between altitude profile and orbit during early climbs. T star system. G shared radar and site pins at Ardin, or landing chart in Oru orbit with Lark. F follows the ground track on Ardin. |
| Map camera | Drag, use two fingers or press arrows to pan. Right-drag or Shift-drag to rotate the orbital view. Pinch or scroll over a point to zoom, or use + and −. F follows the ship on the orbital map. C fits the view. Each player controls their own camera. |
| Observation | J tracks Aster. B looks down from the pod above 180 m. In N choose sunrise, reefs, aurora, storm or lightning and agree on a fast coast. |
| Flight | W/S throttle, Z full, X cut, Space stage. A/D pitch, Q/E heading. I offers prograde and retrograde. |
| Time | 1 restores 1× immediately. 2, 3 and 4 vote for 10×, 50× and 200×. Every connected seat must agree. |
| Spacewalk | V exits or boards. W/S forward/back, A/D left/right, Space up, Shift down. Release to drift. X brakes. Option or Alt gives fine control. |
| Suit attitude | Mouse or arrows steer. Hold right to look around. Q/E roll left/right (comma/period also work). Y faces the ship. Tab frees the pointer for controls, left-drag steering and right-drag orbit. C resumes mouse flight. |
| Repairs | F approaches or interacts. Hover and click the workpiece. Drag the tool or use Ctrl + WASD. Ctrl + D turns the crank. R toggles the operator's work camera. |
| Waystation EVA | H for help, F to approach, latch, test or hold the driver. G grab or release, T recall, J/K pulse, Alt or Option trim, Z roll assist, B change job, R joint camera. |
| Docking at Harbor, Waystation or the orbiter | R port camera. The pilot adjusts closing speed with W/S and holds with Space. The engineer taps arrows to translate and X to brake both axes. |
| Trail | W/S drive, A/D steer, Space brake. Engineer uses 1–3 for sites and Q/E for the mast. F interacts. M shows survey results or a delivery route. T toggles the overhead camera. |
| On foot | V step out or board. WASD lope, Ctrl short steps, Shift bound, Space jump, Q/E turn. B plan, F use tool, G set down case, M map. |
| Commissioning | A/D and Q/E adjust one system per seat. Shift moves slowly. Release both inside their target bands. |
| Local settings | F2 clear view, F6 lightning, F7 reentry vibration, F8 sound, F11 fullscreen. |

## Host saves

In the hangar **Load design**, **Resume**, **Oru record** and **Recovery**
open separate slots. **Load design** keeps the selected mission and checks
your unlocks. Open **P → Free flight** to try a design with locked parts
or to resume a sandbox flight. **Esc → Save flight** saves a clear coast with
everyone aboard at 1× and no pending vote. The program and radar chart
persist separately across flights. Each new save replaces its own slot.

Godot stores these under `user://`. On macOS look in
`~/Library/Application Support/Godot/app_userdata/Twinwake/`.
Designs use format 7, programs use format 8 and flights use format 9.
Earlier rockets retain full tanks, Heron engines and the standard ogive.
Program versions 1–5 keep their foundations and start with no loose
material. Versions 6 and 7 keep the existing regolith stock. The first
save in 0.11.3 keeps the older program as `program-before-0.11.3.json`
and carries forward equipment, progress and unspent points. To go back
to 0.11.2, close the game, set the newer `program.json` aside and copy
the backup to `program.json`. Later progress stays in the newer file.
The separate `workshop.json` (format 1)
stores the three shared variants and the latest attempt from the first
four missions. Returning to the hangar after a short flight records
its climb even if you stopped it early. A save during a coast preserves
the recorded climb. Flights saved before 0.11 have no recorded trace.
A program stores its lunar seed, landing fixes and survey results in
`program.json`. Free flight uses a separate `free-oru.json` on the host.
A previous orbital habitat keeps its stored cargo. The truss, pier and
courier open through play.
Opening an older lander design moves Lark to the nose and preserves
its load. Existing orbital checkpoints start with the fairing gone.
The separate `building-lab.json` uses format 2. It retains the hopper,
site stock, fired batches and partially laid rows. A transfer interrupted
by closing the lab returns to Trail. Reopening puts both seats aboard
and repeats an unfinished test.
Completed sections and cases set down on site persist. A case carried
when the lab closes returns to the pallet with its remaining fittings.
Older chapter files remain separate under `user://lunar-start/`.
Earlier records and coasting saves load without overwriting the originals.
Back up the folder first if you intend to return to an earlier build.
Each new outpost flight remembers the program revision at launch. Once
a plan edit, shipment or research shift changes the outpost, start a new delivery
instead of reusing an older checkpoint. The last recovery remains viewable.

## Verify and distribute

- `./scripts/test` runs model, archive, curriculum, teamwork and networking
  checks. `./scripts/smoke` alone runs two independent processes through
  construction, pilot transfer, coasting, reconnect, EVA, Oru and splashdown.
- `./scripts/test-visuals` runs the desktop tests on a GPU with disposable
  saves. It prints the screenshots folder. To run two suites in the background,
  use `./scripts/test-visuals --minimize school operations`. Run
  `./scripts/test-visuals --minimize keyboard` to play both EVA repairs
  using the keyboard controls. For the new facilities, run
  `./scripts/test-visuals --minimize fit campus_views field_views boots outpost_views`.
  Use `./scripts/test-visuals --minimize freight_views waystation_views terminal_views`
  for planning, docking, shipment, orbital storage and return checks.
- `./scripts/test-visuals --minimize school entry weather` checks the
  altitude chart, post-landing spray and terrain and cloud stability.
  The motion comparison requires 1280 × 800 captures and reports the
  actual size if the viewport differs.
- `./scripts/test-visuals --minimize rover_shop_views landing_views` builds
  and brakes a hauler, checks its crew fit, flies it to a chosen landing
  and inspects the survey log. The headless `rover_parts` suite drives
  all 48 builds and exercises a guest disconnect and handoff.
- `./scripts/test-visuals --minimize workshop_views` follows a failed
  flight, refit, recovery, research purchases and staging tests. The
  `partners` suite adds a two-seat research suggestion and science
  experiment. `./scripts/film workshop` records the design comparison,
  flights and technology choices in portrait format.
- `./scripts/test-visuals --minimize eva_views field_views` flies a pack
  over TCP, drives over a kilometre and checks both surface cameras.
- `./scripts/test-visuals --minimize yard_views beam_views` plays the EVA
  builds and the two-ended lift with two connected seats. `./scripts/film yard`
  records a portrait video of orbital construction, cargo storage and
  sample collection. `./scripts/film outpost` records a portrait tour of
  the rover jump, low-gravity footwork and all three building exercises.
  `./scripts/film regolith` follows a two-player collection run, firing,
  block placement and habitat commissioning in portrait format.
- `./scripts/test-visuals --minimize lark_views` checks the fairing,
  launch, relay deployment, separation, landing, port camera and clamps.
  `./scripts/film lark` records this flight with a crew-flown docking.
- `./scripts/film repair` records the crank close-up. Use `duet` for two
  live seats side by side, `preview` for the flight to Oru and home or
  `field` for a chaptered tour of the campus, crew measurements,
  rover routes and outpost campaign. Use `./scripts/film boots` for a
  closer look at geology and construction, or `./scripts/film groundcrew`
  to see both players' views side by side over a loopback connection.
  `./scripts/film freight` follows a three-flight campaign through orbital
  storage, laboratory assembly, a later pickup and a 64 kg return.
  Scripted inputs drive the game. Each run creates a fresh
  folder under `build/` with an MP4, stills, game sound and logs. Allow
  3 GB for temporary frames and use FFmpeg with AAC and either VideoToolbox
  or libx264. Set `FFMPEG` to its executable path if needed.
- `./scripts/export all` creates macOS, Linux, Windows and source archives
  under `build/`. Choose `macos`, `linux`, `windows` or `source` for one.
  On macOS use Bash, curl, shasum, unzip and zip. The first binary export
  downloads and verifies Godot 4.8 templates. Set `TWINWAKE_TEMPLATES`
  to an existing absolute TPZ path to reuse it.
- `./scripts/test-macos` verifies the extracted archive, tests it as a
  hangar host, loads the orbiter bay and both Lark racks from the guest
  and checks that the exported guest takes the wheel twice during an
  Oru build. Both tests use isolated loopback ports and temporary
  progress. Pass the path to a ZIP to check a signed distribution copy.
- **Desktop builds** runs the headless game checks and a two-client flight
  on Linux for pull requests. To share a build with your crew, use
  **Actions → Desktop builds → Run workflow**, choose the branch and
  download its desktop artifact when the build finishes. A matching
  version tag such as `v0.11.3` publishes the ZIPs on GitHub Releases in
  a repository with release permissions. There is no in-game updater.

The standard `scripts/export macos` archive uses an ad hoc signature.
Developer ID signing and Apple notarization are separate distribution
steps. If macOS blocks an ad hoc copy, extract the source ZIP and open
`project.godot` in Godot 4.8.

See the [specification](specification.md), [architecture](architecture.md)
and [roadmap](roadmap.md) in the source tree. Original work is Apache-2.0.
See LICENSE and THIRD_PARTY.md.
