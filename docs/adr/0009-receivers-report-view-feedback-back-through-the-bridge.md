# 0009 – Receivers report view feedback back through the Bridge

- Status: accepted; snapping in the receivers superseded by [0010](0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md)
- Date: 2026-12-16

## Context

Phase 3b of `plans/done/IPHONE_CONTROL_UX.md` adds snapping: when the view comes
close to a standard view, the user should feel a detent on the phone, and
a view released near one should land on it exactly. Until now data flowed
one way, App → Bridge → receivers, and frames carry speeds
(`0004-motion-frames-carry-screen-space-velocities.md`). The App cannot
know where the camera points: it would have to integrate its own speeds,
which drifts, and the CAD app's own mouse, fit all and view changes never
reach it. Only the receiver knows the view.

Alternatives considered:

- **Snap in the receiver without haptics.** Small and one-way, but the
  detent, the part that makes snapping feel physical, is lost. Rejected by
  the user in favor of the haptic.
- **The App tracks the camera itself.** Rejected: it drifts, and it is
  wrong after any change made in the CAD app.
- **A new port or a TCP connection for the reverse path.** Rejected: a new
  port is another fixed number to keep in step in four places, and on the
  phone another local-network rule; a connection needs reconnection logic
  that UDP has avoided so far.

## Decision

A receiver decides about snapping and reports it. While a stream runs, it
checks after each step whether the view direction lies within 6° of a face
view or one of the eight isometric directions; entering such a cone sends
a `detent` once, leaving it re-arms it, and a stream that starts inside a
cone reports nothing until it leaves. When the stream stops inside a cone,
the receiver turns the view onto that direction exactly, with its up
vector on the nearest world axis, and sends `snapped`.

A report is one UTF-8 JSON object per UDP datagram:

```json
{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent","view":"top"}
```

`event` is `detent` or `snapped`; `view` is `front`, `back`, `left`,
`right`, `top`, `bottom` or `isometric`. The receiver sends it to the
address the frames come from, which is the Bridge's output socket. The
Bridge reads that socket, accepts a report only from `127.0.0.1` and a
receiver port, decodes and re-encodes it, and sends it from its iPhone
socket (55731) to the address the last valid iPhone frame came from, and
only while frames arrive. The App's connected UDP flow to 55731 therefore
receives it without a new port or permission. The App plays a click for
`detent` and a firmer knock for `snapped`, and drops a report identical to
the one before it within 100 ms, since two receivers may both report.

The standard views themselves are `buttons` bits 1 to 8 (front, back,
left, right, top, bottom, isometric, level the horizon), under the rules
of `0007-the-buttons-field-carries-one-shot-view-commands.md`. The
protocol version stays 1: every change is additive, an old App ignores the
reports, and an old Bridge drops them.

## Consequences

- The protocol has a second direction. `docs/ARCHITECTURE.md` §"Contracts"
  describes both; the report is implemented in
  `freecad/gyroglide_freecad.py`, `rhino/src/Gyroglide.Core/Views.cs`,
  `bridge/GyroGlide Bridge/ViewFeedback.swift` and
  `app/GyroGlide/ViewFeedback.swift`.
- The Bridge's output socket now reads; it is a second input of the
  Bridge, limited to loopback and the receiver ports.
- A sender on the local network that sends a valid frame to the Bridge
  becomes the target of the reports until the phone sends again: it can
  learn that the view passed a standard view. That is the trust level the
  iPhone listener already accepts; pairing would close both.
- The FreeCAD plugin binds all interfaces, so a datagram to it from the
  network gets its reports back. A report is smaller than the frame that
  causes it and only follows motion, so it cannot amplify traffic.
- Snapping cannot be turned off yet; a setting follows when a user wants
  one.

## Addendum 2026-12-16

On the device, holding a still phone at a standard view snapped the view
under the thumb and knocked again after every wobble: a held, still phone
sends zero frames, and the receivers took the first zero frame for the end
of the stream. A receiver now snaps only when the stream ends — no frame
for 150 ms — and leaving a cone mid-stream sends a third event, `exit`,
which the App plays as a short, softer rumble (the user asked for a
signal on leaving). The App plays nothing for `snapped` any more: the
user found a vibration on landing one too many, since the detent already
marked the view. Receivers still send it. An App that predates `exit` refuses the report as an
unknown event and plays nothing, so the change is backwards compatible.
