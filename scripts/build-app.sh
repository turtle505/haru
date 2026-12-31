#!/bin/sh
# Builds dist/Haru.app from the Swift package.
#   --install   also copies it to ~/Applications (this Mac only: ad-hoc signed unless HARU_SIGN is set)
#   --release   a build to hand out: for Apple silicon and Intel, signed with the Developer ID in HARU_SIGN,
#               notarised by Apple, and zipped as dist/Haru-<version>.zip
# HARU_SIGN    the signing identity, e.g. "Developer ID Application: Your Name (TEAMID)"
# HARU_NOTARY  the keychain profile made with `xcrun notarytool store-credentials` (default: haru-notary)
set -e
cd "$(dirname "$0")/.."
INSTALL=; RELEASE=
for a in "$@"; do
  case "$a" in
    --install) INSTALL=1 ;;
    --release) RELEASE=1 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done
if [ -n "$RELEASE" ] && [ -z "$HARU_SIGN" ]; then
  echo "--release needs HARU_SIGN, the Developer ID Application identity (see: security find-identity -v -p codesigning)" >&2
  exit 2
fi
# the version people see is the latest tag (v0.2.0 -> 0.2.0); the build number is how many commits there are
VERSION=$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
[ -n "$VERSION" ] || VERSION=0.1.0
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
APP=dist/Haru.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ -n "$RELEASE" ]; then
  # one binary for both kinds of Mac: each built on its own, then joined (building both at once needs Xcode)
  for arch in arm64 x86_64; do swift build -c release --triple "$arch-apple-macosx14.0" --product Haru; done
  lipo -create -output "$APP/Contents/MacOS/Haru" \
    "$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)/Haru" \
    "$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path)/Haru"
else
  swift build -c release --product Haru
  cp "$(swift build -c release --show-bin-path)/Haru" "$APP/Contents/MacOS/Haru"
fi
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
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
if [ -n "$HARU_SIGN" ]; then
  # a Developer ID signature with the hardened runtime and a timestamp: what Apple's notary asks for
  codesign --force --options runtime --timestamp --sign "$HARU_SIGN" "$APP"
else
  # ad-hoc signature: enough to run on this Mac and to be listed under Login Items
  codesign --force --sign - "$APP"
fi
echo "built $APP ($VERSION, build $BUILD)"
if [ -n "$RELEASE" ]; then
  ZIP="dist/Haru-$VERSION.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  # Apple checks the zip; the ticket it gives is then stapled to the app, so it opens with no network too
  xcrun notarytool submit "$ZIP" --keychain-profile "${HARU_NOTARY:-haru-notary}" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  spctl --assess --type execute --verbose "$APP"
  echo "ready to hand out: $ZIP"
fi
if [ -n "$INSTALL" ]; then
  mkdir -p "$HOME/Applications"
  # in place, so the folder stays the same one and an icon kept in the Dock goes on pointing at it
  mkdir -p "$HOME/Applications/Haru.app"
  rsync -a --delete "$APP/" "$HOME/Applications/Haru.app/"
  echo "installed $HOME/Applications/Haru.app"
fi
