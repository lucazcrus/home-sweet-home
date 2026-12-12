#!/usr/bin/env bash
set -euo pipefail

# Default: validate the project once, then build and verify the distributed ZIP.
# --validated is only for a caller that just ran tools/validate-godot.sh itself.
repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot_binary="${GODOT_BIN:-godot}"
validated=0
output=''
for argument in "$@"; do
  case "$argument" in
    --validated) validated=1 ;;
    --help)
      printf '%s\n' 'Usage: tools/export-home-macos.sh [output.zip] [--validated]'
      printf '%s\n' '--validated: only after a successful tools/validate-godot.sh run.'
      exit 0 ;;
    -*) printf 'Unknown export option: %s\n' "$argument" >&2; exit 2 ;;
    *)
      [[ -z "$output" ]] || { printf '%s\n' 'Specify only one output ZIP.' >&2; exit 2; }
      output="$argument" ;;
  esac
done
output="${output:-$repository/builds/Home-macOS.zip}"
[[ "$output" == *.zip ]] || { printf '%s\n' 'The macOS output must end in .zip.' >&2; exit 2; }
if ! command -v "$godot_binary" >/dev/null 2>&1 && [[ ! -x "$godot_binary" ]]; then
  printf '%s\n' 'Godot was not found. Set GODOT_BIN to Godot 4.7.2.' >&2
  exit 1
fi
mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
staging="$(mktemp -d "$(dirname "$output")/.home-export.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

run_checked() {
  local label="$1" status=0
  shift
  "$godot_binary" "$@" > "$staging/$label.log" 2>&1 || status=$?
  cat "$staging/$label.log"
  # Godot can return zero after a script, import or export failure.
  if [[ "$status" -ne 0 ]] || grep -Eq '(^|[[:space:]])(SCRIPT ERROR|ERROR):' "$staging/$label.log"; then
    printf 'Home export failed: %s\n' "$label" >&2
    exit 1
  fi
}

if [[ "$validated" == 0 ]]; then bash "$repository/tools/validate-godot.sh"; fi
run_checked export --headless --path "$repository" --export-release macOS "$staging/Home-macOS.zip"
cp "$repository/tools/macos/Install-Home.command" "$staging/Install-Home.command"
cp "$repository/assets/platform/check-updates.sh" "$staging/check-updates.sh"
cp "$repository/docs/LEIA-ME-macOS.txt" "$staging/LEIA-ME-macOS.txt"
cp "$repository/docs/THIRD_PARTY_NOTICES.txt" "$staging/THIRD_PARTY_NOTICES.txt"
chmod 755 "$staging/Install-Home.command" "$staging/check-updates.sh"
(
  cd "$staging"
  zip -q Home-macOS.zip Install-Home.command check-updates.sh LEIA-ME-macOS.txt THIRD_PARTY_NOTICES.txt
)
python3 "$repository/tools/verify-macos-package.py" "$staging/Home-macOS.zip" \
  --repository "$repository" --pck-output "$staging/Home.pck" \
  --runtime-check-output "$staging/verify-runtime.gd"
mkdir "$staging/packed-runtime"
run_checked packed-runtime --headless --path "$staging/packed-runtime" \
  --main-pack "$staging/Home.pck" --script "$staging/verify-runtime.gd" \
  --quit-after 180 -- --no-save --no-restore
grep -Fq 'Home exported runtime verified.' "$staging/packed-runtime.log" || {
  printf '%s\n' 'The exported runtime did not finish its verification.' >&2
  exit 1
}
if [[ "$(uname -s)" == Darwin ]]; then
  unzip -q "$staging/Home-macOS.zip" 'Home.app/*' -d "$staging/native-verification"
  /usr/bin/codesign --verify --deep --strict "$staging/native-verification/Home.app"
  # Apple's -verify_arch consumes every following token as an architecture.
  /usr/bin/lipo "$staging/native-verification/Home.app/Contents/MacOS/Home" -verify_arch arm64 x86_64
else
  printf '%s\n' 'Native macOS signature verification will run in the macOS release workflow.'
fi

# Preserve a previously verified output until every package check has passed.
checksum="$(shasum -a 256 "$staging/Home-macOS.zip" | awk '{print $1}')"
printf '%s  %s\n' "$checksum" "$(basename "$output")" > "$staging/checksum"
mv "$staging/Home-macOS.zip" "$output"
mv "$staging/checksum" "$output.sha256"
printf 'Mac app exported and verified: %s\nSHA-256: %s.sha256\n' "$output" "$output"
