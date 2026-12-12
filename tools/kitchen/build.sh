#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
case "${1:-}" in
  --from-blend)
    "$blender" -b assets/blender/kitchen-fittings.blend --python-exit-code 1       --python tools/kitchen/model.py -- "$temp" --from-blend
    ;;
  "")
    ./node_modules/.bin/esbuild tools/kitchen/source.ts --bundle --platform=node --format=esm --outfile="$temp/source.mjs"
    node "$temp/source.mjs" "$temp/source.glb"
    "$blender" -b --factory-startup --python-exit-code 1 --python tools/kitchen/model.py -- "$temp"
    mkdir -p assets/blender
    cp "$temp/kitchen-fittings.blend" assets/blender/
    ;;
  *) printf 'Usage: sh tools/kitchen/build.sh [--from-blend]\n' >&2; exit 2 ;;
esac
mkdir -p public/kitchen
cp "$temp/fittings.glb" public/kitchen/
