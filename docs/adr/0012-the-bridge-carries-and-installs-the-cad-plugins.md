# 0012 – The Bridge carries and installs the CAD plugins

- Status: accepted
- Date: 2026-12-16

## Context

Release 1.0.0 shipped three zips: the Bridge, the FreeCAD plugin and the
Rhino plugin, each installed by hand
(`0011-the-mac-side-ships-as-github-release-assets-and-the-app-through-testflight.md`).
Since `0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md` the
Bridge and the plugins speak `orient` and `pose` to each other, so a
plugin from one release and a Bridge from another can fail silently. A
user also had to find FreeCAD's macro folder, run the macro after every
FreeCAD start, and drag a `.rhp` onto Rhino. The user asked for one
download and for the Bridge to install the plugins
(`plans/done/BRIDGE_INSTALLS_PLUGINS.md`).

A spike settled where the plugins go:

- FreeCAD keeps its user data per version in
  `~/Library/Application Support/FreeCAD/v<major>-<minor>/`; an addon in
  its `Mod/` folder with an `InitGui.py` runs at every GUI start.
- Rhino removes a package folder that its package manager, Yak, did not
  install. Rhino's own Yak (`<Rhino.app>/Contents/Resources/bin/yak`)
  installs a `.yak` package from a local folder into
  `~/Library/Application Support/McNeel/Rhinoceros/packages/<8.0|9.0>/`,
  and Rhino loads it at the next start, even beside a 1.0.0 path
  registration.

## Decision

- The release asset is one notarized `Gyroglide.dmg` with the Bridge and
  a link to Applications.
- The Bridge carries the plugins in `Contents/Resources/Plugins`: the
  FreeCAD addon (`InitGui.py`, `gyroglide_freecad.py`, the macro) and the
  Rhino package `gyroglide-<version>-rh8_19-mac.yak`, built by
  `scripts/release.sh` and placed in the archived app before the export
  signs it.
- The Bridge installs them (`PluginInstaller`): for FreeCAD it copies the
  addon to `Mod/Gyroglide` and the macro to `Macro/` in every version
  folder; for Rhino 8 and 9 it runs that Rhino's Yak. It offers this once
  per Bridge version and lists every CAD app with its state under
  **CAD Plugins** in its menu, with an update when an older plugin is
  installed.
- The FreeCAD plugin starts with FreeCAD as an addon and listens on
  `127.0.0.1` only.
- The plugins carry the Bridge's version; a release bumps all three
  together.

## Consequences

- A user downloads one file and never touches a plugin folder; the
  Bridge and its plugins always come from the same release.
- The Bridge writes into folders owned by FreeCAD and Rhino; it removes
  only what Gyroglide put there (1.0.0's module in the macro folder, an
  older Yak package).
- Building a release needs Rhino 8 or 9 on the build Mac for its `yak`.
- Yak splits a `--source` path at spaces, and the Bridge lives in
  "Gyroglide Bridge.app"; the Bridge hands the package over from a
  temporary folder.
- A plugin change still needs a restart of the CAD app, and a new Bridge
  to ship it.
