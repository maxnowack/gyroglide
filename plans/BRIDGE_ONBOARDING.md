# The Bridge welcomes its user

## Status

**In progress (2026-12-16).** The user asked for it on 2026-12-16 after
seeing the 1.1.0 menu ("sieht zu technisch aus … Beim ersten Start muss
nochmal ein Wizard kommen") and confirmed this plan with "Ja, Plan anlegen
und umsetzen".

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

After the setup has been finished once, a new Bridge version with older
plugins keeps the existing one-time alert.

## Phases and Definition of Done

1. **Menu** — every row above; in daily use the menu shows at most five
   lines above Advanced.
2. **Setup window** — opens on first start, detects FreeCAD, Rhino and
   neither (checked against a temporary home with `PluginInstaller`),
   installs plugins inline, shows the check when the iPhone sends.
3. **Docs and check** — `docs/DESIGN.md`, `docs/SPEC.md`,
   `docs/INSTALL.md`, a Bridge end-to-end plan in `bridge/e2e/`; build
   without new warnings, `swift test` green; the user looks at menu and
   setup window (the menu bar is out of reach for the agent's tools).

Release as 1.2.0 only on the user's word.
