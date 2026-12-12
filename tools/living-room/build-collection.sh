#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

case "${1:-}" in
  --from-blend)
    "$blender" -b assets/blender/living-furniture.blend --python-exit-code 1       --python tools/living-room/collection.py -- "$temp" --from-blend
    ;;
  "")
    ./node_modules/.bin/esbuild tools/living-room/dimensions.ts --bundle --platform=node       --format=esm --outfile="$temp/dimensions.mjs"
    node "$temp/dimensions.mjs" "$temp/dimensions.json"
    "$blender" -b --factory-startup --python-exit-code 1 --python tools/living-room/collection.py -- "$temp"
    mkdir -p assets/blender
    cp "$temp/living-furniture.blend" assets/blender/
    ;;
  *) printf 'Usage: sh tools/living-room/build-collection.sh [--from-blend]\n' >&2; exit 2 ;;
esac

mkdir -p public/living
cp "$temp/furniture.glb" public/living/
