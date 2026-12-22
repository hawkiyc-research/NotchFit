# Shared by build.sh and package_release.sh (sourced, not run).
#
# App updaters (Homebrew front ends such as Stein) stop when macOS has registered more than one copy
# of an app. macOS registers apps it finds in many places, the temporary folder included, so the
# scripts assemble the app outside the project and delete it once it is installed or packed.
#
# Expects ROOT to be set.

APP_NAME="NotchFit"
CASK="notchfit"
STAGE_DIR="${${STAGE_DIR:-${TMPDIR:-/tmp}/NotchFit-build}%/}"
INSTALL_DIR="${${INSTALL_DIR:-/Applications}%/}"
STAGED_APP="$STAGE_DIR/$APP_NAME.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# The staged copy is deleted, so staging in the install folder would delete the app.
if [[ -z "$STAGE_DIR" || -z "$INSTALL_DIR" || "$STAGE_DIR" -ef "$INSTALL_DIR" ]]; then
  echo "STAGE_DIR must be a folder other than the install folder ($INSTALL_DIR)." >&2
  exit 2
fi

# Deletes the one copy these scripts assemble, and nothing else.
remove_staged() {
  [[ -e "$STAGED_APP" ]] || return 0
  if [[ -L "$STAGED_APP" || "$STAGED_APP" -ef "$INSTALL_DIR/$APP_NAME.app" ]]; then
    echo "Not removing $STAGED_APP: it is not a staged copy." >&2
    return 1
  fi
  "$LSREGISTER" -u "$STAGED_APP" >/dev/null 2>&1 || true
  rm -R -- "$STAGED_APP"
}

# Fails with the list of copies macOS knows besides the installed one.
check_other_copies() {
  local others
  if ! others="$("${SWIFT:-/usr/bin/swift}" -module-cache-path "${TMPDIR:-/tmp}/notchfit-module-cache" "$ROOT/Tools/registered_copies.swift" \
      io.github.hawkiyc.NotchFit "$INSTALL_DIR/$APP_NAME.app")"; then
    echo "macOS has other copies of $APP_NAME registered, or they could not be listed:" >&2
    echo "$others" >&2
    echo "Remove them, or app updaters may refuse to update it." >&2
    return 1
  fi
}
