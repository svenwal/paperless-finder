#!/bin/bash
# Build, sign, notarize and publish a GitHub release. Usage: scripts/release.sh
# Needs a Developer ID certificate, a notarytool keychain profile (NOTARY_PROFILE), xcodegen and gh.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${NOTARY_PROFILE:-paperless-finder}"
TEAM=$(awk '/DEVELOPMENT_TEAM:/{print $2}' project.yml)
VERSION=$(awk '/MARKETING_VERSION:/{gsub(/"/,"",$2); print $2}' project.yml)
OUT=build/release
APP="$OUT/export/PaperlessFinder.app"
DMG="$OUT/PaperlessFinder-$VERSION.dmg"

[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch -q origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || { echo "Push (or pull) first." >&2; exit 1; }
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null

rm -rf "$OUT"; mkdir -p "$OUT/dmg"
(cd PaperlessKit && swift test)
xcodegen generate
xcodebuild -quiet -project PaperlessFinder.xcodeproj -scheme PaperlessFinder -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$OUT/app.xcarchive" -allowProvisioningUpdates archive
cat > "$OUT/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>method</key><string>developer-id</string>
<key>teamID</key><string>$TEAM</string>
<key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
xcodebuild -quiet -exportArchive -archivePath "$OUT/app.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/export.plist" -allowProvisioningUpdates

notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait | tee "$OUT/notary.log"
  grep -q "status: Accepted" "$OUT/notary.log" || { echo "Notarization failed for $1" >&2; exit 1; }
}

# The app is notarized and stapled on its own, so it also passes Gatekeeper offline once copied out of the DMG.
ditto -c -k --keepParent "$APP" "$OUT/app.zip"
notarize "$OUT/app.zip"
xcrun stapler staple "$APP"

ditto "$APP" "$OUT/dmg/Paperless Finder.app"
ln -s /Applications "$OUT/dmg/Applications"
hdiutil create -volname "Paperless Finder" -srcfolder "$OUT/dmg" -ov -format UDZO "$DMG"
codesign --sign "Developer ID Application" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

spctl --assess --type execute -v "$APP"
spctl --assess --type open --context context:primary-signature -v "$DMG"
(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")

gh release create "v$VERSION" "$DMG" "$DMG.sha256" --target "$(git rev-parse HEAD)" \
  --title "Paperless Finder $VERSION" --generate-notes \
  --notes "Developer ID signed and notarized. Requires macOS 13 or later. Open the DMG and drag Paperless Finder to Applications."
