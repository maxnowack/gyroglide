# Architecture

This document owns the system's components, the communication paths between
them, the API and channel contracts, the data and sync formats, and the auth
model. It describes what *is*; why it is that way lives in `docs/adr/`, and
the rules it must keep to live in `docs/ARCHITECTURE_PRINCIPLES.md`.

```text
Gyroglide App (iPhone)
  CoreMotion attitude (+ optional user acceleration)
       |  Gyroglide Motion Protocol v0, UDP → Bridge:55731, ~60 Hz
       v
Gyroglide Bridge (macOS menu bar app)
  validates and relays iPhone frames, or generates synthetic motion
       |  same schema, UDP → 127.0.0.1:55732, ~60 Hz
       v
Gyroglide FreeCAD Plugin (Python macro inside FreeCAD)
  polls the socket from a Qt timer, moves the active 3D view's camera
```

## Components

### Gyroglide App (`app/`)

Native SwiftUI iOS app (`de.unsou.GyroGlide`, iOS 18.6+). Owns reading
CoreMotion, mapping the attitude to the rotation axes (`MotionMapper`:
degrees, smoothed, deadzoned, clamped) and sending frames every 16 ms while
the user holds the control surface. Translation is currently always zero:
the acceleration path exists in `MotionMapper` but the control view calls it
with `useAccel: false`. `MotionManager.calibrate()` exists but is not
called; the neutral pose is established by the plugin (baseline below). It discovers Bridges over Bonjour (`ServiceBrowser`) and falls back
to a manually entered host. It owns no knowledge of FreeCAD and never talks
to the plugin directly. Depends on: a reachable Bridge.

### Gyroglide Bridge (`bridge/`)

AppKit/SwiftUI macOS menu bar app (`de.unsou.GyroGlide-Bridge`, accessory
activation policy, no Dock icon). Owns the iPhone listener
(`UDPReceiver`, all interfaces, port 55731), the Bonjour advertisement
(`_gyroglide._tcp.`), the choice of input source (iPhone or one of the
synthetic modes in `SyntheticMotionGenerator`), the forwarding to FreeCAD
(`FreeCADBroadcaster`), diagnostics (`BridgeDiagnostics`, debug panel) and
launch at login (`SMAppService`). Starts listening and forwarding on launch.
It owns no camera logic. Depends on nothing; the app and the plugin depend
on it.

### Gyroglide FreeCAD Plugin (`freecad/`)

A single Python module, `gyroglide_freecad.py`, started and stopped by the
macro `Gyroglide.FCMacro`. Runs inside FreeCAD's Python and Qt. Owns turning
frames into camera motion: it takes the camera pose at stream start as
neutral, treats the first frame of a stream as the phone's baseline, applies
later frames as deltas that orbit the cached focal point, and commits the
last applied pose as the new neutral when the stream stops. Writes a log
next to itself (`gyroglide_freecad.log`, ignored by git). Depends on the
Bridge and on FreeCAD's GUI/camera API.

## Communication paths

### App → Bridge

UDP datagrams from the iPhone to the Bridge's port 55731 over the local
network. Connectionless: the app "connects" only by choosing a target
(`UDPClient`, `NWConnection`); nobody reconnects. Discovery is the Bonjour
service `_gyroglide._tcp.` published by the Bridge with
`includesPeerToPeer`, which the app's `Info.plist` declares under
`NSBonjourServices`.

### Bridge → FreeCAD plugin

UDP datagrams from the Bridge to `127.0.0.1:55732`. The plugin binds the
port (by default on all interfaces, `DEFAULT_HOST = "0.0.0.0"`), receives
on a background thread (`GyroglideUDP`) and applies the latest motion to
the camera from a Qt timer on the GUI thread (16 ms), so FreeCAD's UI
thread never waits on the network and the camera is only touched from the
GUI thread.

Inside the Bridge, the iPhone socket is read by a dispatch source on the
main queue and each valid frame is forwarded from there; the synthetic
generator's timer also runs on the main queue.

## Contracts

### Gyroglide Motion Protocol v0

One UTF-8 JSON object per UDP datagram, the same schema on both hops
(`docs/adr/0003-motion-frames-are-json-over-udp-relayed-by-the-bridge.md`).
Implemented by `app/GyroGlide/MotionFrame.swift`,
`bridge/GyroGlide Bridge/MotionFrame.swift` and `_parse_packet` in
`freecad/gyroglide_freecad.py`.

```json
{
  "magic": "GYROGLIDE",
  "version": 0,
  "sequence": 123,
  "timestampNs": 0,
  "source": "iphone",
  "x": 0, "y": 0, "z": 0,
  "rx": 120, "ry": -40, "rz": 12,
  "buttons": 0
}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `magic` | string | Always `"GYROGLIDE"` |
| `version` | integer | Always `0` in this version |
| `sequence` | integer | Increases by one per frame from one sender |
| `timestampNs` | integer | Sender's monotonic timestamp, `0` if unavailable |
| `source` | string | `"iphone"`, `"synthetic"` or `"manual"` |
| `x`, `y`, `z` | integer | Translation axes, −350…+350 |
| `rx`, `ry`, `rz` | integer | Rotation axes, −350…+350; from the app, the absolute attitude in degrees |
| `buttons` | integer | Button bitmask, unused in v0 |

The Bridge rejects a frame whose `magic` or `version` differs, clamps every
axis to −350…+350, and drops invalid frames silently while counting them.
The plugin is deliberately lenient and does *not* check `magic` or
`version`: it reads `rx`/`ry`/`rz`/`x`/`y`/`z` (or `*_rad` variants) from a
JSON object, and also accepts a JSON array or a comma-separated line of
three or six numbers, which its console helpers use for manual tests. A
sender that stops sends three neutral frames. Adding an optional field is
additive; renaming, removing or reinterpreting a field, changing a range or
the encoding is a `version` bump that changes all three implementations in
one change set.

### Axis model

`x`, `y`, `z` are translation (pan, pan, zoom); `rx`, `ry`, `rz` are
rotation (from the app: roll, pitch, yaw). The plugin maps them to the
camera with per-axis inversion flags and an Euler order (`INVERT_*`,
`EULER_ORDER` in `freecad/gyroglide_freecad.py`). A sign change on any side
is a contract change: it moves the view the wrong way and still looks
plausible.

## Trust boundaries

### Bridge iPhone listener (UDP 55731, all interfaces)

Anyone on the local network can send datagrams to it. It accepts only
well-formed v0 frames, clamps the axes, and forwards them; it never
executes, stores or reflects input beyond the diagnostics panel. Worst case
for a hostile sender on the same network: the FreeCAD view moves. This is
accepted for a proof of concept; a pairing step is the fix if the product
ever leaves a trusted network.

### FreeCAD plugin listener (UDP 55732)

Runs inside FreeCAD with the user's privileges, so anything it does with
input runs with full access to the open documents. It parses JSON or a
comma-separated line and uses only the numeric values as camera motion; it must never evaluate, import or
open anything named in a frame. Because it binds all interfaces by default,
it is reachable from the local network, not only from the Bridge.

## Auth

There is none on either hop. Reachability on the local network is the only
gate; the consequence is described per boundary above.

## Data

No persistent data and nothing personal leaves the devices. The app keeps the
chosen host in memory only. The Bridge keeps counters
and the last frame for diagnostics. The plugin writes a local log file
beside itself.

## Deployment shape

One Bridge per Mac: the listener and the forwarding target are fixed ports,
so a second Bridge instance fails to bind 55731. One plugin instance per
FreeCAD process; re-running the macro stops the running controller and
reloads the module.
