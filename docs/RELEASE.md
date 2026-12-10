# Release

This document owns how each unit is versioned, released and rolled back,
and the release checklist. It describes the procedure; the rules it
satisfies are in `docs/ARCHITECTURE_PRINCIPLES.md` §"Release and
versioning". A release is performed by following this document, and a step
it lacks is added in the release that needed it.

Gyroglide has not been released. Every unit is built from source and run
locally; there is no distribution channel yet (no TestFlight, no
notarised Bridge, no FreeCAD addon listing).

## Versioning

- **The protocol** is the surface the three units share: Gyroglide Motion
  Protocol, version field `version` in every frame
  (`docs/ARCHITECTURE.md` §"Contracts"). A change that is not additive
  bumps it, and all three units ship it together.
- **App** and **Bridge**: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`
  in each Xcode project, bumped by hand. Both are `1.0` today.
- **Plugin**: no version yet; it is the file at the commit it was copied
  from.

## Review

A single-person project: the user reviews the change in the session and
on the commit. What a reviewer checks beyond the builds: the plan's
Definitions of Done, the living documents the change touched, the ADR when
the change contains a decision, and that the three units still agree on
the protocol.

## Release procedure

Not defined until the first distribution channel is chosen. Today a "release"
is:

1. Build and run the Bridge from `bridge/` and the App on a physical iPhone
   from `app/`.
2. Run `freecad/Gyroglide.FCMacro` in FreeCAD.
3. Walk the acceptance criteria in `docs/SPEC.md`.

## Rollback procedure

Check out the previous commit and rebuild the unit; there is no persistent
state to migrate.

## Release checklist

Starts from `AGENTS.md` §"Before reporting done" and adds:

1. Every end-to-end test plan in every unit's `e2e/` executed, outcomes
   recorded.
2. The changelog written or generated, and read.
3. The version bumped per the rules above; a protocol change shipped in all
   three units at once.
4. The rollback procedure confirmed to apply to this release.
