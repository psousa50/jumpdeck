#!/bin/sh
# Build Links.app and install it to ~/Applications. Usage: ./build.sh [--no-install]
set -eu
cd "$(dirname "$0")"

APP=build/Links.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14" \
  Sources/*.swift -o "$APP/Contents/MacOS/Links"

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
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" != "--no-install" ]; then
  # The links file lives in this repo; ~/.config/links/links.json points to it.
  REPO_LINKS="$PWD/links.json"
  CONFIG_LINKS="$HOME/.config/links/links.json"
  mkdir -p "$(dirname "$CONFIG_LINKS")"
  if [ ! -e "$REPO_LINKS" ] && [ -f "$CONFIG_LINKS" ] && [ ! -L "$CONFIG_LINKS" ]; then
    mv "$CONFIG_LINKS" "$REPO_LINKS"
    echo "Moved $CONFIG_LINKS into the repo"
  fi
  if [ -e "$REPO_LINKS" ]; then
    if [ -f "$CONFIG_LINKS" ] && [ ! -L "$CONFIG_LINKS" ]; then
      mv "$CONFIG_LINKS" "$CONFIG_LINKS.bak"
      echo "Kept the old $CONFIG_LINKS as links.json.bak"
    fi
    ln -sfn "$REPO_LINKS" "$CONFIG_LINKS"
  fi

  pkill -x Links 2>/dev/null || true
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Links.app"
  cp -R "$APP" "$HOME/Applications/"
  open "$HOME/Applications/Links.app"
  echo "Installed and started ~/Applications/Links.app"
fi
