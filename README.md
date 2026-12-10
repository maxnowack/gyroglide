# Gyroglide

Gyroglide turns an iPhone into a motion controller for the 3D view in
**FreeCAD** on macOS: hold the screen, tilt the phone, and the camera
follows. It is a proof of concept and needs no 3Dconnexion hardware, no
virtual HID device and no entitlement
(`docs/adr/0002-freecad-is-driven-by-a-plugin-not-a-virtual-hid-device.md`).

```text
iPhone App ──UDP :55731──▶ Bridge (macOS menu bar) ──UDP 127.0.0.1:55732──▶ FreeCAD plugin
```

## Repository layout

| Path | What it is |
| --- | --- |
| `app/` | Gyroglide App — iOS, Swift/SwiftUI (`GyroGlide.xcodeproj`) |
| `bridge/` | Gyroglide Bridge — macOS menu bar app, Swift/AppKit (`GyroGlide Bridge.xcodeproj`) |
| `freecad/` | Gyroglide FreeCAD plugin — `gyroglide_freecad.py` and the macro `Gyroglide.FCMacro` |
| `docs/` | The living documents (below) and the decision records in `docs/adr/` |
| `plans/` | Open plans and, in `plans/done/`, implemented ones |

## Where to find what

| Question | Document |
| --- | --- |
| What does it do, and what counts as working? | `docs/SPEC.md` |
| How is it built — components, ports, the frame format, trust? | `docs/ARCHITECTURE.md` |
| Why is it built that way? | `docs/adr/` |
| How do screens look? | `docs/DESIGN.md` |
| How is it versioned and released? | `docs/RELEASE.md` |
| How do people and agents work on it? | `AGENTS.md`, and `app/`, `bridge/`, `freecad/` `AGENTS.md` per unit |
| What is planned? | `plans/README.md` |

## Run it

Requirements: a Mac on macOS 26.5 or later with Xcode and FreeCAD; an iPhone on the
same network for the real thing.

1. **Bridge.** Open `bridge/GyroGlide Bridge.xcodeproj` and run (⌘R). It
   appears in the menu bar and starts listening and forwarding at once.
2. **FreeCAD.** Open a document with 3D geometry, then
   **Macro → Macros… → `freecad/Gyroglide.FCMacro` → Execute**. Run it
   again to stop. The Report View confirms both.
3. **Without a phone:** pick *Sine Rx* or *Orbit+Pan* in the Bridge menu —
   the view moves.
4. **With the phone:** open `app/GyroGlide.xcodeproj`, run on a physical
   iPhone (the simulator has no motion sensors), allow local network
   access, pick the Bridge from the list, then hold the control surface
   and tilt.

Diagnostics: the Bridge menu's *Debug Panel*, and `status()`, `debug()`
and `tail_log()` in FreeCAD's Python console.

## Known limitations

- FreeCAD only; another CAD application needs its own plugin.
- No authentication: anyone on the local network can send frames
  (`docs/ARCHITECTURE.md` §"Trust boundaries").
- UDP is best effort; a lost frame is a moment of jitter.

## Legal

Gyroglide is released under the MIT License (`LICENSE`).

FreeCAD, macOS and iPhone are trademarks of their respective owners.
3Dconnexion, SpaceMouse, SpaceNavigator, 3DxWare and CadMouse are
trademarks of 3Dconnexion SE; this project does not use, emulate or
integrate with 3Dconnexion hardware or software.
