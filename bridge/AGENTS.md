# macOS Bridge working rules (`bridge/`)

These rules cover the Gyroglide Bridge: Swift with AppKit and SwiftUI on
macOS, built with Xcode. Repository-wide rules — how to work, plan and ADR
duties, commit and staging discipline, the Swift conventions shared with
`app/` — live in the root `AGENTS.md`; the architectural rules they
specialise live in `docs/ARCHITECTURE_PRINCIPLES.md`; the root file says
when each is read. `docs/ARCHITECTURE.md` §"Gyroglide Bridge",
§"Communication paths" and §"Contracts" describe this unit — read them
before making changes here.

## Toolchain

- **(MUST)** The project is `bridge/GyroGlide Bridge.xcodeproj`, scheme
  `GyroGlide Bridge`, deployment target macOS 26.5. Build from `bridge/`:
  `xcodebuild -project "GyroGlide Bridge.xcodeproj" -scheme "GyroGlide Bridge" build`,
  holding the `build` lock (`~/.claude/CLAUDE.md`).
- **(MUST)** Until `bridge/` has its `precommit`-style command, the
  stand-in is: the build above with no new warnings, and
  `xcrun swift-format lint --recursive "GyroGlide Bridge"` with no new
  findings in the files the change touched, and `swift test` (§"Tests").
  Wiring the command is open work in `plans/README.md`.
- **(MUST NOT)** Start, quit or replace the user's running Bridge without
  asking. It is a menu bar app the user keeps running, and only one
  instance can bind its port (§"Ports and the single instance").

## Verifying a change

- **(MUST)** Verify relay and forwarding behaviour end to end with a
  synthetic mode before reaching for the phone: select Sine Rx or
  Orbit+Pan, and check the debug panel's counters and last-frame JSON and
  the view of each CAD app whose receiver runs. Synthetic input is deterministic and needs no device;
  it isolates a Bridge or plugin fault from a phone fault.
- **(MUST)** A change to the iPhone path is additionally verified with the
  App on a physical iPhone (`app/AGENTS.md` §"Verifying a change"). The
  synthetic path bypasses `UDPReceiver` and the codec's decode side, so it
  proves nothing about them.
- **(SHOULD)** Probe the receiver without a phone by sending a datagram
  with `nc -u 127.0.0.1 55731`; a well-formed frame must raise the iPhone
  frame count, a malformed one the error count.

## Tests

The Bridge's pure code is tested on the Mac by the Swift package in
`bridge/Package.swift`, which compiles those Bridge files and nothing
else, with `swift test` run from `bridge/`; it needs no lock. It covers
the view logic (`ViewMath`: the standard views, level, the snap
directions; `ViewSnapper`: the dwell, the release cone, the snap at the
end of a stream; `ViewCoordinator`: view bits to `orient` per receiver and
cleared from the forwarded frame, streams that a command frame does not
start, a snap per receiver), the receiver codecs (`ViewFeedback`,
`ReceiverMessage`, with their refusals), and `PluginInstaller` (which CAD
apps it finds, each plugin's state, the FreeCAD copy and the Rhino Yak
call, run against a temporary home folder). **(MUST)** A change to the view
logic or a codec adds or adjusts a test in `bridge/Tests/BridgeCoreTests/`,
and a new pure file is added to the package's `sources` list; nothing
that imports AppKit or SwiftUI is. The tests live outside
`GyroGlide Bridge/`, whose folder the Xcode target includes whole.
`MotionFrameCodec` (round-trip, `magic`/`version` refusals, clamping) and
the synthetic generator's output have no test yet.

## Ports and the single instance

- **(MUST)** The ports are fixed: the Bridge listens on 55731 on all
  interfaces, sends every frame to each CAD app receiver on `127.0.0.1` —
  55732 (FreeCAD), 55733 (Rhino), listed in
  `ReceiverBroadcaster.receiverPorts` — and advertises `_gyroglide._tcp.`
  on 55731. Changing a port or the service type changes the App
  (`app/AGENTS.md` §"Local network and discovery"), the receiving plugin's
  port and `docs/ARCHITECTURE.md` in the same change set. A
  mismatch fails silently: frames go nowhere and nothing reports an error.
- **(MUST)** A second Bridge instance — the agent's debug build beside the
  user's installed one — fails to bind 55731 and shows a failed state. Quit
  one before judging the other; a "Bridge receives nothing" finding made
  with two instances running is about the wrong process.

## Security

- **(MUST)** `UDPReceiver` accepts datagrams from the whole local network
  (`docs/ARCHITECTURE.md` §"Trust boundaries"). Every frame goes through
  `MotionFrameCodec.decode` — `magic`, `version`, axis clamping — before
  anything forwards or displays it; no code path forwards raw bytes. The
  plugin trusts what the Bridge forwards more than it should, so the Bridge
  is where validation has to hold.
- **(MUST)** The output socket reads the receivers' `pose`
  (`ReceiverBroadcaster.readPose`) only from `127.0.0.1` and a receiver
  port, as validated numbers, and passes nothing it read on; the feedback
  to the phone is the Bridge's own `ViewFeedback`, and `UDPReceiver`
  sends it only to the last valid iPhone sender while frames arrive. A
  path that relays raw bytes, or to an address a datagram names, turns
  the Bridge into a reflector on the local network.

## Hazards

- **(MUST NOT)** Do slow work on the main queue. The iPhone socket's read
  source, the forwarding and the synthetic timer all run there; a blocking
  call or a heavy debug-panel update shows up as stutter in FreeCAD, at
  ~60 frames a second, and never as an error.
- **(MUST)** Stopping any source sends neutral frames
  (`SyntheticMotionGenerator.stop`). The plugin keeps applying the last
  motion until its stale timeout; a stop without neutral frames leaves the
  view drifting for that time.

## Coding rules

- **(SHOULD)** Keep the menu in `AppDelegate`, networking in
  `UDPReceiver`/`ReceiverBroadcaster`, the wire in
  `MotionFrame`/`MotionFrameCodec`, and observable state in
  `BridgeDiagnostics`; the debug panel only reads diagnostics.
- **(SHOULD)** Log through `debugLog` (`DebugLog.swift`), not `print`: it
  appends to `/tmp/gyroglide_bridge.log` off the main queue, which is the
  one place a menu bar app's history can be read after the fact.
