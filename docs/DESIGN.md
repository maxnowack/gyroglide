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

*(Not yet extracted. Candidates found in the screens: the hold-to-stream
touch surface, the axis value bar, the Bridge list row, the status dot.)*

## Screens

- **App · Connect** (`app/GyroGlide/HostSelectionView.swift`) — title, the
  Bonjour Bridge list with refresh, the manual IP field.
- **App · Control** (`app/GyroGlide/TouchControlView.swift`) — the
  hold-to-stream surface, the live axis values, the back-to-settings
  control.
- **Bridge · Menu** (`bridge/GyroGlide Bridge/AppDelegate.swift`) — the
  status-item menu.
- **Bridge · Debug panel** (`bridge/GyroGlide Bridge/DebugPanelView.swift`)
  — status, rate, axes, counters, last frame JSON, frame log.
