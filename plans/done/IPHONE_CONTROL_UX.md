# The iPhone steers FreeCAD the way a 3D mouse does, without looking at it

## Status

**2026-12-16: Implemented. All phases are done and were tested by the
user on the iPhone against FreeCAD and Rhino.**

Final changes after the device test of Phase 3b (2026-12-16):

- **Tilt mode descoped and removed.** The user decided, after trying it:
  "Tilt können wir komplett rausschmeißen, das kann man nicht gut
  benutzen." `TiltMapper`, the Grab/Tilt switch and the tilt tuning are
  gone; grab and turn is the App's one way of turning. The open item "the
  final tilt values" is void.
- **Haptics.** The device test found the detent and snap impacts too
  weak to tell from the tap haptics; they are now Core Haptics patterns of
  their own (`docs/DESIGN.md`), which the user confirmed.
- **Snap once.** Holding a still phone at a standard view snapped under
  the thumb and knocked again after each wobble, because the receivers
  took a held phone's zero frames for the end of the stream. Only the end
  of the stream (no frame for 150 ms) snaps now, and leaving a cone sends
  a new `exit` event the App plays as a softer rumble, as the user asked
  (ADR 0009, addendum). On the user's wish the landing itself no longer
  vibrates, and nothing vibrates while the model turns faster than
  150 °/s (`TurnSpeed`). Checked: 45 FreeCAD, 56 Rhino and 16 App tests;
  a probe holding still at front through the Bridge got one detent and
  one snap from each receiver, against two snaps before.
- Phase 3a's header and setup guide were accepted by the user on the
  device ("Guide klappt").

Phase 3b, as built (2026-12-16, ADR 0009): FreeCAD and Rhino run the
standard views, "level the horizon" and snapping and report detents and
snaps back; the Bridge relays them to the iPhone; the App has the views
menu in the bottom-right corner and plays the feedback as haptics.
Checked: 43 FreeCAD, 56 Rhino and 20 App tests; the FreeCAD plugin in a
running FreeCAD, driven by a probe standing in for the Bridge (view front,
one detent on the way back to front, a snap on stop, none 20° away, level
and top). The same probe against Rhino 9 with the new plugin gave the
same feedback, and "top" left the camera looking straight down with Y up.
Through the new Bridge, standing in for the phone at 55731, both
receivers reported the detent and the snap (four datagrams, which the
App's filter folds into two), and the Bridge dropped a forged feedback
from a non-receiver port. Not yet checked: the haptics and the menu on
the device, the tilt values. Phase 2 is done (grab is the default mode, the
tilt values are still being tuned). Phase 1 is complete except for the
Bridge-menu check below.

Phase 3a, as built:

- **Setup guide** on first launch and from the settings: five pages,
  live check on the connect page, download links as placeholders in
  `DownloadLinks` (the repository is private and has no release yet; the
  user chose placeholders).
- **Plain App.** The axis bars are gone; a status pill says "Connected to
  …", "Looking for your Mac…" or "Not connected". Settings are a grouped
  list: Your Mac, Rotation, Show the setup guide, Advanced (tuning). The
  chosen Bridge is remembered across launches (`BridgeConnection`).
- **Liquid Glass on iOS 26+, material below**, each through one modifier
  in `Components.swift`; tokens in `Theme.swift`; both documented in
  `docs/DESIGN.md`. The deployment target stays iOS 18.6 (user's choice).
- **Copy is CAD-app neutral** (user, 2026-12-16: other tools such as Rhino
  may follow): "your CAD app", FreeCAD named only where a step is its own.
- **Removed** `UDPClient`'s sent/error counters: published at 60 Hz and
  read by nothing, they re-rendered every view observing the client.
- **Verified:** build without new warnings, typecheck against iOS 18.6,
  `swift test` 15/15, the screens of `app/e2e/setup-guide.md` steps 1–7
  and 9 executed on the simulator (iOS 27.2) against the running Bridge.
- **Not verified:** the iOS 18 fallback look (no iOS 18 simulator runtime
  on this machine, and none may be created), the VoiceOver pass, and
  `app/e2e/control.md`, which needs the phone in the user's hand. In the
  first simulator run the gear did not open the settings twice right
  after the guide closed; it could not be reproduced afterwards and is
  watched in the user's test.

Phase 2, as built:

- **Grip zones.** The control page is pan (upper 40 %) over rotate (lower
  60 %). The first build switched zones live and zoomed by pinch; both
  were revised after the first trial (below).
- **Modes.** Grab (`MotionMapper`) and tilt (`TiltMapper`) sit behind
  `Steering`, and a Grab/Tilt switch on the page selects one. The tilt is
  the gyro-integrated rotation since touch-down, so no attitude reference
  frame is involved. Tilt mode takes a new neutral on a zone change and
  after a pinch.
- **Tuning.** A sheet sets the grab gain (2.0×), pan per degree (2.5 %),
  tilt top speed (120 °/s), deadzone (5°), curve (2.0) and pinch gain
  (1.0×). The values persist on the phone.
- **Haptics.** Grab, release, zone change and fit all each have their own.
- **Checks.**
  - 13 steering tests pass with `swift test` in `app/`.
  - The plugin's 31 tests pass.
  - App and Bridge build with no new warnings.
  - The touched Swift files lint clean in the repository's 4-space style.
  - A fit-all request sent through the running Bridge fitted the FreeCAD
    view exactly once for its three frames.

Deviations from the plan, decided by the agent and open to the user:

- **Fit all was pulled forward from Phase 3.** It is the first bit of
  `buttons`, edge-triggered and additive within v1
  (`docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md`).
- **The App tests are a Swift package**, `app/Package.swift`, run on the
  Mac, not an Xcode test target. A test target would need more than a
  file reference added to `project.pbxproj` by hand (`AGENTS.md`). It
  would also need the shared simulator for every run.
- **The zone layout and mode B's neutral were chosen without answers to
  open questions 1 and 2.** One-handed thumb reach puts rotate at the
  bottom, and the neutral is the touch-down pose (phone in the air).

**2026-12-16, after the user's first trial.** The user asked for
one-handed operation, and the controls changed accordingly:

- **Pan** is a finger drag in the pan zone, like a trackpad, and no
  longer phone motion. The model follows the finger at 0.3 % of the
  visible height per point.
- **Zoom** is a vertical swipe in the rotate zone, up for in, at 0.005
  e-folds per point beyond a 12-point deadband. It works while the phone
  turns the model, and it replaces the two-finger pinch, which was too
  hard with one hand.
- **The zone** is fixed at touch-down for the whole grab, so a zoom swipe
  cannot slide into the pan zone. The zone-change haptic is gone with it.
- **The page swipe is gone.** It interfered with the control surface. The
  connection page and the tuning live in a settings sheet behind a gear
  button, which opens on its own while no Bridge is chosen.
- **Double tap to fit all** stays.

Steering tests: 15 pass.

**2026-12-16, the user's decision (DoD 3):** Grab stays the default, and
both modes are kept. Tilt was too coarse for a phone tipped on the desk,
where a tilt of about 10° should already be fast. Its defaults are now a
2° deadzone and full speed 10° beyond it, and a "Full speed at" slider is
added. The final tilt values are still to be settled by trying them.

Phase 2 is complete apart from those tilt values, which carry into
Phase 3.

---

Phase 1 is implemented, checked by tests and builds, and verified end to
end through the Bridge in FreeCAD; the iPhone check passed (2026-12-10 and
2026-12-16, free rotation over the top included). ADR 0004 is accepted. Protocol v1
is implemented in all three units, and `docs/ARCHITECTURE.md` and
`docs/SPEC.md` describe it. The plugin integrates the speeds as a
turntable. Its 20 pure tests pass under both plain `python3` and
FreeCAD's interpreter, and the App and the Bridge build without new
warnings.

**End-to-end check, 2026-12-10.** Scripted v1 frames went through the
Bridge's iPhone listener (debug build) to the plugin in FreeCAD 26.3, with
a camera trace sampled every 50 ms. Each phase was run with both the
perspective and the orthographic camera, starting from the isometric view:

- **Turn about up** (`ry` = 30 °/s for 3 s): the view orbited 90.0° (90.4°
  with perspective). The horizon tilt was 0.0000 and the focal point did
  not move.
- **Tip** (`rx` = 30 °/s for 2 s): the view rose 53.7°, from −35.3° to the
  1° pole margin, and stopped there.
- **Roll** (`rz`): ignored. ADR 0005 later changed this; see the device
  check below.
- **Pan** (`x` 0.2 and `y` 0.1 heights/s for 2 s): the view moved 25.6 units
  against the expected 25.4.
- **Zoom** (`z` = 0.5 e-folds/s for 2 s): the focal distance went from 68.6
  to 25.1 with perspective, and the visible height from 56.8 to 20.9 with
  orthographic, both ×e⁻¹ as expected.
- **Stopping:** after neutral frames the view stopped within 34 ms. After a
  stream broke off without them, it stopped within 130 ms with
  perspective and 152 ms with orthographic, the second figure within the
  trace's sampling.
- **A v0 frame** (`rx` = 120) is dropped by the Bridge, and the view does
  not move.

**Device check by the user, 2026-12-10**, on an iPhone 15 Pro against the
Bridge and FreeCAD. Turning and tipping move the model the same way the
phone moves, with any grip and heading. Releasing stops the view, and the
next grab continues from there. The user expected a sideways roll to roll
the view in the screen plane, not to be ignored, so the turntable now
applies `rz` as a roll about the view axis
(`docs/adr/0005-the-turntable-rolls-the-view-about-its-axis.md`).
The tests pin the roll direction. The user confirmed the roll on the
device. They then found the turntable's pole limit, which stops tipping
over the top, to feel like a lock, and chose free rotation as the
default (`docs/adr/0006-rotation-is-free-by-default.md`). The turntable
stays available as `TURNTABLE = True`.

**Deviation from the Goal.** The goal "Orbiting is a turntable … by
default" no longer holds, by the user's decision of 2026-12-10: the
default is free rotation, and turntable is an option. This also answers
open question 4.

The next device test showed that tipping over the top made the model turn
back. The cause was in the App, not the plugin. `MotionMapper` derived the
phone's pointing direction from its pose on every sample, and that
direction flips by 180° once the phone tips 45° past upright, or 45° top
down from flat. A simulation showed `rx` jumping from +60 to −60 °/s
there. The direction is now fixed at the grab and carried along with the
gyro. In the same simulation `rx` stays constant through a full 360° tip.

Not yet done:

- ~~Free rotation on the device.~~ Confirmed by the user on 2026-12-16.
- **The Bridge's synthetic modes, driven from its menu.** The agent's
  desktop control cannot reach a menu bar app that is not indexed; the
  modes' code changed only in the speeds it emits.

The Bridge-menu check is the one DoD item of Phase 1 still open.

Deviations from the plan:

- **The App's input.** The App derives mode A from CoreMotion's rotation
  rate and gravity instead of from attitude deltas. It needs no
  quaternion differences and has no yaw drift. Its pointing direction is
  re-derived each sample, so after the phone itself turns, "tilt the top
  toward you" still means its current top.
- **Direction semantics.** "Turning the phone to the right turns the model
  to the right" is pinned down as "the model turns the same way the phone
  turns" (ADR 0004 §"Decision", `docs/ARCHITECTURE.md` §"Axis model").
- **The `buttons` field.** Its bits are left for Phase 3 as an additive
  change instead of being defined in v1.
- **The plugin's console helpers.** `recache()` and `commit()` remain as
  messages only, because muscle memory calls them (`freecad/AGENTS.md`
  §"Reload and the socket").

The open questions below are not yet answered. Phase 2 is built so that
their answers are settings, not rewrites.

## Problem

The proof of concept (`plans/done/PROOF_OF_CONCEPT.md`) works, but the
user's own verdict on 2026-12-10 is that steering is usable and not good:
turning the phone the way one wants to see the object is not intuitive.
Reading the code, five causes stand out. Each of them can produce that
verdict alone:

1. **Absolute 1:1 mapping.** The App sends the phone's attitude in degrees
   (`MotionMapper.map`, `rotationGain` 180 per π), and the Plugin orbits
   the camera by that angle from the stream-start pose
   (`_apply_motion` in `freecad/gyroglide_freecad.py`). A wrist turns
   comfortably by about ±40°. Seeing the back of the part means re-gripping
   or turning the phone upside down.
2. **Phone-frame axes, not screen-frame axes.** `rx`/`ry`/`rz` are the
   phone's roll/pitch/yaw in the `.xArbitraryZVertical` frame
   (`MotionManager.start`). What "tilt forward" does to the model depends on
   how the phone is held, so the user translates in their head.
3. **Free trackball, not turntable.** Every delta rotates the camera and,
   with `ALLOW_ROLL = True`, its up vector, so the model's horizon tilts.
   CAD users nearly always want the world's up axis to stay up.
4. **Rotation only.** `useAccel: false` in the control view: translation
   and zoom always send zero, so every pan and zoom goes back to the mouse.
5. **No feedback for an eyes-on-monitor instrument.** The control surface
   is one large area with text on it; there is no haptic confirmation of
   grabbing, of a mode, or of reaching an aligned view.

## Goal

When this plan is done:

- The user orbits, pans and zooms the FreeCAD view from the iPhone without
  looking at the phone and without re-gripping for a half turn.
- Orbiting is a turntable about the world's up axis by default: the model's
  horizon does not tilt unless the user asks for free rotation.
- Directions are screen-relative: moving the phone to the right turns the
  model to the right, whatever the phone's absolute heading.
- Grabbing, switching between rotate and pan, and passing an aligned
  standard view are each confirmed by a haptic the user can feel.
- Fit-all and the standard views (front, top, right, isometric) can be
  reached from the phone.
- The interaction the user chose after trying the prototypes is the
  default, its behavior is specified in `docs/SPEC.md`, and it has an
  end-to-end test plan executed on a physical iPhone.

## Approach

### Interaction: grip zones, with two ways to rotate tried side by side

The control page becomes a set of large thumb zones that can be hit blind:

- **Rotate zone.** While the thumb rests here, phone motion rotates.
- **Pan zone.** While the thumb rests here, the same motion pans in the
  screen plane.
- **Pinch** anywhere zooms. **Double tap** fits all. **An edge swipe**
  jumps to a standard view.

How motion rotates is the open feel question. It is decided by trying both
modes on the device, not on paper:

- **A · Grab and turn (direct, relative).** Touch-down grabs the model and
  touch-up releases it; re-gripping is part of the design (a clutch). The
  phone's rotation *since the last frame*, expressed in the screen frame,
  turns the model, through a speed-dependent gain: slow is fine-grained,
  fast covers 180° in about 30° of wrist. The appeal is that it feels like
  holding the part.
- **B · Tilt for speed (rate control, 3D-mouse style).** Touch-down takes
  the current pose as neutral. The tilt away from it, after a deadzone and
  a progressive curve, sets the rotation *speed*; holding still at a tilt
  keeps turning, and release stops. The appeal is unlimited rotation with
  no wrist strain and precise slow motion. This is how a SpaceMouse
  behaves.

Considered and rejected:

- **Keeping the absolute mapping and only fixing axes and gain.** It still
  caps the turn at what the wrist allows, which is cause 1 above.
- **Touchscreen gestures only (trackpad-style orbit, pan, zoom).** Familiar,
  but it gives up the motion sensing that is the product, and a laptop
  trackpad already does it.
- **Translation from integrated acceleration.** It drifts by centimeters
  within a second. Pan comes from the same rotation signal in the pan zone
  instead.

### Contract: frames carry camera-space velocities (protocol v1)

Both modes, and a 3D mouse, can be expressed as one thing: a velocity per
axis in the camera's frame. Mode A's velocity is the gained attitude change
divided by the frame interval; mode B's is the tilt curve. The App
therefore owns *the feel* (modes, zones, gain curves, deadzone, haptics),
and the Plugin owns *the camera* (integrating velocities against the
current view each tick, the turntable constraint about the world's up axis,
pan scaled to the visible extent, zoom that works for perspective and
orthographic cameras).

The change for each component:

- **Wire.** `version` becomes 1. `rx`/`ry`/`rz` become angular velocities
  in camera space (orbit yaw about up, orbit pitch, roll) and
  `x`/`y`/`z` become pan and zoom velocities, each in the existing
  −350…+350 range scaled to a full-scale speed that the ADR fixes. The
  `buttons` bitmask gains fit-all and the standard views as one-shot
  events.
- **Plugin.** It applies motion incrementally to the *current* camera
  rather than as an offset from a stream-start neutral. The baseline and
  neutral-commit logic disappear with it.
- **Stale handling.** The Plugin stops a stale stream within about 150 ms,
  not 1 s, because a stale velocity keeps the view spinning.
- **Bridge.** It accepts v1 and its synthetic modes produce v1 velocities.

This is a breaking change of the Gyroglide Motion Protocol, shipped as one
joint release of all three units (`AGENTS.md` §"Conventions shared by
every unit of one stack"), and it meets the ADR bar. **ADR 0004** records
it in Phase 1, before the code: the velocity semantics, the full-scale
values, the camera frame, and the rejected alternative. That alternative
was the App sending raw attitude while the Plugin owns the feel: it would
put the tunables a user adjusts on the phone into FreeCAD, and every future
receiver would re-implement them.

## Phases

### Phase 1 — Velocity contract and a camera that integrates it

Work:

- ADR 0004.
- Protocol v1 in `app/GyroGlide/MotionFrame.swift`,
  `bridge/GyroGlide Bridge/MotionFrame.swift` and `_parse_packet`, with
  `docs/ARCHITECTURE.md` §"Contracts" and §"Axis model" updated together.
- The Plugin integrates the velocities: turntable orbit about the world's
  up axis through the focal point, pan in the screen plane scaled to the
  visible extent, zoom for both camera types, stop on stale within 150 ms.
- The Bridge's synthetic modes are rewritten to v1 ("Orbit" turns at a
  constant rate, "Orbit+Pan" adds a pan).
- The App keeps its current screen. It sends mode A's rotation as v1
  velocities, so the pipeline is usable end to end.
- The first plain-`python3` tests cover the integration helpers and the
  parser's v1 shape (`freecad/AGENTS.md` §"Tests").

Definition of Done:

- With the Bridge's Orbit mode, the FreeCAD view turns about the world's
  up axis at a steady rate without its horizon tilting, and it stops
  within 150 ms of switching the output off. Checked in FreeCAD with both
  a perspective and an orthographic camera.
- With the iPhone, holding and turning the phone turns the model the same
  way, for any heading the phone starts at, held flat or upright (the user
  performs and reports this).
- The new Python tests pass. Both Swift units build without new warnings,
  and swift-format shows no new findings in the touched files.
- ADR 0004 is accepted, and `docs/ARCHITECTURE.md` describes v1.

### Phase 2 — Prototype the interaction on the device

Work:

- The control page is rebuilt as grip zones: rotate, pan, pinch to zoom,
  double tap to fit all.
- Modes A and B are both implemented. A switch on the control page selects
  the mode, and a small tuning sheet exposes gain, curve and deadzone, so
  the user can compare them in one sitting without a rebuild.
- Haptics are added on grab, on release and on a zone change.
- Interaction logic lives in a new type beside `MotionMapper` (one per
  mode, pure, fed attitude samples and touch state, returning velocities).
  It is not added to the control view's send timer (`app/AGENTS.md`
  §"Coding rules").
- The first App test target covers both mode types as pure functions.

Definition of Done:

- On a physical iPhone, the user can orbit, pan, zoom and fit all in
  FreeCAD without the mouse, in either mode, and switch modes and tunables
  live.
- The mode types' tests pass. The build and lint are clean as in Phase 1.
- The user has tried both modes and decided: one of them as the default,
  both kept as a setting, or a combination. The decision, and the tunable
  values they settled on, are recorded in this plan's Status section.

### Phase 3a — A friendly App: setup guide, plain controls, Liquid Glass

Scope decided by the user on 2026-12-16: look and guide first. Snapping
and standard views follow in Phase 3b.

Work:

- **Setup guide.** It opens on first launch and can be reopened from the
  settings. Short pages lead through four steps:
  1. Get the Bridge onto the Mac and open it, with a download link.
  2. Get the plugin into FreeCAD and run the macro, with a download link.
  3. Put both devices on the same Wi-Fi and choose the Bridge, with a
     live check mark as soon as the App finds a Bridge.
  4. A short introduction to the gestures: turn, swipe to zoom, drag to
     pan, double tap.

  The App cannot see the plugin, because frames flow one way only, so the
  FreeCAD step is an instruction, not a check.
- **Plain controls.** The axis values leave the control page. A small
  status shows "Connected to <Bridge>" or "Not connected", with a way to
  fix it. Zone labels and hints use the user's words. The mode switch
  explains its two modes. The tuning moves under "Advanced" in the
  settings. The settings become a standard grouped list: Bridge, Mode,
  Setup guide, Advanced. The manual address sits behind "Enter address
  manually".
- **Liquid Glass.** On iOS 26 and later, the floating controls (top bar,
  status, guide buttons) use the system glass (`glassEffect`, glass
  button styles, `GlassEffectContainer`), and sheets and lists get the
  system look. Below iOS 26 the same views fall back to `.ultraThinMaterial`.
  Every screen still targets iOS 18.6 (user decision of 2026-12-16).
  The branch lives in one place per effect, a small view modifier, so no
  screen is written twice.
- **Tokens.** The App's screens move onto tokens and components in
  `docs/DESIGN.md`: colors, type, spacing, radii and the glass surface.
  This follows the design system rules
  (`docs/ARCHITECTURE_PRINCIPLES.md` §"User interface") and closes the
  App's part of the design-token item in `plans/README.md`.
- **VoiceOver.** Every zone, button and guide page gets labels and
  actions.
- **End-to-end plan.** `app/e2e/` gets the plans for the setup flow and
  the control flow, and the coverage index.

Definition of Done:

- A fresh install on the user's iPhone runs the guide. It finds the
  running Bridge with a visible check, and it ends on the control page.
- The control page shows no raw numbers and no technical terms. The
  user confirms it reads as friendly.
- On iOS 27 the floating controls render as Liquid Glass. A build for
  iOS 18.6 compiles, and on an iOS 18 simulator it falls back to the
  material look. That run is subject to the simulator lock and to an
  iOS 18 runtime being installed; without one, the summary says the
  check is open.
- `docs/DESIGN.md` names the tokens and components, and the screens use
  no other literals.
- Both end-to-end plans, VoiceOver pass included, were executed on the
  physical iPhone. The outcome is in the Status section.
- `docs/SPEC.md`, `docs/DESIGN.md` and `docs/ARCHITECTURE.md` describe
  what was built.

### Phase 3b — Snapping and standard views

Decided by the user on 2026-12-16: snapping is felt on the iPhone, through
a feedback channel from the receiver back to the App; standard views are
picked from a menu behind a button at the bottom of the control screen,
not by an edge swipe (an edge swipe collides with the system gestures and
the zoom swipe, and the page swipe was already rejected in Phase 2).

Design:

- **Only the receiver knows the view.** Frames flow one way and carry
  speeds, and the CAD app's own mouse, fit all and view changes never
  reach the App, so the App cannot track the camera. The receiver
  detects a nearby standard view and reports it.
- **Standard views.** The six face views (front, back, left, right, top,
  bottom) and isometric, plus "level the horizon" (promised by ADR 0006).
  Each is a further `buttons` bit (ADR 0007): bit 1 front, 2 back, 3 left,
  4 right, 5 top, 6 bottom, 7 isometric, 8 level. A receiver turns the
  camera about its focal point to the view and keeps the distance and
  zoom, through one function per receiver that snapping uses too. Additive;
  the protocol stays at version 1.
- **Snapping.** While a stream runs, the receiver checks after each step
  whether the view direction lies within 6° of a face view or the
  isometric views. Entering that cone emits a `detent` event once; leaving
  it re-arms it. When the stream stops while the view is inside a cone,
  the receiver snaps the view exactly onto it, with its up vector on the
  nearest world axis. This snaps on release rather than after a dwell
  while held: a snap that fires under a still-held thumb takes the view
  out of the hand. No setting to turn it off until it is wanted.
- **Feedback channel.** A receiver sends a feedback datagram, one JSON
  object (`{"magic":"GYROGLIDE","version":1,"type":"feedback",
  "event":"detent"|"snapped","view":"top"}`), back to the address the
  frame came from: the Bridge's sending socket. The Bridge reads that
  socket and forwards each valid feedback datagram from its iPhone socket
  (55731) to the address the last iPhone frame came from, so the App's
  connected UDP flow receives it without a new port, entitlement or
  local-network entry. The App plays a light detent for `detent` and a
  firmer one for `snapped`. Additive; old Apps ignore it, old Bridges
  drop it. With two receivers running both may report; the App drops a
  second identical event within 100 ms. Recorded as ADR 0009.
- **Trust.** The Bridge relays only well-formed feedback from loopback
  receivers, and only to the address the current iPhone stream comes
  from; the App only plays a haptic. Reviewed class by class in the
  summary.

Work, in its own commits per unit: the receivers (FreeCAD and Rhino:
standard views, snapping, feedback, with tests), the Bridge relay, the App
(menu button, haptics on feedback, tests for the event parser), then the
documents (ARCHITECTURE contracts and trust boundaries, SPEC, DESIGN,
ADR 0009, `app/e2e/control.md`).

Definition of Done:

- Each standard view and "level" runs exactly once per menu pick in
  FreeCAD and in Rhino, verified through the Bridge; receiver tests cover
  every view's direction and up vector and the level command.
- Snapping: tests cover the cone, the single event per entry and the exact
  snap on stop; the Bridge relays feedback to the App's address, verified
  with a test sender standing in for the phone.
- The user has felt the detent and the snap and tried the menu on the
  device, and has named the tilt values to record (or kept the current
  ones).
- The plan is moved to `plans/done/`, with every reference rewritten.

## Risks

- **Lost frames under velocity semantics.** With velocities, a dropped UDP
  frame loses a sliver of motion rather than being corrected by the next
  frame. At 60 Hz on a local network this is invisible. If it is not, the
  frame carries a cumulative counter and the Plugin catches up.
- **A stale stream keeps spinning.** If the App dies mid-stream, the last
  velocity persists until the stale timeout. The 150 ms timeout in Phase 1
  and the existing three neutral frames on every stop path
  (`app/AGENTS.md` §"Local network and discovery") bound it.
- **Yaw drift.** `.xArbitraryZVertical` has no magnetometer correction and
  its yaw drifts slowly. Mode A uses frame-to-frame deltas and mode B a
  neutral taken at touch-down, so neither accumulates drift across grabs.
- **Camera API variance.** Turntable and zoom differ between perspective
  and orthographic cameras and between FreeCAD versions. They go through
  the existing camera helpers with fallbacks (`freecad/AGENTS.md`
  §"Camera API"), and Phase 1 verifies both camera types.
- **Feel cannot be verified by the agent.** Every judgment about how it
  feels is the user's, on the device. Phase 2 exists so that this judgment
  happens before polishing, not after it.

## Open questions

Asked on 2026-12-10, not yet answered. None blocks Phase 1.

1. Is the phone held in the air while working, or does it lie or stand on
   the desk? This decides whether mode B's neutral is the touch-down pose
   (in the air) or flat (on the desk).
2. One hand on the phone and the other on the mouse, or both hands on the
   phone? This decides the zone layout (thumb reach of one hand versus two).
3. What bothered most in the current version: direction, range, the
   tilting horizon, or the missing pan and zoom?
4. Turntable only, or a free-rotation option as well?
5. The protocol change is breaking. Is one joint release of App, Bridge
   and Plugin acceptable, with no compatibility for v0 senders? Nothing
   outside this repository is known to send v0.
