# iOS app working rules (`app/`)

These rules cover the Gyroglide App: Swift and SwiftUI on iOS, built with
Xcode. Repository-wide rules — how to work, plan and ADR duties, commit and
staging discipline, the Swift conventions shared with `bridge/` — live in
the root `AGENTS.md`; the architectural rules they specialise live in
`docs/ARCHITECTURE_PRINCIPLES.md`; the root file says when each is read.
`docs/ARCHITECTURE.md` §"Gyroglide App" and §"Contracts" describe this
unit — read them before making changes here.

## Toolchain

- **(MUST)** The project is `app/GyroGlide.xcodeproj`, scheme `GyroGlide`,
  deployment target iOS 18.6. Build from `app/`:
  `xcodebuild -project GyroGlide.xcodeproj -scheme GyroGlide -destination 'id=DAC06547-ED0C-488B-9482-4A15E90F174D' build`.
  The destination is the machine's one shared simulator; using it holds the
  `ios-simulator` lock, and the build holds the `build` lock
  (`~/.claude/CLAUDE.md`). A simulator build proves that the code compiles
  and the screens render, nothing about motion (§"Verifying a change").
- **(MUST)** Until `app/` has its `precommit`-style command, the stand-in
  is: the build above with no new warnings, and
  `xcrun swift-format lint --recursive GyroGlide` with no new findings in
  the files the change touched, and `swift test` (§"Tests"). Wiring the
  command is open work in `plans/README.md`.
- **(MUST NOT)** Add a third-party dependency without an ADR. The app
  needs CoreMotion, Network and SwiftUI and nothing else; every package is
  a signing, privacy-manifest and review question later.

## Verifying a change

- **(MUST)** Anything that depends on CoreMotion — the rotation rate, the
  mapping, the hold-to-stream timing, what FreeCAD does with it — is
  verified on a physical iPhone against a running Bridge and FreeCAD, never
  only in the simulator: the simulator has no motion sensors, so a green
  simulator run says nothing about the steering. The agent cannot hold the
  phone; tilting it and judging the view is a step the user performs and
  reports, and the summary says so.
- **(SHOULD)** Verify the sender side without the phone where it can be:
  the frames the App would send for a given motion sample and touch state
  are a pure function of `Steering` (§"Tests"), and the Bridge's debug panel shows exactly what arrives
  (`bridge/AGENTS.md` §"Verifying a change").

## Tests

The pure steering code — `MotionSample`, `ScreenFrame`, `MotionMapper`,
`TiltMapper`, `Steering` — is tested on the Mac by the Swift package in
`app/Package.swift`, which compiles those App files and nothing else, with
`swift test` run from `app/`. It needs no simulator and no lock.
**(MUST)** A change to the steering math adds or adjusts a test in
`app/Tests/GyroGlideCoreTests/`: a sign or a range error would otherwise
surface only as a view that moves wrong. A new pure steering file is
added to the package's `sources` list as well as to the Xcode target, and
nothing that imports CoreMotion, UIKit or SwiftUI is. The package also
compiles `MotionFrame` and `ViewFeedback`, whose tests cover the view
command bits and the feedback parser's refusals (the App's only input
from the network). `MotionFrameCodec`
(round-trip, rejection of wrong `magic`/`version`) has no test yet.

## End-to-end test plans

The plans live in `app/e2e/`, indexed by `app/e2e/README.md`. Screens are
executed on the shared simulator with the simulator tool (holding the
`ios-simulator` lock), reinstalling the App for a fresh-install flow
rather than erasing the device. Steps that need motion run on a physical
iPhone and are performed by the user, who reports each outcome; the
summary says which steps were executed by whom.

- **(MUST)** A screen built from the components in `Components.swift` uses
  `Theme` tokens only, and a new token or component is added to
  `docs/DESIGN.md` in the same change set.

## Local network and discovery

- **(MUST)** Discovery and sending need the local-network permission: the
  `_gyroglide._tcp` entry in `NSBonjourServices` and
  `NSLocalNetworkUsageDescription`, set through the target's
  `INFOPLIST_KEY_*` build settings and `GyroGlide/Info.plist`. Changing the service type changes the Bridge's
  advertisement in the same change set (`bridge/GyroGlide Bridge/AppDelegate.swift`).
  A missing or mismatched entry fails silently: the browser simply finds
  nothing, and the user is told no Bridge is running.
- **(MUST)** A stream ends with three neutral frames, on every path that
  ends it (`TouchControlView.stopStreaming`); a new way to end a stream
  calls it rather than cancelling the timer itself. UDP gives no "connection closed"; without them the Bridge forwards the
  last non-neutral frame's effect until the plugin's stale timeout.

## Hazards

- **(MUST NOT)** Block or allocate heavily in the 16 ms send timer
  (`TouchControlView.startTimer`). It runs on a global queue at
  `userInteractive`; a stall there arrives in FreeCAD as stutter, and it
  never shows in the simulator.
- **(MUST)** Axis sign and order are a contract
  (`docs/ARCHITECTURE.md` §"Axis model"). A change to which CoreMotion
  value feeds which axis, or to its sign, is verified on the device against
  FreeCAD and recorded there; a sign error still moves the view, just the
  wrong way.

## Coding rules

- **(SHOULD)** Keep CoreMotion in `MotionManager`, mapping in
  `MotionMapper`, the wire in `MotionFrame`/`MotionFrameCodec`/`UDPClient`,
  and views free of all three beyond calling them. The control view
  already holds the send timer; new logic does not join it there.
