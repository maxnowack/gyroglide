#!/bin/bash
# Builds the Mac-side release asset into OUT (docs/RELEASE.md §"Release procedure"):
#   Gyroglide.dmg   Gyroglide Bridge, which carries the FreeCAD addon and the
#                   Rhino package in Contents/Resources/Plugins and installs
#                   them (docs/adr/0012). Developer ID signed; notarized and
#                   stapled when ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID are set.
#   appcast.xml     The Sparkle feed naming this release, signed with the
#                   update key in the login keychain (account "gyroglide";
#                   docs/adr/0013).
# Needs Xcode, the .NET SDK and Rhino 8 or 9 (for its `yak build`).
# Usage: scripts/release.sh OUT   (OUT must be outside the repository)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: scripts/release.sh OUT}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
case "$OUT/" in "$ROOT"/*) echo "OUT must be outside the repository" >&2; exit 1 ;; esac

TEAM=95ZC649QPM
WORK="$OUT/work"
rm -rf "$WORK" "$OUT/Gyroglide.dmg" "$OUT/appcast.xml"
mkdir -p "$WORK"

echo "== Version"
BRIDGE_VERSION=$(sed -n 's/.*MARKETING_VERSION = \([0-9.]*\);/\1/p' \
    "$ROOT/bridge/GyroGlide Bridge.xcodeproj/project.pbxproj" | sort -u)
RHINO_VERSION=$(sed -n 's:.*<Version>\(.*\)</Version>.*:\1:p' \
    "$ROOT/rhino/src/Gyroglide.RhinoPlugin/Gyroglide.RhinoPlugin.csproj")
FREECAD_VERSION=$(sed -n 's/^__version__ = "\(.*\)"/\1/p' "$ROOT/freecad/gyroglide_freecad.py")
if [[ "$BRIDGE_VERSION" != "$RHINO_VERSION" || "$BRIDGE_VERSION" != "$FREECAD_VERSION" ]]; then
    echo "versions differ: Bridge $BRIDGE_VERSION, Rhino $RHINO_VERSION, FreeCAD $FREECAD_VERSION" >&2
    exit 1
fi
VERSION="$BRIDGE_VERSION"
echo "$VERSION"
# Sparkle compares build numbers: the Bridge's is MAJOR*10000+MINOR*100+PATCH.
IFS=. read -r MAJOR MINOR PATCH <<<"$VERSION"
BUILD=$((MAJOR * 10000 + MINOR * 100 + PATCH))
BRIDGE_BUILD=$(sed -n 's/.*CURRENT_PROJECT_VERSION = \([0-9]*\);/\1/p' \
    "$ROOT/bridge/GyroGlide Bridge.xcodeproj/project.pbxproj" | sort -u)
if [[ "$BRIDGE_BUILD" != "$BUILD" ]]; then
    echo "the Bridge's CURRENT_PROJECT_VERSION is $BRIDGE_BUILD, must be $BUILD for $VERSION" >&2
    exit 1
fi

echo "== Plugins"
PLUGINS="$WORK/Plugins"
mkdir -p "$PLUGINS/FreeCAD/Gyroglide" "$PLUGINS/Rhino" "$WORK/yak"
cp "$ROOT/freecad/InitGui.py" "$ROOT/freecad/gyroglide_freecad.py" "$ROOT/freecad/Gyroglide.FCMacro" \
    "$PLUGINS/FreeCAD/Gyroglide/"
dotnet build "$ROOT/rhino/Gyroglide.Rhino.slnx" -c Release -nologo -v quiet
cp "$ROOT/rhino/src/Gyroglide.RhinoPlugin/bin/Release/net7.0/Gyroglide.rhp" "$WORK/yak/"
sed "s/^version: VERSION$/version: $VERSION/" "$ROOT/rhino/manifest.yml" > "$WORK/yak/manifest.yml"
YAK="${YAK:-}"
for app in "/Applications/Rhino 9.app" "/Applications/Rhino 8.app"; do
    [[ -z "$YAK" && -x "$app/Contents/Resources/bin/yak" ]] && YAK="$app/Contents/Resources/bin/yak"
done
[[ -n "$YAK" ]] || { echo "Rhino's yak not found; set YAK" >&2; exit 1; }
(cd "$WORK/yak" && "$YAK" build --platform mac >/dev/null)
mv "$WORK"/yak/gyroglide-"$VERSION"-*.yak "$PLUGINS/Rhino/"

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
    -configuration Release -derivedDataPath "$WORK/derived" -archivePath "$WORK/Bridge.xcarchive" archive
# The plugins go into the archived app before the export, which signs the
# whole bundle again with the Developer ID, so they are sealed with it.
cp -R "$PLUGINS" "$WORK/Bridge.xcarchive/Products/Applications/GyroGlide Bridge.app/Contents/Resources/"
xcodebuild -quiet -exportArchive -archivePath "$WORK/Bridge.xcarchive" \
    -exportOptionsPlist "$WORK/ExportOptions.plist" -exportPath "$WORK/Bridge" -allowProvisioningUpdates
APP="$WORK/Bridge/GyroGlide Bridge.app"
codesign --verify --deep --strict "$APP"
test -f "$APP/Contents/Resources/Plugins/FreeCAD/Gyroglide/InitGui.py"
ls "$APP"/Contents/Resources/Plugins/Rhino/gyroglide-"$VERSION"-*.yak >/dev/null

echo "== Disk image"
mkdir -p "$WORK/dmg"
cp -R "$APP" "$WORK/dmg/Gyroglide Bridge.app"
ln -s /Applications "$WORK/dmg/Applications"
hdiutil create -quiet -volname "Gyroglide" -srcfolder "$WORK/dmg" -fs HFS+ -format UDZO "$OUT/Gyroglide.dmg"
codesign --sign "Developer ID Application" --timestamp "$OUT/Gyroglide.dmg"
if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
    xcrun notarytool submit "$OUT/Gyroglide.dmg" --key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" \
        --issuer "$ASC_ISSUER_ID" --wait
    xcrun stapler staple "$OUT/Gyroglide.dmg"
    spctl --assess --type open --context context:primary-signature --verbose "$OUT/Gyroglide.dmg"
else
    echo "warning: ASC_KEY_* not set; the disk image is signed but not notarized" >&2
fi

echo "== Appcast"
SIGN_UPDATE="$(find "$WORK/derived/SourcePackages/artifacts" -path '*Sparkle/bin/sign_update' | head -1)"
[[ -x "$SIGN_UPDATE" ]] || { echo "Sparkle's sign_update not found" >&2; exit 1; }
SIGNATURE=$("$SIGN_UPDATE" --account gyroglide "$OUT/Gyroglide.dmg")
MINIMUM=$(sed -n 's/.*MACOSX_DEPLOYMENT_TARGET = \([0-9.]*\);/\1/p' \
    "$ROOT/bridge/GyroGlide Bridge.xcodeproj/project.pbxproj" | sort -u | head -1)
cat > "$OUT/appcast.xml" <<APPCAST
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Gyroglide Bridge</title>
    <item>
      <title>Gyroglide $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MINIMUM</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>https://github.com/maxnowack/gyroglide/releases/tag/v$VERSION</sparkle:releaseNotesLink>
      <enclosure url="https://github.com/maxnowack/gyroglide/releases/download/v$VERSION/Gyroglide.dmg" type="application/octet-stream" $SIGNATURE/>
    </item>
  </channel>
</rss>
APPCAST
xmllint --noout "$OUT/appcast.xml"

echo "== Done"
ls -l "$OUT/Gyroglide.dmg" "$OUT/appcast.xml"
