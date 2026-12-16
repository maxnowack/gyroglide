# 0004 – Motion frames carry screen-space velocities, and the sender owns the feel

- Status: accepted
- Date: 2026-12-10

## Context

Protocol v0 (ADR 0003, `docs/ARCHITECTURE.md` §"Contracts") carries the
phone's absolute attitude in degrees. The plugin takes the first frame of
a stream as a baseline and orbits the camera by the difference. The user
judged the result usable but not intuitive (`plans/done/IPHONE_CONTROL_UX.md`
§"Problem"). The causes that sit in the contract are these:

- **Limited range.** An absolute angle caps every turn at what the wrist
  can reach.
- **The phone's frame, not the screen's.** The meaning of each axis depends
  on how the phone is held.
- **No rate control.** A 3D-mouse-style mode cannot be expressed at all.
  It needs a speed, not a pose.

Alternatives considered:

- **Keep v0 and move the interaction into the plugin.** The App would send
  raw attitude and the plugin would turn it into grab-and-turn or
  tilt-for-speed motion. Rejected: the tunables the user adjusts while
  holding the phone (mode, gain, curve, deadzone) would live in FreeCAD,
  and every future receiver would have to re-implement the interaction.
- **Send camera poses or per-frame deltas.** A pose ties the sender to one
  camera. A per-frame delta makes a lost UDP datagram a lost movement,
  and the receiver's frame rate would set the speed. A velocity held until
  the next frame degrades gracefully on both counts.
- **3Dconnexion's raw HID semantics.** These are unitless, device-specific
  counts. Defining units here keeps the wire self-describing, and the
  shape stays the same: six axes, each a speed.

## Decision

We change the Gyroglide Motion Protocol to version 1. A frame states how
the model on screen should be moving *now*. Each axis is a speed in the
screen's frame:

| Field | Meaning | Unit per count | Range ±350 = |
| --- | --- | --- | --- |
| `rx` | Model rotates about the screen's right axis | 2 °/s | 700 °/s |
| `ry` | Model rotates about the screen's up axis | 2 °/s | 700 °/s |
| `rz` | Model rotates about the axis out of the screen | 2 °/s | 700 °/s |
| `x` | Model moves right | 1 % of the visible height per s | 3.5 heights/s |
| `y` | Model moves up | 1 % of the visible height per s | 3.5 heights/s |
| `z` | Model comes closer (zoom in) | 0.01 e-folds per s | ×33 per s |

The rules that make the speeds mean the same thing everywhere:

- **Signs.** Rotations follow the right-hand rule in a right-handed frame:
  x right, y up, z out of the screen toward the viewer. A positive `rx`
  tips the model's top toward the viewer, and a positive `ry` turns its
  front to the right.
- **Holding a speed.** The receiver applies the latest frame's speeds
  continuously, scaled by its own elapsed time. A frame replaces the speeds
  of the one before it.
- **Stale stream.** A stream that sends nothing for 150 ms counts as
  stopped, and its speeds count as zero.
- **Stopping.** The three neutral frames a stopping sender sends stay the
  explicit stop.

The roles of the three components:

- **The sender owns the feel.** It decides what a gesture means as a
  speed: grab and turn, tilt for speed, gains, curves, deadzones.
- **The plugin owns the camera.** It integrates the speeds against the
  current view, orbiting the focal point. Its default turntable constraint
  turns `ry` into a rotation about the world's up axis and ignores `rz`.
  Pan is scaled to the visible height, and zoom works for both perspective
  and orthographic cameras.
- **The Bridge** validates `magic` and `version`, which must be 1, and
  clamps every axis. It forwards nothing else.

`buttons` stays in the frame and remains unused in v1. The meaning of its
bits will be added later as an additive change.

## Consequences

- **Joint release.** This is a breaking change: App, Bridge and plugin
  ship it together, and a v0 sender is rejected by the Bridge. The plugin
  also refuses a JSON frame that names a `version` other than 1. A v0
  frame read as a velocity would spin the view at up to 350 °/s.
- **What the plugin drops.** The stream-start baseline, the
  neutral-pose commit, the ±180° unwrap, the zero-frame debounce and the
  Euler-order and per-axis inversion settings disappear. Signs are now
  fixed by this contract, not by plugin tunables.
- **Stale timeout.** The plugin's stale timeout drops from 1 s to 150 ms,
  because a stale speed keeps the view moving.
- **Lost frames.** A lost frame no longer loses motion: the previous speed
  is held for one more interval.
- **A path to a 3D mouse.** The same frame could later drive a virtual 3D
  mouse, since its axes already have 3D-mouse semantics. ADR 0002's
  reasons against a virtual HID device are unchanged.
