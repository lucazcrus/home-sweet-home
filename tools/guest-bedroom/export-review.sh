#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/guest-bedroom/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/quarto-de-hospedes/Quarto de hóspedes - revisão 01.blend'
output=${1:-public/guest-bedroom/furnishings.glb}
mkdir -p "$(dirname "$output")"
stage=$(mktemp -d "$(dirname "$output")/.hospedes-glb.XXXXXX")
trap 'rm -f "$stage/furnishings.glb"; rmdir "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/guest-bedroom/export-review.py -- "$stage/furnishings.glb"
mv "$stage/furnishings.glb" "$output"
