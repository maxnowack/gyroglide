# Release 1.0.0: GitHub Releases for the Mac side, TestFlight for the App

## Status

**2026-12-16: Implemented; done.** The tag `v1.0.0` and `main` are pushed
and the GitHub release "Gyroglide 1.0.0" lists the three zips (the user
said "Ja"). The repository stays private until the user switches it; that
step is the user's, and until then the `latest/download` links resolve
for nobody else. Done: every unit is 1.0.0; the App is TestFlight-ready and
build 1.0.0 (1) is uploaded to App Store Connect; the Bridge zip is
notarized and stapled (`spctl`: accepted, Notarized Developer ID); the
three zips were unpacked as a download would be and the released Bridge
drove FreeCAD through the zipped macro (detent, snap and exit reported);
the Rhino zip holds the same `.rhp` that was verified in Rhino (identical
hash). The listing (texts, categories, privacy URL, five 6.9" screenshots)
is uploaded to App Store Connect as a draft, not submitted. The internal TestFlight
group "Internal" (all builds) exists with the account holder invited by
email, as the user asked; build 1 carries the "What to Test" notes. Addendum 2026-12-16: the
user had the repository made public (history scanned for keys first,
none found) and asked for external testing: the external group "Public"
has the public link https://testflight.apple.com/join/bvwsE1Rq, linked
from the README and `docs/INSTALL.md`; build 1 is in it and submitted to
beta app review, with the review contact and feedback address copied
from CatchFlights at the user's word. README,
`docs/INSTALL.md`, `docs/PRIVACY.md`, `docs/RELEASE.md` and ADR 0011 are
written.

Decisions on the way: the user confirmed the plan ("Ja, starten"), chose
1.0.0 for every unit, the existing Icon Composer icon, a public
repository, and an upload by the agent. The user registered
`dev.nowack.gyroglide`; the Bridge follows as `dev.nowack.gyroglide.bridge`.
"GyroGlide" was taken as a store name, so the listing is "Gyroglide: 3D
Mouse for CAD", chosen for search as the user asked. The user asked for
marketing screenshots and store texts after the CatchFlights example;
they are in `marketing/`. The App Store Connect API key is the team key
CatchFlights uses (the user pointed there). The user decided against the
Mac App Store for the Bridge ("kein mac appstore", ADR 0011). Deviation:
the key may not use Xcode's cloud signing, so the App is signed with the
local distribution certificate and a `fastlane sigh` profile
(`docs/RELEASE.md`). A truncated text in the setup guide's gesture page,
found while capturing, was fixed.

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
