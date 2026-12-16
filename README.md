<div align="center">

<img src="marketing/readme/icon.png" width="112" height="112" alt="Gyroglide icon">

# Gyroglide

**Use your iPhone as a 3D mouse for FreeCAD and Rhino on the Mac.**<br>
Turn the phone, the model turns. Free and open source.

<a href="https://testflight.apple.com/join/bvwsE1Rq"><img src="marketing/readme/button-iphone.png" height="60" alt="iPhone App: join the beta on TestFlight"></a>&nbsp;
<a href="https://github.com/maxnowack/gyroglide/releases/latest"><img src="marketing/readme/button-mac.png" height="60" alt="Mac and CAD plugins: download from GitHub"></a>

<br>

<img src="marketing/readme/hero.png" alt="The Gyroglide iPhone app in front of a 3D model in FreeCAD on a Mac">

</div>

## What it does

Gyroglide turns the iPhone you already own into a wireless 3D mouse
(a SpaceMouse alternative) for CAD on macOS.

- **Orbit:** hold the screen and turn your phone. The model follows on all three axes.
- **Pan and zoom:** drag with your thumb to pan, swipe to zoom, double-tap to fit.
- **Standard views:** front, top, side and isometric snap into place with a haptic tick.
- **No extra hardware:** no account, no cloud. Everything stays on your Wi-Fi.

## Supported CAD software

| CAD app | Platform | Status |
| --- | --- | --- |
| **FreeCAD** | macOS | ✅ Supported |
| **Rhino 8 & 9** | macOS | ✅ Supported |
| Your CAD app? | | [Contributions welcome](#contributing) |

Requires a Mac with macOS 26.5 or later and an iPhone with iOS 18.6 or later.

## How it works

```text
iPhone app  ──Wi-Fi──▶  Gyroglide Bridge (Mac menu bar)  ──▶  plugin in FreeCAD or Rhino
```

1. **iPhone:** install the app from [TestFlight](https://testflight.apple.com/join/bvwsE1Rq).
2. **Mac:** download [Gyroglide Bridge](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-Bridge.zip) and move it to Applications.
3. **CAD app:** add the plugin for [FreeCAD](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-FreeCAD.zip) or [Rhino](https://github.com/maxnowack/gyroglide/releases/latest/download/Gyroglide-Rhino.zip).

The app's setup guide walks you through the rest. Details and
troubleshooting: [install guide](docs/INSTALL.md).

## Contributing

Contributors are welcome: a plugin for another CAD app, a fix, an idea.
Open an [issue](https://github.com/maxnowack/gyroglide/issues) or a pull
request. How the parts fit together is in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), the working rules are in
[AGENTS.md](AGENTS.md).

<details>
<summary>Build from source</summary>

| Part | Path | How |
| --- | --- | --- |
| iPhone app | `app/` | Open `GyroGlide.xcodeproj`, run on an iPhone |
| Bridge | `bridge/` | Open `GyroGlide Bridge.xcodeproj`, run |
| FreeCAD plugin | `freecad/` | Run `Gyroglide.FCMacro` from **Macro → Macros…** |
| Rhino plugin | `rhino/` | `dotnet build -c Release Gyroglide.Rhino.slnx`, drag `Gyroglide.rhp` onto Rhino |

</details>

<details>
<summary>Documentation</summary>

| Question | Document |
| --- | --- |
| How do I install it? | [docs/INSTALL.md](docs/INSTALL.md) |
| What does it do? | [docs/SPEC.md](docs/SPEC.md) |
| How is it built? | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), decisions in [docs/adr/](docs/adr/) |
| How do the screens look? | [docs/DESIGN.md](docs/DESIGN.md) |
| How is it released? | [docs/RELEASE.md](docs/RELEASE.md) |
| What happens to my data? | [docs/PRIVACY.md](docs/PRIVACY.md) |
| What is planned? | [plans/README.md](plans/README.md) |
| App Store texts and images | [marketing/README.md](marketing/README.md) |
</details>

## License

MIT © 2026 [Max Nowack](https://github.com/maxnowack). See [LICENSE](LICENSE).

<sub>FreeCAD, Rhino, macOS and iPhone are trademarks of their respective
owners. SpaceMouse is a trademark of 3Dconnexion SE; Gyroglide is not
affiliated with 3Dconnexion.</sub>
