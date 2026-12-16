# A new user sets the App up and connects to their Mac

- Covers: Setup guide (all five pages), Settings (reopening the guide),
  Control (arrival)
- Build: Debug, on the shared simulator for the screens or on an iPhone;
  no arming. The simulator proves the screens and the connection, not
  motion.

## Preconditions

- A Bridge runs on a Mac in the same network (the debug build is enough)
  and advertises `_gyroglide._tcp`.
- The App is freshly installed (`xcrun simctl uninstall <udid>
  dev.nowack.gyroglide` on the simulator, delete the App on a phone), so the
  guide has not been completed and no Bridge is remembered.

## Steps

1. Launch the App. The guide's welcome page shows "Steer your 3D models
   with your iPhone", a Skip button, "Get started" and five page dots,
   the first one current.
2. Tap "Get started". "Open the Bridge on your Mac" shows, with "The
   download link arrives with the first release." and a Back button.
3. Tap "Continue". "Add the plugin to your CAD app" shows, naming FreeCAD
   as the app supported today, with the same download note.
4. Tap "Continue". "Connect to your Mac" shows; within a few seconds the
   Bridge appears in the list; "Continue" is disabled. (Grant the
   local-network prompt if it appears.)
5. Tap the Bridge's row. A green check appears beside it and "Continue"
   becomes enabled.
6. Tap "Continue". "How to steer" lists Turn, Zoom, Move and Fit all; the
   top shows Back but no Skip; the button reads "Start steering".
7. Tap "Start steering". The control page shows a green dot alone in
   the top-left corner, the gear in the top-right corner, the Move and Turn zones and
   "Double-tap to fit all".
8. Relaunch the App. The control page shows directly, without the guide,
   and reaches the green dot without any tap.
9. Tap the gear, then "Show the setup guide". The guide opens on its
   welcome page; tap "Skip". The control page shows again.

## Assertions

- After step 7 and after step 8 the status is the green dot alone, read out
  by VoiceOver as "Connected to <Bridge name>"; nowhere does the App show a sensor value or an axis
  number.
- The guide does not open by itself after step 7.

## Screen reader pass

With VoiceOver on, the same steps announce: each page's title as a
header, then its text; the page dots as "Step n of 5"; "Back, button",
"Skip, button" with the hint that the guide can be reopened in the
settings; on the connect page the Bridge row as a button and, once
chosen, "Connected"; "Continue, dimmed" before a Bridge is reachable. On
the control page: the status sentence with the hint "Opens the settings",
"Settings, button", and the control surface with the action "Fit all".
