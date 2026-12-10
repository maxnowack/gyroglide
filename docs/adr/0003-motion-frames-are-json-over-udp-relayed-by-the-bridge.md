# 0003 – Motion frames are JSON over UDP, relayed by the Bridge

- Status: accepted
- Date: 2026-12-10 (records the decision made with the proof-of-concept plan
  in 2026; see `plans/done/PROOF_OF_CONCEPT.md`)

## Context

The iPhone produces a motion sample about 60 times a second; FreeCAD has to
apply it without blocking its UI thread. The three components are written in
Swift (iOS, macOS) and Python (inside FreeCAD), so the format has to be
trivial to produce and parse in both, and inspectable while debugging.

Alternatives considered:

- **TCP or WebSocket.** Ordered and reliable, but a lost packet stalls every
  later one (head-of-line blocking). For live motion a late frame is worth
  less than no frame.
- **A binary frame.** Smaller and faster to parse, but unreadable in a log
  and in the Bridge debug panel, and at ~60 small frames per second size
  and parse time do not matter yet.
- **iPhone straight to FreeCAD.** Saves a hop, but every CAD plugin would
  then have to do discovery, validation and synthetic test input itself.

## Decision

We send one UTF-8 JSON object per UDP datagram, the *Gyroglide Motion
Protocol v0*. The iPhone sends to the Bridge on UDP port 55731; the Bridge
validates, and forwards the same schema to the FreeCAD plugin on
`127.0.0.1:55732`. The Bridge advertises itself over Bonjour so the iPhone
finds it without an IP address. The schema is specified in
`docs/ARCHITECTURE.md` §"Contracts".

## Consequences

- Delivery is best effort: a dropped datagram is a momentary jitter, and
  receivers must tolerate gaps and reordering. Today no receiver evaluates
  `sequence`.
- There is no authentication on either hop; the trust model is in
  `docs/ARCHITECTURE.md` §"Trust boundaries".
- The frame type exists twice in Swift (`app/` and `bridge/`) and once in
  Python. A schema change touches all three in one change set and bumps
  `version`.
- Moving to a binary format is a version bump of the protocol and a new
  ADR.
