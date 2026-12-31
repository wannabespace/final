#!/bin/sh
# Makes Final.icns, icon.png (its largest, for marrow.json), avatar.png, favicon.png and social.png from the SVGs beside this script. Each size of the
# icon is its own drawing, rendered at its own size: 16, 32 and 64 are redrawn by hand, 128 and up
# keep the mark's cells on whole pixels. Needs only what macOS has: swift and iconutil.
set -eu
cd "$(dirname "$0")"
set_dir=$(mktemp -d)/Final.iconset
mkdir -p "$set_dir"
png() { swift render.swift "$1" "$2"; }
png icon-16.svg "$set_dir/icon_16x16.png"
png icon-32.svg "$set_dir/icon_16x16@2x.png"
png icon-32.svg "$set_dir/icon_32x32.png"
png icon-64.svg "$set_dir/icon_32x32@2x.png"
png icon-128.svg "$set_dir/icon_128x128.png"
png icon-256.svg "$set_dir/icon_128x128@2x.png"
png icon-256.svg "$set_dir/icon_256x256.png"
png icon-512.svg "$set_dir/icon_256x256@2x.png"
png icon-512.svg "$set_dir/icon_512x512.png"
png icon-1024.svg "$set_dir/icon_512x512@2x.png"
iconutil -c icns -o Final.icns "$set_dir"
cp "$set_dir/icon_512x512@2x.png" icon.png
rm -r "$(dirname "$set_dir")"
png avatar.svg avatar.png
png favicon.svg favicon.png
png social.svg social.png
