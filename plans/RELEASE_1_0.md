# Release 1.0.0: GitHub Releases for the Mac side, TestFlight for the App

## Status

**2026-12-16: In progress; nothing is published yet.** The plan was
confirmed by the user ("Ja, starten") with these decisions: the repository
becomes public (the user switches it), every unit is versioned 1.0.0, the
existing Icon Composer icon (`AppIcon.icon`) is used, and the agent
uploads to TestFlight and notarizes the Bridge with an App Store Connect
API key from 1Password. The user creates the App Store Connect app record
and names the 1Password item. The user registered the bundle identifier
`dev.nowack.gyroglide`, which replaces `de.unsou.GyroGlide`; "GyroGlide" is
taken as a store name, so the record is named for search ("Gyroglide: 3D
Mouse for CAD", the user asked for a search-friendly name) while the home
screen shows "Gyroglide".

## Goal

Someone who is not the developer can install Gyroglide without Xcode, the
.NET SDK or a checkout: the Bridge, the FreeCAD plugin and the Rhino plugin
from a GitHub release, the App from TestFlight, each with a short guide.

## Decisions

- **Channels.** The Bridge and both plugins are assets of a GitHub release
  of this repository, which becomes public; the App goes to TestFlight.
  Recorded in `docs/adr/0011-the-mac-side-ships-as-github-release-assets-and-the-app-through-testflight.md`.
- **Bridge.** A Release build signed with the Developer ID certificate,
  hardened runtime, notarized and stapled, shipped as a zip made with
  `ditto`. No installer: the app is dragged to Applications.
- **Plugins.** The FreeCAD plugin is a zip of `Gyroglide.FCMacro` and
  `gyroglide_freecad.py`; the Rhino plugin a zip of `Gyroglide.rhp`. Both
  carry a short `README.txt`. No FreeCAD addon listing and no Rhino
  package (Yak) yet.
- **Stable asset names.** The assets have no version in their name
  (`Gyroglide-Bridge.zip`, `Gyroglide-FreeCAD.zip`, `Gyroglide-Rhino.zip`),
  so the App's setup guide can link to `releases/latest/download/<name>`
  and stays right for every later release.
- **App.** iPhone only (`TARGETED_DEVICE_FAMILY = 1`): the App is
  portrait-only and built for one-handed use; an iPad build would have to
  support every orientation. Export compliance: no non-exempt encryption.
  A privacy manifest declares the one required-reason API it uses
  (`UserDefaults`) and no data collection.

## Phases

### Phase 1 — Release-ready projects

- Versions 1.0.0 (`MARKETING_VERSION`, Rhino `<Version>`, a FreeCAD
  `__version__`), build number 1.
- App: device family, `ITSAppUsesNonExemptEncryption`, `PrivacyInfo.xcprivacy`,
  `DownloadLinks` filled.
- **DoD:** the App and the Bridge build without new warnings, the orientation
  warning is gone; every unit's tests pass.

### Phase 2 — Packages

- `scripts/release.sh` builds the three zips into a directory outside the
  repository: the Bridge archived, exported with Developer ID, notarized
  and stapled; the Rhino plugin built in Release; the FreeCAD files copied.
- **DoD:** `spctl --assess` accepts the Bridge; the Bridge, the FreeCAD
  plugin and the Rhino plugin from the zips work with FreeCAD and Rhino on
  this Mac, driven through the Bridge.

### Phase 3 — Documentation

- `README.md` rewritten for users: what it is, install from the release,
  build from source, limitations.
- `docs/INSTALL.md` (new): the install and troubleshooting guide for the
  Bridge, FreeCAD, Rhino and the iPhone. `docs/PRIVACY.md` (new): the
  privacy policy TestFlight asks for. Both registered in `AGENTS.md`
  §"Living documents and their owners".
- `docs/RELEASE.md`: the real procedure and checklist. ADR 0011.
- **DoD:** every living document that owns something changed is updated;
  the setup-guide end-to-end plan passes on the simulator with the links.

### Phase 4 — Publish

- Push `main` and the tag `v1.0.0`, create the GitHub release with the three
  zips and release notes from the commit history.
- Archive the App and upload it to TestFlight with the API key.
- **DoD:** the release page lists the three assets and the
  `latest/download` links resolve once the repository is public; the build
  appears in App Store Connect. The user switches the repository to public
  and creates the app record; neither is done by the agent.

## Risks

- **Notarization credentials.** Notarizing needs the same API key as the
  upload; until the user names the 1Password item, Phase 2 stops at a
  signed, not notarized Bridge.
- **Quarantine.** A downloaded `.rhp` and `.py` carry the quarantine
  attribute; Rhino and FreeCAD load them as data, not as executables, so
  Gatekeeper does not block them. Verified in Phase 2 by installing from
  a quarantined copy.
