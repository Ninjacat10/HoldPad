#!/bin/bash
# Builds dist/HoldPad.app for this Mac, or with --release a zip for Apple silicon and Intel. Set SIGN_IDENTITY to sign with a certificate instead of ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.2.0}"
APP="dist/HoldPad.app"

ARCHS=("$(uname -m)")
[[ "${1:-}" == "--release" ]] && ARCHS=(arm64 x86_64)
BINS=()
for ARCH in "${ARCHS[@]}"; do
    BUILD=(swift build -c release --product HoldPad --triple "$ARCH-apple-macosx14.0" --scratch-path ".build/$ARCH")
    "${BUILD[@]}"
    BINS+=("$("${BUILD[@]}" --show-bin-path)/HoldPad")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/HoldPad"

ICONSET="$(mktemp -d)/HoldPad.iconset"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/HoldPad.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>HoldPad</string>
    <key>CFBundleIconFile</key><string>HoldPad</string>
    <key>CFBundleIdentifier</key><string>io.github.holdpad.HoldPad</string>
    <key>CFBundleName</key><string>HoldPad</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--release" ]]; then
    ZIP="dist/HoldPad-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    (cd dist && shasum -a 256 "HoldPad-$VERSION.zip" | tee "HoldPad-$VERSION.zip.sha256")
fi
