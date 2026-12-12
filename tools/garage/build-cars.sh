#!/bin/sh
set -eu

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
source=assets/blender/garage-cars.blend
export GARAGE_PHOTO_DIR="${GARAGE_PHOTO_DIR:-$PWD/../Fotos 3D/Referencias Automotivas}"

case "${1:-}" in
  --from-blend)
    "$blender" -b "$source" --python-exit-code 1 --python tools/garage/full-car.py -- "$temp" --from-blend
    ;;
  "")
    ./node_modules/.bin/esbuild tools/garage/source.ts --bundle --platform=node --format=esm --outfile="$temp/source.mjs"
    node "$temp/source.mjs" "$temp" --complete
    "$blender" -b assets/blender/garage-fronts.blend --python-exit-code 1 --python tools/garage/full-car.py -- "$temp"
    cp "$temp/garage-cars.blend" "$source"
    ;;
  *)
    printf 'Usage: sh tools/garage/build-cars.sh [--from-blend]\n' >&2
    exit 2
    ;;
esac

cp "$temp/tiggo.glb" "$temp/volvo.glb" public/garage/
