#!/bin/zsh
# Builds NotchFit.app with the Swift compiler from Xcode or the Command Line Tools (no Xcode project).
#   ./build.sh            release build, assembled in $STAGE_DIR for package_release.sh
#   ./build.sh --install  also copy it to $INSTALL_DIR and delete the assembled copy
#   ./build.sh --tools    also build the developer helpers in Tools/
# STAGE_DIR (default: $TMPDIR/NotchFit-build) and INSTALL_DIR (default: /Applications) set the folders.
# The app is never left in the project: a second copy can stop app updaters (see app_copies.sh).
set -euo pipefail
ROOT="${0:A:h}"
cd "$ROOT"
source "$ROOT/app_copies.sh"

install=0 tools=0
for option in "$@"; do
  case "$option" in
    --install) install=1 ;;
    --tools) tools=1 ;;
    *) echo "Unknown option: $option" >&2; exit 2 ;;
  esac
done
# This build is signed ad hoc. Over a copy from Homebrew it would lose the approval macOS keeps for the
# release certificate, and Homebrew would still believe its own version is installed.
if (( install )) && command -v brew >/dev/null && [[ -d "$(brew --caskroom)/$CASK" ]]; then
  echo "Homebrew manages $INSTALL_DIR/$APP_NAME.app. Uninstall the cask first." >&2
  exit 1
fi

# Prefer xcrun; fall back to the Command Line Tools paths when xcrun is unavailable.
SWIFTC="${SWIFTC:-$(xcrun -f swiftc 2>/dev/null || echo /Library/Developer/CommandLineTools/usr/bin/swiftc)}"
SDK="${SDK:-$(xcrun --show-sdk-path 2>/dev/null || echo /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk)}"
CACHE="${TMPDIR:-/tmp}/notchfit-module-cache"
ARCH="$(uname -m)"
APP="$STAGED_APP"

mkdir -p build "$CACHE" "$APP/Contents/MacOS" "$APP/Contents/Resources"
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
# Not meant to be opened from here: keep it out of the apps macOS knows.
"$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
echo "built $APP"

if (( install )); then
  ditto "$APP" "$INSTALL_DIR/$APP_NAME.app"
  remove_staged
  echo "installed $INSTALL_DIR/$APP_NAME.app"
fi

if (( tools )); then
  for t in probe scanline; do
    "$SWIFTC" -O -swift-version 5 -sdk "$SDK" -module-cache-path "$CACHE" -o "build/$t" "Tools/$t.swift"
    echo "built build/$t"
  done
fi
