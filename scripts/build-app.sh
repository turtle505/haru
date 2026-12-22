#!/bin/sh
# Builds dist/Haru.app from the Swift package. `--install` also copies it to ~/Applications.
set -e
cd "$(dirname "$0")/.."
VERSION=$(git describe --tags --always 2>/dev/null || echo 0.1.0)
swift build -c release --product Haru
APP=dist/Haru.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Haru" "$APP/Contents/MacOS/Haru"
# the icon is drawn by the app itself, then packed into an .icns
SET=dist/Haru.iconset
rm -rf "$SET"; mkdir -p "$SET"
"$APP/Contents/MacOS/Haru" icon dist/icon-1024.png
for n in 16 32 128 256 512; do
  sips -z $n $n dist/icon-1024.png --out "$SET/icon_${n}x${n}.png" >/dev/null
  sips -z $((n * 2)) $((n * 2)) dist/icon-1024.png --out "$SET/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$APP/Contents/Resources/Haru.icns"
rm -rf "$SET" dist/icon-1024.png
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Haru</string>
  <key>CFBundleIdentifier</key><string>app.haru.todo</string>
  <key>CFBundleIconFile</key><string>Haru</string>
  <key>CFBundleName</key><string>Haru</string>
  <key>CFBundleDisplayName</key><string>하루</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# ad-hoc signature: enough to run on this Mac and to be listed under Login Items
codesign --force --sign - "$APP"
echo "built $APP"
if [ "$1" = "--install" ]; then
  mkdir -p "$HOME/Applications"
  # in place, so the folder stays the same one and an icon kept in the Dock goes on pointing at it
  mkdir -p "$HOME/Applications/Haru.app"
  rsync -a --delete "$APP/" "$HOME/Applications/Haru.app/"
  echo "installed $HOME/Applications/Haru.app"
fi
