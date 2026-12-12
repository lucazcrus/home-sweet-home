#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

case "${1:-}" in
  --from-blend)
    "$blender" -b assets/blender/media-devices.blend --python-exit-code 1 --python tools/media/model.py -- "$temp" --from-blend
    ;;
  "")
    "$blender" -b --factory-startup --python-exit-code 1 --python tools/media/model.py -- "$temp"
    mkdir -p assets/blender
    cp "$temp/media-devices.blend" assets/blender/
    ;;
  *) printf 'Usage: sh tools/media/build.sh [--from-blend]\n' >&2; exit 2 ;;
esac
mkdir -p public/media
cp "$temp/devices.glb" public/media/
