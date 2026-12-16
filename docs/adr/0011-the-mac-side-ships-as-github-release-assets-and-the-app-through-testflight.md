# 0011 – The Mac side ships as GitHub release assets, and the App through TestFlight

- Status: accepted; the three zips superseded by [0012](0012-the-bridge-carries-and-installs-the-cad-plugins.md) (one `Gyroglide.dmg`)
- Date: 2026-12-16

## Context

Until 1.0.0, every part of Gyroglide was built from source: the App from
Xcode onto a phone, the Bridge from Xcode, the Rhino plugin with the .NET
SDK. Nobody but the developer could install it. The first release needs a
channel for each part that a user without developer tools can follow,
and that the App's setup guide can link to.

Alternatives considered:

- **Mac App Store for the Bridge.** Possible: sandboxed, the Bridge needs
  only the standard network server and client entitlements, and its log
  moves into its container. Rejected by the user on 2026-12-16 ("kein
  mac appstore"): it adds a sandbox migration and an App Review, and the
  plugins would still come from GitHub, which the store cannot deliver.
- **Homebrew cask, FreeCAD Addon Manager, Rhino package manager (Yak).**
  Each is a further listing to maintain and review; worth it once there
  are users asking for it, not for the first release.
- **An installer package (`.pkg`).** Rejected: the Bridge is one app with
  nothing to place outside its bundle; a drag to Applications is enough.

## Decision

- The Bridge, the FreeCAD plugin and the Rhino plugin are assets of a
  GitHub release of this repository, which is public. The Bridge is
  signed with Developer ID, uses the hardened runtime, and is notarized
  and stapled; the plugins are plain zips.
- The assets keep the same names in every release
  (`Gyroglide-Bridge.zip`, `Gyroglide-FreeCAD.zip`, `Gyroglide-Rhino.zip`),
  so `releases/latest` and `docs/INSTALL.md` stay right without an App
  update.
- The App is distributed through TestFlight, as `dev.nowack.gyroglide`.
- `scripts/release.sh` builds the three assets; `docs/RELEASE.md` owns
  the procedure.

## Consequences

- A user installs without Xcode or the .NET SDK, and the setup guide can
  link to real pages.
- Gatekeeper accepts the Bridge only while it is notarized: every release
  is notarized, and that needs an App Store Connect API key.
- Plugins are installed by hand, once per release; ADR 0010 keeps them
  thin so that a release rarely has to change them.
- Making the repository public publishes its history, plans and ADRs.
