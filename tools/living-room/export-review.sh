#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/living-room/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/sala/Sala - revisao 01.blend'
output=${1:-public/living/furniture.glb}
stage=$(mktemp -d "$(dirname "$output")/.sala-glb.XXXXXX")
trap 'rm -rf "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/living-room/export-review.py -- "$stage/source.glb"
node tools/compact-glb-images.mjs "$stage/source.glb" "$stage/furniture.glb"
mv "$stage/furniture.glb" "$output"
