# FreeCAD plugin working rules (`freecad/`)

These rules cover the Gyroglide FreeCAD plugin: one Python module,
`gyroglide_freecad.py`, run inside FreeCAD's Python and Qt and started by
the macro `Gyroglide.FCMacro`. Repository-wide rules — how to work, plan
and ADR duties, commit and staging discipline — live in the root
`AGENTS.md`; the architectural rules they specialise live in
`docs/ARCHITECTURE_PRINCIPLES.md`; the root file says when each is read.
`docs/ARCHITECTURE.md` §"Gyroglide FreeCAD Plugin" and §"Contracts"
describe this unit — read them before making changes here.

## Toolchain

- **(MUST)** The code runs in the Python that ships with FreeCAD
  (`/Applications/FreeCAD.app`), with its PySide/Qt, and nothing else: no
  third-party package, no `pip install`. A user installs the plugin by
  copying two files; a dependency would make that an installation guide.
- **(MUST)** The module stays importable without FreeCAD (`FreeCAD = None`
  when the import fails). That is what lets the pure parts — packet
  parsing, the vector and rotation helpers — be checked with a plain
  `python3` outside FreeCAD.
- **(MUST)** Until `freecad/` has its `precommit`-style command, the
  stand-in is `python3 -m py_compile gyroglide_freecad.py` and the tests
  (§"Tests"). Wiring a real check (formatter, linter, tests) is open
  work in `plans/README.md`.
- **(MUST NOT)** Start, quit or restart the user's FreeCAD without asking.
  It holds the user's open documents.

## Verifying a change

- **(MUST)** A change to camera motion is verified in FreeCAD with a 3D
  document open, driven by the Bridge's synthetic modes first (`bridge/AGENTS.md`
  §"Verifying a change") and then by the iPhone. Judging the view is a step
  the user performs and reports unless the agent can see FreeCAD's window;
  the summary says which.
- **(SHOULD)** Drive the plugin without the Bridge where a fixed input
  answers the question: `send_test_packet(...)` and
  `send_zero_test_packet()` from FreeCAD's Python console, then
  `status()`, `debug()` and `tail_log()`. The log file
  `gyroglide_freecad.log` beside the module records every decision the
  controller makes when `LOG_EVERY_PACKET`/`LOG_EVERY_APPLY` are on.

## Tests

`tests/test_gyroglide_freecad.py` covers the pure parts with `unittest`:
`_parse_packet` (every accepted shape, the v0 refusal, garbage), the wire
units, the stale and tick timing, and `_integrate_camera_pose` (signs of
every axis, the turntable horizon, the pole limit, pan and zoom for both
camera types), the `orient` command (exact landing, focal point and
distance kept, the animation, its refusals) and the `pose` report (its
datagram, sent once while still, rate-limited while moving) with the
camera faked. Standard views and snapping are the Bridge's and are
tested there. Run it from `freecad/` with
`python3 -I -m unittest discover -s tests` — FreeCAD's own interpreter
(`/Applications/FreeCAD.app/Contents/Resources/bin/python`) works too.
**(MUST)** A change to the camera math or the parser adds or adjusts a
test there: they are where a sign error turns into a view that spins.

## FreeCAD's UI thread

- **(MUST)** Touch the camera, the view or any FreeCAD GUI object only from
  the Qt timer on the GUI thread (`_on_gui_timer`); the UDP thread only
  receives and hands over. FreeCAD and Coin are not thread-safe; a camera
  write from the socket thread crashes FreeCAD intermittently, and the
  crash takes the user's unsaved document with it.
- **(MUST NOT)** Block in the GUI timer — no socket read, no sleep, no
  file I/O beyond the log. It runs every 16 ms in FreeCAD's event loop; a
  slow tick freezes the whole application, not just the plugin.

## Reload and the socket

- **(MUST)** `stop()` releases everything `start()` took: the GUI timer,
  the UDP thread and the socket. The macro reloads the module and stops the
  previous controller (`_ctl`) before starting a new one; a resource the
  old instance kept — a bound socket, a running timer — survives the reload
  and either blocks the port or moves the camera from stale state, and only
  a FreeCAD restart clears it.
- **(MUST)** Keep the module-level entry points (`start`, `stop`,
  `toggle`, `status`, …) and the `_ctl` global the macro reads stable. The
  macro and the user's muscle memory call them by name.

## Camera API

- **(MUST)** Read FreeCAD's camera through the helpers that already exist
  (`_get_active_view`, `_get_camera`, `_read_camera_pose`,
  `_write_camera_pose`) and keep a fallback when an API is missing.
  The camera API differs between FreeCAD versions and between the Coin
  camera types (perspective, orthographic); a direct call that works on
  one fails with an `AttributeError` on the other, inside a timer, where
  nobody sees it but the log.
- **(MUST)** Axis signs are part of the contract (`docs/ARCHITECTURE.md`
  §"Axis model"), fixed by ADR 0004 and pinned by the tests; the plugin
  has no per-axis inversion setting. Changing a sign is a protocol change.

## Coding rules

- **(SHOULD)** Report to the user through `_msg`/`_err` (Report View) and
  to the log through `_log`; never `print`, which goes to a console the
  user rarely has open.
- **(SHOULD)** Keep tunables as the module-level constants at the top of
  the file, named in upper snake case, so a user can adjust them in one
  place.
