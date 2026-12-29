#!/bin/zsh
# Builds build/LoadGlow.dmg for release: universal, signed with Developer ID, and notarized.
# Needs the "loadglow" notarytool profile, saved once with `xcrun notarytool store-credentials loadglow`.
set -euo pipefail
cd "${0:A:h}"
identity="Developer ID Application: Juhyeon Park (5SKV62YC2M)"
app=build/LoadGlow.app
dmg=build/LoadGlow.dmg
contents=build/dmg

rm -rf "$dmg" "$contents"
./build-app.sh --arch arm64 --arch x86_64
codesign --force --options runtime --timestamp --sign "$identity" "$app"

mkdir "$contents"
ditto "$app" "$contents/LoadGlow.app"
ln -s /Applications "$contents/Applications"
hdiutil create -volname LoadGlow -srcfolder "$contents" -format UDZO "$dmg"
rm -rf "$contents"
codesign --timestamp --sign "$identity" "$dmg"

# Notarizing the disk image also covers the app inside it.
xcrun notarytool submit "$dmg" --keychain-profile loadglow --wait
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature -vv "$dmg"
echo "$PWD/$dmg"
