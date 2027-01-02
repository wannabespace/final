#!/bin/sh
# Final's own Linux packages, opened and updated on a system that has nothing of Final's or Blood's, as root in a container
# of it (an AppImage mounts itself: --device /dev/fuse --cap-add SYS_ADMIN --security-opt apparmor=unconfined):
#
#   sh release/linux_proof.sh <dist> <later dist> [<folder for pictures>]
#
# Both are `marrow build`'s, of one key made for this and of the address http://127.0.0.1:8123/ (`gate.yml` makes them), the
# second with a later --build-number. A virtual display, a scratch HOME, and no agent of any kind.
set -eu
one=$(cd "$1" && pwd) two=$(cd "$2" && pwd) pictures=${3:-}
[ -z "$pictures" ] || { mkdir -p "$pictures"; pictures=$(cd "$pictures" && pwd); }
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null
apt-get install -qy --no-install-recommends xvfb openbox xdotool imagemagick dbus dbus-x11 procps python3 mesa-vulkan-drivers \
    fuse3 libfuse2 git ca-certificates curl openssl "$one"/*.deb >/dev/null 2>&1 || { echo "the .deb does not install" >&2; exit 1; }
id proof >/dev/null 2>&1 || useradd -m proof
chmod a+rw /dev/fuse 2>/dev/null || true
dpkg -L final | grep -q 'usr/share/applications/com.wannabespace.final.desktop'
echo "installed: $(dpkg-query -W -f '${Package} ${Version} ${Architecture}' final)"

cat > /tmp/as_proof.sh <<'EOF'
set -eu
export DISPLAY=:77 HOME=/home/proof XDG_RUNTIME_DIR=/tmp/proof-run FINAL_DEBUG=1 FINAL_TERMINAL=none FINAL_TRASH= LIBGL_ALWAYS_SOFTWARE=1
mkdir -p "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
Xvfb :77 -screen 0 1400x900x24 >/dev/null 2>&1 & xvfb=$!
sleep 1
eval "$(dbus-launch --sh-syntax)"
openbox >/dev/null 2>&1 &
mkdir -p "$HOME/project"; cd "$HOME/project"
fail() { echo "does not hold: $1" >&2; cat /tmp/window.log "$HOME/.final/server.log" >&2 || true; import -window root /tmp/failed.png || true; exit 1; }
until_true() { n=0; until eval "$2"; do n=$((n + 1)); [ "$n" -lt "$3" ] || fail "$1"; sleep 1; done; echo "  $1"; }
say() { printf '%s\n' "$1" > "$HOME/.final/inject.new"; mv "$HOME/.final/inject.new" "$HOME/.final/inject"; }
shown() { xdotool search --onlyvisible --name '^Final$' >/dev/null 2>&1; }
served() { [ "$(pgrep -fc -- '/.final/bin/final --serve' || true)" = 1 ] && [ -S "$HOME/.final/server.sock" ]; }

echo "the .deb"
final --window > /tmp/window.log 2>&1 & w=$!
until_true "its window opens" shown 60
until_true "one server runs, from the person's own folder" served 30
sleep 2
import -window root /tmp/deb.png
server=$(pgrep -f -- '/.final/bin/final --serve')
[ "$(identify -format %k /tmp/deb.png)" -gt 20 ] || fail "the window draws"
echo "  the window draws"
xdotool search --onlyvisible --name '^Final$' windowclose
until_true "the window closes" "! kill -0 $w 2>/dev/null" 20
kill -0 "$server" || fail "the server outlives the window"
echo "  the server outlives the window"

echo "the AppImage, and its update"
mkdir -p "$HOME/Apps"; cp /tmp/one/*.AppImage "$HOME/Apps/Final.AppImage"; chmod 755 "$HOME/Apps/Final.AppImage"
was=$(sha256sum < "$HOME/Apps/Final.AppImage")
(cd /tmp/two && exec python3 -m http.server 8123 --bind 127.0.0.1 >/tmp/feed.log 2>&1) & feed=$!
"$HOME/Apps/Final.AppImage" --window > /tmp/window.log 2>&1 &
until_true "its window opens" shown 60
until_true "it joins the server that runs" "pgrep -f -- '/.final/bin/final --serve' | grep -qx $server && served" 20
say updates
until_true "it finds and fetches the later one" 'grep -qs "AppImage" /tmp/feed.log' 90
sleep 10
import -window root /tmp/ready.png
say updatenow
until_true "the later one stands in its place" '[ "$(sha256sum < "$HOME/Apps/Final.AppImage")" = "$(cat /tmp/two/*.AppImage | sha256sum)" ]' 90
[ "$was" != "$(sha256sum < "$HOME/Apps/Final.AppImage")" ] || fail "it is another file"
until_true "it opens again" shown 90
until_true "one server runs" served 60
sleep 3
import -window root /tmp/updated.png
# The command that opens it ends, and its mount with it.
"$HOME/Apps/Final.AppImage" window open "$HOME/project" >/tmp/window.log 2>&1 || fail "the command opens a second window"
until_true "a second window opens" '[ "$(xdotool search --onlyvisible --name "^Final$" | wc -l)" = 2 ]' 60
sleep 5
[ "$(xdotool search --onlyvisible --name '^Final$' | wc -l)" = 2 ] || fail "it stays when what opened it is gone"
echo "  it stays when what opened it is gone"
kill $feed
for p in $(pgrep -u proof -f -- '--serve|--window'); do kill "$p" || true; done
kill $xvfb
EOF
rm -f /tmp/one /tmp/two
ln -s "$one" /tmp/one; ln -s "$two" /tmp/two
code=0
su proof -c "sh /tmp/as_proof.sh" || code=$?
[ -z "$pictures" ] || cp /tmp/deb.png /tmp/ready.png /tmp/updated.png /tmp/failed.png "$pictures"/ 2>/dev/null || true
[ $code = 0 ] && echo "proof: Final opens and updates itself on Linux"
exit $code
