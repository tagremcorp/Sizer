#!/bin/bash
# Builds Sizer.app (universal: Apple silicon + Intel) into build/.
#   ./build.sh            build only
#   ./build.sh install    build, copy to /Applications and relaunch
#   ./build.sh dist       build, then package dist/Sizer.dmg and dist/Sizer.zip
#
# Signing: a fixed identity keeps the code requirement stable across builds, so the
# Accessibility permission survives updates (ad-hoc signing changes it every build).
# Uses $SIZER_SIGN_IDENTITY, else a self-signed "Sizer Local Signing" identity in the
# keychain, else signs ad hoc with a warning.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
APP=build/Sizer.app

identity="${SIZER_SIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
  identity=$(security find-identity -p codesigning | awk '/"Sizer Local Signing"/ {print $2; exit}')
fi
if [ -z "$identity" ]; then
  echo 'WARNING: "Sizer Local Signing" identity not found; signing ad hoc. Accessibility must be granted again after each install.' >&2
  identity="-"
fi

rm -rf "$APP" build/obj
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" \
    -framework AppKit -framework Carbon -framework ServiceManagement -framework ApplicationServices \
    Sources/*.swift -o "build/obj/Sizer-$arch"
done
lipo -create build/obj/Sizer-arm64 build/obj/Sizer-x86_64 -output "$APP/Contents/MacOS/Sizer"
cp Info.plist "$APP/Contents/Info.plist"

if [ ! -f build/Sizer.icns ]; then
  swift tools/make-icon.swift build/Sizer.iconset
  iconutil -c icns build/Sizer.iconset -o build/Sizer.icns
fi
cp build/Sizer.icns "$APP/Contents/Resources/Sizer.icns"

if [ "$identity" = "-" ]; then
  codesign --force --sign - "$APP"
else
  codesign --force --options runtime --timestamp=none --sign "$identity" "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP $VERSION ($(lipo -archs "$APP/Contents/MacOS/Sizer"))"

case "${1:-}" in
  install)
    pkill -x Sizer || true
    sleep 0.5
    rm -rf /Applications/Sizer.app
    cp -R "$APP" /Applications/Sizer.app
    open /Applications/Sizer.app
    echo "Installed /Applications/Sizer.app"
    ;;
  dist)
    out=dist/$VERSION
    rm -rf "$out"; mkdir -p "$out"
    staging=$(mktemp -d)
    ditto "$APP" "$staging/Sizer.app"
    ln -s /Applications "$staging/Applications"
    cp scripts/Install.txt "$staging/Install Sizer.txt"
    hdiutil create -quiet -ov -volname Sizer -srcfolder "$staging" -format UDZO "$out/Sizer.dmg"
    hdiutil verify -quiet "$out/Sizer.dmg"
    rm -rf "$staging"
    ditto -c -k --keepParent "$APP" "$out/Sizer.zip"
    (cd "$out" && shasum -a 256 Sizer.dmg Sizer.zip | tee SHA256SUMS)
    echo "Packaged $out"
    ;;
esac
