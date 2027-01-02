#!/bin/sh
# Builds Final's server for Linux into servers/, where the app finds it to put on another machine
# (server/remote.blood). It holds the server's files alone: ui's own C needs a Linux desktop to build.
# On Windows its own server too, which the app there starts (`place_server`): a program in an app for Windows is named in
# marrow.json or is not signed, so it is the helper.
#
#   headless/build.sh [--stale] [arm64|x86_64|windows]…      all without arguments; --stale: only one that is
#                                                            missing or older than a source of it
#
# Each is linked static against musl, so it runs on any Linux of that architecture (an old
# glibc, Alpine). It needs ld.lld (Rust's own, or brew install lld), zstd, and musl's and gcc's files
# for that architecture: Ubuntu's own packages, fetched once into servers/.musl from Launchpad, which
# keeps every version, and taken only with the SHA-256 written here. MUSL_ROOT_<arch> names a tree to
# use in their place, gcc's crt*.o and libgcc*.a in the folder of musl's.
set -eu
unset BLOOD_TOOLCHAIN_ACTIVE # started by ./marrow, blood would not switch to the pinned compiler
root=$(cd "$(dirname "$0")/.." && pwd)
# Git's shell on Windows has none where marrow starts this.
command -v shasum >/dev/null || shasum() { shift 2; case ${1-} in -c) sha256sum "$@" ;; *) sha256sum -t "$@" ;; esac; }
stale=
if [ "${1:-}" = --stale ]; then stale=1; shift; fi
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
mkdir -p "$tree/lib" "$root/servers"
# The build number, the app's own: which of two Finals on a machine is the later (`build_of`).
echo "${MARROW_BUILD:-$(git -C "$root" rev-list --count HEAD)}" > "$root/servers/build"
cp -p "$root"/headless/*.blood "$root"/headless/vision.c "$tree"
# server/, cli/ and mcp/, their folders kept, with no test.
(cd "$root" && find server cli mcp -type f \( -name '*.blood' -o -name '*.c' \) ! -name '*_tests.blood') | while read -r f; do
    mkdir -p "$tree/$(dirname "$f")"
    cp -p "$root/$f" "$tree/$f"
done
toolchain=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' "$root/workspace.blood")
printf 'Workspace { members: ["."], toolchain: "%s" }\n' "$toolchain" > "$tree/workspace.blood"
cp -p "$root/lib/sqlite.blood" "$root/lib/folded.blood" "$root/lib/term.blood" "$root/lib/asks.blood" "$root/lib/diff.blood" "$root/lib/commits.blood" "$root/lib/kinds.blood" "$root/lib/local_url.blood" "$root/lib/words.blood" "$root/lib/this_system.blood" "$root/lib/on_windows.blood" "$tree/lib"
# The server's code as one word, the compiler's version and the Mac's own file with it: an update that leaves it
# as it was leaves the server running (`Server.outlasts`).
(cd "$tree" && cp -p "$root/server/chats/vision.m" . && find . -type f | LC_ALL=C sort | while read -r f; do shasum -a 256 "$f"; done | shasum -a 256 | cut -c1-16) > "$root/servers/code"
rm "$tree/vision.m"
on_windows=
case $(uname) in MINGW*|MSYS*) on_windows=1 ;; esac
[ $# -gt 0 ] || set -- arm64 x86_64 ${on_windows:+windows}
file_of() { [ "$1" = windows ] && echo "$root/servers/final-helper" || echo "$root/servers/final-linux-$1"; }
if [ -n "$stale" ]; then
    for arch; do
        shift
        out=$(file_of "$arch")
        [ -f "$out" ] && [ -z "$(find "$tree" "$root/headless/build.sh" "$root/workspace.blood" -type f ! -path "$tree/workspace.blood" -newer "$out")" ] || set -- "$@" "$arch"
    done
    [ $# -gt 0 ] || exit 0
fi

# A .deb is an `ar` archive, which the Mac's tar and Windows' read and GNU's does not; Windows' reads zstd too.
part() { if [ "$(uname)" = Darwin ]; then tar -xOf "$1" data.tar.zst | zstd -dc; elif [ -n "$on_windows" ]; then "$SYSTEMROOT/System32/tar.exe" -xOf "$(cygpath -w "$1")" data.tar.zst > "$1.zst" && "$SYSTEMROOT/System32/tar.exe" -cf - "@$(cygpath -w "$1.zst")"; else ar p "$1" data.tar.zst | zstd -dc; fi; }

# deb FILE SHA256 FOLDER: Ubuntu's package FILE unpacked into FOLDER, refused unless it is that one.
deb() {
    curl -fsSL --proto =https --proto-redir =https --retry 3 -o "$tree/$1" "https://launchpad.net/ubuntu/+archive/primary/+files/$1"
    echo "$2  $tree/$1" | shasum -a 256 -c - >/dev/null || { echo "headless/build.sh: $1 is not the file expected" >&2; exit 1; }
    # No shared library, nor its papers: a static link takes none, and some are links to files of other packages.
    part "$tree/$1" | tar -xf - -C "$3" --exclude '*.so' --exclude ./usr/share
}
# musl ARCH: the folder with that architecture's files, fetched when it is not there.
musl() {
    [ -z "$(ls "$root/servers/.musl/$1"/usr/lib/*-linux-musl/libgcc.a 2>/dev/null)" ] || return 0
    [ -n "$on_windows" ] || command -v zstd >/dev/null || { echo "headless/build.sh: no zstd (brew install zstd)" >&2; exit 1; }
    mkdir -p "$tree/$1" "$root/servers/.musl"
    case $1 in
        arm64)
            deb musl-dev_1.2.4-2_arm64.deb 56e4fa8e6fcd2825ca9e262e8807d2038d4a0e91274bd51fce1653b219f5ae92 "$tree/$1"
            deb libgcc-13-dev_13.3.0-6ubuntu2~24.04.2_arm64.deb adca1bc1b7e050e438768a0d5c3c1ceee1823ae7d9ee2e1ec1ae98255a943eeb "$tree/$1" ;;
        x86_64)
            deb musl-dev_1.2.4-2_amd64.deb 4b451ecb6a0f8469883058cf22a807f3bd9cc16d115cc08b7efc35fe8eb44db2 "$tree/$1"
            deb libgcc-13-dev_13.3.0-6ubuntu2~24.04.2_amd64.deb 577669ab6c521d0b874575d0a680b716cbc8bbdcd03840551c61fe249a4b7b4c "$tree/$1" ;;
        *) echo "headless/build.sh: no $1 (arm64 or x86_64)" >&2; exit 1 ;;
    esac
    # gcc's few files beside musl's own, where the one folder clang is given has them all.
    cp "$tree/$1"/usr/lib/gcc/*/*/crt*.o "$tree/$1"/usr/lib/gcc/*/*/libgcc*.a "$tree/$1"/usr/lib/*-linux-musl/
    rm -rf "$root/servers/.musl/$1"
    mv "$tree/$1" "$root/servers/.musl/$1"
}

if ! command -v ld.lld >/dev/null; then
    lld=$(find "$HOME/.rustup/toolchains" -path '*gcc-ld/ld.lld' 2>/dev/null | head -1)
    [ -n "$lld" ] || { echo "headless/build.sh: no ld.lld (brew install lld)" >&2; exit 1; }
    PATH=$(dirname "$lld"):$PATH
fi
cd "$tree"
blood pkg lock >/dev/null
blood pkg fetch >/dev/null
for arch; do
    if [ "$arch" = windows ]; then blood build --release -o "$tree/server.exe"; mv "$tree/server.exe" "$(file_of windows)"; continue; fi
    cpu=$arch
    [ "$arch" = arm64 ] && cpu=aarch64
    sys=$(eval echo "\${MUSL_ROOT_$arch:-}")
    [ -n "$sys" ] || { musl "$arch"; sys=$root/servers/.musl/$arch; }
    lib=$sys/usr/lib/$cpu-linux-musl
    [ -f "$lib/crt1.o" ] && [ -f "$lib/libgcc.a" ] || { echo "headless/build.sh: no musl's and gcc's files for $arch in '$sys'" >&2; exit 1; }
    BLOOD_MUSL_SYSROOT=$sys blood build --release --target "$cpu-linux-musl" -o "$(file_of "$arch")"
done
