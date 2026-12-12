#!/bin/sh
set -eu

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
source=assets/blender/garage-fronts.blend

case "${1:-}" in
  --from-blend)
    "$blender" -b "$source" --python-exit-code 1 --python tools/garage/export.py -- "$temp" --from-blend
    ;;
  "")
    ./node_modules/.bin/esbuild tools/garage/source.ts --bundle --platform=node --format=esm --outfile="$temp/source.mjs"
    node "$temp/source.mjs" "$temp"
    "$blender" -b --factory-startup --python-exit-code 1 --python tools/garage/export.py -- "$temp"
    mkdir -p assets/blender
    cp "$temp/garage-fronts.blend" "$source"
    ;;
  *)
    printf 'Usage: sh tools/garage/build.sh [--from-blend]\n' >&2
    exit 2
    ;;
esac

mkdir -p public/garage
cp "$temp/tiggo-front.glb" "$temp/volvo-front.glb" public/garage/
