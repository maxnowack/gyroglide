# Design

This document owns the visual appearance of the product: the tokens, the
component vocabulary built on them, and the states every component renders.
It is extended in the same change set that adds a token or a component
(`docs/ARCHITECTURE_PRINCIPLES.md` §"Design system"). What the product
*does* lives in `docs/SPEC.md`; how it is built lives in
`docs/ARCHITECTURE.md`.

**State on adoption (2026-12-10):** the screens below were built before
this document existed. They style with literals in the views (system fonts
with fixed sizes, `Color.white` with opacities) and there is no token set
and no component library yet. Until the tokens are extracted, a change to a
screen keeps to the literals that screen already uses and adds none; the
extraction is open work in `plans/README.md`.

## Principles

- **The phone is an instrument, not a screen to read.** The control page is
  one large touch surface that works without looking at it; information on
  it is secondary.
- **Platform first.** Standard SwiftUI on iOS and AppKit menus on macOS; the
  Bridge lives in the menu bar and shows a window only for debugging.
- **Diagnostics are honest.** Every number shown is the live value, never a
  smoothed or invented one.

## Tokens

*(Not yet extracted — see the state note above. One subsection each once
they are: colour, typography, spacing, shape, elevation, motion.)*

## Components

*(Not yet extracted. Candidates found in the screens: the grip zone, the
axis value bar, the Bridge list row, the status dot.)*

## Screens

- **App · Settings** (`app/GyroGlide/SettingsView.swift`,
  `HostSelectionView.swift`) — a sheet over the control page: title, the
  controls explained, the Bonjour Bridge list with refresh, the manual IP
  field; a Tuning link (a standard form of labeled sliders with their
  values) and Done.
- **App · Control** (`app/GyroGlide/TouchControlView.swift`) — full
  screen on black: the grip zones (pan in the upper 40 %, rotate below;
  the grabbed zone is tinted while streaming), the live axis values and
  the double-tap hint at the bottom, a top bar with the Grab/Tilt mode
  switch and the gear button. Haptics: a medium impact on grab, a light
  one on release, a rigid impact on fit all.
- **Bridge · Menu** (`bridge/GyroGlide Bridge/AppDelegate.swift`) — the
  status-item menu.
- **Bridge · Debug panel** (`bridge/GyroGlide Bridge/DebugPanelView.swift`)
  — status, rate, axes, counters, last frame JSON, frame log.
