# The Bridge welcomes its user

## Status

**In progress (2026-12-16): released as 1.2.0** (tag `v1.2.0`, GitHub
release with `Gyroglide.dmg` and `appcast.xml`, published at the user's
word "Ja, veröffentlichen"); the feed answers at
`releases/latest/download/appcast.xml`. Done: the plain menu, the setup window (looked at
rendered on all four pages, `bridge/e2e/setup.md`), the accent taken from
the icon, Sparkle with a daily check and **Check for Updates…**, the
release script writing a signed `appcast.xml` (signature verified with
`sign_update --verify`), ADR 0013. The update key is backed up in 1Password
("Gyroglide Sparkle update key", vault Employee). Open: the menu and the
"none found" branch are not yet seen; a real update can first be watched
from 1.2.0 to the next release. The user asked for it on 2026-12-16 after
seeing the 1.1.0 menu ("sieht zu technisch aus … Beim ersten Start muss
nochmal ein Wizard kommen") and confirmed this plan with "Ja, Plan anlegen
und umsetzen".

*Addendum 2026-12-19: released as 1.2.1* (tag `v1.2.1`, GitHub release
with `Gyroglide.dmg` and `appcast.xml`, at the user's word "Release 1.2.1,
ohne App"; Bridge and plugins only, the App unchanged while in review).
The user reported the Bridge not showing a connected iPhone: the App sends
only while its screen is touched, so an idle phone looked absent. The
menu's waiting line now asks to touch the screen, and the setup window's
Connect page keeps "connected" after the first frame. The menu was seen
in both states and the Connect page latching was checked with a debug
build and frames sent with `nc`; a check with the real iPhone and the
first Sparkle update from 1.2.0 are still open. Presence without a touch
(an App heartbeat) is a protocol change and not part of this plan.

## Goal

Someone who downloads `Gyroglide.dmg` understands within a minute what
Gyroglide needs — the iPhone app, the Bridge, a plugin in FreeCAD or
Rhino — and gets each piece set up, without reading a guide. The Bridge's
menu speaks to that person, not to a developer.

## Design

### Menu

| Today | New |
| --- | --- |
| "Status: apiRunning", "iPhone: waiting… (0 frames)" | One line: "iPhone connected", "Waiting for your iPhone", "Test motion: …", or "Another Gyroglide Bridge is running" |
| Zero, Sine Rx, Orbit+Pan, iPhone [active], CAD App Output | Under **Advanced**, with the Debug Panel and the plugin versions |
| A "CAD Plugins" section with checkmarks | Only lines that need an action: "Install FreeCAD Plugin…", "Update Rhino 9 Plugin…" |
| "Launch at Login: Off" | "Open at Login", a checkmark item |
| — | "Set Up Gyroglide…" reopens the setup window |
| Quit | "Quit Gyroglide Bridge" (⌘Q) |

### Setup window

Opens on the first start of a Bridge that has never finished it; the menu
reopens it. Four pages, Back and Continue at the bottom:

1. **Welcome** — iPhone → Bridge → CAD app, one sentence each.
2. **iPhone** — a QR code for the TestFlight link and the link itself.
3. **CAD app** — each FreeCAD and Rhino found, with its plugin's state and
   one **Install Plugins** button; with none found: "Gyroglide works with
   FreeCAD and Rhino for now", links to both, and "Pull requests for
   other CAD apps are welcome" with the repository link.
4. **Connect** — "Open Gyroglide on your iPhone and choose this Mac";
   turns into a check once frames arrive. "Open at Login" toggle. Done.

The Connect page offers **Open Gyroglide Bridge at login** (the user
asked for it on 2026-12-16) as a switch with one line of why; macOS
registers the login item only when the user turns it on.

### Updates with Sparkle

The user asked on 2026-12-16 for updates through Sparkle. Sparkle 2 is
added as a Swift package; the Bridge checks once a day and offers a new
version in Sparkle's standard window, and the menu gets **Check for
Updates…**. The feed is `appcast.xml`, a release asset like the disk image,
so `releases/latest/download/appcast.xml` always names the newest
release. Updates are signed with an EdDSA key: its public half is in the
Bridge's Info.plist, its private half in the release Mac's keychain (and a
backup the user keeps). `scripts/release.sh` signs the disk image and
writes the appcast. This is a new framework and a new update channel, so
it gets an ADR.

After the setup has been finished once, a new Bridge version with older
plugins keeps the existing one-time alert.

## Phases and Definition of Done

1. **Menu** — every row above; in daily use the menu shows at most five
   lines above Advanced.
2. **Setup window** — opens on first start, detects FreeCAD, Rhino and
   neither (checked against a temporary home with `PluginInstaller`),
   installs plugins inline, shows the check when the iPhone sends.
3. **Updates** — Sparkle added; a 1.2.0 Bridge sees a test appcast with a
   newer version and offers it; the release script writes and signs the
   appcast; ADR written.
4. **Docs and check** — `docs/DESIGN.md`, `docs/SPEC.md`,
   `docs/INSTALL.md`, a Bridge end-to-end plan in `bridge/e2e/`; build
   without new warnings, `swift test` green; the user looks at menu and
   setup window (the menu bar is out of reach for the agent's tools).

Release as 1.2.0 only on the user's word.
