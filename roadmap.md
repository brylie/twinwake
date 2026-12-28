# Twinwake roadmap

## Playable in 0.1.0

- Shared 3D hangar with procedural tanks, snapping, reservations and a starter.
- Host-authoritative flight, guided ascent, staging, transfer and Oru capture.
- Two-seat pilot handover, unanimous coasting votes and independent maps.
- Joint panel repair, host checkpoints, reconnect and desktop export workflow.

## Added in 0.2.0

- Fixed-scale workshop, resizable paired side boosters, protective interstage,
  heat shield, parachutes and two science instruments.
- A waiting launch pad, explicit ignition, guided ascent cues, finite RCS
  turns, a predicted return trajectory, atmospheric heating and splashdown.
- Independent thruster packs, drift and braking, joint latch repair and
  recorded measurements around Ardin and Oru.
- Window-filling flight, unrestricted camera rotation, compact controls
  and an Aster system view. Optional viewing stops for reefs, aurora,
  sunrise, sunlit storms and night lightning.
- Volumetric clouds, relief and biome shading, ocean depth, surface waves,
  craters on Oru and sky lighting driven by orbital position.
- Separate Oru and recovery records, version 1 save migration, protocol 2
  and a two-process mission test through all six milestones.

## Added in 0.3.0

- [Fourteen assigned flights](mission-series.md), a branch map, module
  unlocks, prediction questions, step explanations and recovery debriefs.
- Pilot and engineer controls for the same flight. Shared circularization
  and entry planning, including a live comparison of trial orbits.
- Independent six-axis EVA, slack safety lines and separate work sites.
  The operator can watch the load from a work camera while trimming it.
  The technician turns a portable crank at the hinge or handles the
  antenna cable with insulated pliers and points the dish. Both tools
  return to the suit. A mechanical brake holds the load in solo play.
- A persistent shared radar survey, pins, polar launches and plane changes.
- Powered radio, wings, a loaded bay and a folding arm inside the doors.
  Kite and Tern orbit after deployment. Transfer supplies, bring two
  stranded crew home or service Kite.
- Harbor rendezvous, port optics, independent closing and translation
  controls, two-axis braking prediction, soft capture and six clamps.
- Lark landing, sample drill, ascent and rendezvous with the waiting
  orbiter before a crewed return and splashdown.
- Procedural suit skinning, glove poses, visor reflections and an optional
  fist bump. Curved pressure glass, rocket finishes, engine startup,
  plume trails, airflow, ablation, wave shading, vibration controls and
  local lunar terrain. Mechanical feedback for tool motion and docking.
- Format 3 designs and saves with migration, protocol 3, independent
  program and survey files, desktop visual tests and preview scripts.

## Limits and next validation

The game serves one trusted LAN, one host and one guest. Each flight uses
one crew-controlled ship, one or two inline stages and one optional pair
of liquid side boosters. The lander can leave its orbiter above Oru.
The planner favors low equatorial orbits. Arbitrary designs can run out
of propellant. The model omits planetary rotation, wind forces, lift,
surface relief collisions, independent debris physics and finite suit or
attitude-jet fuel. Close approach translation and lander thrust use fuel.
The sky and ocean are procedural scenery. There is no forecast simulation.

Each assignment uses fixed initial target orbits. Deployed satellites
persist in their flight save. There is no fleet simulation between launches.
Rescue and supplies use mass and mission state. The passengers are not
extra playable seats. Harbor assists fine centering after a good brake.
The grapple and supply transfers follow fixed joint paths. Lark's
descent, ascent and final approach are assisted. Its two rendezvous
burns are impulsive.

Next, playtest on two physical computers and on Windows, Linux and Intel
Mac. Evaluate slower integrated graphics and high-resolution displays.
Developer ID signing and notarization would improve Mac distribution.
A public download channel requires a repository with release permissions.

## Possible later branches

- Continue a survey pin into targeted recovery or terrain-aware landing.
- Track a deployed relay across missions, then diagnose and service that
  exact satellite. Add independent power budgets for long eclipses.
- Expand the Oru surface mission with walking, a rover and sample choices.
- Add manual descent, docking without fine centering, solid motors and more
  flexible mounting. Other possibilities include space planes and a research economy.
- Revisit browser delivery with a compatible transport and an export and
  performance review.
