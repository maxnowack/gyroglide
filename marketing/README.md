# Marketing

The App Store listing of the Gyroglide App, its texts and screenshots,
and the images of the repository's README.
How a release is made, and when these are uploaded, is in
`docs/RELEASE.md`.

```
appstore/                       the listing in the layout `fastlane deliver` reads
  en-US/name.txt …              name (30), subtitle (30), keywords (100 bytes),
                                promotional text (170), description (4000), URLs
  primary_category.txt …        categories and copyright
  testflight_what_to_test.txt   the "What to Test" note for TestFlight builds
store-screenshots/
  copy.json                     eyebrow, headline, subline per screenshot
  source/app/*.png              captures of the App, 1206 × 2622 (iPhone 17)
  source/cad/*.png              FreeCAD renders of a sample part
  render_cad.py                 makes source/cad inside FreeCAD
  generate.py                   renders out/ with headless Chromium
  out/ios-6.9/, out/ios-6.5/    the deliverables, 1290 × 2796 and 1242 × 2688
readme/
  icon.png                      the App icon, exported from app/GyroGlide/AppIcon.icon
  hero.png, button-*.png        the README's hero and download buttons
  generate.py                   renders hero.png and the buttons
```

Rules for the copy: every claim is true of the App and visible in the
screenshot beneath it; third-party names (FreeCAD, Rhino) appear in the
description where Gyroglide works with them, never in the keywords; no
3Dconnexion trademark appears anywhere.

## Regenerating the screenshots

1. **CAD renders** (only when the part should change):
   `open -n -a FreeCAD --args "$PWD/marketing/store-screenshots/render_cad.py"`;
   FreeCAD writes `source/cad/` and closes.
2. **App captures:** on the fixed simulator (holding the `ios-simulator`
   lock), with a Bridge running on this Mac, capture with
   `xcrun simctl io <udid> screenshot`:
   `welcome` (the guide's first page), `connect` (the guide's connect page
   with the Mac checked), `control` (the control page, connected), `views`
   (the control page with the views menu open). Hide the status bar's
   clutter first with
   `xcrun simctl status_bar <udid> override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3`.
3. `python3 -I marketing/store-screenshots/generate.py`.

The README's hero and buttons: `python3 -I marketing/readme/generate.py`
(it reuses `store-screenshots/source`).

The README icon comes from Icon Composer's `ictool`:
`"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" app/GyroGlide/AppIcon.icon --export-image --output-file marketing/readme/icon.png --platform macOS --rendition Default --width 256 --height 256 --scale 2`.
