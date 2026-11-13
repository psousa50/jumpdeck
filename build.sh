#!/bin/sh
# Build Jumpdeck.app and install it to /Applications (shared by all accounts). Usage: ./build.sh [--no-install]
set -eu
cd "$(dirname "$0")"

APP=build/Jumpdeck.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# One binary for Apple Silicon and Intel Macs
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14" \
    Sources/*.swift -o "build/Jumpdeck-$arch"
done
lipo -create build/Jumpdeck-arm64 build/Jumpdeck-x86_64 -output "$APP/Contents/MacOS/Jumpdeck"
rm build/Jumpdeck-arm64 build/Jumpdeck-x86_64

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Jumpdeck</string>
  <key>CFBundleDisplayName</key><string>Jumpdeck</string>
  <key>CFBundleIdentifier</key><string>io.github.pedronsousa.jumpdeck</string>
  <key>CFBundleExecutable</key><string>Jumpdeck</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Jumpdeck switches to a browser tab that already shows the link instead of opening a new one.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" != "--no-install" ]; then
  pkill -x -U "$(id -u)" Jumpdeck 2>/dev/null || true
  rm -rf /Applications/Jumpdeck.app
  cp -R "$APP" /Applications/
  open /Applications/Jumpdeck.app
  echo "Installed /Applications/Jumpdeck.app and started it for $(id -un)"
fi
