#!/bin/zsh
# Signs the built app with the release certificate and packs it into the ZIP that is attached to a
# GitHub Release.
#   ./build.sh && ./package_release.sh
# DIST_DIR sets the folder that receives the ZIP (default: build). STAGE_DIR is where build.sh left the app.
# That copy is deleted afterwards, also when packing fails, so only the ZIP remains (see app_copies.sh).
#
# The version comes from the built app. The Homebrew tap expects this exact file
# name, a single app at the top level and an arm64 executable.
set -euo pipefail
ROOT="${0:A:h}"
cd "$ROOT"
source "$ROOT/app_copies.sh"

DIST_DIR="${DIST_DIR:-build}"
APP="$STAGED_APP"
BINARY="$APP/Contents/MacOS/NotchFit"

[[ -d "$APP" ]] || { echo "Build the app first: ./build.sh" >&2; exit 1; }
trap remove_staged EXIT

plist_version() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1"; }
VERSION="$(plist_version "$APP/Contents/Info.plist")"
if [[ "$VERSION" != "$(plist_version Resources/Info.plist)" ]]; then
  echo "The built app is version $VERSION, not the one in Resources/Info.plist. Build it again." >&2
  exit 1
fi
for program in "$BINARY" "$APP/Contents/Helpers/NotchFitKeep"; do
  if [[ "$(file -b "$program")" != *arm64* ]]; then
    echo "The release ZIP needs an arm64 build (Apple silicon): $program" >&2
    exit 1
  fi
  if grep -qaF "$HOME/" "$program"; then
    echo "$program contains paths of this Mac. Not packing it." >&2
    exit 1
  fi
done

ZIP="$DIST_DIR/NotchFit-$VERSION.zip"
# A published file must never change, so do not replace an existing one silently.
[[ ! -e "$ZIP" ]] || { echo "$ZIP already exists. Move it away first." >&2; exit 1; }

# Replaces the ad-hoc signature from build.sh, and stops here when the certificate is not the pinned one.
./sign_release.sh sign "$APP"
codesign --verify --deep --strict "$APP"

# Leave out Finder metadata; the signature is stored in regular files.
mkdir -p "$DIST_DIR"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$APP" "$ZIP"
echo "packed $ZIP"
shasum -a 256 "$ZIP"
remove_staged
# Publishing is the next step; catch copies that would stop an update first.
check_other_copies
