#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/kitchen/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/cozinha/Cozinha - revisao 01.blend'
output=${1:-public/kitchen/fittings.glb}
stage=$(mktemp -d "$(dirname "$output")/.cozinha-glb.XXXXXX")
trap 'rm -rf "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/kitchen/export-review.py -- "$stage/fittings.glb"
mv "$stage/fittings.glb" "$output"
