#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/winter-garden/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/jardim-de-inverno/Jardim de inverno - revisao 01.blend'
output=${1:-public/winter-garden/garden.glb}
mkdir -p "$(dirname "$output")"
stage=$(mktemp -d "$(dirname "$output")/.jardim-glb.XXXXXX")
trap 'rm -rf "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/winter-garden/export-review.py -- "$stage/source.glb"
node tools/compact-glb-images.mjs "$stage/source.glb" "$stage/garden.glb"
mv "$stage/garden.glb" "$output"
