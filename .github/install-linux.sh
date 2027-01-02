#!/bin/sh
# What an app in Blood with a window is built and packaged with on Debian and Ubuntu, 22.04 or newer: clang, the headers of
# the system's window libraries, wgpu-native, which draws, and what makes an AppImage and a .deb. ./marrow doctor says
# what is there. Run it as root:
#
#   sudo sh .github/install-linux.sh
#
# A program runs on the system it was built on and on newer ones: Ubuntu 22.04 is where to build what others open.
set -eu
[ "$(id -u)" = 0 ] || { echo "install-linux.sh installs packages, so it is run as root: sudo sh $0" >&2; exit 2; }
command -v apt-get > /dev/null || { echo "install-linux.sh knows Debian's packages alone; ./marrow doctor names what is needed" >&2; exit 2; }
export DEBIAN_FRONTEND=noninteractive
case "$(uname -m)" in
  x86_64) cpu=x86_64 sum=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a ;;
  aarch64) cpu=aarch64 sum=015fcdf1dbae82e614a783cc38017e5399ae0927a889fe9b69c9b664bc61b47a ;;
  *) echo "Blood's window is built for x86_64 and arm64 alone, and this is $(uname -m)" >&2; exit 2 ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

apt-get update -q
apt-get install -qy --no-install-recommends ca-certificates curl git gzip openssl unzip xz-utils binutils \
  libc6-dev libdbus-1-dev libfontconfig-dev libfreetype-dev libharfbuzz-dev libvulkan1 libwayland-dev libxcb1-dev \
  libxcb-randr0-dev libxkbcommon-dev imagemagick patchelf squashfs-tools

# Blood compiles C with a clang newer than an old system has: LLVM's own packages, its key known by its checksum.
if ! clang --version 2> /dev/null | grep -Eq 'version (19|[2-9][0-9])'; then
  codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
  curl -fsSL --proto '=https' --retry 3 -o "$work/llvm.asc" https://apt.llvm.org/llvm-snapshot.gpg.key
  echo "8b2a587ffd672c4687e7581dad4b2f6c1bb2ad6b480cd9771ba2ff48e0b8c75d  $work/llvm.asc" | sha256sum -c -
  install -m 644 "$work/llvm.asc" /etc/apt/trusted.gpg.d/llvm.asc
  echo "deb http://apt.llvm.org/$codename/ llvm-toolchain-$codename-19 main" > /etc/apt/sources.list.d/llvm.list
  apt-get update -q
  apt-get install -qy --no-install-recommends clang-19 lld-19
  ln -sf /usr/bin/clang-19 /usr/local/bin/clang
  ln -sf /usr/bin/ld.lld-19 /usr/local/bin/ld.lld
fi

if ! echo "$sum  /usr/local/share/marrow/wgpu.zip" | sha256sum -c - > /dev/null 2>&1; then
  curl -fsSL --proto '=https' --retry 3 -o "$work/wgpu.zip" "https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-$cpu-release.zip"
  echo "$sum  $work/wgpu.zip" | sha256sum -c -
  unzip -q "$work/wgpu.zip" -d "$work/wgpu"
  mkdir -p /usr/local/include/webgpu /usr/local/lib /usr/local/share/marrow
  cp "$work"/wgpu/include/webgpu/*.h /usr/local/include/webgpu/
  install -m 644 "$work/wgpu/lib/libwgpu_native.so" /usr/local/lib/libwgpu_native.so
  # Kept last: what is there in full is not fetched again.
  install -m 644 "$work/wgpu.zip" /usr/local/share/marrow/wgpu.zip
  ldconfig
fi
echo "ready: ./marrow doctor"
