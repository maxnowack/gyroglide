# Install Gyroglide

This guide owns how a user installs, updates and troubleshoots Gyroglide
from a release. Building from source is in `README.md` §"Build from
source"; how a release is made is in `docs/RELEASE.md`.

Gyroglide has three parts. You download two of them; the third comes with
the Bridge:

| Part | Where it runs | Where you get it |
| --- | --- | --- |
| **Gyroglide** (the App) | your iPhone | TestFlight: [join the beta](https://testflight.apple.com/join/bvwsE1Rq) |
| **Gyroglide Bridge** | your Mac's menu bar | `Gyroglide.dmg` from the [latest release](https://github.com/maxnowack/gyroglide/releases/latest) |
| **The plugin for your CAD app** | FreeCAD or Rhino on your Mac | carried by the Bridge, which installs it |

You need a Mac on macOS 26.5 or later and an iPhone on iOS 18.6 or later,
both on the same Wi-Fi.

## Bridge

1. Download `Gyroglide.dmg` and open it.
2. Drag **Gyroglide Bridge** onto **Applications**, then open it from
   your Applications folder. A Gyroglide icon appears in the menu bar,
   and on the first start the **Set Up Gyroglide** window opens.
3. If macOS asks whether the Bridge may accept incoming network
   connections, choose **Allow**. Without it your iPhone cannot reach it.
4. The setup window walks you through the rest: a QR code for the iPhone
   app, the plugin for each FreeCAD and Rhino it found (**Install
   Plugins**), and connecting your iPhone. On its last page, turn on
   **Start automatically** so the Bridge opens when you log in. **Set Up
   Gyroglide…** in the menu opens it again.

The Bridge is signed and notarized by Apple, so it opens without a
warning.

## FreeCAD

The Bridge installs the plugin: choose **Install Plugins** in the setup
window, or **Install FreeCAD Plugin…** in its menu. Then restart
FreeCAD. From then on Gyroglide starts with FreeCAD by itself; the Report
View says that it is listening.

- If the setup window says **Open it once first**, FreeCAD has not made
  its settings folder yet. Open FreeCAD once, quit
  it, and install again.
- To stop or start Gyroglide by hand, run the macro `Gyroglide.FCMacro`
  from **Macro → Macros…**. The Bridge puts it there.

## Rhino

For Rhino 8 (Service Release 19 or later) and Rhino 9 for Mac.

The Bridge installs the plugin through Rhino's own package manager:
choose **Install Plugins** in the setup window, or **Install Rhino 9
Plugin…** (or Rhino 8) in its menu. Then restart Rhino. From then
on it loads with Rhino and listens at once; the command `Gyroglide` shows
its status and stops or starts it. It also appears in Rhino's Package
Manager as **gyroglide**.

## iPhone

1. Open <https://testflight.apple.com/join/bvwsE1Rq> on your iPhone,
   install TestFlight if asked, and install **Gyroglide**.
2. Open it. The setup guide walks you through the Mac side and finds your
   Bridge. Allow **Local Network** access when iOS asks; without it the
   App cannot see the Bridge.
3. Hold the lower part of the screen and turn the phone to turn the
   model. Drag on the upper part to pan, swipe up or down on the lower
   part to zoom, and double-tap to fit everything into view. The cube
   button opens the standard views.

## Update

From 1.2.0 on the Bridge updates itself: it checks GitHub once a day and
offers a new version in a window; **Check for Updates…** in its menu
checks at once. Coming from 1.0.0 or 1.1.0, download the new
`Gyroglide.dmg` once and drag the Bridge onto Applications, replacing the
old one. After an update the Bridge offers to update the
plugins; its menu shows **Update … Plugin** for each one that is older.
Restart the CAD app after the update. The Bridge and its plugins always
come from the same release.

Coming from 1.0.0, where the plugins were installed by hand: the Bridge
removes the module that 1.0.0 put in FreeCAD's macro folder. A
`Gyroglide.rhp` that you dragged onto Rhino can stay where it is; Rhino
loads the installed package instead. Delete the old file if you like.

## Troubleshooting

| What you see | What to do |
| --- | --- |
| The App finds no Bridge | Check that the Bridge runs (menu bar icon), that both devices are on the same Wi-Fi, and that the App has **Local Network** access in iOS **Settings → Privacy & Security → Local Network**. Networks that isolate devices from each other (guest or hotel Wi-Fi) block Gyroglide. Enter the Mac's address by hand under **Settings → Enter address manually** if discovery is blocked. |
| The App is connected, but the view does not move | Open **Set Up Gyroglide…** from the Bridge menu: the plugin must show **Ready**. Restart the CAD app after installing. In FreeCAD the Report View says whether Gyroglide listens; in Rhino type `Gyroglide`. Only one copy of each can listen: quit a second FreeCAD or Rhino. |
| The plugin could not be installed | The Bridge says why. For Rhino, update Rhino and try again; its package manager comes with Rhino 8 and 9. |
| The Bridge menu shows "Status: failed" | Another Bridge is already running. Quit it and open the Bridge again. |
| macOS asks again about incoming connections | Allow them; the firewall asks once per Bridge version. |
| The view keeps moving a moment after you let go | The Wi-Fi dropped frames; the view stops on its own within a fifth of a second. |

Still stuck? Open the Bridge's **Debug Panel** from its menu, and in
FreeCAD run `gyroglide_freecad.status()` in the Python console; then open
an [issue](https://github.com/maxnowack/gyroglide/issues) with what they
show.
