#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
case "${1:-}" in
  --from-blend)
    "$blender" -b assets/blender/office.blend --python-exit-code 1 --python tools/office/model.py -- "$temp" --from-blend
    ;;
  "")
    ./node_modules/.bin/esbuild tools/office/source.ts --bundle --platform=node --format=esm --outfile="$temp/source.mjs"
    node "$temp/source.mjs" "$temp"
    "$blender" -b --factory-startup --python-exit-code 1 --python tools/office/model.py -- "$temp"
    mkdir -p assets/blender
    cp "$temp/office.blend" assets/blender/
    ;;
  *) printf 'Usage: sh tools/office/build.sh [--from-blend]\n' >&2; exit 2 ;;
esac
mkdir -p public/office
cp "$temp/office.glb" public/office/
