#!/bin/zsh
# Builds build/LoadGlow.zip for release: universal, signed with Developer ID, and notarized.
# Needs the "loadglow" notarytool profile, saved once with `xcrun notarytool store-credentials loadglow`.
set -euo pipefail
cd "${0:A:h}"
app=build/LoadGlow.app
zip=build/LoadGlow.zip

rm -f "$zip"
./build-app.sh --arch arm64 --arch x86_64
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: Juhyeon Park (5SKV62YC2M)" "$app"
ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --keychain-profile loadglow --wait
rm "$zip"
xcrun stapler staple "$app"
spctl --assess --type execute -vv "$app"
# Zip again so the download contains the stapled ticket.
ditto -c -k --keepParent "$app" "$zip"
echo "$PWD/$zip"
