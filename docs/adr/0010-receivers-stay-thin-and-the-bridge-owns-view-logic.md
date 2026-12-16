# 0010 – Receivers stay thin, and the Bridge owns the view logic

- Status: accepted
- Date: 2026-12-16

## Context

The CAD receivers — the FreeCAD plugin and the Rhino plugin — grew
interaction logic with Phase 3b of `plans/done/IPHONE_CONTROL_UX.md`: the
standard views, "level the horizon", the snap cones, when a detent counts,
when a stream ends and the view snaps
(`0009-receivers-report-view-feedback-back-through-the-bridge.md`). Every
change to how snapping feels then had to be written twice, in Python and
C#, and installed into each CAD app by hand: the FreeCAD macro copied into
a folder, the Rhino `.rhp` registered and Rhino restarted. Tuning snapping
on the device on 2026-12-16 took three such rounds in an hour. The user
decided that the plugins should be as simple as possible, so they rarely
need an update, and that the rest runs in the Bridge or the App.

Alternatives considered:

- **Keep the logic in the receivers.** Each receiver knows its own
  camera, so no pose has to travel. Rejected: two implementations of every
  rule, and a plugin reinstall for every change in feel.
- **Put the logic in the App.** One implementation, updated with the App.
  Rejected: the poses of every receiver would cross the Wi-Fi to the phone
  at frame rate, and the App would have to keep FreeCAD and Rhino apart
  although its frames reach both alike. The Bridge already addresses each
  receiver on its own port, on the same Mac.

## Decision

A receiver does only what needs the CAD app: it applies the speed
frames to the active view's camera, runs "fit all", turns the view onto an
absolute orientation it is given (an `orient` command: a forward and an up
vector, animated), and reports its camera's orientation (a `pose`: forward
and up) back to the address its frames come from. It holds no list of
standard views and makes no decision about snapping.

The Bridge owns the view logic: it turns the App's view commands into
`orient` commands per receiver, computes "level the horizon" from the
receiver's pose, and decides snapping — the cones, the dwell before a
detent, the wider cone an armed view has to leave, the snap when the
stream ends — for each receiver from its poses. It sends the App the
same `detent` and `exit` feedback as before. The App owns input and
haptics.

## Consequences

- A change in how snapping or the views feel is a Bridge (or App) release;
  the plugins change only when the camera interface does.
- The wire gains two message types between the Bridge and the receivers,
  `orient` and `pose`, in the same version-1 envelope; the receivers stop
  handling `buttons` bits 1–8 and stop sending feedback. A plugin and a
  Bridge from before and after this change do not snap together, so the
  change ships as a joint release of the Bridge and both plugins.
- The Bridge's output socket, which already reads receiver feedback, reads
  `pose` instead, with the same restriction to `127.0.0.1` and a receiver
  port; a receiver's listener accepts `orient`, numbers only, and refuses
  vectors that are not finite or not of unit length.
- The view math moves from Python and C# to Swift in the Bridge, which
  gets its first tested pure code.
- ADR 0009's decision that receivers decide about snapping is superseded
  in that part; its feedback channel from the Bridge to the App stays.
