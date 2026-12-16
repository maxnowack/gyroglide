# The CAD plugins only move and report the camera; the Bridge decides views and snapping

## Status

**2026-12-16: Implemented and verified; done.** The user installed the
App after confirming and tested on the iPhone against FreeCAD and Rhino:
"Funktioniert". The dwell (150 ms), the cone (6°) and the release cone
(10°) stay as planned; no item was descoped. All three phases are built
and were first verified through the Bridge by a probe standing in for the
iPhone. Phase 3 wired the Bridge:
`ViewCoordinator` (pure, 7 tests; the package now 24) and `ViewDirector`
turn the view bits into `orient` per receiver and clear them from the
forwarded frame, keep each receiver's `pose` from the output socket, run a
`ViewSnapper` per receiver, and end a stream after 150 ms without an
iPhone frame; a frame that does not move starts no stream, so a view
chosen from the menu does not vibrate. The App dropped `TurnSpeed`
(16 tests). The probe, with FreeCAD and Rhino 9 restarted on the new
plugins: Front from the menu landed exactly in both; a fast sweep through
Front gave nothing; a slow approach held 0.5 s gave one detent per
receiver and, after a drift inside the release cone, a snap onto Front;
turning on to about 24° gave an exit and no snap; "level" kept the
direction and put the up on Z in both (FreeCAD forward (0.42, 0.91, 0),
Rhino (0.41, 0.91, 0)); a forged `pose` from another port was logged and
dropped. Phase 2 thinned both plugins: they take `orient` (refused
unless both vectors are three finite numbers of unit length and at right
angles within 1e-3) and animate onto it over 0.25 s, and report `pose`
to the frames' sender whenever the camera's direction changed by more
than 0.001°, at most every 33 ms — on any change, the mouse's included,
so the Bridge's level and snap start from the current view. The view
table, the view bits 1–8, level, snapping and feedback left both plugins;
FreeCAD has 43 tests, Rhino 56. Phase 1 added
`ViewMath`, `ViewSnapper` and `ReceiverMessage` to the Bridge and the
`bridge/Package.swift` test package: 17 tests, the Bridge builds without
new warnings. The isometric detent counts all eight corners as
"isometric", as before. The
decision is recorded in
`docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md` and
the rule in `AGENTS.md` §"Conventions shared by every unit of one stack".
Before Phase 2, snapping ran in the plugins as built in Phase 3b of
`plans/done/IPHONE_CONTROL_UX.md`; a dwell-and-release-cone version of it
in the plugins was built and discarded on the user's decision, in favor of
this plan.

## Problem

On the device (2026-12-16) snapping felt wrong in two ways: the phone
vibrated as the view reached a standard view, the user let go, and nothing
snapped, because the view drifted out of the 6° cone between the detent and
the release; and a view swept past fast vibrated too. Both are matters of
feel: a dwell before the detent and a wider cone to leave once armed. Each
such change had to be written in Python and in C# and installed into
FreeCAD and Rhino by hand, three times in one afternoon. The user decided
the plugins should be as simple as possible and the logic should live in
the Bridge or the App (ADR 0010).

## Goal

- The plugins apply speeds, run fit all, turn the view onto a given
  orientation (`orient`) and report their pose (`pose`); they contain no
  standard views and no snapping.
- The Bridge decides, per receiver: the standard views and "level the
  horizon" (as `orient` commands), and snapping — a detent only after the
  view has stayed inside a 6° cone for 150 ms, armed until it leaves a 10°
  cone, a snap when the stream ends on an armed view or inside a cone.
- The App plays `detent` and `exit` as now; its speed gate (`TurnSpeed`)
  is gone, because the dwell already keeps a fast sweep silent.
- The user, holding the phone: reaching a view and letting go after the
  detent always snaps; a fast sweep never vibrates.

## Approach

**Contract (protocol version 1, additive types).** Both directions use
the existing envelope, one JSON object per UDP datagram:

- Bridge → receiver:
  `{"magic":"GYROGLIDE","version":1,"type":"orient","forward":[x,y,z],"up":[x,y,z]}`
  — turn the active view to look along `forward` with `up` up, over 0.25 s,
  keeping the target and the distance or zoom. A receiver refuses a vector
  that is not three finite numbers of unit length (±1e-3) or an `up` not
  perpendicular to `forward`.
- Receiver → sender address: `{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[x,y,z],"up":[x,y,z]}`
  — the camera's orientation in world coordinates, after every tick that
  moved the camera and at most every 33 ms, and once after an `orient` or a
  fit all has finished.
- Frames keep `buttons` bit 0 (fit all), which the receiver still runs.
  Bits 1–8 (the view commands, ADR 0007) stay on the App → Bridge leg only:
  the Bridge turns them into `orient` and clears them before forwarding.

**Bridge.** A new pure Swift module — `ViewMath` (standard view
directions, the eight isometric corners, level, the nearest-axis up) and
`ViewSnapper` (one per receiver: `pose(at:)`, `streamEnded()`, returning
detents, exits and an `orient` to snap) — fed by the poses read on the
output socket (`ReceiverBroadcaster`, still loopback and receiver port
only) and by the stream state the Bridge already sees (a frame with motion
starts or continues the stream, no frame for 150 ms or the App's neutral
frames end it; a held, still phone sends zero frames and does not end it).
Feedback to the App is sent through the existing `UDPReceiver.sendFeedback`,
and when FreeCAD and Rhino both run the App's `FeedbackFilter` keeps
folding the twins. The Bridge gets its first tests: a Swift package in
`bridge/` compiling the pure files, like `app/Package.swift`.

**Plugins.** FreeCAD and Rhino lose `_snap*`/`Views`/`Snapper`, the
standard view table, level and the feedback sender, and gain the `orient`
parser and animation (the animation code exists) and the `pose` report.

Alternatives: logic in the App (rejected in ADR 0010: poses over Wi-Fi,
two receivers to keep apart in the App); the dwell in the App with the
geometry in the plugins (rejected by the user: the plugins would still
carry the cones and the snap).

**Compatibility.** A plugin and a Bridge from before and after this plan
do not snap together; this ships as one joint release of the Bridge and
both plugins (`docs/ARCHITECTURE_PRINCIPLES.md` §"Contracts between
components"). The App changes only by losing `TurnSpeed`, so an older App
keeps working with the new Bridge.

## Phases

### Phase 1 — Bridge view logic, tested

- `ViewMath`, `ViewSnapper` and the `orient`/`pose` codec in the Bridge,
  with a `bridge/Package.swift` test target.
- **DoD:** `swift test` in `bridge/` covers every standard view and
  isometric corner, level (including looking straight down), the dwell (no
  detent before 150 ms, one after), a fast sweep with no detent, the
  release cone (a drift to 8° still snaps, 11° exits), a stream starting
  inside a cone, the snap only at stream end, and the codec's refusals
  (non-finite, not unit, not perpendicular, wrong type, oversized). The
  Bridge builds without new warnings.

### Phase 2 — Thin plugins

- FreeCAD and Rhino: `orient` and `pose`; snapping, the view table and
  feedback removed.
- **DoD:** the plugin suites pass with tests for `orient` (applied exactly,
  animated, target and distance kept, both camera types, refusals) and
  `pose` (sent after a move, rate-limited, after an orient); no snapping
  code remains (`grep` for `snap`, `detent`, `STANDARD_VIEWS` finds
  none); `freecad/AGENTS.md` and `rhino/AGENTS.md` describe the thin
  plugin.

### Phase 3 — Wire it up and verify

- The Bridge translates view commands, runs a `ViewSnapper` per receiver,
  sends feedback; the App drops `TurnSpeed`.
- `docs/ARCHITECTURE.md` (components, contracts, trust boundaries),
  `docs/SPEC.md` (snapping criteria), `app/e2e/control.md` and the area
  files are updated.
- **DoD:** a probe standing in for the iPhone drives FreeCAD and Rhino
  through the Bridge: the menu views and level land exactly in both; a
  slow approach gives one detent after the dwell, a release after an 8°
  drift snaps, a fast sweep gives nothing; a forged `pose` from a
  non-receiver port is ignored. Then the user, after confirming the
  install, tests on the iPhone and accepts the feel.

## Risks

- **Pose latency.** The pose arrives up to one tick late at the Bridge, so
  a detent is at most ~33 ms later than in the plugin version; below the
  150 ms dwell, so not noticeable.
- **Two receivers disagree.** FreeCAD and Rhino may face different
  directions; each gets its own snapper and its own `orient`, and the App
  hears both detents, folded by `FeedbackFilter` when they coincide.
- **Joint release.** A user who updates only one side loses snapping and
  the view menu until both are updated; the release notes say so.

## Open questions

None; the user decided the placement (Bridge) and the rule.
