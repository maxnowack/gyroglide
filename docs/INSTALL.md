# Install Gyroglide

This guide owns how a user installs, updates and troubleshoots Gyroglide
from a release. Building from source is in `README.md` §"Build from
source"; how a release is made is in `docs/RELEASE.md`.

Gyroglide has three parts, and you need all three:

| Part | Where it runs | Where you get it |
| --- | --- | --- |
| **Gyroglide** (the App) | your iPhone | TestFlight: [join the beta](https://testflight.apple.com/join/bvwsE1Rq) |
| **Gyroglide Bridge** | your Mac's menu bar | `Gyroglide-Bridge.zip` from the [latest release](https://github.com/maxnowack/gyroglide/releases/latest) |
| **The plugin for your CAD app** | FreeCAD or Rhino on your Mac | `Gyroglide-FreeCAD.zip` or `Gyroglide-Rhino.zip` from the same release |

You need a Mac on macOS 26.5 or later and an iPhone on iOS 18.6 or later,
both on the same Wi-Fi.

## Bridge

1. Download `Gyroglide-Bridge.zip` and double-click it.
2. Drag **GyroGlide Bridge** into your Applications folder and open it.
   A Gyroglide icon appears in the menu bar; there is no window.
3. If macOS asks whether the Bridge may accept incoming network
   connections, choose **Allow**. Without it your iPhone cannot reach it.
4. Optional: to start it with your Mac, add it under **System Settings →
   General → Login Items**.

The Bridge is signed and notarized by Apple, so it opens without a
warning.

## FreeCAD

1. Download `Gyroglide-FreeCAD.zip` and double-click it.
2. In FreeCAD, open **Macro → Macros…** and note the folder shown as
   **User macros location**.
3. Copy `Gyroglide.FCMacro` and `gyroglide_freecad.py` into that folder.
   Both files must sit side by side.
4. Open a model, then select `Gyroglide.FCMacro` in **Macro → Macros…**
   and click **Execute**. The Report View says that Gyroglide is
   listening. Run the macro again to stop it.

Run the macro each time you start FreeCAD. To make that one click, add it
to a toolbar: **Tools → Customize → Macros**, then add the macro to a
toolbar.

## Rhino

For Rhino 8 (Service Release 19 or later) and Rhino 9 for Mac.

1. Download `Gyroglide-Rhino.zip` and double-click it.
2. Drag `Gyroglide.rhp` onto Rhino's window. Rhino installs the plugin
   and loads it with every start from then on; it listens at once.
3. Type the command `Gyroglide` to see its status or to stop and start it.

Keep `Gyroglide.rhp` where it is after installing: Rhino loads it from
that place. A folder in your Documents is a good spot.

## iPhone

1. Open <https://testflight.apple.com/join/bvwsE1Rq> on your iPhone, install TestFlight if asked, and install
   **Gyroglide**.
2. Open it. The setup guide walks you through the Mac side and finds your
   Bridge. Allow **Local Network** access when iOS asks; without it the
   App cannot see the Bridge.
3. Hold the lower part of the screen and turn the phone to turn the
   model. Drag on the upper part to pan, swipe up or down on the lower
   part to zoom, and double-tap to fit everything into view. The cube
   button opens the standard views.

## Update

Download the new release and replace each part: the Bridge in
Applications, the two FreeCAD files in the macro folder, and
`Gyroglide.rhp` in its folder (then restart Rhino). The release notes say
when the Bridge and the plugins must be updated together.

## Troubleshooting

| What you see | What to do |
| --- | --- |
| The App finds no Bridge | Check that the Bridge runs (menu bar icon), that both devices are on the same Wi-Fi, and that the App has **Local Network** access in iOS **Settings → Privacy & Security → Local Network**. Networks that isolate devices from each other (guest or hotel Wi-Fi) block Gyroglide. Enter the Mac's address by hand under **Settings → Enter address manually** if discovery is blocked. |
| The App is connected, but the view does not move | Make sure the plugin runs: in FreeCAD run the macro (the Report View confirms it), in Rhino type `Gyroglide`. Only one copy of each can listen: quit a second FreeCAD or Rhino. |
| The Bridge menu shows "Status: failed" | Another Bridge is already running. Quit it and open the Bridge again. |
| macOS asks again about incoming connections | Allow them; the firewall asks once per Bridge version. |
| The view keeps moving a moment after you let go | The Wi-Fi dropped frames; the view stops on its own within a fifth of a second. |

Still stuck? Open the Bridge's **Debug Panel** from its menu, and in
FreeCAD run `status()` in the Python console; then open an
[issue](https://github.com/maxnowack/gyroglide/issues) with what they show.
