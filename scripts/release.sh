#!/bin/bash
# Builds the Mac-side release assets into OUT (docs/RELEASE.md §"Release procedure"):
#   Gyroglide-Bridge.zip   the Bridge, Developer ID signed; notarized and stapled
#                          when ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID are set
#   Gyroglide-FreeCAD.zip  the macro and the module
#   Gyroglide-Rhino.zip    Gyroglide.rhp
# Usage: scripts/release.sh OUT   (OUT must be outside the repository)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: scripts/release.sh OUT}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
case "$OUT/" in "$ROOT"/*) echo "OUT must be outside the repository" >&2; exit 1 ;; esac

TEAM=95ZC649QPM
GUIDE="https://github.com/maxnowack/gyroglide/blob/main/docs/INSTALL.md"
WORK="$OUT/work"
rm -rf "$WORK" "$OUT"/Gyroglide-*.zip
mkdir -p "$WORK"

echo "== Bridge"
cat > "$WORK/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>developer-id</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
</dict>
</plist>
EOF
xcodebuild -quiet -project "$ROOT/bridge/GyroGlide Bridge.xcodeproj" -scheme "GyroGlide Bridge" \
    -configuration Release -archivePath "$WORK/Bridge.xcarchive" archive
xcodebuild -quiet -exportArchive -archivePath "$WORK/Bridge.xcarchive" \
    -exportOptionsPlist "$WORK/ExportOptions.plist" -exportPath "$WORK/Bridge" -allowProvisioningUpdates
APP="$WORK/Bridge/GyroGlide Bridge.app"
codesign --verify --deep --strict "$APP"
if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
    ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
    xcrun notarytool submit "$WORK/notarize.zip" --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" \
        --issuer "$ASC_ISSUER_ID" --wait
    xcrun stapler staple "$APP"
    spctl --assess --type execute --verbose "$APP"
else
    echo "warning: ASC_KEY_* not set; the Bridge is signed but not notarized" >&2
fi
ditto -c -k --keepParent "$APP" "$OUT/Gyroglide-Bridge.zip"

echo "== FreeCAD plugin"
mkdir -p "$WORK/Gyroglide-FreeCAD"
cp "$ROOT/freecad/Gyroglide.FCMacro" "$ROOT/freecad/gyroglide_freecad.py" "$WORK/Gyroglide-FreeCAD/"
cat > "$WORK/Gyroglide-FreeCAD/README.txt" <<EOF
Gyroglide plugin for FreeCAD

1. In FreeCAD, open Macro > Macros... and note the folder shown under
   "User macros location".
2. Copy Gyroglide.FCMacro and gyroglide_freecad.py into that folder.
3. Open a model, then run Gyroglide.FCMacro from Macro > Macros....
   Run it again to stop.

Full guide: $GUIDE#freecad
EOF
(cd "$WORK" && ditto -c -k --keepParent Gyroglide-FreeCAD "$OUT/Gyroglide-FreeCAD.zip")

echo "== Rhino plugin"
dotnet build "$ROOT/rhino/Gyroglide.Rhino.slnx" -c Release -nologo -v quiet
mkdir -p "$WORK/Gyroglide-Rhino"
cp "$ROOT/rhino/src/Gyroglide.RhinoPlugin/bin/Release/net7.0/Gyroglide.rhp" "$WORK/Gyroglide-Rhino/"
cat > "$WORK/Gyroglide-Rhino/README.txt" <<EOF
Gyroglide plugin for Rhino 8 (SR19 or later) and Rhino 9 for Mac

1. Open Rhino.
2. Drag Gyroglide.rhp onto Rhino's window. From then on it loads with
   Rhino and listens at once.
3. The Gyroglide command shows its status and starts or stops it.

Full guide: $GUIDE#rhino
EOF
(cd "$WORK" && ditto -c -k --keepParent Gyroglide-Rhino "$OUT/Gyroglide-Rhino.zip")

echo "== Done"
ls -l "$OUT"/Gyroglide-*.zip
