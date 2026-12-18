#!/bin/bash
# Builds SkyWatch.app from Weather.swift. Needs the Xcode command line tools (xcode-select --install).
# Run:  chmod +x build_weather.sh && ./build_weather.sh
set -euo pipefail
cd "$(dirname "$0")"

SOURCE="Weather.swift"
APP_NAME="SkyWatch"
BUNDLE_ID="com.example.SkyWatch"
VERSION="1.0"
MIN_MACOS="13.0"

if [ ! -f "$SOURCE" ]; then
    echo "Error: $SOURCE not found next to this script." >&2
    exit 1
fi

echo "Cleaning old build..."
rm -rf "$APP_NAME.app" "$APP_NAME.zip" .build_tmp
mkdir -p .build_tmp

for arch in arm64 x86_64; do
    echo "Compiling for $arch..."
    swiftc -parse-as-library -O -target "$arch-apple-macos$MIN_MACOS" "$SOURCE" -o ".build_tmp/$APP_NAME-$arch"
done

echo "Creating the app..."
mkdir -p "$APP_NAME.app/Contents/MacOS" "$APP_NAME.app/Contents/Resources"
lipo -create ".build_tmp/$APP_NAME-arm64" ".build_tmp/$APP_NAME-x86_64" -output "$APP_NAME.app/Contents/MacOS/$APP_NAME"

echo "Writing Info.plist..."
cat > "$APP_NAME.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>SkyWatch</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MIN_MACOS</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoadsInWebContent</key>
        <true/>
        <key>NSExceptionDomains</key>
        <dict>
            <key>bom.gov.au</key>
            <dict>
                <key>NSIncludesSubdomains</key>
                <true/>
                <key>NSExceptionAllowsInsecureHTTPLoads</key>
                <true/>
            </dict>
        </dict>
    </dict>
</dict>
</plist>
PLIST

echo "Signing (ad-hoc, no Apple Developer account needed)..."
codesign --force --deep --sign - "$APP_NAME.app"

rm -rf .build_tmp
echo
echo "Done. Open $APP_NAME.app (right-click and choose Open the first time)."
