# Specification

This document owns what the product does: its features, rules, flows and
acceptance criteria. It describes behaviour the user can observe; how that
behaviour is built lives in `docs/ARCHITECTURE.md`, and why it was decided
lives in `docs/adr/`.

Gyroglide is a proof of concept: it turns an iPhone into a motion
controller that moves the 3D view of a CAD app on a Mac — FreeCAD, and
Rhino 8 and 9. No end-to-end test
plans exist yet; every feature below is unverified by a plan until its
`Verified by:` line names one.

## Vocabulary

- **App** — the Gyroglide iOS app on the iPhone. Not a controller for any
  application other than through the Bridge.
- **Bridge** — the Gyroglide macOS menu bar app that receives the App's
  motion and forwards it to every Plugin. Not a driver; it creates no input
  device.
- **Plugin** — the Gyroglide receiver inside a CAD app that moves its
  view: the FreeCAD macro module, or the Rhino plugin (`Gyroglide.rhp`).
- **Frame** — one motion command on the wire: six axis speeds plus
  metadata (`docs/ARCHITECTURE.md` §"Contracts").
- **Axis** — one of `x`, `y`, `z` (pan and zoom) or `rx`, `ry`, `rz`
  (rotation), an integer speed in −350…+350, relative to the screen.
- **Stream** — the frames sent while the user holds the App's control
  surface; it starts on touch-down and ends on touch-up.
- **Rotate zone / Pan zone** — the lower and upper part of the App's
  control surface. The zone the thumb lands in holds for the whole grab:
  in the rotate zone phone motion turns the model and a vertical swipe
  zooms; in the pan zone a finger drag slides the model.
- **Grab and turn** — phone motion turns the model the way the phone
  turns; the turn stops when the phone stops. It is the App's one way of
  turning: a tilt-for-speed mode was tried and removed (the user found it
  hard to use).
- **Fit all** — the CAD app's "fit all" of the active view (FreeCAD's fit
  all, Rhino's zoom extents), asked for by a double tap.
- **Standard view** — front, back, left, right, top, bottom or isometric:
  the CAD app's named views of a Z-up world. "Level the horizon" turns the
  view about its own axis until the world's up is up on screen.
- **Snapping** — a view that stays within 6° of a standard view for
  150 ms during a grab gives a detent on the phone once; turning it more
  than 10° away again gives a softer one. Released while the detent holds,
  or within 6° of a view, it lands on the view exactly, once. A view swept
  past does not vibrate.
- **Free rotation** — the Plugin's default orbit: the model turns about
  the screen's three axes exactly as the phone does, over the top
  included; combined motions can tilt its horizon.
- **Turntable** — the FreeCAD Plugin's optional orbit (`TURNTABLE`): turning left
  and right happens about the world's up axis and tipping stops short of
  the poles.
- **Input source** — what the Bridge forwards: the iPhone, or a synthetic
  mode.
- **Synthetic mode** — motion the Bridge generates itself for testing
  without a phone: Zero, Sine Rx, Orbit+Pan.

## Features

### Set up the App (App)

On first launch a setup guide covers the control page. It walks through
five pages: what Gyroglide does; opening the Bridge on the Mac; adding the
plugin to the CAD app; connecting to the Mac; the gestures. The copy speaks
of "your CAD app" and names FreeCAD or Rhino only where a step is that
app's own. The Bridge page links to the latest release, the plugin page
to the install guide for FreeCAD and for Rhino; both are pages to open on
the Mac, since that is where the downloads go. The guide can be
skipped and reopened from the settings.

Acceptance criteria:

- A fresh install opens the guide; finishing or skipping it opens the
  control page, and it does not open again on the next launch.
- On the connect page, Continue is disabled until a Bridge is chosen and
  reachable; the chosen Bridge shows a check once it is.
- Without the local-network permission, the connect page says so and how
  to allow it.
- "Show the setup guide" in the settings opens it again.
- Every page is usable with VoiceOver: the title is a header, the page
  dots read "Step n of m", Back and Skip are named buttons.

Verified by: `app/e2e/setup-guide.md`

### Find and choose a Bridge (App)

The App lists the Macs running a Bridge, found on the local network over
Bonjour, in the guide's connect page and in the settings, and accepts a
manually entered address (port 55731). The chosen Bridge is remembered
and reconnected on the next launch; if it appears at a new address under
the same name, the App follows it. The control page shows the connection
small in its top-left corner: a green dot alone when connected, otherwise
a dot or spinner with "Searching…" or "Not connected" (VoiceOver reads
"Connected to <name>" and so on); tapping it opens the settings.

Acceptance criteria:

- With the Bridge running on a Mac in the same network, the App lists it
  within a few seconds without any address being typed.
- With no Bridge running, the App says it is looking for the Mac and how
  to fix it.
- A manually entered address is used as the target on port 55731.
- After a relaunch the App reconnects to the remembered Bridge without
  asking.
- The App shows no sensor values or axis numbers anywhere.

Verified by: `app/e2e/setup-guide.md`, `app/e2e/control.md`

### Steer the view with the phone (App → Bridge → Plugin)

The control page fills the screen and works with one hand; there is no
page swipe, and the settings (choosing a Bridge, the rotation mode, the
setup guide, tuning under Advanced) sit behind a gear
button and open on their own while no Bridge is chosen. The surface is
split into grip zones that can be hit blind; the zone the thumb lands in
holds for the whole grab. In the rotate zone, phone motion turns the model
in the CAD app's active 3D view, and swiping up or down zooms in or out at
the same time. In the pan zone, a finger drag slides the model the way the
finger moves, like a trackpad. A double tap fits all. A views button at
the bottom right lists the standard views, "Level the horizon" and "Fit
all". While turning, the phone gives a detent once when the view has
stayed within 6° of a standard view for 150 ms, so a view swept past does
not vibrate, and a softer one when it is turned more than 10° away again;
released while the detent holds, the view settles onto it without a
further vibration, even if the thumb drifted a few degrees on letting go.
On release the view
stops and the App sends three neutral frames. The camera orbits the focal point with free rotation.
Directions are relative to the screen, whichever way the phone points when
grabbed.

The model turns the way the phone turns, at twice the phone's angle by
default; each grab continues from the current view, so the user re-grabs
to turn further.

The settings' Advanced page sets the turn gain and the pan and zoom
speeds; the values persist on the phone.

Acceptance criteria:

- Touch-down and turning moves the CAD app's view within a frame or two;
  lifting the finger stops it where it is.
- Holding the phone still stops the view; it does not snap while the
  thumb still holds.
- Turning the phone left/right turns the model the same way about the
  screen's up axis; tilting the phone's top toward the user tips the
  model's top toward the viewer; rolling the phone sideways rolls the view
  in the screen plane, the same way the phone rolls.
- In the pan zone, dragging right slides the model right and dragging up
  slides it up; phone motion does nothing there.
- In the rotate zone, swiping up zooms in and swiping down zooms out;
  sideways drift and the first 12 points of vertical travel do nothing.
- A sideways swipe never leaves the control page.
- A double tap fits all once, even when one of its frames is lost.
- Grab, release and fit all each play a distinct haptic.
- Each entry of the views menu turns the view once, about its focal point,
  keeping distance and zoom; "Level the horizon" keeps the direction.
- Passing within 6° of a standard view while turning clicks once per pass;
  a view that starts inside such a cone clicks only after leaving it.
- Releasing within 6° of a standard view lands on it exactly, once and
  without a vibration; holding a still phone there does not snap or
  vibrate again; releasing anywhere else leaves the view where it is.
- With FreeCAD and Rhino both running, a pass clicks once, not twice.
- Tipping continues over the top and under the bottom without a stop.
- The directions hold for any heading the phone starts at, held flat or
  upright.
- If the stream breaks off without neutral frames, the view stops within
  150 ms.
- While the thumb holds a zone, that zone is highlighted; the App shows no
  axis values.

Verified by: `app/e2e/control.md`

### Choose the input source and output (Bridge)

The Bridge's menu bar menu shows the status and the iPhone frame count,
switches the input source between iPhone and the synthetic modes, starts
and stops the output to the CAD app, toggles launch at login and opens the debug
panel. On launch it listens for the iPhone and forwards to every CAD app's
Plugin without any click; the default source is iPhone. With FreeCAD and
Rhino both running, both views move.

Acceptance criteria:

- Selecting a synthetic mode moves the CAD app's view without an iPhone:
  Zero holds it, Sine Rx rocks it about one axis, Orbit+Pan orbits and pans.
- Stopping the output sends neutral frames; the view stops.
- Launch at login reports an error in the menu instead of failing silently
  when registration is not possible.

Verified by: *(no plan yet)*

### Install the CAD plugins (Bridge)

The Bridge carries the plugin for each supported CAD app and installs it,
from its setup window or from a menu line that appears while a plugin is
missing or older. After an update of the Bridge it offers, once, to
update older plugins.

Acceptance criteria:

- With FreeCAD and Rhino 8 or 9 installed, one click installs both; after
  a restart each listens and the iPhone steers it.
- An older plugin (from 1.0.0) shows as "Update … (1.0.0 → 1.1.0)" and is
  replaced; FreeCAD's 1.0.0 module in the macro folder is removed.
- A FreeCAD that was never opened shows "open it once" instead of an
  install.
- A failed install names the CAD app and the reason; nothing half
  installed is left behind.

Verified by: *(no plan yet)*

### Set up the Mac side (Bridge)

On its first start the Bridge opens a setup window that explains the
three parts (iPhone app, Bridge, CAD plugin), shows a QR code for the
iPhone app, installs the plugins and waits for the iPhone, and offers to
start the Bridge at login.

Acceptance criteria:

- The window opens on the first start and not again once closed; **Set
  Up Gyroglide…** reopens it.
- With FreeCAD and Rhino installed, the CAD page lists both with their
  state; with neither, it says so, links to both and welcomes pull
  requests for other CAD apps.
- The Connect page shows the check within a second of the iPhone's first
  frame.
- **Start automatically** registers the Bridge as a login item only when
  turned on.

Verified by: `bridge/e2e/setup.md`

### Update the Bridge (Bridge)

The Bridge checks GitHub once a day for a newer release and offers it in
Sparkle's window; **Check for Updates…** checks at once. An update is
installed only if its signature matches the key built into the Bridge.

Acceptance criteria:

- A newer release in the feed is offered with its version and notes; an
  equal or older one is not.
- A disk image whose signature does not match is refused.

Verified by: *(no plan yet)*

### Diagnose the pipeline (Bridge, Plugin)

The Bridge's debug panel shows the state, frame rate, the six axes, frame
counts and the last frame as JSON (copyable). The FreeCAD Plugin reports
to FreeCAD's Report View and to its log file, and offers console helpers
(`status()`, `debug()`, `tail_log()`, `send_test_packet()`, …); the Rhino
Plugin reports through its `Gyroglide` command.

Acceptance criteria:

- With frames flowing, the Bridge panel's counters increase and its axes
  match what the App shows.
- `status()` in FreeCAD's Python console states whether the Plugin is
  running and what it last received.
- The `Gyroglide` command in Rhino states whether the Plugin is listening,
  how many frames it received and refused, how long ago the last one came,
  and its last error.

Verified by: *(no plan yet)*

### Start and stop the Plugin (FreeCAD)

Once the Bridge has installed it, the Plugin starts with FreeCAD and
listens at once. Running `Gyroglide.FCMacro` stops it; running it again
starts it. Re-running after editing `gyroglide_freecad.py` loads the new
code without restarting FreeCAD.

Acceptance criteria:

- After the install and a FreeCAD restart, the Plugin listens with no
  macro run and no model open.

- The Report View confirms start and stop.
- Re-running the macro never leaves two receivers bound to the port.

Verified by: *(no plan yet)*

### Start and stop the Plugin (Rhino)

Once the Bridge has installed it as a Rhino package, the Plugin loads with every Rhino 8 (SR19 or later) or Rhino 9 for Mac and
listen at once, with no command to run. The `Gyroglide` command shows the
status; its options `Start` and `Stop` start and stop the Plugin.

Acceptance criteria:

- With the Bridge running and a model open, the Bridge's synthetic modes
  and the iPhone turn, tip, roll, pan and zoom Rhino's active viewport the
  same way as FreeCAD's view, in perspective and parallel viewports.
- A double tap zooms the active viewport to extents once.
- The views menu and snapping behave as in FreeCAD.
- If the stream breaks off without neutral frames, the view stops within
  150 ms.
- `Stop` releases the port: `Start` afterwards listens again.
- A second Rhino running beside the first reports that it cannot listen
  instead of failing silently.

Verified by: *(no plan yet)*
