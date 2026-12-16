# Rhino plugin working rules (`rhino/`)

These rules cover the Gyroglide Rhino plugin: a C# RhinoCommon plugin
(`Gyroglide.rhp`) for Rhino 8 and Rhino 9 for Mac. Repository-wide rules —
how to work, plan and ADR duties, commit and staging discipline — live in
the root `AGENTS.md`; the architectural rules they specialise live in
`docs/ARCHITECTURE_PRINCIPLES.md`; the root file says when each is read.
`docs/ARCHITECTURE.md` §"Gyroglide Rhino Plugin" and §"Contracts"
describe this unit, and
`docs/adr/0008-rhino-is-driven-by-a-rhinocommon-plugin-on-its-own-port.md`
says why it is shaped this way — read them before making changes here.

## Layout

| Path | What it is |
| --- | --- |
| `src/Gyroglide.Core/` | The pure parts: protocol parsing, wire units, timing, the camera math. No RhinoCommon. |
| `src/Gyroglide.RhinoPlugin/` | The plugin: load at startup, the socket thread, the UI timer, Rhino's camera, the `Gyroglide` command. Compiles the core sources into the one `.rhp`. |
| `tests/Gyroglide.Core.Tests/` | xUnit tests of the core |

## Toolchain

- **(MUST)** Build and test from `rhino/` with the .NET SDK:
  `dotnet build Gyroglide.Rhino.slnx`,
  `dotnet test Gyroglide.Rhino.slnx` and
  `dotnet format Gyroglide.Rhino.slnx --verify-no-changes`. Warnings are
  errors (`Directory.Build.props`). Until `rhino/` has its
  `precommit`-style command, these three are its stand-in; wiring one is
  open work in `plans/README.md`.
  A `dotnet` build is not a heavy build in the sense of the machine's
  `build` lock.
- **(MUST)** The plugin targets `net7.0` and references `RhinoCommon`
  8.19.25132.1001 with `ExcludeAssets="runtime"`. Rhino 8 for Mac runs
  plugins on .NET 7 or 8, Rhino 9 on .NET 10 by roll-forward; 8.19 is the
  oldest Rhino 8 SDK with a .NET build, so the plugin loads in Rhino 8
  SR19 and later and in Rhino 9. Raising the RhinoCommon version raises
  the oldest Rhino that loads the plugin — it is a release note, not a
  routine update. `CheckEolTargetFramework` is off because .NET 7 and 8
  are past their support, but they are what Rhino 8 loads.
- **(MUST)** The plugin ships as one file, `Gyroglide.rhp`: the core is
  compiled into it, and RhinoCommon and Eto come from Rhino. A runtime
  dependency beside it would turn installing into a folder to copy.
- **(MUST NOT)** Start, quit or restart the user's Rhino without asking.
  It holds the user's open models.

## Verifying a change

- **(MUST)** A change to camera motion is verified in Rhino with a model
  open, with the Bridge's synthetic modes or frames sent straight to
  `127.0.0.1:55733`, and then with the iPhone. Rhino's own `rhinocode`
  (`/Applications/Rhino 9.app/Contents/Resources/bin/rhinocode`) runs a
  command or a Python script in the running Rhino, so the camera can be
  read as numbers before and after a stream instead of judged by eye.
  `rhinocode script` returns before the script has run, so a probe writes
  its result to a file and the caller waits for it; two probes in flight
  read each other's input.
- **(MUST)** A change to the tick or to `NapGuard` is measured with
  Rhino hidden (`⌘H`, at least 15 s so App Nap has set in) as well as in
  front: a tick rate that only holds in front is the bug of the rule
  below coming back. `Status()` says "nap held off" while the activity
  is held.
- **(MUST)** Load the freshly built `.rhp`, not an older installed copy:
  Rhino keeps a plugin loaded until it quits, so a rebuilt plugin is
  checked after a Rhino restart (asked first, see above).

## Tests

`tests/Gyroglide.Core.Tests` covers the core: `Protocol.Parse` (the v1
frame, the v0 and non-numeric refusals, garbage, clamping, buttons), the
wire units, the rising fit-all bit, the stale, awake and tick timing, and
`CameraMath.Integrate` (the sign of every axis in Rhino's Front view,
going over the top, the orbit keeping target and distance, pan in visible
heights, zoom for perspective and parallel cameras), and `Views` (the
`orient` command landing exactly with target, distance and zoom kept,
its animation and refusals, the `pose` datagram and its change check).
Standard views and snapping are the Bridge's and are tested there.
**(MUST)** A change
to the parser or the camera math adds or adjusts a test there: they are
where a sign error turns into a view that spins. The tests mirror the
FreeCAD plugin's; a sign test that passes on one side and not on the
other is a contract break (`docs/ARCHITECTURE.md` §"Axis model").

## Rhino's UI thread

- **(MUST)** Touch Rhino — the document, a view, a viewport, the command
  line — only on the UI thread: from the plugin's load, the command, or
  the `UITimer` tick (`Controller.OnTick`). The receive loop runs on the
  thread pool and only parses and hands over under the lock. RhinoCommon is not thread-safe, and a
  camera write from the socket thread crashes Rhino intermittently.
- **(MUST NOT)** Block in the tick: it runs every 16 ms in Rhino's event
  loop, and a slow tick freezes Rhino, not just the plugin.
- **(MUST)** `Stop()` releases what `Start()` took: the timer and the
  socket. A socket left bound keeps 55733 until Rhino quits.
- **(MUST)** The tick holds `NapGuard` — an `NSProcessInfo` activity,
  user-initiated *and* latency-critical — while frames arrive and for
  `Timing.AwakeSeconds` after the last one, and `Stop()` releases it.
  Once no Rhino window is visible, App Nap throttles the tick to about 10
  per second and the time beyond the 50 ms tick cap is lost, so the view
  turns a fraction as far and in steps. Measured 2026-12-16 on Rhino 9.2,
  hidden: 12 ticks per second without the activity, 43 with a
  user-initiated one, 62 with latency-critical added — the same as in
  front. Merely not being frontmost does not nap Rhino. The activity is
  not held while idle, so Rhino still naps when nobody steers.
- **(MUST NOT)** Receive with a blocking call that `Stop()` has to end by
  closing the socket. On macOS, disposing a socket while a synchronous
  receive waits on it hangs the disposing thread — here Rhino's UI
  thread, on `Stop` and on quit (found 2026-12-16; a console test hung
  for more than 3 s, while cancelling `ReceiveAsync` returned in 6 ms).
  The loop awaits `ReceiveAsync` with a token that `Stop()` cancels
  before it disposes the socket.

## Camera API

- **(MUST)** Read and write Rhino's camera only in `RhinoCamera`. Rhino
  describes a camera by location, target, up and frustum;
  `CameraMath` works on the same terms (`CameraPose`), so the plugin
  converts, never reinterprets.
- **(MUST)** Axis signs are part of the contract (`docs/ARCHITECTURE.md`
  §"Axis model") and pinned by the tests; there is no per-axis inversion
  setting. Changing a sign is a protocol change.

## Security

- **(MUST)** The listener binds `127.0.0.1` only, and takes nothing from a
  datagram but numbers: it never evaluates, opens or runs anything a frame
  names (`docs/ARCHITECTURE.md` §"Trust boundaries"). A refusal case for a
  new field ships with the field, in `ProtocolTests`.
