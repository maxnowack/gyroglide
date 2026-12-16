# Gyroglide

**Your iPhone as a 3D mouse for CAD.** Hold the screen and turn the phone,
and the model in FreeCAD or Rhino turns with it. Drag to pan, swipe to
zoom, double-tap to fit, and snap to the standard views with a click you
can feel. One hand, no extra hardware.

- **Works with** FreeCAD and Rhino 8 and 9 on macOS.
- **Six degrees of freedom:** rotate on all three axes, pan both ways,
  zoom.
- **Feels right:** the model follows the phone in screen space, with no
  gimbal lock and nothing that springs back; it snaps onto front, top,
  isometric and the other standard views, and the phone ticks when you
  reach one.
- **Private by design:** everything stays on your Wi-Fi; no account, no
  cloud, no tracking (`docs/PRIVACY.md`).

```text
iPhone App ──Wi-Fi──▶ Gyroglide Bridge (Mac menu bar) ─┬─▶ FreeCAD plugin
                                                       └─▶ Rhino plugin
```

## Install

1. **iPhone:** join the beta at [testflight.apple.com/join/bvwsE1Rq](https://testflight.apple.com/join/bvwsE1Rq) and install
   **Gyroglide** through TestFlight.
2. **Mac:** download `Gyroglide-Bridge.zip` from the
   [latest release](https://github.com/maxnowack/gyroglide/releases/latest),
   unzip it, move the Bridge to Applications and open it.
3. **CAD app:** from the same release, `Gyroglide-FreeCAD.zip` (copy two
   files into FreeCAD's macro folder and run the macro) or
   `Gyroglide-Rhino.zip` (drag `Gyroglide.rhp` onto Rhino).
4. Open the App: its setup guide finds your Mac.

Step by step, with troubleshooting: [`docs/INSTALL.md`](docs/INSTALL.md).
Requirements: macOS 26.5 or later, iOS 18.6 or later, FreeCAD, or Rhino 8
(SR19 or later) or Rhino 9 for Mac.

## Build from source

You need Xcode, and the .NET SDK for the Rhino plugin.

| Part | How |
| --- | --- |
| Bridge | Open `bridge/GyroGlide Bridge.xcodeproj` and run (⌘R). Without a phone, pick *Sine Rx* or *Orbit+Pan* in its menu and the view moves. |
| FreeCAD plugin | Run `freecad/Gyroglide.FCMacro` from **Macro → Macros…**; run it again to stop. |
| Rhino plugin | `dotnet build -c Release Gyroglide.Rhino.slnx` in `rhino/`, then drag `src/Gyroglide.RhinoPlugin/bin/Release/net7.0/Gyroglide.rhp` onto Rhino. |
| App | Open `app/GyroGlide.xcodeproj` and run on a physical iPhone (the simulator has no motion sensors). |
| Release assets | `scripts/release.sh <out-dir>` (`docs/RELEASE.md`). |

Diagnostics: the Bridge menu's *Debug Panel*, `status()`, `debug()` and
`tail_log()` in FreeCAD's Python console, and the `Gyroglide` command in
Rhino.

## Repository layout

| Path | What it is |
| --- | --- |
| `app/` | Gyroglide App: iOS, Swift/SwiftUI |
| `bridge/` | Gyroglide Bridge: macOS menu bar app, Swift/AppKit |
| `freecad/` | FreeCAD plugin: `gyroglide_freecad.py` and the macro `Gyroglide.FCMacro` |
| `rhino/` | Rhino plugin: C# RhinoCommon, `Gyroglide.rhp` for Rhino 8 and 9 for Mac |
| `scripts/` | `release.sh`, which builds the release assets |
| `marketing/` | The App Store listing: texts and screenshots (`marketing/README.md`) |
| `docs/` | The living documents (below) and the decision records in `docs/adr/` |
| `plans/` | Open plans and, in `plans/done/`, implemented ones |

## Where to find what

| Question | Document |
| --- | --- |
| How do I install and troubleshoot it? | `docs/INSTALL.md` |
| What does it do, and what counts as working? | `docs/SPEC.md` |
| How is it built: components, ports, the frame format, trust? | `docs/ARCHITECTURE.md` |
| Why is it built that way? | `docs/adr/` |
| How do the screens look? | `docs/DESIGN.md` |
| How is it versioned and released? | `docs/RELEASE.md` |
| What happens to my data? | `docs/PRIVACY.md` |
| How do people and agents work on it? | `AGENTS.md`, and the `AGENTS.md` of each unit |
| What is planned? | `plans/README.md` |

## Known limitations

- macOS only, and only FreeCAD and Rhino; another CAD app needs its own
  plugin. With both running, both views move.
- No authentication: anyone on the local network can send motion to the
  Bridge (`docs/ARCHITECTURE.md` §"Trust boundaries"). Use it on a network
  you trust.
- Networks that isolate devices from each other (guest Wi-Fi) block it.

## Legal

Gyroglide is released under the MIT License (`LICENSE`).

FreeCAD, Rhino, macOS and iPhone are trademarks of their respective
owners. 3Dconnexion, SpaceMouse, SpaceNavigator, 3DxWare and CadMouse are
trademarks of 3Dconnexion SE; this project does not use, emulate or
integrate with 3Dconnexion hardware or software.
