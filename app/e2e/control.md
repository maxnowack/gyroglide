# The user steers the model in their CAD app with one thumb

- Covers: Control (grip zones, views menu, snapping haptics), Settings
  (opening, rotation mode)
- Build: Debug on a physical iPhone; the simulator has no motion sensors
  (`app/AGENTS.md` §"Verifying a change"). The phone is held by the user,
  who reports each observation.

## Preconditions

- The Bridge runs on the Mac with its source set to iPhone; FreeCAD runs
  with the Gyroglide macro started and a model open.
- The App is set up and connected (`setup-guide.md`, steps 1–7, or a
  remembered Bridge).
- Settings ▸ Rotation is Grab; Settings ▸ Advanced ▸ Reset to defaults.

## Steps

1. Look at the control page. It shows a green dot alone in the top-left
   corner (VoiceOver: "Connected to <Bridge name>"), the gear in the
   top-right corner, the Move zone above the Turn zone, "Double-tap to
   fit all" and the cube in the bottom-right corner; no numbers.
2. Hold the Turn zone and turn the phone left and right. The zone
   highlights while held; the model turns the same way; lifting the thumb
   stops it where it is.
3. Hold the Turn zone and swipe up, then down. The view zooms in, then
   out.
4. Hold the Move zone and drag right, then up. The model slides right,
   then up; turning the phone meanwhile does nothing.
5. Double-tap anywhere on the surface. FreeCAD fits all, once.
6. Tap the cube and choose Front. The view turns to the front over a
   quarter second and keeps its zoom. Repeat with Top and Isometric.
7. Hold the Turn zone and turn slowly to the left until the model's side
   faces you, and pause there: the phone clicks once, a moment after the
   view arrives. Lift the thumb, letting it drift a few degrees: the view
   settles onto the side view without a further vibration. Grab again,
   hold the phone still at a standard view for two seconds: nothing
   repeats. Turn away by about 30°: a soft rumble as the view leaves;
   lift: no knock, the view stays where it is. Swing the phone quickly
   past several sides without pausing: no vibration. Run once with
   FreeCAD and Rhino both receiving: each still clicks once.
8. Roll the phone so the horizon tilts, lift, then tap the cube and
   choose "Level the horizon". The horizon is level again and the view
   still looks the same way.
9. Quit the Bridge on the Mac. Within a few seconds the dot turns amber
   with "Searching…" beside it; restart the Bridge and the green dot
   returns alone, without a tap.

## Assertions

- Every movement in steps 2–9 starts within a frame or two of the gesture
  and stops when the thumb lifts.
- The App shows no sensor values or axis numbers at any step.

## Screen reader pass

With VoiceOver on: the status sentence with "Opens the settings";
"Settings, button"; the surface as "Control surface" with the hint about
the upper and lower areas and the action "Fit all" (swipe up or down to
reach it, double-tap to perform; FreeCAD fits all); the cube as
"Views, button", whose menu reads each view by name. In the settings the
Rotation switch reads its selected segment and the sentence below it.
