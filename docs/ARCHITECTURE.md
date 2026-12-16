# Architecture

This document owns the system's components, the communication paths between
them, the API and channel contracts, the data and sync formats, and the auth
model. It describes what *is*; why it is that way lives in `docs/adr/`, and
the rules it must keep to live in `docs/ARCHITECTURE_PRINCIPLES.md`.

```text
Gyroglide App (iPhone)
  CoreMotion rotation rate + gravity → screen-space speeds
       |  Gyroglide Motion Protocol v1, UDP → Bridge:55731, ~60 Hz
       v
Gyroglide Bridge (macOS menu bar app)
  validates and relays iPhone frames, or generates synthetic motion
       |  same schema, UDP → 127.0.0.1:55732 and :55733, ~60 Hz
       v
Gyroglide FreeCAD Plugin (Python macro inside FreeCAD, :55732)
  integrates the speeds from a Qt timer into the active 3D view's camera
Gyroglide Rhino Plugin (RhinoCommon plugin inside Rhino 8/9, :55733)
  integrates the speeds from a UI timer into the active viewport's camera
```

## Components

### Gyroglide App (`app/`)

Native SwiftUI iOS app (`dev.nowack.gyroglide`, shown as "Gyroglide", iOS 18.6+). Owns reading
CoreMotion (`MotionManager`: rotation rate and gravity, handed on as a
plain `MotionSample`) and the feel of the interaction. `Steering` turns
samples and the touch state (`ControlInput`: the grip zone and the
finger's travel) into one frame's screen-space speeds: in the rotate zone
`MotionMapper` sets rotation (grab and turn: rotation rate, with a gain,
a deadzone and smoothing, read in the screen's frame, `ScreenFrame`) and
a vertical drag sets zoom; in the pan zone the finger drag sets pan. The pure steering
code is tested on the Mac with `swift test` from `app/`. It sends a frame
every 16 ms while the user holds the control surface; a double tap
sends the fit-all bit and the views menu a view bit. It reads view
feedback on the same UDP flow (`ViewFeedback`) and plays it as haptics. `BridgeConnection` owns the link: it discovers
Bridges over Bonjour (`ServiceBrowser`), accepts a manually entered host,
sends over `UDPClient`, remembers the chosen Bridge across launches and
follows it to a new address under the same name, and reduces all of it
to the plain status the control page shows. The setup guide's download
links live in one place, `DownloadLinks` (`BridgePicker.swift`): the
latest GitHub release and the sections of `docs/INSTALL.md`. The screens are built from `Theme` and the
components in `Components.swift` (`docs/DESIGN.md`). It owns no knowledge of FreeCAD and never
talks to the plugin directly. Depends on: a reachable Bridge.

### Gyroglide Bridge (`bridge/`)

AppKit/SwiftUI macOS menu bar app (`dev.nowack.gyroglide.bridge`, accessory
activation policy, no Dock icon). Owns the iPhone listener
(`UDPReceiver`, all interfaces, port 55731), the Bonjour advertisement
(`_gyroglide._tcp.`), the choice of input source (iPhone or one of the
synthetic modes in `SyntheticMotionGenerator`), the forwarding to every
CAD app receiver (`ReceiverBroadcaster`), diagnostics (`BridgeDiagnostics`, debug panel) and
launch at login (`SMAppService`), and the CAD plugins: it carries them in
`Contents/Resources/Plugins` and `PluginInstaller` installs them —
FreeCAD's addon into `Mod/Gyroglide` of each
`~/Library/Application Support/FreeCAD/v<major>-<minor>/`, Rhino's
package through that Rhino's own Yak
(`docs/adr/0012-the-bridge-carries-and-installs-the-cad-plugins.md`),
the first-start setup window (`SetupWindow`), and its own updates through
Sparkle, which reads the signed `appcast.xml` of the latest GitHub release
once a day (`docs/adr/0013-the-bridge-updates-itself-with-sparkle.md`).
Starts listening and forwarding on launch.
It owns the view logic, not the camera
(`docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md`):
`ViewDirector` runs `ViewCoordinator` on the main queue, which turns the
iPhone's view bits into `orient` for each receiver and clears them from the
forwarded frame, keeps each receiver's reported `pose`, and decides
snapping per receiver (`ViewSnapper`, `ViewMath`): a detent once the view
has stayed 150 ms within 6° of a standard view, an exit once it leaves the
10° release cone, and at the end of the stream (no iPhone frame for
150 ms) an `orient` onto the armed or nearest view within 6°. These pure
parts are tested with `swift test` from `bridge/`. Depends on nothing; the app and the plugin depend
on it.

### Gyroglide FreeCAD Plugin (`freecad/`)

A single Python module, `gyroglide_freecad.py`, installed by the Bridge as
the addon `Mod/Gyroglide`, whose `InitGui.py` starts it with FreeCAD's GUI;
the macro `Gyroglide.FCMacro` stops and starts it by hand. Runs inside FreeCAD's Python and Qt. Owns the
camera: each GUI tick it integrates the latest frame's speeds against the
*current* view over the real elapsed time — orbiting the focal point with
free rotation by default, or as a turntable about the world's up axis
(`TURNTABLE`), panning by
the visible height, zooming perspective and orthographic cameras alike.
A rising fit-all bit fits the active view on the next tick. It stays
thin (ADR 0010): an `orient` from the Bridge turns the view onto the
orientation it names, and it reports its camera's `pose` back
(§"Receiver orientation"); standard views and snapping are the
Bridge's. A
stream silent for 150 ms counts as stopped. Writes a log next to itself
(`gyroglide_freecad.log`, ignored by git). Depends on the Bridge and on
FreeCAD's GUI/camera API.

## Communication paths

### App → Bridge

UDP datagrams from the iPhone to the Bridge's port 55731 over the local
network. Connectionless: the app "connects" only by choosing a target
(`UDPClient`, `NWConnection`); nobody reconnects. Discovery is the Bonjour
service `_gyroglide._tcp.` published by the Bridge with
`includesPeerToPeer`, which the app's `Info.plist` declares under
`NSBonjourServices`.

### Gyroglide Rhino Plugin (`rhino/`)

A C# RhinoCommon plugin, `Gyroglide.rhp`, for Rhino 8 (SR19 or later) and
Rhino 9 for Mac
(`docs/adr/0008-rhino-is-driven-by-a-rhinocommon-plugin-on-its-own-port.md`).
It loads with Rhino and starts listening at once; the `Gyroglide` command
shows its status and starts or stops it. Owns the camera the same way as
the FreeCAD plugin: each UI tick (`Controller`, an Eto `UITimer`, 16 ms)
it integrates the latest frame's speeds against the *current* active
viewport over the real elapsed time — free rotation about the target,
pan by the visible height, zoom for perspective (distance) and parallel
(frustum) cameras alike (`CameraMath`, on location, target, up and
frustum). A rising fit-all bit runs `ZoomExtents` on the next tick;
`orient` and `pose` work as in the FreeCAD plugin (`Views`). A
stream silent for 150 ms counts as stopped. While frames arrive, and for
2 s after the last one, it holds a user-initiated, latency-critical
`NSProcessInfo` activity (`NapGuard`), so App Nap does not throttle the
tick to about 10 per second when no Rhino window is visible; the FreeCAD
plugin needs none, since FreeCAD was measured not to nap. It has no
turntable option.
The pure parts live in `Gyroglide.Core`, compiled into the `.rhp`.
Depends on the Bridge and on RhinoCommon.

### Bridge → CAD app receivers

The Bridge sends every frame to each receiver's fixed port on
`127.0.0.1`: 55732 for the FreeCAD plugin, 55733 for the Rhino plugin
(`ReceiverBroadcaster.receiverPorts`,
`docs/adr/0008-rhino-is-driven-by-a-rhinocommon-plugin-on-its-own-port.md`).
A receiver that is not running gets nothing and nothing reports it; with
both running, both views move. Receivers answer on the same socket with
their `pose`, and the Bridge sends each its own `orient` from it
(§"Receiver orientation").

### Bridge → FreeCAD plugin

UDP datagrams from the Bridge to `127.0.0.1:55732`. The plugin binds the
port on `127.0.0.1` only (`DEFAULT_HOST`), receives
on a background thread (`GyroglideUDP`) and applies the latest motion to
the camera from a Qt timer on the GUI thread (16 ms), so FreeCAD's UI
thread never waits on the network and the camera is only touched from the
GUI thread.

Inside the Bridge, the iPhone socket is read by a dispatch source on the
main queue and each valid frame is forwarded from there; the synthetic
generator's timer also runs on the main queue.

## Contracts

### Gyroglide Motion Protocol v1

One UTF-8 JSON object per UDP datagram, the same schema on both hops
(`docs/adr/0003-motion-frames-are-json-over-udp-relayed-by-the-bridge.md`).
Each frame states how fast the model on screen should move *now*
(`docs/adr/0004-motion-frames-carry-screen-space-velocities.md`).
Implemented by `app/GyroGlide/MotionFrame.swift`,
`bridge/GyroGlide Bridge/MotionFrame.swift` and `_parse_packet` /
`_velocity_from_wire` in `freecad/gyroglide_freecad.py`, and `Protocol`
in `rhino/src/Gyroglide.Core/Protocol.cs`.

```json
{
  "magic": "GYROGLIDE",
  "version": 1,
  "sequence": 123,
  "timestampNs": 0,
  "source": "iphone",
  "x": 0, "y": 0, "z": 0,
  "rx": 12, "ry": -40, "rz": 0,
  "buttons": 0
}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `magic` | string | Always `"GYROGLIDE"` |
| `version` | integer | Always `1` in this version |
| `sequence` | integer | Increases by one per frame from one sender |
| `timestampNs` | integer | Sender's timestamp, `0` if unavailable |
| `source` | string | `"iphone"`, `"synthetic"` or `"manual"` |
| `rx`, `ry`, `rz` | integer, −350…+350 | Model rotation speed about the screen's right, up and toward-viewer axes; 1 count = 2 °/s |
| `x`, `y` | integer, −350…+350 | Model pan speed right and up; 1 count = 1 % of the visible height per second |
| `z` | integer, −350…+350 | Zoom-in speed; 1 count = 0.01 e-folds per second |
| `buttons` | integer | Bitmask of one-shot view commands, each run once when its bit rises from one frame to the next: bit 0 = fit all; bits 1–8 = the standard views front, back, left, right, top, bottom, isometric and "level the horizon", which the Bridge turns into `orient` and clears before forwarding; other bits are reserved and ignored (`docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md`, `docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md`) |

The receiver holds the latest frame's speeds and integrates them over its
own elapsed time; a frame replaces the previous speeds. A sender that stops
sends three neutral frames, and a stream silent for 150 ms counts as
stopped. The Bridge rejects a frame whose `magic` or `version` differs,
clamps every axis to −350…+350, and drops invalid frames silently while
counting them. Neither plugin checks `magic`, but both refuse a JSON object
that names a `version` other than 1 — a v0 frame carries absolute angles,
which read as speeds would spin the view. For its console helpers the
FreeCAD plugin also accepts a JSON array or a comma-separated line of three
or six numbers; the Rhino plugin accepts only the JSON object, and refuses
a frame whose axis is not a number.

The standard views are those of a Z-up world as FreeCAD and Rhino name
them, isometric looking from front, right and top (`ViewMath`).

#### Receiver orientation (Bridge ↔ receiver)

Two messages in the same version-1 envelope, one UTF-8 JSON object per
datagram (`docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md`):

```json
{"magic":"GYROGLIDE","version":1,"type":"orient","forward":[0,0,-1],"up":[0,1,0]}
{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1,0],"up":[0,0,1]}
```

`forward` is the view direction (camera to model) and `up` the screen's up,
both world vectors of unit length at right angles. The Bridge sends
`orient` to one receiver's port; the receiver turns its camera about its
focal point (FreeCAD) or target (Rhino) onto it over 0.25 s and keeps the
distance and the zoom. A receiver sends `pose` to the address its frames
come from whenever its camera's direction changed by more than 0.001°,
at most every 33 ms, whatever moved it. Both sides refuse a message unless
both vectors are three finite numbers, of unit length and at right angles
within 1e-3; the Bridge also refuses one over 512 bytes. Implemented by
`_parse_orient` and `_pose_datagram` in `freecad/gyroglide_freecad.py`,
`Views` in `rhino/src/Gyroglide.Core/Views.cs`, and `ReceiverMessage` in
`bridge/GyroGlide Bridge/ReceiverMessage.swift`.

#### View feedback (Bridge → App)

The reverse direction to the phone
(`docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md`,
decided by the Bridge since ADR 0010): one UTF-8 JSON object per datagram.

```json
{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent","view":"top"}
```

| Field | Type | Meaning |
| --- | --- | --- |
| `magic`, `version` | | As in a frame |
| `type` | string | Always `"feedback"` |
| `event` | string | `"detent"`: the view stayed 150 ms within 6° of a standard view mid-stream; `"exit"`: it then left the 10° release cone; `"snapped"`: the stream ended (no frame for 150 ms; zero frames from a held, still phone do not end it) on such a view and the view was turned onto it |
| `view` | string | `"front"`, `"back"`, `"left"`, `"right"`, `"top"`, `"bottom"` or `"isometric"` (any of the eight corners) |

The Bridge decides it per receiver and sends it from 55731 to the
address of the last valid iPhone frame, only while frames arrive; with
two receivers on the same view the phone gets each report twice. The App
ignores anything else on its flow and drops a report identical to the
previous one within 100 ms. Implemented by `ViewCoordinator` and
`ViewFeedback` in
`bridge/GyroGlide Bridge/ViewFeedback.swift` and
`app/GyroGlide/ViewFeedback.swift`.
Adding an optional field is additive; renaming, removing or reinterpreting
a field, changing a range, a unit or the encoding is a `version` bump that
changes all four implementations in one change set.

### Axis model

The frame is right-handed and screen-relative: x right, y up, z out of the
screen toward the viewer. Rotations follow the right-hand rule: positive
`rx` tips the model's top toward the viewer, positive `ry` turns its front
to the right. By default both plugins rotate freely about all three screen
axes at once, with no lock at the poles
(`docs/adr/0006-rotation-is-free-by-default.md`). With `TURNTABLE` on, the
FreeCAD plugin
applies `ry` about the world's up axis, `rz` as a roll about the view axis
and stops tipping short of the poles
(`docs/adr/0005-the-turntable-rolls-the-view-about-its-axis.md`). The App maps the phone so that
the model turns the way the phone turns (`MotionMapper.screenRate`). Signs
are fixed by this contract; a sign change on any side is a contract change:
it moves the view the wrong way and still looks plausible.

## Trust boundaries

### Bridge iPhone listener (UDP 55731, all interfaces)

Anyone on the local network can send datagrams to it. It accepts only
well-formed v1 frames, clamps the axes, and forwards them; it never
executes or stores input beyond the diagnostics panel. It reflects
nothing but view feedback, re-encoded, to the address of the last valid
frame while frames arrive. Worst case
for a hostile sender on the same network: the CAD app's view moves, and
the sender learns when the view settles on a standard view. This is
accepted for a proof of concept; a pairing step is the fix if the product
ever leaves a trusted network.

### FreeCAD plugin listener (UDP 55732)

Runs inside FreeCAD with the user's privileges, so anything it does with
input runs with full access to the open documents. It parses JSON or a
comma-separated line and uses only the numeric values as camera motion; it must never evaluate, import or
open anything named in a frame. It binds `127.0.0.1` only, so it is
reachable from programs on this Mac, not from the network; since the
plugin starts with FreeCAD (it is installed as an addon), binding all
interfaces would have exposed every running FreeCAD. It
takes an `orient` only as two validated unit vectors. It answers a
frame's sender with its camera's direction (`pose`), at most once per
33 ms and only when the direction changed, smaller than the frames that
cause it, so it cannot amplify traffic; a local sender learns which way
the view looks, and can turn it, which it could already do with frames.

### Bridge output socket (loopback, ephemeral port)

The socket the Bridge sends frames from also reads, for the receivers'
`pose`. It takes a datagram only from `127.0.0.1` and a receiver port,
only as a well-formed `pose` of at most 512 bytes with validated vectors,
and keeps only the numbers; nothing it reads is passed on. Anything else
is logged and dropped.

### Rhino plugin listener (UDP 55733, loopback)

Runs inside Rhino with the user's privileges. It binds `127.0.0.1` only,
so only processes on the same Mac reach it. It parses one JSON object per
datagram (at most four levels deep) and takes only numbers from it as
camera motion and the buttons bitmask; it never evaluates, opens or runs
anything named in a frame. Worst case for a hostile local process: the
Rhino view moves. It answers only to loopback, with its `pose`.

## Auth

There is none on either hop. Reachability on the local network is the only
gate; the consequence is described per boundary above.

## Data

Nothing personal leaves the devices. The app keeps in `UserDefaults` the
chosen Bridge (its name, host, port and whether it was typed in), whether
the setup guide was completed, the rotation mode and the tuning values. The Bridge keeps counters
and the last frame for diagnostics. The FreeCAD plugin writes a local log
file beside itself; the Rhino plugin keeps counters and its last error in
memory for the `Gyroglide` command and writes nothing.

## Deployment shape

One Bridge per Mac: the listener and the forwarding targets are fixed
ports, so a second Bridge instance fails to bind 55731. One plugin instance per
FreeCAD process; the addon starts it, and re-running the macro stops the
running controller and reloads the module. The release is one
`Gyroglide.dmg`; the Bridge in it installs both plugins (ADR 0012). One Rhino plugin instance per Mac: it binds the fixed
port 55733, so a second running Rhino reports that it cannot listen.
