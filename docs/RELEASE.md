# Release

This document owns how each unit is versioned, released and rolled back,
and the release checklist. It describes the procedure; the rules it
satisfies are in `docs/ARCHITECTURE_PRINCIPLES.md` §"Release and
versioning". A release is performed by following this document, and a step
it lacks is added in the release that needed it.

Gyroglide ships through two channels
(`docs/adr/0011-the-mac-side-ships-as-github-release-assets-and-the-app-through-testflight.md`):
the Bridge and both plugins as assets of a GitHub release, the App
through TestFlight. Users install from `docs/INSTALL.md`.

## Versioning

- **The protocol** is the surface the units share: Gyroglide Motion
  Protocol, version field `version` in every frame
  (`docs/ARCHITECTURE.md` §"Contracts"). A change that is not additive
  bumps it, and every unit ships it together.
All four units carry one version, `MAJOR.MINOR.PATCH`, and the release
tag is `v<version>`. A unit that did not change still carries the new
number, so a user never has to match versions across parts.

- **App** and **Bridge**: `MARKETING_VERSION` in each Xcode project. The
  App's `CURRENT_PROJECT_VERSION` is the build number, raised for every
  upload to App Store Connect. The Bridge's is
  `MAJOR*10000 + MINOR*100 + PATCH` (1.2.0 → 10200), because Sparkle
  compares it to decide what is newer; `scripts/release.sh` refuses any
  other (`docs/adr/0013-the-bridge-updates-itself-with-sparkle.md`).
- **FreeCAD plugin**: `__version__` in `freecad/gyroglide_freecad.py`,
  shown in its load message and in `status()`.
- **Rhino plugin**: `<Version>` in
  `rhino/src/Gyroglide.RhinoPlugin/Gyroglide.RhinoPlugin.csproj`. The
  RhinoCommon version it references sets the oldest Rhino that loads it
  (`rhino/AGENTS.md` §"Toolchain"); raising it is named in the release
  notes.

## Review

A single-person project: the user reviews the change in the session and
on the commit. What a reviewer checks beyond the builds: the plan's
Definitions of Done, the living documents the change touched, the ADR when
the change contains a decision, and that every unit still agrees on the
protocol.

## Release procedure

What it needs: the Developer ID and Apple Distribution certificates in
the keychain, the Sparkle update key in the login keychain (account
`gyroglide`; restore it from the 1Password item "Gyroglide Sparkle update
key" with Sparkle's `generate_keys --account gyroglide -f <file>`), the .NET SDK, `gh` signed in, `fastlane`, and the team's App
Store Connect API key (key id, issuer id and the `.p8` file). The key has
no permission for Xcode's cloud signing, so the App is signed with the
local Apple Distribution certificate and an App Store profile that
`fastlane sigh` creates with the key.

1. Bump the version in every unit (§"Versioning") and commit.
2. Build `Gyroglide.dmg` (the Bridge with both plugins inside) and the
   signed Sparkle feed `appcast.xml`, with the
   API key in the environment so it is notarized. It needs Rhino 8 or 9
   installed, for its `yak`:
   `ASC_KEY_PATH=… ASC_KEY_ID=… ASC_ISSUER_ID=… scripts/release.sh <out>`,
   run under one `op run` so that 1Password asks once. `<out>` lies
   outside the repository. The script stops if notarization fails.
3. Open `<out>/Gyroglide.dmg`, install the Bridge the way
   `docs/INSTALL.md` says, let it install the plugins, and drive FreeCAD
   and Rhino through it.
4. Raise `CURRENT_PROJECT_VERSION` if this version was uploaded before.
   Archive the App:
   `xcodebuild -project app/GyroGlide.xcodeproj -scheme GyroGlide -configuration Release -destination 'generic/platform=iOS' -archivePath <out>/App.xcarchive archive`.
   Create the profile once per certificate:
   `fastlane sigh --api_key_path <key.json> -a dev.nowack.gyroglide -q gyroglide-appstore.mobileprovision`.
   Export and upload with `xcodebuild -exportArchive`, export options
   `method` `app-store-connect`, `destination` `upload`, `signingStyle`
   `manual`, the profile `dev.nowack.gyroglide AppStore`, and the API key
   (`-authenticationKeyPath`, `-authenticationKeyID`,
   `-authenticationKeyIssuerID`).
5. Push `main` and the tag `v<version>`, then
   `gh release create v<version> <out>/Gyroglide.dmg <out>/appcast.xml`; a
   release without its `appcast.xml` stops every Bridge from seeing
   later ones with notes written
   from the commits since the last tag.
6. Upload the listing from `marketing/` (`marketing/README.md`) with
   `fastlane deliver --metadata_path … --screenshots_path …
   --skip_binary_upload true --submit_for_review false`. A version that
   has never had review details makes `deliver` fail with "No data";
   create the empty review detail on the version first.
7. In App Store Connect, add the build to the TestFlight group once it
   has processed, with `marketing/appstore/testflight_what_to_test.txt`
   as its notes.

## Rollback procedure

- **Mac assets:** mark the bad GitHub release as a pre-release or delete
  it, so `releases/latest` points at the previous one again; users
  reinstall from there. There is no persistent state to migrate.
- **App:** expire the build in TestFlight; testers fall back to the
  previous build they still have, or get the next one.

## Release checklist

Starts from `AGENTS.md` §"Before reporting done" and adds:

1. Every end-to-end test plan in every unit's `e2e/` executed, outcomes
   recorded.
2. The changelog written or generated, and read.
3. The version bumped per the rules above; a protocol change shipped in
   every unit at once.
4. The rollback procedure confirmed to apply to this release.
