#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/primary-bedroom/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/quarto-principal/Quarto principal - revisao 01.blend'
output=${1:-public/primary-bedroom/furnishings.glb}
mkdir -p "$(dirname "$output")"
stage=$(mktemp -d "$(dirname "$output")/.quarto-glb.XXXXXX")
trap 'rm -rf "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/primary-bedroom/export-review.py -- "$stage/source.glb"
node tools/compact-glb-images.mjs "$stage/source.glb" "$stage/furnishings.glb"
mv "$stage/furnishings.glb" "$output"
