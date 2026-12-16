# The Bridge installs the CAD plugins

## Status

**Done (2026-12-16): released as 1.1.0** (tag `v1.1.0`, GitHub release
with `Gyroglide.dmg`), published at the user's word "Push". Deviations from the design
below: the Rhino plugin installs through Rhino's own Yak (`yak install
--source=<folder>`) rather than by copying a package folder, because Rhino
deletes package folders Yak did not install; no `package.xml` is needed;
`scripts/release.sh` places the plugins in the archived app before the
export signs it, so `project.pbxproj` is untouched; Yak splits a source
path at spaces, so the Bridge hands the package over from a temporary
folder. Verified: `swift test` 36/36; the notarized DMG passes Gatekeeper;
its installer, run on this Mac, installed FreeCAD's addon and updated
Rhino 9's package from 1.0.0 to 1.1.0; after a restart FreeCAD (no macro
run) and Rhino listened, and a probe through the DMG's Bridge got detent,
snap and exit feedback from both. Not verified: the Bridge's own install
alert and menu clicks (the menu bar app was not reachable by the
desktop-control tool), and the App on an iPhone against 1.1.0. The user chose this approach
on 2026-12-16 ("Direkt B, die Bridge installiert die Plugins") over a disk
image that only carries the plugins as files, and confirmed the plan with
"Alle Phasen fertig machen".

## Goal

One download for the Mac: `Gyroglide.dmg` holds Gyroglide Bridge, and the
Bridge carries both plugins inside its app bundle and installs or updates
them with one click. Nobody copies a macro, drags an `.rhp` or runs a
macro after each FreeCAD start any more, and a Bridge never runs beside a
plugin from another release.

## What was found (2026-12-16, on the user's Mac)

- **FreeCAD** keeps its user data per version:
  `~/Library/Application Support/FreeCAD/v<major>-<minor>/` with `Mod/`
  and `Macro/` (here `v1-1` and `v26-3`). A folder in `Mod/` is an addon:
  FreeCAD runs its `InitGui.py` at every start of the GUI. An addon can
  therefore start the listener by itself; today the user must run the
  macro after each start.
- **Rhino for Mac** registers a dragged-in `.rhp` by its *path* in
  `~/Library/Application Support/McNeel/Rhinoceros/<8.0|9.0>/settings/`.
  Rhino also loads packages from its package folder
  (`…/McNeel/Rhinoceros/packages/<8.0|9.0>/<name>/<version>/`, the folder
  the package manager Yak installs into, with a `manifest.yml`). Whether
  Rhino for Mac loads a package placed there by another program, and what
  it does with a plugin that 1.0.0 already registered by path (same
  GUID), is **not verified** — phase 1 answers it before anything is
  built.
- The Bridge runs without the App Sandbox (Developer ID, hardened
  runtime), so it may write to these folders.

## Design

- **Plugins in the bundle.** The Bridge's `Contents/Resources/Plugins/`
  holds `FreeCAD/Gyroglide/` (the module, the macro, a new `InitGui.py`
  and `package.xml`) and `Rhino/Gyroglide/` (`Gyroglide.rhp` and
  `manifest.yml`). The Xcode build copies them from `freecad/` and from the
  Rhino Release build, so they always come from the same commit as the
  Bridge. Each carries the release version.
- **Where they go.** FreeCAD: `Mod/Gyroglide/` in every
  `FreeCAD/v*` folder that exists. Rhino: the package folder for every
  installed Rhino 8 or 9. If FreeCAD has never been started (no `v*`
  folder), the Bridge says so instead of guessing a folder.
- **The menu.** A section "CAD plugins" in the Bridge menu, one line per
  CAD app found on the Mac: *Install FreeCAD plugin*, *FreeCAD plugin
  1.1.0 ✓*, or *Update FreeCAD plugin (1.0.0 → 1.1.0)*; likewise for
  Rhino. A CAD app that is not installed gets no line.
- **First start and after an update** the Bridge asks once: "Install the
  plugin for FreeCAD and Rhino?" with the apps it found. After installing
  it says to restart the CAD app if it is running.
- **FreeCAD starts by itself.** `InitGui.py` starts the listener once
  FreeCAD's GUI is up. The macro stays for stopping and starting by hand.
  The plugin stays thin (ADR 0010): starting at launch is no decision
  about the interaction.
- **Old manual installs.** A 1.0.0 macro in the user's macro folder would
  bind the same port as the addon. The Bridge detects
  `Macro/gyroglide_freecad.py` and offers to remove it with the install.
  For Rhino, phase 1 decides how the path registration from 1.0.0 is
  handled.
- **Release.** `scripts/release.sh` builds one notarized `Gyroglide.dmg`
  (Bridge plus a link to Applications) instead of three zips. Version
  1.1.0 for the Bridge and both plugins; the App keeps 1.0.0 (its links
  point to the release page and keep working).

An ADR (0012) records that the Bridge distributes and installs the
plugins, and amends ADR 0011's release assets.

## Phases

### Phase 1 — Verify the install locations (spike)

- Copy the current plugins by hand into the folders above; start FreeCAD
  and Rhino 9 and check each loads Gyroglide and listens.
- Rhino: check package loading, and the behavior with the 1.0.0 path
  registration present.
- **DoD:** for both apps a written answer in this plan: the folder, what
  file layout loads, how an old install is cleaned up. Anything that does
  not work is brought back to the user before phase 2.

**Result (2026-12-16, Rhino 9.2 and FreeCAD 26.3 on the user's Mac):**

- **Rhino:** a folder copied into `packages/9.0/` by hand is *deleted* by
  Rhino at its next start. A package installed with Rhino's own Yak CLI
  (`<Rhino.app>/Contents/Resources/bin/yak install --source <folder>
  gyroglide <version>`, the folder holding the `.yak` file that
  `yak build --platform mac` makes from `Gyroglide.rhp` and
  `manifest.yml`) loads at the next start and listens on 55733. Yak keeps
  the installed version in `packages/<8.0|9.0>/gyroglide/manifest.txt`.
  With the 1.0.0 path registration still in Rhino's settings, Rhino
  loads the package copy; the old registration needs no cleanup. So the
  Bridge installs through each Rhino's own `yak`, from a feed folder in
  its bundle, and reads `manifest.txt` for the installed version.
- **FreeCAD:** a folder `Mod/Gyroglide/` with `InitGui.py`, the module and
  the macro loads at FreeCAD's start. `start()` refused to start without
  an open model ("active 3D view is not available"); it now needs only
  the GUI, since every tick looks for the active view anyway. With that,
  FreeCAD listens right after its start. Because the listener now runs
  whenever FreeCAD runs, it binds `127.0.0.1` instead of all interfaces
  (`docs/ARCHITECTURE.md` §"Trust boundaries"); the Bridge sends only to
  loopback.

### Phase 2 — Plugins ready to install

- FreeCAD: `InitGui.py` and `package.xml`; tests that the module starts
  once and only once.
- Rhino: `manifest.yml` and the build output the package needs.
- **DoD:** both load from their install folder on a fresh start, with
  their tests green.

### Phase 3 — The Bridge installs them

- Bundling via the Xcode build; an installer type in the Bridge that
  finds the CAD apps, reads the installed version, copies, updates and
  removes the 1.0.0 leftovers; the menu section and the one-time prompt.
- Unit tests for finding versions and folders and for refusing to write
  outside them, run against a temporary home folder.
- **DoD:** on this Mac the Bridge installs, shows ✓, updates from an older
  version, and FreeCAD and Rhino steer from the installed plugins after a
  restart; `swift test` green, no new warnings.

### Phase 4 — Release 1.1.0

- `release.sh` builds the notarized DMG; README, `docs/INSTALL.md`,
  `docs/RELEASE.md`, `docs/SPEC.md`, `docs/ARCHITECTURE.md`,
  `docs/DESIGN.md` (the new menu section), ADR 0012.
- **DoD:** the DMG, opened as a download would be, passes Gatekeeper; the
  Bridge from it installs both plugins; the GitHub release is created
  after the user's yes.

## Risks

- Rhino may not load a package it did not install itself; then the
  fallback is the path registration in Rhino's settings, which phase 1
  evaluates.
- FreeCAD's folder naming changes between versions (`v1-1`, `v26-3`);
  the Bridge installs into every existing one instead of predicting it.
- Writing into another app's folders can fail (permissions, a running CAD
  app); every failure is shown in the menu with what to do.
