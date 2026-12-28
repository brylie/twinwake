# Twinwake 0.3.0

A 3D space program for one or two people. Design a rocket, map Ardin,
service a satellite, dock at Harbor and fly to Oru and home. Start with
a short hop or open the hangar with every part available.

## Connect

For a desktop build, extract the entire ZIP on each computer. Keep the
Windows PCK beside the executable.

To play from source, clone this repository or extract the source ZIP.
Open `project.godot` with standard Godot 4.8 stable and press F5.
From a terminal, `./scripts/godot` finds `godot4`,
`godot` or the macOS app. Set `GODOT` to override its executable path.

1. Choose **Host a program** or **Free flight**. You can fly alone.
2. On the second computer choose **Join** with the host's LAN address.
   Use the Wi-Fi or Ethernet IPv4 address if the hangar suggests a VPN.
   Both computers need the same build. This version uses protocol 3.
3. Keep the host running. Rejoin it after a disconnect for a fresh
   snapshot at 1×. The host keeps the design, program, chart and saves.

Use a trusted private network. Twinwake listens on TCP 42821 without
authentication or encryption. It has no accounts, relay or public lobby.
For two local windows, run one command in each terminal. These start in
the hangar. Press **P** for missions. Use `--host` for LAN hosting.

```sh
./scripts/godot -- --host-local
./scripts/godot -- --join=127.0.0.1
```

Press **U** in the vehicle assembly building to check crew fit. Switch
between the two-seat capsule, four-seat rescue cabin and Lark lander.
**T** looks down through the roof. The cutaways use the flight suits,
with the backpacks stowed, and show dimensions in metres.

## First splash

1. Select **01 First splash → Prepare flight**. Either builder can fit
   **Parachutes** under **Equipment**. The pilot chooses **Go to launch pad**.
2. Open **P** for the checklist. Pick a step for the reason behind it.
   Try the prediction question before flying. The mission clock waits
   for the pilot to ignite the engine. Let the clamps release and the
   engine cut off. The pod keeps rising until vertical speed crosses zero.
3. On descent the pilot separates the capsule. The engineer opens the
   drogue first and the main chutes once the airspeed and height allow.
   Follow the prompts at the lower left. Solo, perform both jobs.
4. Splash down at 12 m/s or less and open **Debrief → Missions**. The
   host unlocks the next flight after a safe return with all steps complete.

The [flight guide](mission-series.md) covers the 14 missions, their
prerequisites, the crew jobs and the physics to try along the way.
**Esc → Pass the pilot seat** exchanges flight jobs. During a repair the
two workstations stay assigned to the astronauts who started it.

## Work together outside

To try this immediately, host **Free flight** and use the starter. Leave
ascent assist on. Ignite at the pad, follow the climb and coast prompts,
then **Drop core** after orbital cutoff. For a solar hinge repair, add
**Solar wings** in **Modules** before launch and extend them in **O**
after staging. Otherwise the starter has a loose sensor latch.

- At 1× in a stable orbit, press **V** on each computer. Each astronaut
  has a thruster pack, a separate line to the hull and a local camera.
  Try a burst of thrust, coast and brake. **F** flies only your suit
  to its station. You can take back control with the jets.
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
docking collar, rescue seats and lander. Select the bay to choose a load.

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

## Controls

| In flight | Keys and gestures |
| --- | --- |
| Camera | Drag through full rotations. Right-drag or `[` / `]` to roll. Scroll or pinch to zoom. C resets. |
| Overlays | P checklist, O operations, I instruments, N science, L log, Esc menu. Flight continues in menus. |
| Maps | M trajectory, T star system, G shared radar and site pins. F follows your ground track in G. |
| Observation | J tracks Aster. B looks down from the pod above 180 m. In N choose sunrise, reefs, aurora, storm or lightning and agree on a fast coast. |
| Flight | W/S throttle, Z full, X cut, Space stage. A/D pitch, Q/E heading. I offers prograde and retrograde. |
| Time | 1 restores 1× immediately. 2, 3 and 4 vote for 10×, 50× and 200×. Every connected seat must agree. |
| Spacewalk | V exit or board. W/S up/down, A/D left/right, Q away from the camera, E toward it. Release to drift. Space or X brakes. |
| Suit attitude | Arrows pitch and yaw. Comma and period roll. Release to stabilize at the new angle. |
| Repairs | F approaches or interacts. Hover and click the workpiece. Drag the tool or use Shift + WASD. Shift + D turns the crank. R toggles the operator's work camera. |
| Harbor | R port camera. The pilot adjusts closing speed with W/S and holds with Space. The engineer taps arrows to translate and X to brake both axes. |
| Local settings | F2 clear view, F6 lightning, F7 reentry vibration, F8 sound, F11 fullscreen. |

## Host saves

In the hangar **Load design**, **Resume**, **Oru record** and **Recovery**
open separate slots. **Esc → Save flight** saves a clear coast with
everyone aboard at 1× and no pending vote. The program and radar chart
persist separately across flights. Each new save replaces its own slot.

Godot stores these under `user://`. On macOS look in
`~/Library/Application Support/Godot/app_userdata/Twinwake/`.
Format 3 imports earlier designs and flight saves. Back up the folder
before switching versions if you also intend to use an older build.

## Verify and distribute

- `./scripts/test` runs model, archive, curriculum, teamwork and networking
  checks. `./scripts/smoke` alone runs two independent processes through
  construction, pilot transfer, coasting, reconnect, EVA, Oru and splashdown.
- `./scripts/test-visuals` runs the desktop tests on a GPU with disposable
  saves. It prints the screenshots folder. To run two suites in the background,
  use `./scripts/test-visuals --minimize school operations`. Run
  `./scripts/test-visuals --minimize keyboard` to play both EVA repairs
  using the keyboard controls.
- `./scripts/film repair` records the crank close-up. Use `duet` for two
  live seats side by side or `preview` for the flight to Oru and home.
  Scripted inputs drive the game in all three. Each run creates a fresh
  folder under `build/` with an MP4, stills, game sound and logs. Allow
  3 GB for temporary frames and use FFmpeg with AAC and either VideoToolbox
  or libx264. Set `FFMPEG` to its executable path if needed.
- `./scripts/export all` creates macOS, Linux, Windows and source archives
  under `build/`. Choose `macos`, `linux`, `windows` or `source` for one.
  On macOS use Bash, curl, shasum, unzip and zip. The first binary export
  downloads and verifies Godot 4.8 templates. Set `TWINWAKE_TEMPLATES`
  to an existing absolute TPZ path to reuse it.
- `./scripts/test-macos` verifies the extracted archive and runs it as
  a loopback host for a second client. Port 42821 must be free.
- **Desktop builds** runs the headless game checks and a two-client flight
  on Linux for pull requests. To share a build with your crew, use
  **Actions → Desktop builds → Run workflow**, choose the branch and
  download its desktop artifact when the build finishes. A matching
  version tag such as `v0.3.0` publishes the ZIPs on GitHub Releases in
  a repository with release permissions. There is no in-game updater.

The Mac build is signed ad hoc and lacks notarization. On the Apple
silicon test Mac, `codesign --verify --deep --strict` passed and Gatekeeper
rejected the app during `spctl --assess`. If macOS blocks a downloaded
copy, extract the source ZIP and open `project.godot` in Godot 4.8.

See the [specification](specification.md), [architecture](architecture.md)
and [roadmap](roadmap.md) in the source tree. Original work is Apache-2.0.
See LICENSE and THIRD_PARTY.md.
