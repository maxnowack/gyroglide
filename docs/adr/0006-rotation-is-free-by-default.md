# 0006 – Rotation is free by default; the turntable stays as an option

- Status: accepted
- Date: 2026-12-10

## Context

ADR 0004 made the plugin's turntable the default orbit, and ADR 0005 added
roll to it. The turntable turns about the world's up axis, and its tipping
stops 1° short of the poles, so the meaning of left and right never
flips.

On the device test (2026-12-10) the user could not tip the model over the
top: the pole limit felt like an arbitrary lock. Grab and turn means "the
phone is the object", and an object in the hand turns freely about every
axis. With roll already allowed, the turntable's remaining benefit, an
untilted horizon, was half gone anyway.

Alternatives considered:

- **Keep the turntable and drop only the pole limit.** Rejected: once the
  model is upside down, turning about the world's up axis reads as left and
  right swapped on screen, which is a known source of confusion in CAD
  turntables.
- **Keep the turntable as it was.** Rejected by the user: the lock feels
  wrong.

## Decision

The plugin's default orbit is free rotation (`TURNTABLE = False`). Each
tick it rotates the model once, about the axis given by `rx`·right +
`ry`·up + `rz`·out in the screen's current frame, by that vector's length.
The three speeds therefore act together, and there is no lock at the
poles. The turntable of ADRs 0004 and 0005 remains available as
`TURNTABLE = True`. This revises the default those ADRs named; the wire
contract is unchanged.

## Consequences

- **The horizon.** Combined motions can tilt the horizon over time, and
  the user levels it by rolling back. A one-touch "level the horizon"
  action belongs with the standard views in Phase 3 of
  `plans/done/IPHONE_CONTROL_UX.md`.
- **Left and right.** These always mean the screen's up axis, upside down
  included, so they never flip.
- **Choosing the mode.** Phase 2 can offer free and turntable as a user
  setting. Until then, the plugin constant chooses.
- **Tests.** The plugin's tests cover both modes and keep free rotation
  pinned as the default.
