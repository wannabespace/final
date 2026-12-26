#!/bin/sh
# Builds Final's server for Linux into servers/, where the app finds it to put on another machine
# (server/remote.blood). It holds the server's files alone: ui's own C needs a Linux desktop to build.
#
#   headless/build.sh [arm64|x86_64]…      both without arguments
#
# Each is linked static against musl, so it runs on any Linux of that architecture (an old
# glibc, Alpine). It needs ld.lld (brew install lld, or Rust's own) and a Linux tree of that
# architecture holding musl's and gcc's files: by default the OrbStack machine
# final-build-<arch>, whose files OrbStack shows at ~/OrbStack/<machine>. Once:
#
#   orb create --arch arm64 ubuntu:noble final-build-arm64
#   orb create --arch amd64 ubuntu:noble final-build-amd64
#   for a in arm64 amd64; do orb -m final-build-$a -u root sh -c 'apt-get update && apt-get install -y musl-dev libgcc-13-dev'; done
#
# MUSL_ROOT_<arch> names another such tree (any Linux of that architecture with musl's and gcc's
# development files).
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
mkdir -p "$tree/lib" "$tree/pkg/edit" "$root/servers"
cp "$root"/headless/*.blood "$root"/headless/vision.c "$root"/server/secret.c "$tree"
for f in "$root"/server/*.blood; do
    case $f in *_tests.blood) ;; *) cp "$f" "$tree" ;; esac
done
for f in "$root"/term/*.blood; do
    case $f in *_tests.blood) ;; *) cp "$f" "$tree" ;; esac
done
cp "$root"/pkg/edit/*.blood "$tree/pkg/edit"
toolchain=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' "$root/workspace.blood")
printf 'Workspace { members: [".", "pkg/edit"], toolchain: "%s" }\n' "$toolchain" > "$tree/workspace.blood"
cp "$root/lib/sqlite.blood" "$root/lib/json_cut.blood" "$root/lib/term.blood" "$root/lib/asks.blood" "$root/lib/diff.blood" "$root/lib/commits.blood" "$root/lib/kinds.blood" "$root/lib/local_url.blood" "$tree/lib"
if ! command -v ld.lld >/dev/null; then
    lld=$(find "$HOME/.rustup/toolchains" -path '*gcc-ld/ld.lld' 2>/dev/null | head -1)
    [ -n "$lld" ] || { echo "headless/build.sh: no ld.lld (brew install lld)" >&2; exit 1; }
    PATH=$(dirname "$lld"):$PATH
fi
cd "$tree"
blood pkg lock >/dev/null
[ $# -gt 0 ] || set -- arm64 x86_64
real=$(command -v ld.lld)
for arch; do
    cpu=$arch
    [ "$arch" = arm64 ] && cpu=aarch64
    orb=$arch
    [ "$arch" = x86_64 ] && orb=amd64
    sys=$(eval echo "\${MUSL_ROOT_$arch:-$HOME/OrbStack/final-build-$orb}")
    lib=$sys/usr/lib/$cpu-linux-musl
    gcc=$(ls -d "$sys/usr/lib/gcc/$cpu-linux-gnu/"* 2>/dev/null | tail -1)
    [ -f "$lib/crt1.o" ] && [ -n "$gcc" ] || { echo "headless/build.sh: no musl tree for $arch at '$sys' (see the setup above)" >&2; exit 1; }
    # ld.lld given the tree: its start files by path, its libraries on the search path.
    mkdir -p "$tree/ld-$arch"
    cat > "$tree/ld-$arch/ld.lld" <<EOF
#!/bin/sh
for a; do
    shift
    case \$a in
        Scrt1.o|crt1.o|crti.o|crtn.o) a='$lib'/\$a ;;
        crtbegin*.o|crtend*.o) a='$gcc'/\$a ;;
    esac
    set -- "\$@" "\$a"
done
exec '$real' --sysroot='$sys' -L'$lib' -L'$gcc' "\$@"
EOF
    chmod 755 "$tree/ld-$arch/ld.lld"
    PATH=$tree/ld-$arch:$PATH BLOOD_MUSL_SYSROOT=$sys blood build --release --target "$cpu-linux-musl" -o "$root/servers/final-linux-$arch"
done
