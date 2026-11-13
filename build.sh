#!/bin/sh
# Build Links.app and install it to /Applications (shared by all accounts). Usage: ./build.sh [--no-install]
set -eu
cd "$(dirname "$0")"

APP=build/Links.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# One binary for Apple Silicon and Intel Macs
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14" \
    Sources/*.swift -o "build/Links-$arch"
done
lipo -create build/Links-arm64 build/Links-x86_64 -output "$APP/Contents/MacOS/Links"
rm build/Links-arm64 build/Links-x86_64

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Links</string>
  <key>CFBundleDisplayName</key><string>Links</string>
  <key>CFBundleIdentifier</key><string>local.links.launcher</string>
  <key>CFBundleExecutable</key><string>Links</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Links switches to a browser tab that already shows the link instead of opening a new one.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" != "--no-install" ]; then
  pkill -x -U "$(id -u)" Links 2>/dev/null || true
  rm -rf /Applications/Links.app
  cp -R "$APP" /Applications/
  open /Applications/Links.app
  echo "Installed /Applications/Links.app and started it for $(id -un)"
fi
