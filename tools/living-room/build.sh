#!/bin/sh
set -eu

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
./node_modules/.bin/esbuild tools/living-room/source.ts --bundle --platform=node --format=esm --outfile="$temp/source.mjs"
node "$temp/source.mjs" "$temp/source.glb"
"$blender" -b --factory-startup --python-exit-code 1 --python tools/living-room/export.py -- "$temp/source.glb" "$temp/living-coffee.glb"
mkdir -p public/pilot
cp "$temp/living-coffee.glb" public/pilot/living-coffee.glb
