# Plan index

Rules for structure and upkeep: `AGENTS.md` §"Documentation structure" and
§"Plan and ADR rules". In short: `plans/` holds open or in-progress plans,
`plans/done/` the implemented ones. This index is updated with every status
change; the authoritative status description always lives in the plan's own
`## Status` section.

## Open / in progress (`plans/`)

| Plan | Topic | State |
| --- | --- | --- |
| [BRIDGE_ONBOARDING](BRIDGE_ONBOARDING.md) | A plain Bridge menu and a setup window on first start: iPhone app, CAD plugins, connection | Released as 1.2.1; iPhone check and first Sparkle update open |

## Implemented (`plans/done/`)

| Plan | Topic | Done |
| --- | --- | --- |
| [PROOF_OF_CONCEPT](done/PROOF_OF_CONCEPT.md) | iPhone → Bridge → FreeCAD proof of concept, software-only | 2026-06 |
| [IPHONE_CONTROL_UX](done/IPHONE_CONTROL_UX.md) | iPhone steering as a 3D mouse: velocity protocol v1, grip zones, one-handed grab and turn, standard views and snapping with haptic feedback | 2026-12 |
| [RHINO_RECEIVER](done/RHINO_RECEIVER.md) | Rhino 8 and 9 for Mac as a second receiver: a RhinoCommon plugin on UDP 55733, the Bridge sending to both | 2026-12 |
| [THIN_RECEIVERS](done/THIN_RECEIVERS.md) | The CAD plugins only move and report the camera; the Bridge decides standard views and snapping (dwell, release cone) | 2026-12 |
| [RELEASE_1_0](done/RELEASE_1_0.md) | Release 1.0.0: GitHub release with the notarized Bridge and both plugins, TestFlight build 1, App Store listing draft | Done 2026-12-16 |
| [BRIDGE_INSTALLS_PLUGINS](done/BRIDGE_INSTALLS_PLUGINS.md) | Release 1.1.0: one `Gyroglide.dmg`; the Bridge carries the FreeCAD and Rhino plugins and installs or updates them | Done 2026-12-16 |

## Known open work without a plan yet

Named by the rules and documents that depend on it; each gets a plan file
here before it is started.

- **Checks per unit.** A `precommit`-style command for every unit, and a
  test coverage of the Bridge's frame codec; `app/` (`swift test`, steering only),
  `bridge/` (`swift test`, view logic and receiver codecs),
  `freecad/` (`freecad/tests/`) and `rhino/` (`dotnet test`) have tests (`AGENTS.md`
  §"Conventions shared by every unit of one stack", the area files'
  §"Tests").
- **One protocol definition.** The frame type is copied in `app/` and
  `bridge/` and re-implemented in `freecad/` and `rhino/`; a shared Swift package for the
  two Swift copies, and a contract test the Python side runs against the
  same sample frames (and the C# side too), would make drift fail a check
  instead of the view.
- **End-to-end test plans.** `app/e2e/` covers the App's screens; the
  Bridge has no `e2e/` yet, and the SPEC features of the Bridge and the
  plugin have no plan.

## The shape of a plan

A plan is `plans/<NAME>.md`, `NAME` in upper snake case naming the concern,
not the ticket. It has these sections:

```markdown
# <Title: what the plan delivers, as a sentence>

## Status

<First sentence: the actual implementation status, with a date.
Deviations from the plan, items the user descoped — each with the decision
that descoped it — and dated addenda once the plan is done. A duty the
work made necessary is never listed here as open (`AGENTS.md` §"Plan and
ADR rules").>

## Problem

<What is wrong or missing, with the measurement or the incident that says
so. Cite the report, the log line, the number.>

## Goal

<What is true when the plan is done, stated so that it can be checked.>

## Approach

<The chosen approach and the alternatives that were considered, with the
reason each was rejected. A decision this section makes that meets the ADR
bar gets its ADR; the plan cites it.>

## Phases

<One subsection per phase, each with a Definition of Done that a reader can
verify. Sized to be productive but focused: big enough to get somewhere,
small enough not to lose the thread.>

## Risks

<What could go wrong while this is built or once it ships, and what
mitigates it. Where the dossier is maintained, each row this plan adds to
or removes from its risk register (`docs/DOSSIER.md` §10).>

## Open questions

<What has to be decided by the user before or during the work.>
```
