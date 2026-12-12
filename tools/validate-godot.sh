#!/usr/bin/env bash
set -euo pipefail

repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_binary="${GODOT_BIN:-godot}"
if ! command -v "$godot_binary" >/dev/null 2>&1 && [[ ! -x "$godot_binary" ]]; then
  echo 'Godot was not found. Set GODOT_BIN to the Godot 4.7.2 executable.' >&2
  exit 1
fi
log_directory="$(mktemp -d)"
trap 'rm -rf "$log_directory"' EXIT

check() {
  local label="$1"
  shift
  local log_path="$log_directory/$label.log"
  local status=0
  "$godot_binary" --headless --path "$repository" "$@" >"$log_path" 2>&1 || status=$?
  cat "$log_path"
  # The Godot editor can return 0 even when a script fails to parse.
  if [[ "$status" -ne 0 ]] || grep -Eq '^(SCRIPT ERROR|ERROR):' "$log_path"; then
    echo "Godot validation failed: $label" >&2
    exit 1
  fi
}

"$godot_binary" --version
check import --editor --quit
check foundation --script res://tests/test_foundation.gd
check application --script res://tests/test_application.gd -- --no-save --no-restore
check curtains --script res://tests/test_curtains.gd
check curtains_slow_frames --fixed-fps 1 --script res://tests/test_curtains.gd
check living --script res://tests/test_living_room.gd -- --no-save --no-restore
check living_architecture --script res://tests/test_living_architecture.gd
check living_context --script res://tests/test_living_context.gd -- --no-save --no-restore
check living_fixed --script res://tests/test_living_fixed_assets.gd -- --no-save --no-restore
check light_fixtures --script res://tests/test_light_fixtures.gd
check media --script res://tests/test_media.gd
check devices --script res://tests/test_devices.gd -- --no-save --no-restore
check navigation --script res://tests/test_navigation.gd -- --no-save --no-restore
check hud --script res://tests/test_hud.gd -- --no-save --no-restore
check window_ui_scale --script res://tests/test_window_ui_scale.gd -- --no-save --no-restore
check graphics --script res://tests/test_graphics_preferences.gd -- --no-save --no-restore
check performance_recorder --script res://tests/test_performance_recorder.gd -- --no-save --no-restore
check atmosphere --script res://tests/test_atmosphere.gd -- --no-save --no-restore
check weather --script res://tests/test_weather.gd -- --no-save --no-restore
check vegetation --script res://tests/test_vegetation.gd -- --no-save --no-restore
check fixtures --script res://tests/test_fixtures.gd -- --no-save --no-restore
check cabinetry --script res://tests/test_cabinet_interactions.gd -- --no-save --no-restore
check environment_integration --script res://tests/test_environment_integration.gd -- --no-save --no-restore
check living_quality --script res://tests/test_living_quality.gd -- --no-save --no-restore
check kitchen --script res://tests/test_kitchen_assets.gd -- --no-save --no-restore
check private_rooms --script res://tests/test_private_room_assets.gd -- --no-save --no-restore
check outdoors --script res://tests/test_outdoor_assets.gd -- --no-save --no-restore
check primary_bath --script res://tests/test_primary_bath_assets.gd -- --no-save --no-restore
check powder_rooms --script res://tests/test_powder_room_assets.gd -- --no-save --no-restore
check closet --script res://tests/test_closet_assets.gd -- --no-save --no-restore
check bathroom_integration --script res://tests/test_bathroom_integration.gd -- --no-save --no-restore
check bathroom_context --script res://tests/test_bathroom_context.gd -- --no-save --no-restore
check vanity_mirror --script res://tests/test_vanity_mirror.gd -- --no-save --no-restore
check room_presentation --script res://tests/test_room_presentation.gd -- --no-save --no-restore
check experience --script res://tests/test_experience.gd -- --no-save --no-restore
check startup --quit-after 120 -- --no-save --no-restore
echo 'Home Godot validation passed.'
