# Architecture Decision Records (ADR)

Architecture decisions are recorded here. The binding rule for when an ADR
must be written is in `AGENTS.md` §"Plan and ADR rules".

## Format

One file per decision, numbered consecutively:
`NNNN-short-kebab-case-title.md`. Language is English. Every ADR contains
exactly these sections:

```markdown
# NNNN – Title of the decision

- Status: accepted | superseded by [NNNN](NNNN-….md)
- Date: YYYY-MM-DD

## Context

What problem was at hand, which forces/alternatives existed. Name rejected
alternatives with the reason for rejection.

## Decision

What was decided, in full sentences and active voice ("We use …").

## Consequences

What follows — positives, negatives, new duties, affected modules.
```

The title is a sentence that states the decision, not a topic: "The socket
is the app's transport", not "Transport". A reader of the index should be
able to tell what was decided without opening the file.

## Rules

- An accepted ADR is not rewritten. A revised decision gets a new ADR; the
  old one gets the status "superseded by" with a link.
- ADRs record the decision and its rationale, not the implementation —
  implementation detail belongs in the corresponding plan under `plans/`.
- Where a decision was set by a *measurement* — a limit, a floor, a threshold
  — the ADR records the measurement and its date, so a later reader can tell
  whether the reason still holds.
- A number collision after a rebase is resolved in the commit that created
  the file, with every reference rewritten repo-wide (`docs/COMMITS.md`).

## Index

- [0001 – The project keeps no technical dossier](0001-the-project-keeps-no-technical-dossier.md)
- [0002 – Gyroglide drives FreeCAD through a plugin, not a virtual HID device](0002-freecad-is-driven-by-a-plugin-not-a-virtual-hid-device.md)
- [0003 – Motion frames are JSON over UDP, relayed by the Bridge](0003-motion-frames-are-json-over-udp-relayed-by-the-bridge.md)
- [0004 – Motion frames carry screen-space velocities, and the sender owns the feel](0004-motion-frames-carry-screen-space-velocities.md)
- [0005 – The turntable rolls the view about its own axis](0005-the-turntable-rolls-the-view-about-its-axis.md)
- [0006 – Rotation is free by default; the turntable stays as an option](0006-rotation-is-free-by-default.md)
- [0007 – The `buttons` field carries one-shot view commands](0007-the-buttons-field-carries-one-shot-view-commands.md)
- [0008 – Rhino is driven by a RhinoCommon plugin on its own port](0008-rhino-is-driven-by-a-rhinocommon-plugin-on-its-own-port.md)
- [0009 – Receivers report view feedback back through the Bridge](0009-receivers-report-view-feedback-back-through-the-bridge.md) (its snapping in the receivers superseded by 0010)
- [0010 – Receivers stay thin, and the Bridge owns the view logic](0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md)
- [0011 – The Mac side ships as GitHub release assets, and the App through TestFlight](0011-the-mac-side-ships-as-github-release-assets-and-the-app-through-testflight.md)
- [0012 – The Bridge carries and installs the CAD plugins](0012-the-bridge-carries-and-installs-the-cad-plugins.md)
- [0013 – The Bridge updates itself with Sparkle](0013-the-bridge-updates-itself-with-sparkle.md)
