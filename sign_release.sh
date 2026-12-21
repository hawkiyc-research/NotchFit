#!/bin/zsh
# Signs release builds with NotchFit's fixed certificate, so that updates keep the same identity.
#   ./sign_release.sh init                 create the certificate and private key (once, on the maintainer's Mac)
#   ./sign_release.sh sign <app>           sign an app (package_release.sh does this)
#   ./sign_release.sh self-test <app> <dir>  test with throwaway certificates
# See Tools/release_signer.swift for where the key is kept.
set -euo pipefail
ROOT="${0:A:h}"
cd "$ROOT"

SWIFTC="${SWIFTC:-$(xcrun -f swiftc 2>/dev/null || echo /Library/Developer/CommandLineTools/usr/bin/swiftc)}"
SDK="${SDK:-$(xcrun --show-sdk-path 2>/dev/null || echo /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk)}"
CACHE="${TMPDIR:-/tmp}/notchfit-module-cache"
SIGNER="build/release_signer"

# Only rebuild after a change: the keychain asks again when a different build reads the password.
if [[ ! -x "$SIGNER" || Tools/release_signer.swift -nt "$SIGNER" ]]; then
  mkdir -p build "$CACHE"
  "$SWIFTC" -O -swift-version 5 -sdk "$SDK" -target "$(uname -m)-apple-macos27.0" -module-cache-path "$CACHE" \
    -o "$SIGNER" Tools/release_signer.swift
fi
exec "$SIGNER" "$@"
