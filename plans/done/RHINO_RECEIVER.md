# The iPhone steers Rhino's viewport the way it steers FreeCAD

## Status

**2026-12-16: Done.** All three phases are built and verified in Rhino
9.2 for Mac, through the Bridge and with the iPhone. The separate check in
Rhino 8 is descoped (user, 2026-12-16: "Rhino 8 checken wir nicht
gesondert"); the plugin is built against the Rhino 8.19 SDK, so Rhino 8
SR19 or later is supported but not tested.
The shape was decided with the user on 2026-12-16: a C# RhinoCommon plugin
for Rhino 8 and Rhino 9, macOS only, Rhino on its own port with the Bridge
sending every frame to both receivers.

As built:

- **Bridge** sends each frame to 55732 and 55733
  (`ReceiverBroadcaster.receiverPorts`); checked with two listeners on
  rolled ports, both receiving every frame, and a missing receiver
  raising no error. The user's FreeCAD and another session's running
  Bridge were left alone, so the installed Bridge → Rhino hop itself has
  not run yet.
- **Rhino plugin** `rhino/`: targets `net7.0` against RhinoCommon
  8.19.25132.1001, the oldest Rhino 8 SDK with a .NET build — so the
  minimum is Rhino 8 SR19, not every Rhino 8 (deviation from the plan,
  which assumed 8.0; the 8.0–8.18 packages ship only .NET Framework).
  It writes no log file (deviation): the `Gyroglide` command reports
  frames, refusals, ticks, moves and the last error instead. No turntable
  option: free rotation is the default and the only mode.
- **Verified in Rhino 9.2** (user approved, 2026-12-16), driven by
  `rhinocode` with frames sent straight to 55733 and the camera read as
  numbers: every axis moves with the FreeCAD sign in both directions;
  a one-step call of the camera code turns, pans and zooms exactly as
  computed; fit-all zooms to extents; the view stops 0.14 s after the
  stream breaks off and stays put; the parallel Top view zooms by its
  frustum and pans; the plugin loads at Rhino's start; `Stop` frees the
  port and `Start` takes it again; Rhino quits cleanly.
- **Fixed during verification:** `Stop` and quitting Rhino hung Rhino's
  UI thread, because disposing a socket that a blocking receive waits on
  hangs on macOS. The receive loop now awaits a cancellable
  `ReceiveAsync` (`rhino/AGENTS.md` §"Rhino's UI thread").
- **Found and fixed (2026-12-16, `2a0aa2a`):** with no Rhino window
  visible, macOS App Nap throttled the timer to about 12 ticks a second
  (62 in front), and the view turned about half as far, in steps. While
  a stream runs and for 2 s after, the plugin now holds a user-initiated,
  latency-critical activity (`NapGuard`); hidden it measured 62.5 ticks a
  second. FreeCAD was measured unaffected.

- **End to end (2026-12-16):** the Bridge built from `main` relayed
  frames sent to its iPhone port to Rhino (51 frames, none refused, the
  view moved), and the user steered Rhino 9.2 with the iPhone:
  everything works (user's report).


## Problem

Gyroglide drives only FreeCAD. Rhino is the next CAD app the user wants
to steer. The Bridge forwards to one fixed receiver port (55732), which
the FreeCAD plugin binds, so a second receiver has no way to get frames
while FreeCAD's plugin runs.

## Goal

- With the Bridge running and Rhino 8 or Rhino 9 for Mac open, a protocol-v1 stream
  turns, tilts, rolls, pans and zooms Rhino's active viewport with the
  same signs as FreeCAD (`docs/ARCHITECTURE.md` §"Axis model").
- A rising fit-all bit zooms the active viewport to extents.
- The view stops within 150 ms when the stream breaks off.
- The parser, the wire units, the timing and the camera math have
  automated tests that run without Rhino.
- FreeCAD keeps working unchanged while both receivers run.

## Approach

**Receiver: a C# RhinoCommon plugin, `rhino/`** (user's choice). One
`.rhp` for Rhino 8 and Rhino 9 (user, 2026-12-16), built for `net8.0`
against the Rhino 8 RhinoCommon package: Rhino 8 for Mac runs it on
.NET 8, Rhino 9 on .NET 10 by roll-forward, and only APIs both versions
have are used. It loads at startup, binds UDP 55733 on a background thread and
applies the latest speeds to the active viewport from a UI-thread timer
(Eto `UITimer`, 16 ms), mirroring the FreeCAD plugin's split between the
socket thread and the GUI thread. One command, `Gyroglide`, toggles it and
reports its status. The pure parts — packet parsing, wire units, the
stale and tick timing, the camera integration on a plain
location/target/up/frustum pose — live in a library with no RhinoCommon
reference, so tests run with `dotnet test` and no Rhino.
Rejected: a Rhino 8 Python 3 script (simplest to build and the same shape
as FreeCAD's module, but the user wants the installable plugin); Rhino on
Windows (the Bridge runs only on macOS and sends to 127.0.0.1 — a separate
change if it is ever wanted).

**Routing: a second port, the Bridge sends to both** (user's choice). The
Bridge sends each frame to 127.0.0.1:55732 (FreeCAD) and :55733 (Rhino).
Whichever CAD app runs its receiver moves; with both open, both move.
This is additive — the frame schema does not change, no `version` bump.
Rejected: one shared port (only one receiver can bind it, so both apps
cannot keep their receivers running); an output choice in the Bridge menu
(a setting to remember to switch, and new Bridge UI, for a case the
fan-out already covers).

Both decisions are recorded in
`docs/adr/0008-rhino-is-driven-by-a-rhinocommon-plugin-on-its-own-port.md`.

## Phases

### Phase 1 — The Bridge sends to every receiver

- Refactor commit: `FreeCADBroadcaster` becomes `ReceiverBroadcaster`,
  the menu item "FreeCAD Output" becomes CAD-app neutral; no behavior
  change.
- Feature commit: the broadcaster sends each frame to 55732 and 55733.
- `docs/ARCHITECTURE.md` (diagram, Bridge, communication paths,
  deployment shape), `docs/DESIGN.md` (menu text), `bridge/AGENTS.md`
  (fixed ports) updated; ADR 0008 written.

**DoD:** the Bridge builds without warnings; with the Bridge's synthetic
mode on, a listener on 55732 and one on 55733 both receive v1 frames;
FreeCAD's plugin still moves the view from the Bridge.

### Phase 2 — The Rhino plugin

- `rhino/` with `AGENTS.md`, `CLAUDE.md` (`@AGENTS.md`), a solution with
  the core library, the plugin project and the test project; build and
  test commands named in `rhino/AGENTS.md` as the stand-in for a
  `precommit` command.
- Core: v1 parser (JSON object only; refuses `version` ≠ 1; ignores
  unknown fields; clamps axes), wire units, rising-bit detection, stale
  (150 ms) and tick timing (capped), and the free-rotation integrator on
  a camera pose (location, target, up, parallel flag, frustum height).
- Plugin: UDP thread on 55733, UI timer, read/write of the active
  viewport's camera (`CameraLocation`, `CameraTarget`, `CameraUp`,
  frustum for parallel views), `ZoomExtents` on the fit-all bit, redraw;
  a log file; the `Gyroglide` command (start/stop/status).
- Tests: signs of every axis, pan in visible heights, zoom for
  perspective and parallel cameras, parser refusals, stale timing.
- Protocol rule extended: the C# parser is a fourth implementation;
  root `AGENTS.md` and `docs/ARCHITECTURE.md` §"Contracts" name it.
- `README.md`, `docs/SPEC.md`, `docs/RELEASE.md`, root `AGENTS.md` (unit
  table) updated.

**DoD:** `dotnet build` of the solution has no warnings, `dotnet test`
passes, the `.rhp` is produced; the docs above name the new unit.

### Phase 3 — Verified in Rhino (deferred)

**DoD:** in Rhino 8 and in Rhino 9 for Mac with a model open, driven by the Bridge's
synthetic modes and then the iPhone: every axis moves with the same sign
as in FreeCAD, fit-all zooms to extents, the view stops within 150 ms of
the stream ending, and FreeCAD still moves alongside. Starting Rhino and
judging its window is asked of the user first.

## Risks

- **No Rhino on the development Mac.** The plugin compiles against the
  RhinoCommon NuGet package; API misuse that compiles shows only in
  Rhino. Mitigation: the camera access stays in a few small functions,
  and Phase 3 is not done until it ran in Rhino.
- **One build for two Rhino versions.** Rhino 9 runs .NET 10 and McNeel
  recommends `net10.0` for Rhino-9-only plugins; Rhino 8 cannot load
  that. The `net8.0` build relies on .NET roll-forward and on Rhino 9
  loading a plugin referencing Rhino 8's RhinoCommon. Mitigation: Phase
  3 checks both; if Rhino 9 refuses it, the project multi-targets
  `net8.0`/`net10.0` and ships two `.rhp` files. Earlier Rhino 8 builds
  for Mac ran .NET 7; the minimum supported Rhino 8 service release is
  stated in `rhino/AGENTS.md`.
- **Both apps move at once** when both receivers run. Accepted by the
  user; an output choice is the later fix if it bothers.

## Open questions

None at the start; the shape was settled on 2026-12-16.
