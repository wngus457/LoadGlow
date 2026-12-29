#!/bin/zsh
# Builds the files of a release in build/release: LoadGlow.dmg (universal, signed with Developer ID, and notarized)
# and appcast.xml, which tells installed apps about the new version. Also updates the Homebrew cask.
# Needs two things in the keychain: the "loadglow" notarytool profile, saved once with
# `xcrun notarytool store-credentials loadglow`, and Sparkle's "loadglow" key, made once with `generate_keys`.
set -euo pipefail
cd "${0:A:h}"
identity="Developer ID Application: Juhyeon Park (5SKV62YC2M)"
app=build/LoadGlow.app
release=build/release
dmg=$release/LoadGlow.dmg
contents=build/dmg

rm -rf "$release" "$contents"
./build-app.sh --arch arm64 --arch x86_64
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
# From the inside out, because each signature covers what is inside.
sparkle=$app/Contents/Frameworks/Sparkle.framework
for item in "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" "$sparkle" "$app"; do
  codesign --force --options runtime --timestamp --sign "$identity" "$item"
done

mkdir -p "$release" "$contents/.background"
ditto "$app" "$contents/LoadGlow.app"
ln -s /Applications "$contents/Applications"
# How the window looks in Finder: its size, the icon positions, and the background.
cp Installer/background.tiff "$contents/.background/"
cp Installer/DS_Store "$contents/.DS_Store"
hdiutil create -volname LoadGlow -srcfolder "$contents" -fs HFS+ -format UDZO "$dmg"
rm -rf "$contents"
codesign --timestamp --sign "$identity" "$dmg"

# Notarizing the disk image also covers the app inside it.
xcrun notarytool submit "$dmg" --keychain-profile loadglow --wait
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature -vv "$dmg"

# After stapling, which changes the file and would break the update's signature.
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --account loadglow \
  --download-url-prefix "https://github.com/wngus457/LoadGlow/releases/download/v$version/" "$release"

sed -i '' -e "s/^  version .*/  version \"$version\"/" \
  -e "s/^  sha256 .*/  sha256 \"$(shasum -a 256 "$dmg" | cut -d ' ' -f 1)\"/" Casks/loadglow.rb
echo "Commit and push Casks/loadglow.rb, then publish with:"
echo "gh release create v$version $dmg $release/appcast.xml --generate-notes"
