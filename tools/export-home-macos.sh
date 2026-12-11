#!/usr/bin/env bash
set -euo pipefail
repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_binary="${GODOT_BIN:-godot}"
output="${1:-$repository/builds/Home-macOS.zip}"
mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
"$godot_binary" --headless --path "$repository/godot" --editor --quit
"$godot_binary" --headless --path "$repository/godot" --export-release macOS "$output"
(
  cd "$repository/godot/docs"
  zip -q "$output" LEIA-ME-macOS.txt THIRD_PARTY_NOTICES.txt
)
echo "Mac app exported to $output"
