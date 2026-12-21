#!/bin/zsh
# Builds build/NotchFit.app with the Swift compiler from Xcode or the Command Line Tools (no Xcode project).
#   ./build.sh            release build
#   ./build.sh --tools    also build the developer helpers in Tools/
set -euo pipefail
ROOT="${0:A:h}"
cd "$ROOT"

# Prefer xcrun; fall back to the Command Line Tools paths when xcrun is unavailable.
SWIFTC="${SWIFTC:-$(xcrun -f swiftc 2>/dev/null || echo /Library/Developer/CommandLineTools/usr/bin/swiftc)}"
SDK="${SDK:-$(xcrun --show-sdk-path 2>/dev/null || echo /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk)}"
CACHE="${TMPDIR:-/tmp}/notchfit-module-cache"
ARCH="$(uname -m)"
APP="build/NotchFit.app"

mkdir -p "$CACHE" "$APP/Contents/MacOS" "$APP/Contents/Resources"
"$SWIFTC" -O -swift-version 5 -sdk "$SDK" -target "$ARCH-apple-macos27.0" -module-cache-path "$CACHE" \
  -o "$APP/Contents/MacOS/NotchFit" Sources/*.swift
# The helper has to be a program of its own; see Sources/PhotoList.swift.
mkdir -p "$APP/Contents/Helpers"
"$SWIFTC" -O -swift-version 5 -sdk "$SDK" -target "$ARCH-apple-macos27.0" -module-cache-path "$CACHE" \
  -o "$APP/Contents/Helpers/NotchFitKeep" Helper/NotchFitKeep.swift
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Menu text, one folder per language.
for strings in Resources/*.lproj/Localizable.strings; do
  plutil -lint -s "$strings"
  mkdir -p "$APP/Contents/$(dirname "$strings")"
  cp "$strings" "$APP/Contents/$strings"
done

# App icon, drawn in code (Sources/IconArt.swift).
"$SWIFTC" -O -swift-version 5 -parse-as-library -sdk "$SDK" -module-cache-path "$CACHE" \
  -o build/make_icon Sources/IconArt.swift Tools/make_icon.swift
build/make_icon "$APP/Contents/Resources/AppIcon.icns" --preview build/app-icon.png
# Ad-hoc signature: required on Apple silicon, enough for local use. package_release.sh replaces it
# with the fixed release certificate.
codesign --force --sign - --timestamp=none --identifier io.github.hawkiyc.NotchFit.keep "$APP/Contents/Helpers/NotchFitKeep" >/dev/null
codesign --force --sign - --timestamp=none "$APP" >/dev/null
echo "built $APP"

if [[ "${1:-}" == "--tools" ]]; then
  for t in probe scanline; do
    "$SWIFTC" -O -swift-version 5 -sdk "$SDK" -module-cache-path "$CACHE" -o "build/$t" "Tools/$t.swift"
    echo "built build/$t"
  done
fi
