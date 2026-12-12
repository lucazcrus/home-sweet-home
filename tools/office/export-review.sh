#!/bin/sh
set -eu

if [ "$#" -gt 1 ]; then
  printf 'Uso: sh tools/office/export-review.sh [destino.glb]\n' >&2
  exit 2
fi

cd "$(dirname "$0")/../.."
blender=${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}
review='assets/blender/reviews/escritorio/Escritorio - revisao 01.blend'
output=${1:-public/office/office.glb}
stage=$(mktemp -d "$(dirname "$output")/.escritorio-glb.XXXXXX")
trap 'rm -rf "$stage"' EXIT

"$blender" -b "$review" --python-exit-code 1 --python tools/office/export-review.py -- "$stage/office.glb"
mv "$stage/office.glb" "$output"
