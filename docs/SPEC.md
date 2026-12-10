# Specification

This document owns what the product does: its features, rules, flows and
acceptance criteria. It describes behaviour the user can observe; how that
behaviour is built lives in `docs/ARCHITECTURE.md`, and why it was decided
lives in `docs/adr/`.

Gyroglide is a proof of concept: it turns an iPhone into a motion
controller that moves the 3D view in FreeCAD on a Mac. No end-to-end test
plans exist yet; every feature below is unverified by a plan until its
`Verified by:` line names one.

## Vocabulary

- **App** — the Gyroglide iOS app on the iPhone. Not a controller for any
  application other than through the Bridge.
- **Bridge** — the Gyroglide macOS menu bar app that receives the App's
  motion and forwards it to the Plugin. Not a driver; it creates no input
  device.
- **Plugin** — the Gyroglide FreeCAD macro module that moves FreeCAD's view.
- **Frame** — one motion command on the wire: six axis speeds plus
  metadata (`docs/ARCHITECTURE.md` §"Contracts").
- **Axis** — one of `x`, `y`, `z` (pan and zoom) or `rx`, `ry`, `rz`
  (rotation), an integer speed in −350…+350, relative to the screen.
- **Stream** — the frames sent while the user holds the App's control
  surface; it starts on touch-down and ends on touch-up.
- **Free rotation** — the Plugin's default orbit: the model turns about
  the screen's three axes exactly as the phone does, over the top
  included; combined motions can tilt its horizon.
- **Turntable** — the Plugin's optional orbit (`TURNTABLE`): turning left
  and right happens about the world's up axis and tipping stops short of
  the poles.
- **Input source** — what the Bridge forwards: the iPhone, or a synthetic
  mode.
- **Synthetic mode** — motion the Bridge generates itself for testing
  without a phone: Zero, Sine Rx, Orbit+Pan.

## Features

### Find and choose a Bridge (App)

The App lists Bridges found on the local network over Bonjour, offers
"Refresh"/"Scan again", and accepts a manually entered IP address. Choosing
a Bridge switches to the control page.

Acceptance criteria:

- With the Bridge running on a Mac in the same network, the App lists it
  within a few seconds without any address being typed.
- With no Bridge running, the App says that no Bridge was found and how to
  fix it.
- A manually entered IP address is used as the target on port 55731.

Verified by: *(no plan yet)*

### Steer the view by turning the phone (App → Bridge → Plugin)

While the user holds the control surface, the model in the active FreeCAD
3D view turns the way the phone turns ("grab and turn"), at twice the
phone's angle; on release it stops and the App sends three neutral frames.
The camera orbits the focal point with free rotation. Each grab continues from
the current view, so the user re-grabs to turn further. Directions are
relative to the screen, whichever way the phone points when grabbed.

Acceptance criteria:

- Touch-down and turning moves the FreeCAD view within a frame or two;
  holding still or lifting the finger stops it where it is.
- Turning the phone left/right turns the model the same way about the
  screen's up axis; tilting the phone's top toward the user tips the
  model's top toward the viewer; rolling the phone sideways rolls the view
  in the screen plane, the same way the phone rolls.
- Tipping continues over the top and under the bottom without a stop.
- The directions hold for any heading the phone starts at, held flat or
  upright.
- If the stream breaks off without neutral frames, the view stops within
  150 ms.
- The App shows the live axis values and the frame count while streaming.

Verified by: *(no plan yet)*

### Choose the input source and output (Bridge)

The Bridge's menu bar menu shows the status and the iPhone frame count,
switches the input source between iPhone and the synthetic modes, starts
and stops the FreeCAD output, toggles launch at login and opens the debug
panel. On launch it listens for the iPhone and forwards to FreeCAD without
any click; the default source is iPhone.

Acceptance criteria:

- Selecting a synthetic mode moves the FreeCAD view without an iPhone:
  Zero holds it, Sine Rx rocks it about one axis, Orbit+Pan orbits and pans.
- Stopping the output sends neutral frames; the view stops.
- Launch at login reports an error in the menu instead of failing silently
  when registration is not possible.

Verified by: *(no plan yet)*

### Diagnose the pipeline (Bridge, Plugin)

The Bridge's debug panel shows the state, frame rate, the six axes, frame
counts and the last frame as JSON (copyable). The Plugin reports to
FreeCAD's Report View and to its log file, and offers console helpers
(`status()`, `debug()`, `tail_log()`, `send_test_packet()`, …).

Acceptance criteria:

- With frames flowing, the Bridge panel's counters increase and its axes
  match what the App shows.
- `status()` in FreeCAD's Python console states whether the Plugin is
  running and what it last received.

Verified by: *(no plan yet)*

### Start and stop the Plugin (FreeCAD)

Running `Gyroglide.FCMacro` starts the Plugin; running it again stops it.
Re-running after editing `gyroglide_freecad.py` loads the new code without
restarting FreeCAD.

Acceptance criteria:

- The Report View confirms start and stop.
- Re-running the macro never leaves two receivers bound to the port.

Verified by: *(no plan yet)*
