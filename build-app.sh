#!/bin/zsh
# Builds build/LoadGlow.app, signed for this Mac only. Arguments go to `swift build`.
set -euo pipefail
cd "${0:A:h}"
# Raise this for every release. Installed apps update only to a higher version.
version=1.0.2

swift build -c release "$@"
app=build/LoadGlow.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp AppIcon.icns "$app/Contents/Resources/"
cp -R Localization/*.lproj "$app/Contents/Resources/"
cp "$(swift build -c release "$@" --show-bin-path)/LoadGlow" "$app/Contents/MacOS/"
sparkle=.build/artifacts/sparkle/Sparkle
ditto "$sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
# Only sandboxed apps need these.
rm -rf "$app/Contents/Frameworks/Sparkle.framework/XPCServices" "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.wngus457.loadglow</string>
    <key>CFBundleName</key><string>LoadGlow</string>
    <key>CFBundleExecutable</key><string>LoadGlow</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>SUFeedURL</key><string>https://github.com/wngus457/LoadGlow/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key><string>CfXvsBsQd/iAdMAA7XK8ryknPmHe/O2D9FnPJzRCCgc=</string>
    <key>SUEnableAutomaticChecks</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - "$app"
echo "$PWD/$app"
