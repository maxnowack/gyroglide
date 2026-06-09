# Gyroglide

Proof-of-concept system that turns an iPhone into a motion-based 3D navigation controller for **FreeCAD** on macOS.

**Current status:** Desktop proof-of-complete — Bridge synthetic motion → UDP JSON → FreeCAD plugin → active 3D view movement.

## Repository Layout

```text
app/        Empty — iOS Xcode project (not yet implemented)
bridge/     macOS window app — Gyroglide Bridge
freecad/    FreeCAD Python plugin — UDP receiver + view controller
PLAN.md     Full implementation plan
```

## Architecture

```text
Gyroglide Bridge (macOS app, auto-launches UDP output)
  generates synthetic six-axis motion
       |
       | UDP JSON on 127.0.0.1:55732, ~60 Hz
       v
Gyroglide FreeCAD Plugin (Python inside FreeCAD)
  receives frames non-blockingly via Qt timer
  applies motion to active 3D view / camera
       |
       v
FreeCAD 3D view visibly moves
```

No 3Dconnexion hardware, no virtual HID device, no external dependencies.

## Components

| Name | Role |
|------|------|
| **Gyroglide Bridge** | macOS app — auto-starts UDP output, generates synthetic motion and streams Gyroglide Motion API v0 JSON frames over localhost UDP |
| **Gyroglide FreeCAD Plugin** | Python module running inside FreeCAD — receives UDP frames and moves the active 3D view |
| **Gyroglide Motion API v0** | JSON-over-UDP protocol on `127.0.0.1:55732` between Bridge and FreeCAD plugin |
| **Gyroglide Demo Motion** | Synthetic test modes built into the Bridge: Zero, Sine Rx, Orbit+Pan |

### Former Virtual HID Track (archived)

The earlier approach of creating a CoreHID `HIDVirtualDevice` is archived. Apple requires the `com.apple.developer.hid.virtual.device` entitlement, which is only available through a restricted request process. The current software-only architecture does not require any entitlements. The old CoreHID code is no longer in the active build but is available in the git history.

---

## Requirements

### Bridge
- macOS 15+
- Xcode 26.5 or later

### FreeCAD Plugin
- FreeCAD (any recent version, tested with 0.21+)
- Python 3 (bundled with FreeCAD)
- No additional Python packages required

## Build and Run

### Bridge

```bash
cd bridge/
xcodebuild -project "Gyroglide Bridge.xcodeproj" -scheme "Gyroglide Bridge" -sdk macosx build
```

Or open `bridge/Gyroglide Bridge.xcodeproj` in Xcode and run (⌘R).

The app launches with a small floating window. It auto-starts UDP output on launch.

### FreeCAD Plugin

The plugin lives in `freecad/` and can be installed as a macro or manual module.

#### Option A: Macro (easiest for testing)

1. Open FreeCAD and create/open a document with 3D geometry.
2. Macros → Macros... → Create → save as `Gyroglide.FCMacro`
3. Copy the content of `freecad/Gyroglide.FCMacro` and `freecad/gyroglide_freecad.py` to FreeCAD's macro directory, or use the macro directly:
   - In FreeCAD: **Macro → Macros... → User macros → Execute**
   - Select `Gyroglide.FCMacro` from the `freecad/` directory.

#### Option B: Manual module

Copy the `freecad/gyroglide_freecad.py` to FreeCAD's `Mod/` directory or import it from the Python console:

```python
import sys
sys.path.append("/path/to/gyroglide/freecad")
from gyroglide_freecad import start
start()
```

## How to Test End-to-End

### Step 1: Launch the Bridge

Build and run the Bridge from Xcode, or open the built `.app` bundle.
The app auto-starts UDP output — the green status dot confirms it's sending.

### Step 2: Start Synthetic Motion

Click one of the buttons in the Bridge window:

| Mode | Button | Behavior |
|------|--------|----------|
| **Zero** | Click **Zero** | All axes = 0 (neutral) |
| **Sine Rx** | Click **Sine Rx** | Rx oscillates -150…+150 |
| **Orbit+Pan** | Click **Orbit+Pan** | Combined Rx/Ry rotation + X/Y pan |

### Step 3: Start the FreeCAD Plugin

1. Open FreeCAD with a document containing 3D geometry (e.g., a primitive or imported model).
2. **Macro → Macros...** → navigate to `freecad/Gyroglide.FCMacro` → **Execute**.
3. FreeCAD's Report View confirms: "Gyroglide: Controller started" and "Receiver listening on 127.0.0.1:55732".
4. Run the macro again to stop.

### Step 4: Observe

- Bridge diagnostics show frames being sent (count, rate, last JSON).
- FreeCAD Report View shows periodic diagnostics: frame count, sequence, axes.
- The active 3D view moves according to the selected synthetic mode.
- Switch modes without stopping — the view follows immediately.
- Stop the Bridge output → FreeCAD view returns to neutral.

### Diagnostics

The Bridge window shows live diagnostics:

- **Status dot:** inactive (gray) / apiRunning (green) / sending (blue) / failed (red)
- **Frame rate:** Hz counter
- **Axis values:** X, Y, Z, Rx, Ry, Rz
- **Frame count:** total frames sent

The FreeCAD plugin prints diagnostics to the **Report View** (~1 Hz):

```
Gyroglide: frames=123 errors=0 seq=122 rx=45 ry=-23 rz=0
```

## Gyroglide Motion API v0 — Frame Schema

**Transport:** UDP, `127.0.0.1:55732` (localhost only)  
**Encoding:** UTF-8 JSON, one object per UDP packet  
**Frame rate:** ~60 Hz

```json
{
  "magic": "GYROGLIDE",
  "version": 0,
  "sequence": 123,
  "timestampNs": 0,
  "source": "synthetic",
  "x": 0,
  "y": 0,
  "z": 0,
  "rx": 120,
  "ry": 0,
  "rz": 0,
  "buttons": 0
}
```

| Field | Type | Description |
|-------|------|-------------|
| `magic` | string | Must be `"GYROGLIDE"` |
| `version` | integer | Must be `0` |
| `sequence` | integer | Monotonically increasing frame counter |
| `timestampNs` | integer | Sender monotonic timestamp (0 if unavailable) |
| `source` | string | `"synthetic"`, `"iphone"`, or `"manual"` |
| `x`, `y`, `z` | integer | Translation axes, clamped to -350…+350 |
| `rx`, `ry`, `rz` | integer | Rotation axes, clamped to -350…+350 |
| `buttons` | integer | Button bitmask (unused in v0) |

**Validation rules (receiver side):**
- Reject if `magic != "GYROGLIDE"`
- Reject if `version != 0`
- Clamp all axes to -350…+350
- Invalid frames are silently dropped and counted

**Stop behavior:** Bridge sends 3 neutral frames when stopping. FreeCAD plugin decays to neutral after 250 ms of no frames.

## FreeCAD Plugin Details

The plugin (`freecad/gyroglide_freecad.py`) uses a Qt timer to poll the UDP socket at ~60 Hz without blocking the FreeCAD UI thread.

### View Control Strategy

The plugin tries these camera control adapters in order:

| Adapter | Method | Status |
|---------|--------|--------|
| A | `view.setCameraOrientation(FreeCAD.Rotation)` | Primary — works with FreeCAD 0.21+ |
| B | `view.getCameraNode()` via Coin/Pivy | Fallback if Pivy available |
| C | `view.getCamera()` / `view.setCamera()` string format | Fallback for older versions |

### Tunable Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `rotationGain` | 0.5 | Scales rotation axis values |
| `translationGain` | 1.0 | Scales translation axis values |
| `zoomGain` | 1.0 | Scales zoom (Z) axis values |
| `smoothingAlpha` | 0.35 | Low-pass filter coefficient (lower = smoother) |
| `deadzone` | 3 | Axis values below this threshold are treated as zero |
| `staleFrameTimeout` | 250 ms | Motion stops if no frame arrives within this window |

## Project Status

| Requirement | Status |
|-------------|--------|
| Bridge builds and runs as macOS app | ✅ |
| Window-based UI with auto-start | ✅ |
| Synthetic motion generation (Zero, Sine Rx, Orbit+Pan) | ✅ |
| UDP broadcast to 127.0.0.1:55732 at ~60 Hz | ✅ |
| Bridge diagnostics: state, axes, count, rate, JSON | ✅ |
| FreeCAD plugin: UDP receiver on 127.0.0.1:55732 | ✅ |
| FreeCAD plugin: non-blocking Qt timer polling | ✅ |
| FreeCAD plugin: JSON frame validation | ✅ |
| FreeCAD plugin: active 3D view movement | ✅ |
| Bridge stop sends neutral frames | ✅ |
| FreeCAD plugin handles stale frames | ✅ |
| Smoothing and deadzone | ✅ |
| Launch at Login (SMAppService) | ✅ |
| Root README.md with build/test docs | ✅ |
| No virtual HID required | ✅ |
| No TODO stubs in active networking/view-control path | ✅ |

## Launch at Login

The Bridge supports launch-at-login via `SMAppService.mainApp.register()` (macOS 13+).

- Toggle in the Bridge menu shows On/Off.
- If registration fails (e.g., app not in Applications folder, not properly signed), the toggle displays the error.

Launch-at-login is optional — the app works normally without it.

## Known Limitations

- This is a proof of concept, not production software.
- The current primary path is FreeCAD-specific. Other 3D applications are not supported yet.
- FreeCAD camera APIs may vary across versions. The plugin tries multiple adapters and logs which one succeeded.
- CoreMotion-only translation (later iOS phase) is expected to drift if treated as position. Acceleration should be treated as momentary control intent.
- The old CoreHID virtual-HID research path is blocked without Apple's `com.apple.developer.hid.virtual.device` entitlement.
- Only two synthetic motion modes are currently implemented (sine Rx, orbit+pan). Future modes can be added via `SyntheticMotionGenerator.swift`.
- UDP is best-effort — dropped packets may cause momentary jitter. This is acceptable for live motion control.

## Future Work

### After Desktop PoC
1. **Gyroglide iOS App** — CoreMotion streaming over UDP to the Bridge (protocol defined, code not yet implemented in `app/`).
2. **Bridge iPhone receiver** — Switch input source from synthetic to iPhone UDP.
3. **Bonjour discovery** — Automatic Bridge/iOS discovery.

### Research Tracks (not active)
1. **DriverKit virtual HID** — System extension approach for application-agnostic HID control.
2. **Hardware USB-HID PoC** — RP2040/Teensy microcontroller as a USB multi-axis controller.
3. **Karabiner VirtualHIDDevice integration** — Route Gyroglide motion through Karabiner's existing driver.

## Legal

- Third-party trademarks (FreeCAD, macOS, iPhone) are the property of their respective owners.
- 3Dconnexion, SpaceMouse, SpaceNavigator, 3DxWare, and CadMouse are trademarks of 3Dconnexion SE. This project does not use, emulate, or integrate with 3Dconnexion hardware or software.
