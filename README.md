<p align="center">
  <img src="marketing/readme/icon.png" width="128" height="128" alt="Gyroglide app icon">
</p>

<h1 align="center">Gyroglide</h1>

<p align="center">
  <b>Your iPhone is now a 3D mouse for CAD.</b><br>
  Turn your phone, and your model in FreeCAD or Rhino turns with it.
</p>

<p align="center">
  <a href="https://testflight.apple.com/join/bvwsE1Rq"><img src="https://img.shields.io/badge/iPhone-Join_the_beta-5c9eff?style=for-the-badge&logo=apple&logoColor=white" alt="Join the iPhone beta on TestFlight"></a>
  <a href="https://github.com/maxnowack/gyroglide/releases/latest"><img src="https://img.shields.io/badge/Mac-Download-1c2130?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a>
</p>

<p align="center">
  <img src="marketing/readme/screenshots.png" alt="Gyroglide on the iPhone next to a model in FreeCAD: turn, snap to standard views, pan and zoom, automatic setup, private by design">
</p>

---

A 3D mouse makes CAD feel physical, but it is one more gadget on your desk.
You already carry a better one. Gyroglide uses the motion sensors in your
iPhone so you can **grab your model and turn it in your hand**, without a
cable, a dongle or a driver.

## Why you'll like it

|  |  |
| --- | --- |
| 🔄 **Turn it like you're holding it** | Rest your thumb on the screen and turn the phone. The model follows on all three axes, upside down included, with nothing that springs back. |
| 🎯 **Snap to the views you need** | Near front, top, side or isometric, your phone gives a little tick. Let go and the view lands exactly. Or jump straight there from the cube menu. |
| 👍 **One hand, every move** | Drag to pan, swipe to zoom, double-tap to fit the whole model. Your other hand stays on the mouse. |
| ⚡️ **Set up in minutes** | A tiny menu bar app on your Mac and a plugin for your CAD app. The iPhone app finds your Mac by itself. |
| 🔒 **Private by design** | Everything stays on your Wi-Fi. No account, no cloud, no tracking. [Privacy policy](docs/PRIVACY.md) |
| 💸 **Free and open source** | MIT-licensed. Nothing to buy, nothing to subscribe to. |

## Get started

1. **On your iPhone:** [join the beta on TestFlight](https://testflight.apple.com/join/bvwsE1Rq) and install Gyroglide.
2. **On your Mac:** [download Gyroglide Bridge](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-Bridge.zip), unzip it and drag it to Applications.
3. **In your CAD app:** add the plugin for
   [FreeCAD](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-FreeCAD.zip) or
   [Rhino](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-Rhino.zip).

Then open the app on your iPhone. Its setup guide walks you through the
rest. Stuck? The [install guide](docs/INSTALL.md) has every step and a
troubleshooting table.

**Works with** FreeCAD and Rhino 8 & 9 on a Mac with macOS 26.5 or later,
and any iPhone with iOS 18.6 or later on the same Wi-Fi.

## Questions

<details>
<summary><b>Do I need a 3D mouse or any other hardware?</b></summary>

No. Your iPhone and your Mac are all it takes.
</details>

<details>
<summary><b>Does it work on Windows, or with other CAD apps?</b></summary>

Not yet: Gyroglide runs on macOS with FreeCAD and Rhino today. Other CAD
apps need their own small plugin. Tell us which one you'd like in an
[issue](https://github.com/maxnowack/gyroglide/issues).
</details>

<details>
<summary><b>Does my motion data leave my network?</b></summary>

Never. The phone talks only to the Bridge on your Mac, over your Wi-Fi,
and nothing is recorded. Use it on a network you trust: anyone on the same
network could send motion to the Bridge.
</details>

<details>
<summary><b>What does it cost?</b></summary>

Nothing. Gyroglide is open source under the MIT License.
</details>

## For developers

Gyroglide has four parts: the iPhone app (Swift/SwiftUI), the Bridge, a
macOS menu bar app that relays the motion (Swift/AppKit), and one plugin
per CAD app (Python for FreeCAD, C# for Rhino).

```text
iPhone App ──Wi-Fi──▶ Gyroglide Bridge (Mac menu bar) ─┬─▶ FreeCAD plugin
                                                       └─▶ Rhino plugin
```

<details>
<summary><b>Build from source</b></summary>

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
</details>

<details>
<summary><b>Repository layout and documentation</b></summary>

| Path | What it is |
| --- | --- |
| `app/` | Gyroglide App: iOS, Swift/SwiftUI |
| `bridge/` | Gyroglide Bridge: macOS menu bar app, Swift/AppKit |
| `freecad/` | FreeCAD plugin: `gyroglide_freecad.py` and the macro `Gyroglide.FCMacro` |
| `rhino/` | Rhino plugin: C# RhinoCommon, `Gyroglide.rhp` for Rhino 8 and 9 for Mac |
| `scripts/` | `release.sh`, which builds the release assets |
| `marketing/` | The App Store listing and this page's images (`marketing/README.md`) |
| `docs/` | The living documents (below) and the decision records in `docs/adr/` |
| `plans/` | Open plans and, in `plans/done/`, implemented ones |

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

Known limitations: macOS only, FreeCAD and Rhino only (with both running,
both views move); no authentication on the local network
(`docs/ARCHITECTURE.md` §"Trust boundaries"); networks that isolate
devices from each other, such as guest Wi-Fi, block it.
</details>

## License

Gyroglide is released under the [MIT License](LICENSE).

<sub>FreeCAD, Rhino, macOS and iPhone are trademarks of their respective
owners. 3Dconnexion, SpaceMouse, SpaceNavigator, 3DxWare and CadMouse are
trademarks of 3Dconnexion SE; Gyroglide does not use, emulate or integrate
with 3Dconnexion hardware or software.</sub>
