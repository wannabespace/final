#!/bin/sh
# What marrow cannot say of Final's bundle yet, put into it before it is signed (ship.blood's hook;
# release/RELEASE.md, What marrow lacks): the Linux servers, which a hook before the build makes, too
# late for marrow's look at its resources, and the icon with each size drawn by hand, where marrow
# scales one picture.
set -eu
res=$MARROW_APP/Contents/Resources
mkdir -p "$res/servers"
cp servers/final-linux-arm64 servers/final-linux-x86_64 "$res/servers/"
cp assets/brand/Final.icns "$res/AppIcon.icns"
