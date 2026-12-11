#!/bin/bash
set -euo pipefail
repository="$(cd "$(dirname "$0")/.." && pwd)"
godot_binary="${GODOT_BIN:-}"
if [[ -z "$godot_binary" ]]; then
  for candidate in /Applications/Godot.app/Contents/MacOS/Godot "$HOME/Applications/Godot.app/Contents/MacOS/Godot"; do
    if [[ -x "$candidate" ]]; then godot_binary="$candidate"; break; fi
  done
fi
if [[ -z "$godot_binary" ]]; then godot_binary="$(command -v godot || command -v godot4 || true)"; fi
if [[ -z "$godot_binary" || ! -x "$godot_binary" ]]; then
  echo 'Install Godot 4.7.2 Standard in Applications, then open this launcher again.'
  echo 'https://godotengine.org/download/archive/4.7.2-stable/'
  read -r -p 'Press Return to close. '
  exit 1
fi
exec "$godot_binary" --path "$repository/godot"
