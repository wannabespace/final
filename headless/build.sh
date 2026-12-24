#!/bin/sh
# Builds Final's server for Linux into servers/, where the app finds it to put on another machine
# (remote.blood). It holds the server's files alone: ui's own C needs a Linux desktop to build.
#
#   headless/build.sh [arm64|x86_64]…      both without arguments
#
# Needs ld.lld (brew install lld, or Rust's own) and, for each, a musl sysroot in
# BLOOD_MUSL_SYSROOT holding usr/lib/<arch>-linux-musl/{crt1.o,libc.a}. TARGET_LIBC=gnu links
# against glibc instead, from a Linux tree of that architecture with glibc's and gcc's files
# (libc6-dev, libgcc-dev) named by GNU_ROOT_<arch>: an OrbStack machine's is
# ~/OrbStack/<machine>, so with an arm64 Ubuntu machine named sandbox
#
#   TARGET_LIBC=gnu GNU_ROOT_arm64=~/OrbStack/sandbox headless/build.sh arm64
#
# A server linked so runs where glibc is 2.34 or later (Ubuntu 22.04, Debian 12, Amazon Linux 2023).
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
real=$(command -v ld.lld)
for arch; do
    cpu=$arch
    [ "$arch" = arm64 ] && cpu=aarch64
    gnu=$(eval echo "\${GNU_ROOT_$arch:-}")
    if [ "${TARGET_LIBC:-musl}" = gnu ] && [ -n "$gnu" ]; then
        # ld.lld given the tree: its start files by path, its libraries on the search path.
        lib=$gnu/usr/lib/$cpu-linux-gnu
        gcc=$(ls -d "$gnu/usr/lib/gcc/$cpu-linux-gnu/"* | tail -1)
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
exec '$real' --sysroot='$gnu' -L'$lib' -L'$gcc' "\$@"
EOF
        chmod 755 "$tree/ld-$arch/ld.lld"
        PATH=$tree/ld-$arch:$PATH blood build --release --target "$cpu-linux-gnu" -o "$root/servers/final-linux-$arch"
    else
        blood build --release --target "$cpu-linux-${TARGET_LIBC:-musl}" -o "$root/servers/final-linux-$arch"
    fi
done
