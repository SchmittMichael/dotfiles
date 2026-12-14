#!/bin/bash

set -euo pipefail

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypridle"
mode_file="$state_dir/mode"

declare -A labels=(
  [suspend]="Turn off displays and auto-suspend"
  [screen]="Turn off displays only"
  [off]="No idle actions"
)

read_mode() {
  mode=screen
  if [[ -f "$mode_file" ]]; then
    read -r mode <"$mode_file" || mode=screen
  fi
  case "$mode" in
    suspend | screen | off) ;;
    *) mode=screen ;;
  esac
}

read_active_mode() {
  read_mode
  if ! systemctl --user is-active --quiet hypridle.service; then
    mode=off
  fi
}

cycle_mode() {
  mkdir -p "$state_dir"
  exec 9>"$state_dir/lock"
  flock 9

  read_active_mode
  case "$mode" in
    suspend) mode=screen ;;
    screen) mode=off ;;
    off) mode=suspend ;;
  esac

  printf '%s\n' "$mode" >"$mode_file.tmp"
  if ! systemctl --user start hypridle.service; then
    rm -f "$mode_file.tmp"
    notify-send -u normal "Idle mode unchanged" "Could not start hypridle.service"
    return 1
  fi
  mv -fT "$mode_file.tmp" "$mode_file"

  notify-send -e \
    -h "string:x-canonical-private-synchronous:idle_mode" \
    -u low -i preferences-system-power \
    "Idle mode changed" "${labels[$mode]}"
}

case "${1:-}" in
  info)
    read_active_mode
    printf '{"alt":"%s","tooltip":"%s\\nClick to cycle idle modes"}\n' \
      "$mode" "${labels[$mode]}"
    ;;
  cycle)
    cycle_mode
    ;;
  screen-enabled)
    read_mode
    [[ "$mode" != off ]]
    ;;
  suspend-enabled)
    read_mode
    [[ "$mode" == suspend ]]
    ;;
  *)
    printf 'Usage: %s {info|cycle|screen-enabled|suspend-enabled}\n' "$0" >&2
    exit 2
    ;;
esac
