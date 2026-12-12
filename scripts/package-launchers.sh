#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
root=$PWD
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
plutil -lint integrations/alfred/info.plist
mkdir "$stage/alfred" "$stage/openmenu"
cp integrations/alfred/{info.plist,icon.png,link.png,prompt.png} "$stage/alfred/"
ditto -c -k --norsrc "$stage/alfred" "$root/dist/OpenMenu.alfredworkflow"
cd integrations/raycast
npm ci --no-audit --no-fund
npm run check
npm run build
cp -R assets src README.md package.json package-lock.json tsconfig.json "$stage/openmenu/"
ditto -c -k --norsrc --keepParent "$stage/openmenu" "$root/dist/OpenMenu-Raycast.zip"
