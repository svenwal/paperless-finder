#!/bin/bash
# Build, sign, notarize and publish a GitHub release. Usage: scripts/release.sh
# Needs a Developer ID certificate, a notarytool keychain profile (NOTARY_PROFILE), the Sparkle
# signing key in the Keychain (account "paperless-finder"), xcodegen and gh.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${NOTARY_PROFILE:-paperless-finder}"
TEAM=$(awk '/DEVELOPMENT_TEAM:/{print $2}' project.yml)
VERSION=$(awk '/MARKETING_VERSION:/{gsub(/"/,"",$2); print $2}' project.yml)
OUT=build/release
APP="$OUT/export/PaperlessFinder.app"
DMG="$OUT/PaperlessFinder-$VERSION.dmg"
BUILD=$(awk '/CURRENT_PROJECT_VERSION:/{gsub(/"/,"",$2); print $2}' project.yml)
SPARKLE="$OUT/dd/SourcePackages/artifacts/sparkle/Sparkle/bin"
REPO=https://github.com/svenwal/paperless-finder
NOTES="release-notes/$VERSION.md"   # shown on the GitHub release page and in the update dialog

[ -f "$NOTES" ] || { echo "Write $NOTES first." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch -q origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || { echo "Push (or pull) first." >&2; exit 1; }
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null
# Sparkle only offers an update if the build number goes up.
LAST=$(sed -n 's/.*<sparkle:version>\([0-9]*\)<.*/\1/p' docs/appcast.xml 2>/dev/null | sort -n | tail -1 || true)
[ "$BUILD" -gt "${LAST:-0}" ] || { echo "Raise CURRENT_PROJECT_VERSION above $LAST." >&2; exit 1; }

rm -rf "$OUT"; mkdir -p "$OUT/dmg"
(cd PaperlessKit && swift test)
xcodegen generate
xcodebuild -quiet -project PaperlessFinder.xcodeproj -scheme PaperlessFinder -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$OUT/dd" -archivePath "$OUT/app.xcarchive" -allowProvisioningUpdates archive
# Fail before notarizing if the Keychain key doesn't match the public key built into the app.
[ "$("$SPARKLE/generate_keys" --account paperless-finder -p)" = "$(awk -F'"' '/SUPublicEDKey:/{print $2}' project.yml)" ] \
  || { echo "Sparkle signing key does not match SUPublicEDKey." >&2; exit 1; }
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

# Signed update feed; previous entries are kept.
mkdir -p "$OUT/appcast"
cp "$DMG" "$OUT/appcast/"
cp "$NOTES" "$OUT/appcast/$(basename "$DMG" .dmg).md"
[ ! -f docs/appcast.xml ] || cp docs/appcast.xml "$OUT/appcast/"
"$SPARKLE/generate_appcast" --account paperless-finder --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix "$REPO/releases/download/v$VERSION/" \
  --link https://svenwal.github.io/paperless-finder/ "$OUT/appcast"
grep -q "sparkle:edSignature" "$OUT/appcast/appcast.xml" || { echo "Appcast is not signed." >&2; exit 1; }

gh release create "v$VERSION" "$DMG" "$DMG.sha256" --target "$(git rev-parse HEAD)" \
  --title "Paperless Finder $VERSION" --notes-file "$NOTES"

# Publish the feed only now that the download exists.
cp "$OUT/appcast/appcast.xml" docs/appcast.xml
git add docs/appcast.xml
git commit -m "Appcast for $VERSION"
git push

# Build copies would register a second File Provider extension with macOS.
rm -rf "$OUT/dd" "$OUT/app.xcarchive" "$OUT/export" "$OUT/dmg"
