# 0001 – The project keeps no technical dossier

- Status: accepted
- Date: 2026-12-10

## Context

The agents-template ships a technical dossier (`docs/DOSSIER.md`): an index
over the living documents plus the sections nothing else owns — restore
drills, access reviews, a risk register — each with a `Last verified` line.
It pays off when a due diligence or a certification audit is likely, and
only if it starts on day one, because those sections cannot be back-filled.

Gyroglide is a personal proof of concept: an iOS app, a macOS menu bar app
and a FreeCAD macro that talk over the local network. It has no server, no
accounts, no stored personal data and no operational footprint; no due
diligence or audit is in sight.

## Decision

We do not maintain a technical dossier. `docs/DOSSIER.md` is not adopted
and has no row in the ownership map in `AGENTS.md`. The living documents,
the ADRs and the plans are the technical documentation. Should a due
diligence or certification become likely, adopting the dossier is a new
ADR, and reconstructing the sections that were not kept is the accepted
price.

## Consequences

Nothing to maintain beyond the living documents. Decision history,
architecture and specification are still kept because the other rules
require them; the evidence trail (drills, reviews, verified dates) is not.
The release checklist in `docs/RELEASE.md` carries no dossier pass.
