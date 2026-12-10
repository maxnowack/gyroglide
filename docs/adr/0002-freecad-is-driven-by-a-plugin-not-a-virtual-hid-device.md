# 0002 – Gyroglide drives FreeCAD through a plugin, not a virtual HID device

- Status: accepted
- Date: 2026-12-10 (records the decision made with the proof-of-concept plan
  in 2026; see `plans/done/PROOF_OF_CONCEPT.md`)

## Context

The first approach was to make the Mac see a 3D mouse: a virtual HID device
that presents six axes, so that every application with 3D-mouse support
would accept the iPhone as input without knowing about Gyroglide.

Rejected alternatives, with the reason each was rejected:

- **CoreHID `HIDVirtualDevice`.** Requires the
  `com.apple.developer.hid.virtual.device` entitlement, which Apple grants
  only through a restricted request process. Without it the device cannot
  be created at all.
- **DriverKit system extension.** Application-agnostic, but needs a
  DriverKit entitlement, system-extension installation and user approval in
  System Settings — signing and installation work out of proportion to a
  proof of concept.
- **Karabiner VirtualHIDDevice, a 3Dconnexion SDK shim, accessibility
  keyboard/mouse emulation.** Each depends on a third party's driver or
  protocol, or loses the six-axis signal.

## Decision

We drive the CAD application from inside it: a FreeCAD Python plugin
receives motion frames and moves the active 3D view through FreeCAD's own
Python GUI API. A macOS Bridge app sits between the iPhone and the plugin.
The product needs no entitlement, no driver and no 3Dconnexion software.

## Consequences

- Every supported CAD application needs its own plugin; today only FreeCAD
  is supported.
- The plugin depends on FreeCAD's camera API, which varies across FreeCAD
  versions (`freecad/AGENTS.md`).
- The old CoreHID code is no longer in the build; it is retrievable from
  git history. Reviving an application-agnostic path is a new ADR.
