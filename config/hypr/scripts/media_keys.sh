#!/bin/bash

# https://pbs.twimg.com/media/G3-ga2rWsAAhn9R?format=jpg

set -e

STATE_FILE=/tmp/recent_mpris_player
THUMBNAIL_FILE=/tmp/mpris_thumbnail

usage() {
  echo "Usage: $(basename "$0") {play-pause|next|previous|--help|-h}"
}

get_art_url() {
  local player=$1
  local art_url=$(playerctl -p "$player" metadata mpris:artUrl) || art_url=""

  if [[ "$art_url" == http* ]]; then
    curl -sL "$art_url" -o "$THUMBNAIL_FILE"
    echo "$THUMBNAIL_FILE"
  elif [[ "$art_url" == file* ]]; then
    echo "${art_url#file://}"
  else
    echo "media-optical"
  fi
}

wait_for_status() {
  local player=$1
  local expected_status=$2
  local status=$3
  local observed_status attempt

  # MPRIS commands can return before the player publishes its new status.
  for ((attempt = 0; attempt <= 20; attempt++)); do
    if observed_status=$(playerctl -p "$player" status 2>/dev/null); then
      status=$observed_status
      if [[ "$status" == "$expected_status" ]]; then
        printf '%s\n' "$status"
        return 0
      fi
    fi
    if ((attempt < 20)); then
      sleep 0.05
    fi
  done

  echo "Timed out waiting for $player to report $expected_status; last status: $status" >&2
  printf '%s\n' "$status"
}

notify_user() {
  local player=$1
  local command=$2
  local status=$3

  if [ "$command" == "next" ] || [ "$command" == "previous" ]; then
    sleep 0.1
  fi

  local artist=$(playerctl -p "$player" metadata artist) || artist=
  local title=$(playerctl -p "$player" metadata title) || title=
  local cover_art=$(get_art_url "$player")

  if [[ -z "$status" ]]; then
    status=$(playerctl -p "$player" status 2>/dev/null) || status=Unknown
  fi

  notify-send -e \
    -h string:x-canonical-private-synchronous:mpris \
    -u low \
    -i "$cover_art" \
    -n "$player" \
    "$title" "$artist ($status)"
}

get_current_player() {
  if echo "$PLAYERS" | grep -q 'Playing'; then
    local player
    player=$(echo "$PLAYERS" | awk '$2 == "Playing" {print $1; exit}')
    echo "$player"
  elif [[ -f "$STATE_FILE" ]]; then
    cat "$STATE_FILE"
  else
    playerctl -l | head -n1
  fi
}

playerctl_wrapper() {
  local command=$1

  PLAYERS=$(playerctl -a metadata --format '{{playerName}} {{status}}' 2>/dev/null) || PLAYERS=

  if [[ -z "$PLAYERS" ]]; then
    echo "No players running, exiting"
    exit 0
  fi

  local player=$(get_current_player)
  local previous_status=$(playerctl -p "$player" status 2>/dev/null) || previous_status=Unknown

  # Try explicit fallback targets so the command and notification use the same player.
  if ! playerctl -p "$player" "$command"; then
    local found_fallback=false
    while IFS= read -r fallback; do
      [[ -z "$fallback" || "$fallback" == "$player" ]] && continue
      previous_status=$(playerctl -p "$fallback" status 2>/dev/null) || previous_status=Unknown
      if playerctl -p "$fallback" "$command"; then
        player=$fallback
        found_fallback=true
        break
      fi
    done < <(playerctl -l)

    if [[ "$found_fallback" == false ]]; then
      echo "No player accepted $command" >&2
      return 1
    fi
  fi

  printf '%s\n' "$player" >"$STATE_FILE"

  if [[ "$command" == play-pause ]]; then
    case "$previous_status" in
      Playing) expected_status=Paused ;;
      Paused | Stopped) expected_status=Playing ;;
      *) expected_status= ;;
    esac
    if [[ -n "$expected_status" ]]; then
      status=$(wait_for_status "$player" "$expected_status" "$previous_status")
    fi
  fi

  notify_user "$player" "$command" "$status"
}

case $1 in
  play-pause | next | previous)
    playerctl_wrapper "$1"
    ;;
  --help | -h)
    usage
    exit 0
    ;;
  '')
    echo "Missing option"
    usage
    exit 1
    ;;
  *)
    echo "Unkown command '$1'"
    usage
    exit 1
    ;;
esac
