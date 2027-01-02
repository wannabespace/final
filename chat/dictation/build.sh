#!/bin/sh
# Puts final-dictation (chat/dictation/helper.m over tinyasr) in servers/, where marrow.json takes it from: the one built
# already and kept in a release of this repository, taken by its SHA-256, or, once chat/dictation/helper.m is not what
# that one was built from, built here.
#
# On Linux, where there is no dictation, it is a program that only fails: marrow.json has its helpers on every system or on
# none, and the window never asks for this one there (`can_dictate`).
#
#   chat/dictation/build.sh [--stale | --build] --stale: only when it is missing or older than a source of it
#                                               --build: built here whatever is kept
#
# To keep a new one: --build, a release `dictation-helper-<n>` with it and tinyasr's LICENSE, then the
# three lines under BUILT. A build here needs Rust (any since 1.85; tinyasr has no dependencies), clang
# and git, and github.com the first time. A Final with no helper beside it has no microphone. tinyasr is one commit of it, which git checks as
# it comes, its sources without its models.
set -eu
TINYASR=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=$root/servers/final-dictation
if [ "$(uname -s)" = Linux ]; then
    mkdir -p "$root/servers"
    printf 'int main(void) { return 1; }\n' | clang -Os -s -x c -o "$out" -
    exit 0
fi
if [ "${1:-}" = --stale ] && [ -f "$out" ] && [ -z "$(find "$here/helper.m" "$here/build.sh" -newer "$out")" ]; then exit 0; fi
# The one kept: its release, its own SHA-256 and that of the chat/dictation/helper.m it was built from, over TINYASR.
BUILT=dictation-helper-1
BUILT_SHA=55328933b103bdeb509c7e819b7444e7de8ed1e456e7f23ec767baf1e32b5307
BUILT_FROM=fca6b2a459e2eafb6ebada3bbcc5af53de306e01436cf1e41354397374d9941a,c2e03f26442ab2e4b9e14c3919a85eede2f86d84
sum() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
if [ "${1:-}" != --build ] && [ "$(sum "$here/helper.m"),$TINYASR" = "$BUILT_FROM" ]; then
    mkdir -p "$root/servers"
    curl -fsSL --proto =https --proto-redir =https --retry 3 -o "$out.new" "https://github.com/wannabespace/final/releases/download/$BUILT/final-dictation-arm64" ||
        { rm -f "$out.new"; echo "chat/dictation/build.sh: $BUILT could not be fetched from github.com. Try again, or build it here with --build." >&2; exit 1; }
    [ "$(sum "$out.new")" = "$BUILT_SHA" ] || { rm -f "$out.new"; echo "chat/dictation/build.sh: $BUILT is not the file expected" >&2; exit 1; }
    chmod 755 "$out.new" && mv "$out.new" "$out"
    exit 0
fi
cargo=$(command -v cargo || find "$HOME/.cargo/bin" "$HOME/.rustup/toolchains" -name cargo 2>/dev/null | head -1)
lacks() { echo "chat/dictation/build.sh: $1" >&2; exit 1; }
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
clang -O2 -fobjc-arc -Wall -Werror -arch arm64 -I "$src/include" -o "$out" "$here/helper.m" "$src/target/release/libtinyasr.a" \
    -framework Foundation -framework AVFoundation -framework IOKit
# 23 MB of archives, which Blood would read with the package.
rm -rf "$src/target"
strip -x "$out"
codesign --force --sign - "$out" 2>/dev/null
