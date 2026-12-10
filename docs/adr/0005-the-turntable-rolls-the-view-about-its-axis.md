# 0005 – The turntable rolls the view about its own axis

- Status: accepted
- Date: 2026-12-10

## Context

ADR 0004 made the plugin's turntable the default orbit. It applies `ry`
about the world's up axis, `rx` about the screen's right axis, and it
ignored `rz` (roll), so the model's horizon could never tilt.

On the first device test of grab-and-turn (2026-12-10), turning, tipping,
different grips and releasing all behaved as intended. The user, however,
expected rolling the phone sideways to do something, and chose that it
should roll the view in the screen plane.

Alternatives considered:

- **Map roll onto the turntable turn**, steering-wheel style. Rejected by
  the user: rolling should roll.
- **Switch to free rotation** (`TURNTABLE = False`). Rejected: turning and
  tipping would then also tilt the horizon. Turning and tipping are the
  motions the user does most, and they were confirmed as right.

## Decision

In turntable mode the plugin applies `rz` as a rotation of the model about
the axis out of the screen, which rolls the camera about its view
direction. `ry` stays a turn about the world's up axis, and `rx` a tip
about the screen's right axis with the pole limit. This revises only
ADR 0004's statement that the turntable ignores `rz`. The wire contract
is unchanged: `rz` always meant "the model rotates about the axis out of
the screen".

## Consequences

- **Horizon.** Only a deliberate roll tilts the horizon. Turning and
  tipping never do, and the user rolls back to level it.
- **The App.** No change: it already sends the phone's roll as `rz`.
- **Documentation.** `docs/ARCHITECTURE.md` §"Axis model" and the SPEC's
  turntable description follow this ADR, and the plugin's tests pin the
  roll direction.
