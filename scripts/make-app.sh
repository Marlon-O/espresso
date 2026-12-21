#!/bin/bash
# Builds build/Espresso.app for Apple silicon and Intel. Needs only the Command
# Line Tools. Pass --native to build for this Mac alone, which is quicker.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(sed -n 's/.*espressoVersion = "\(.*\)".*/\1/p' Sources/EspressoCore/Version.swift)"
APP="build/Espresso.app"
ARCHS=(arm64 x86_64)
[[ "${1:-}" == "--native" ]] && ARCHS=("$(uname -m)")

# One folder per architecture lets the builds run side by side.
PIDS=()
for ARCH in "${ARCHS[@]}"; do
    swift build -c release --triple "$ARCH-apple-macosx13.0" --scratch-path ".build/release-$ARCH" &
    PIDS+=($!)
done
for PID in "${PIDS[@]}"; do wait "$PID"; done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"
merge() { # <build product> <destination>
    local INPUTS=()
    for ARCH in "${ARCHS[@]}"; do INPUTS+=(".build/release-$ARCH/release/$1"); done
    lipo -create "${INPUTS[@]}" -output "$2"
}
merge EspressoApp "$APP/Contents/MacOS/Espresso"
merge EspressoCLI "$APP/Contents/Helpers/espresso"

ICONSET=".build/AppIcon.iconset"
if [[ ! -f .build/AppIcon.icns || scripts/make-icon.swift -nt .build/AppIcon.icns ]]; then
    swift scripts/make-icon.swift "$ICONSET"
    iconutil -c icns "$ICONSET" -o .build/AppIcon.icns
fi
cp .build/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Espresso</string>
    <key>CFBundleIdentifier</key><string>com.marlonocsan.Espresso</string>
    <key>CFBundleName</key><string>Espresso</string>
    <key>CFBundleDisplayName</key><string>Espresso</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signatures, inner binary first.
codesign --force --sign - --identifier com.marlonocsan.Espresso.cli "$APP/Contents/Helpers/espresso"
codesign --force --sign - "$APP"
echo "Built $APP ($VERSION, $(lipo -archs "$APP/Contents/MacOS/Espresso"))"
