#!/bin/zsh
# Builds build/LoadGlow.app, signed for this Mac only. Arguments go to `swift build`.
set -euo pipefail
cd "${0:A:h}"

swift build -c release "$@"
app=build/LoadGlow.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns "$app/Contents/Resources/"
cp -R Localization/*.lproj "$app/Contents/Resources/"
cp "$(swift build -c release "$@" --show-bin-path)/LoadGlow" "$app/Contents/MacOS/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.wngus457.loadglow</string>
    <key>CFBundleName</key><string>LoadGlow</string>
    <key>CFBundleExecutable</key><string>LoadGlow</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "$PWD/$app"
