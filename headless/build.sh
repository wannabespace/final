#!/bin/sh
# Builds Final's server for Linux into servers/, where the app finds it to put on another machine
# (remote.blood). It holds the server's files alone: ui's own C needs a Linux desktop to build.
#
#   headless/build.sh [arm64|x86_64]…      both without arguments
#
# Needs ld.lld (brew install lld, or Rust's own) and, for each, a musl sysroot in
# BLOOD_MUSL_SYSROOT holding usr/lib/<arch>-linux-musl/{crt1.o,libc.a}. TARGET_LIBC=gnu links
# against glibc instead, for machines at least as new as the sysroot BLOOD_CC knows.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
mkdir -p "$tree/lib" "$root/servers"
cp "$root"/headless/*.blood "$root"/headless/vision.c "$tree"
for f in chat claude rpc memory procs server agent attach remote vision; do cp "$root/$f.blood" "$tree"; done
cp "$root/lib/editor.blood" "$tree/lib"
if ! command -v ld.lld >/dev/null; then
    lld=$(find "$HOME/.rustup/toolchains" -path '*gcc-ld/ld.lld' 2>/dev/null | head -1)
    [ -n "$lld" ] || { echo "headless/build.sh: no ld.lld (brew install lld)" >&2; exit 1; }
    PATH=$(dirname "$lld"):$PATH
fi
cd "$tree"
blood pkg lock >/dev/null
[ $# -gt 0 ] || set -- arm64 x86_64
for arch; do
    cpu=$arch
    [ "$arch" = arm64 ] && cpu=aarch64
    blood build --release --target "$cpu-linux-${TARGET_LIBC:-musl}" -o "$root/servers/final-linux-$arch"
done
