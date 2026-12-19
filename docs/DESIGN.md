# Design

This document owns the visual appearance of the product: the tokens, the
component vocabulary built on them, and the states every component renders.
It is extended in the same change set that adds a token or a component
(`docs/ARCHITECTURE_PRINCIPLES.md` §"Design system"). What the product
*does* lives in `docs/SPEC.md`; how it is built lives in
`docs/ARCHITECTURE.md`.

**State (2026-12-16):** the App's screens are built from the tokens and
components below (`app/GyroGlide/Theme.swift`, `Components.swift`); a
screen uses no literal colour, size or font. The Bridge's menu, setup
window and debug panel are standard AppKit/SwiftUI and have no tokens of
their own, but they share the App's colour world:

- **(MUST)** The Bridge takes its colours from the app icon. Its accent
  colour (`bridge/GyroGlide Bridge/Assets.xcassets/AccentColor`) is the
  icon's blue, `#2f62e6` (dark appearance `#5b9bff`); its windows use that
  accent and the system's semantic colours (label, secondary, and green,
  orange and red for state) and no literal colour.
- **(MUST)** A screen of the App or the Bridge counts as done only after
  it was looked at rendered, and each colour on it was traced to a named
  source (a token, the accent asset, a semantic system colour). A build
  that succeeds says nothing about how a screen looks; the Bridge's accent
  was a leftover red for months because nobody looked.

## Principles

- **The phone is an instrument, not a screen to read.** The control page is
  one large touch surface that works without looking at it; information on
  it is secondary.
- **Platform first.** Standard SwiftUI on iOS and AppKit menus on macOS; the
  Bridge lives in the menu bar and shows a window only for debugging.
- **Plain words, no raw data.** The App says what is happening ("Connected
  to …", "Looking for your Mac…") and never shows sensor values or axis
  numbers; the Bridge's debug panel is where those live.
- **Diagnostics are honest.** Every number the Bridge shows is the live
  value, never a smoothed or invented one.
- **Not FreeCAD only.** App copy says "your CAD app" and names FreeCAD only
  where a step is FreeCAD's own, so a second CAD app adds steps instead of
  rewriting screens.
- **Liquid Glass on iOS 26 and later, material below.** Every glass surface
  and button goes through one modifier with an `#available` branch
  (`glassSurface`, `glassButtonStyle`); no screen branches on the OS.

## Tokens

All in `app/GyroGlide/Theme.swift`. The App is dark only.

**Colour** (`Theme.Colors`)

| Token | Value | Use |
| --- | --- | --- |
| `backdropTop` / `backdropBottom` | #1C2130 → #050508 | The full-screen gradient |
| `onBackdrop` | white | Titles, symbols |
| `onBackdropSecondary` | white 68 % | Hints, body text |
| `inactiveDot` | white 28 % | Page dots not current |
| `accent` | #5C9EFF | Primary buttons, symbols, the active zone's tint |
| `positive` | #4DD980 | Connected (always with words) |
| `caution` | #FFBD47 | Searching or not connected (always with words) |
| `fallbackSurfaceStroke` | white 14 % | Surface outline below iOS 26 |

**Typography** (`Theme.Typography`): system text styles, so Dynamic Type
applies — `hero` (large title, bold), `title` (title 2, semibold),
`headline`, `body`, `caption` (subheadline), `footnote`.

**Spacing** (`Theme.Spacing`): `xs` 4, `s` 8, `m` 12, `l` 16, `xl` 24,
`xxl` 36.

**Shape** (`Theme.Radius`): `card` 32 (grip zones), `row` 16 (panels);
buttons are capsules or circles.

**Size** (`Theme.Size`): `tapTarget` 44 (the minimum for anything
tappable), `zoneSymbol` 40, `heroSymbol` 64, `statusDot` 8.

**Motion** (`Theme.Motion`): `standard` spring for page and state changes;
an active zone scales to `activeScale` 1.02 and is tinted with the accent
at `activeTint` 0.35. Reduce Motion drops the scale.

## Components

All in `app/GyroGlide/Components.swift` unless named otherwise.

| Component | Role | States | Accessibility |
| --- | --- | --- | --- |
| `glassSurface` | A floating surface: Liquid Glass on iOS 26+, ultra-thin material with an outline below | plain, tinted, interactive | Decorative |
| `glassButtonStyle` | Glass button style; `prominent` for a page's one primary action | normal, pressed, disabled | System button traits |
| `GlassGroup` | Lets neighbouring glass shapes blend (iOS 26), a plain container below | — | Transparent |
| `GlassIconButton` | Round glass button with a symbol (the guide's Back) | normal, pressed, disabled | Its `label` is the name; at least 44 pt |
| `PrimaryButton` | Full-width capsule, the one primary action of a page | enabled, disabled | Button; disabled is read out |
| `StatusDot` | The connection in the top-left corner: a green dot alone when connected, a dot or spinner with "Searching…" / "Not connected" otherwise; opens the settings | connected (name), searching, disconnected | One button: "Connected to <name>" etc., hint "Opens the settings" |
| `CornerIconButton` | A bare symbol in a page corner (the gear), no surface | normal, pressed, disabled | Its `label` is the name; at least 44 pt |
| `CornerMenu` | A bare symbol like `CornerIconButton` that opens a system menu in fixed order (the views) | normal, pressed, open, disabled | Its `label` is the name; the menu's entries are text; at least 44 pt |
| `GripZone` | One area of the control surface: symbol, title, hint | idle, active (tint and scale while held) | One combined element; active adds the Selected trait |
| `GuidePage` | A setup-guide page: symbol, title, text, content, primary action | action enabled or not | Title is a header |
| `DownloadRow` | A link to a download page, or "The download link arrives with the first release." when it has none | link, pending | Link or static text |
| `InstructionRow` | A gesture with its symbol, title and detail | — | One combined element |
| `PageDots` | Position in the guide | current page | "Step n of m" |
| `Backdrop` | The dark gradient behind every full-screen page | — | Hidden |
| `BridgeRows` (`BridgePicker.swift`) | The Macs found, the chosen one with a check, "Enter address manually" | searching, found, chosen and reachable, local-network permission missing | Rows are buttons; the check reads "Connected" |

## App icon

One icon for both units: a thick glass plate — the iPhone reduced to its
shape — tilted in space, carrying a G whose open end runs into an
arrowhead. The tilt says "move the device", the G-arrow says "rotate", and
the G is the brand.

- **Source:** `app/GyroGlide/AppIcon.icon` (Icon Composer). The Bridge
  carries an identical copy in `bridge/GyroGlide Bridge/AppIcon.icon`;
  change both together, the units do not share files.
- **Background:** linear gradient from #5C9EFF (`accent`) to #1740AD.
- **Layers, top first:** `G` (#123A8F; white in the dark appearance) in its
  own group; `PlateFace` (white) over `PlateEdge` (#C9D8F5) in a second
  group with specular highlight and 25 % translucency. Each layer is one
  flat shape; glass, shadow and the dark, clear and tinted appearances are
  rendered by the system.
- **Older systems:** below iOS 26 the build derives flat PNG icons from the
  same document; there is no separate asset set.
- **Checking it:** `ictool AppIcon.icon --export-image` (inside Icon
  Composer.app) renders each appearance — Default, Dark, ClearLight,
  ClearDark, TintedLight, TintedDark — without a build.

## Screens

- **App · Setup guide** (`app/GyroGlide/SetupGuideView.swift`) — full
  screen over the control page on first launch, and from the settings.
  Five `GuidePage`s: welcome; open the Bridge on the Mac (download row);
  add the plugin to the CAD app (download row); connect (`BridgeRows` on a
  glass panel, Continue enabled once the chosen Bridge is reachable); how
  to steer (four `InstructionRow`s, "Start steering"). Back and Skip at
  the top, `PageDots` at the bottom.
- **App · Settings** (`app/GyroGlide/SettingsView.swift`) — a sheet with a
  standard grouped list: Your Mac (`BridgeRows`), Show the setup
  guide, Advanced (the tuning sliders with their values and Reset to
  defaults); Done.
- **App · Control** (`app/GyroGlide/TouchControlView.swift`) — full screen
  on the `Backdrop`: the `StatusDot` in the top-left corner and the gear
  (`CornerIconButton`) in the top-right corner, without surfaces, two
  `GripZone`s (Move in the upper 40 %, Turn below; the held zone is
  active), "Double-tap to fit all" at the bottom with the views button
  (`CornerMenu`, a cube) in the bottom-right corner, where the thumb
  reaches it: Front, Back, Left, Right, Top, Bottom, Isometric, then
  "Level the horizon" and "Fit all"; it is disabled without a Bridge and
  while a grip is held. No sensor values.
  Haptics: a medium impact on grab, a light one on release, a rigid
  impact on fit all; the CAD app's view feedback plays Core Haptics
  patterns of its own that no tap resembles: a detent is a 90 ms low
  rumble with a knock at its edge, leaving a cone a 50 ms softer rumble (a heavy impact without Core
  Haptics); a snap plays nothing, since the detent already marked it. A
  view swept past plays nothing, because the Bridge reports a detent only
  once the view has stayed on it. VoiceOver offers "Fit all" as
  an action on the surface, and the views button as "Views".
- **Bridge · Menu** (`bridge/GyroGlide Bridge/AppDelegate.swift`) — the
  status-item menu, written for the person using Gyroglide, not for a
  developer. From the top: one status line with a small dot in a semantic
  colour ("iPhone connected" green while frames arrive, "Waiting for your
  iPhone" tertiary with the subtitle "Touch the screen on your iPhone to
  connect" — the App sends only while its screen is touched, so an idle
  phone looks absent —, "Test motion: …" accent, "Paused" orange,
  "Another Gyroglide Bridge is running" red); a line per plugin that needs an action ("Install FreeCAD
  Plugin…", "Update Rhino 9 Plugin…") and none otherwise; "Set Up
  Gyroglide…", "Check for Updates…", "Open at Login" (checkmark);
  **Advanced** (input source with the test motions, "Send to CAD Apps",
  each plugin's version, Debug Panel); "Quit Gyroglide Bridge" (⌘Q).
  Installing from the menu shows a standard alert with the result, naming
  the apps to restart.
- **Bridge · Setup window** (`bridge/GyroGlide Bridge/SetupWindow.swift`)
  — 560 × 460 pt, four pages with page dots and Back / Continue (Done on
  the last): Welcome (the app icon, iPhone → Bridge → CAD plugin), iPhone
  (QR code for the TestFlight link), CAD app (each CAD app found with
  Ready / Not installed / Update from … / Open it once first, one
  **Install Plugins** button, links to FreeCAD and Rhino when none is
  found, "Pull requests are welcome"), Connect (asks to open the App,
  choose this Mac and touch the screen; a spinner that turns into "Your
  iPhone is connected" at the first frame and stays so while the window is
  open, and a **Start automatically** switch).
  Opens on the first start; closing it counts as finished.
- **Bridge · Plugin offer** — once per Bridge version after the setup was
  finished, when a found CAD app has an older plugin, a standard alert
  asks "Install the Gyroglide plugin for …?" with **Install** (default)
  and **Not Now**.
- **Bridge · Debug panel** (`bridge/GyroGlide Bridge/DebugPanelView.swift`)
  — status, rate, axes, counters, last frame JSON, frame log.
