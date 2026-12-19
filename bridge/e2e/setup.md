# A new user sets up the Mac side

Covers `docs/SPEC.md` §"Set up the Mac side (Bridge)".

## Setup

- A Bridge build with the plugins in `Contents/Resources/Plugins` (a
  release build, or a debug build with the plugins copied in).
- `defaults delete dev.nowack.gyroglide.bridge setupDone`, so the window
  opens as on a first start.

## Steps

| # | Action | Expected |
| --- | --- | --- |
| 1 | Start the Bridge. | **Set Up Gyroglide** opens on the Welcome page: the app icon, "Welcome to Gyroglide", iPhone app → This Bridge → CAD plugin. Accent elements are the icon's blue. |
| 2 | Continue. | A QR code; scanned with an iPhone it opens the TestFlight beta. The link below it opens the same page. |
| 3 | Continue. | Each installed FreeCAD and Rhino 8/9 with its state. With older or missing plugins, **Install Plugins** installs them and says which apps to restart. With none installed: "No FreeCAD or Rhino found", links to both. "Pull requests are welcome" links to GitHub. |
| 4 | Continue. | "Waiting for your iPhone…". Open the App on the iPhone, choose this Mac and touch the screen: the line turns into "Your iPhone is connected", and stays so after you let go. |
| 5 | Turn on **Start automatically**. | The Bridge appears under System Settings → General → Login Items. |
| 6 | Done, then quit and start the Bridge again. | The window does not open again. |
| 7 | *(user)* Open the menu, choose **Set Up Gyroglide…**. | The window opens on the Welcome page. The menu's first line states the connection in plain words: with the App open but untouched, "Waiting for your iPhone" with "Touch the screen on your iPhone to connect" beneath; reopened while touching the App's screen, "iPhone connected"; test motions sit under **Advanced**. |

## Last run

2026-12-16, agent, debug build with the 1.1.0 plugins: steps 1–4
(FreeCAD and Rhino 9 Ready; waiting state; Start automatically shown,
not turned on). Not run: the "none found" branch (both are installed on
this Mac), steps 5–7.
