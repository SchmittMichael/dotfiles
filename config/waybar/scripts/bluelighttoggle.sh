#!/bin/bash

set -euo pipefail

service=hyprsunset.service

service_is_active() {
  systemctl --user is-active --quiet "$service"
}

lock_changes() {
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$UID}/bluelighttoggle.lock" && flock 9
}

get_info() {
  local alt tooltip

  if service_is_active; then
    tooltip="Disable nightlight"
    alt="enabled"
  else
    tooltip="Enable nightlight"
    alt="disabled"
  fi

  printf '{"alt": "%s", "tooltip": "%s"}\n' "$alt" "$tooltip"
}

toggle_bluelight() {
  lock_changes
  if service_is_active; then
    systemctl --user disable --now "$service"
  else
    systemctl --user enable --now "$service"
  fi
}

case "${1:-}" in
  info)
    get_info
    ;;
  toggle)
    toggle_bluelight
    ;;
  *)
    printf 'Usage: %s {info|toggle}\n' "$0" >&2
    exit 2
    ;;
esac
