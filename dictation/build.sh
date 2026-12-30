#!/bin/sh
# Builds final-dictation (helper.m over tinyasr) into servers/, where ship.blood takes it from.
#
#   dictation/build.sh [--stale]      --stale: only when it is missing or older than a source of it
#
# It needs Rust (any since 1.85; tinyasr has no dependencies), clang and git, and github.com the first time. Final itself needs neither: a
# Final with no helper beside it has no microphone. tinyasr is one commit of it, which git checks as
# it comes, its sources without its models.
set -eu
TINYASR=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
root=$(cd "$(dirname "$0")/.." && pwd)
out=$root/servers/final-dictation
if [ "${1:-}" = --stale ] && [ -f "$out" ] && [ -z "$(find "$root/dictation" -type f -newer "$out")" ]; then exit 0; fi
cargo=$(command -v cargo || find "$HOME/.cargo/bin" "$HOME/.rustup/toolchains" -name cargo 2>/dev/null | head -1)
lacks() { echo "dictation/build.sh: $1" >&2; exit 1; }
[ "$(uname -s)" = Darwin ] || lacks "final-dictation is a Mac's alone, and this is $(uname -s)."
[ -n "$cargo" ] || lacks "Rust is missing, which the microphone's helper is built with. Install it (https://rustup.rs, or brew install rust) and build again."
PATH=$(dirname "$cargo"):$PATH
has=$(cargo --version | awk '{print $2}')
[ "$(printf '1.85\n%s\n' "$has" | sort -V | head -1)" = 1.85 ] || lacks "Rust $has is too old for the microphone's helper: it needs 1.85 or newer (rustup update)."
command -v clang >/dev/null && command -v git >/dev/null || lacks "clang or git is missing. Install Apple's command line tools (xcode-select --install) and build again."
src=$root/servers/.tinyasr/$TINYASR
if [ ! -f "$src/include/tinyasr.h" ]; then
    rm -rf "$src" && mkdir -p "$src"
    git -C "$src" init -q
    git -C "$src" remote add origin https://github.com/dkaraush/tinyasr.git
    git -C "$src" config core.sparseCheckout true
    printf '/src/\n/include/\n/Cargo.toml\n/LICENSE\n' > "$src/.git/info/sparse-checkout"
    git -C "$src" fetch -q --depth 1 --filter=blob:none origin "$TINYASR" && git -C "$src" checkout -q FETCH_HEAD ||
        lacks "tinyasr $TINYASR could not be fetched from github.com."
fi
# The oldest macOS Final opens on.
MACOSX_DEPLOYMENT_TARGET=15.0
export MACOSX_DEPLOYMENT_TARGET
CARGO_TARGET_DIR=$src/target cargo build --quiet --release --features c-api --manifest-path "$src/Cargo.toml"
clang -O2 -fobjc-arc -Wall -Werror -arch arm64 -I "$src/include" -o "$out" "$root/dictation/helper.m" "$src/target/release/libtinyasr.a" \
    -framework Foundation -framework AVFoundation -framework IOKit
# 23 MB of archives, which Blood would read with the package.
rm -rf "$src/target"
strip -x "$out"
codesign --force --sign - "$out" 2>/dev/null
