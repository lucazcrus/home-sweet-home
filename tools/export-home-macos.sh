#!/usr/bin/env bash
set -euo pipefail
repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_binary="${GODOT_BIN:-godot}"
output="${1:-$repository/builds/Home-macOS.zip}"
mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
"$godot_binary" --headless --path "$repository" --editor --quit
"$godot_binary" --headless --path "$repository" --export-release macOS "$output"
(
  cd "$repository/docs"
  zip -q "$output" LEIA-ME-macOS.txt THIRD_PARTY_NOTICES.txt
)
if [[ -f "$repository/builds/Home-source.bundle" ]]; then
  bundle_commit="$(git -C "$repository" bundle list-heads "$repository/builds/Home-source.bundle" refs/heads/main | awk '{print $1}')"
  project_commit="$(git -C "$repository" rev-parse HEAD)"
  if [[ "$bundle_commit" != "$project_commit" ]]; then
    echo 'The source-update bundle does not match the current commit. Recreate it before packaging.' >&2
    exit 1
  fi
  (
    cd "$repository/builds"
    shasum -a 256 -c Home-source.bundle.sha256
  )
  cp "$repository/tools/update-home-macos.command" "$repository/builds/Atualizar-projeto-no-Mac.command"
  chmod +x "$repository/builds/Atualizar-projeto-no-Mac.command"
  (
    cd "$repository/builds"
    zip -q "$output" Home-source.bundle Home-source.bundle.sha256 Atualizar-projeto-no-Mac.command
  )
fi
echo "Mac app exported to $output"
