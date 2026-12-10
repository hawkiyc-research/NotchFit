#!/bin/zsh
# Calibration sequence: sets one test wallpaper per step and advances each time the user
# takes a screenshot (a new PNG appears in the screenshot folder). Logs which screenshot
# belongs to which step, then restores the original wallpaper of this Space.
set -u
ROOT="${0:A:h:h}"
PROBE="$ROOT/build/probe"
CAL="$ROOT/build/calib"
LOG="$CAL/seq.log"
# Screenshot folder: $SHOTS, else the system screenshot location, else the Desktop.
SHOTS="${SHOTS:-$(defaults read com.apple.screencapture location 2>/dev/null || echo "$HOME/Desktop")}"
SHOTS="${SHOTS/#\~/$HOME}"
RESTORE_FILE="$1"          # original wallpaper of this Space
RESTORE_RGB=(${(s: :)2})   # original fill colour "r g b"

steps=(
  "center_small72|$CAL/calib_small_72.png|2|0"
  "center_small144|$CAL/calib_small_144.png|2|0"
  "fit_full144|$CAL/calib_full_144.png|3|0"
  "center_full144|$CAL/calib_full_144.png|2|0"
  "tile_small72(user selects Tile)|$CAL/calib_small_72.png|2|0"
)

: > "$LOG"
log() { print -r -- "$(date +%H:%M:%S) $*" >> "$LOG"; }

latest_shot() { ls -t "$SHOTS"/*.png 2>/dev/null | head -1; }

before="$(latest_shot)"
for s in "${steps[@]}"; do
  IFS='|' read -r name file scaling clip <<< "$s"
  "$PROBE" set "$file" "$scaling" "$clip" 0 0 0 >/dev/null 2>&1
  log "STEP $name set (scaling=$scaling clip=$clip)"
  sleep 2
  python3 -I "$ROOT/Tools/store_lookup.py" "$file" 2>&1 | head -2 | sed 's/^/    /' >> "$LOG"
  # Wait (up to 10 minutes) for a new screenshot file.
  for i in {1..1200}; do
    cur="$(latest_shot)"
    if [[ -n "$cur" && "$cur" != "$before" ]]; then
      sleep 1.5   # let the file finish writing
      log "SHOT for $name: $cur"
      "$PROBE" info 2>&1 | grep -E "opt " | sed 's/^/    /' >> "$LOG"
      before="$cur"
      break
    fi
    sleep 0.5
  done
done

"$PROBE" set "$RESTORE_FILE" 3 0 "${RESTORE_RGB[@]}" >/dev/null 2>&1
log "RESTORED $RESTORE_FILE fit ${RESTORE_RGB[*]}"
log "DONE"
