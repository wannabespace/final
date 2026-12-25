#!/bin/bash
# PROOF ONLY: the Linux proof's steps after the setup (see .github/workflows/xplat-proof.yml).
# Every step records its output and exit code under $OUT and goes on, so one run shows them all.
#   proof/linux.sh hello|uiprobe|patch229|wayland|final
# After patch229 (BLOOD_PKG_OFFICIAL_REPO set to a patched clone), uiprobe and final lock again.
set -u
W=$GITHUB_WORKSPACE
OUT=$W/out
mkdir -p "$OUT/shots" "$OUT/logs"
export BLOOD_CC=${CLANG:-/usr/bin/clang}
shot() { import -window root "$OUT/shots/$1.png" 2>>"$OUT/logs/import.txt" || echo "shot $1 failed" >>"$OUT/logs/import.txt"; }
step() { echo "== $*"; }

case $1 in
hello)
    cd "$W/proof/hello"
    blood build hello.main -o "$OUT/hello" >"$OUT/logs/hello-build.txt" 2>&1; echo "build exit $?" >>"$OUT/logs/hello-build.txt"
    XPLAT_TMP=$RUNNER_TEMP "$OUT/hello" >"$OUT/logs/hello-run.txt" 2>&1; echo "exit $?" >>"$OUT/logs/hello-run.txt"
    cat "$OUT/logs/hello-build.txt" "$OUT/logs/hello-run.txt"
    ;;
patch229)
    # ui 0.0.22 cannot build its Linux host as a fetched package (anomalyco/blood#229): take
    # Blood's own packages from a clone of v0.0.22 with the change proposed there.
    src=$RUNNER_TEMP/blood-src
    git clone -q --depth 1 --branch "v$BLOOD_VERSION" https://github.com/anomalyco/blood.git "$src" || exit 1
    python3 -I "$W/proof/patch_ui_229.py" "$src" || exit 1
    git -C "$src" -c user.name=proof -c user.email=proof@localhost commit -q -am "ui: name Linux libraries by pragma (#229)"
    git -C "$src" tag -f "v$BLOOD_VERSION" >/dev/null
    git -C "$src" log --oneline -1
    echo "BLOOD_PKG_OFFICIAL_REPO=$src" >>"$GITHUB_ENV"
    echo "PROOF_PATCHED=229" >>"$GITHUB_ENV"
    ;;
uiprobe)
    cd "$W/proof/uiprobe"
    sfx=${PROOF_PATCHED:+-patched}
    if [ -n "${PROOF_PATCHED:-}" ]; then rm -rf .blood package.lock; blood pkg lock >"$OUT/logs/uiprobe-lock$sfx.txt" 2>&1; fi
    blood pkg fetch >"$OUT/logs/uiprobe-fetch$sfx.txt" 2>&1; echo "fetch exit $?" >>"$OUT/logs/uiprobe-fetch$sfx.txt"
    blood build uiprobe.main -o "$OUT/uiprobe" >"$OUT/logs/uiprobe-build$sfx.txt" 2>&1; echo "build exit $?" >>"$OUT/logs/uiprobe-build$sfx.txt"
    tail -c 3000 "$OUT/logs/uiprobe-build$sfx.txt"
    [ -x "$OUT/uiprobe" ] || exit 0
    ldd "$OUT/uiprobe" >"$OUT/logs/uiprobe-ldd.txt" 2>&1
    "$OUT/uiprobe" >"$OUT/logs/uiprobe-run.txt" 2>&1 &
    pid=$!
    sleep 8
    shot linux-x11-uiprobe
    wid=$(xdotool search --name uiprobe | head -1)
    echo "window: $wid $(xdotool getwindowgeometry "$wid" 2>&1 | tr '\n' ' ')" >>"$OUT/logs/uiprobe-run-steps.txt"
    # Resizing: wider and shorter, then narrow and tall; the edge markers must follow at once.
    xdotool windowsize "$wid" 900 420; sleep 0.4; shot linux-x11-uiprobe-resize-0.4s; sleep 2; shot linux-x11-uiprobe-resize-wide
    xdotool windowsize "$wid" 380 860; sleep 2; shot linux-x11-uiprobe-resize-tall
    # A click on "Add one" (its place in the first screenshot: top row, after the label).
    xdotool windowsize "$wid" 560 720; sleep 1
    kill -0 $pid 2>/dev/null && echo "alive after resizes" >>"$OUT/logs/uiprobe-run-steps.txt"
    kill -TERM $pid; wait $pid; echo "exit $? (after SIGTERM)" >>"$OUT/logs/uiprobe-run.txt"
    cat "$OUT/logs/uiprobe-run.txt" "$OUT/logs/uiprobe-run-steps.txt"
    ;;
wayland)
    [ -x "$OUT/uiprobe" ] || exit 0
    # The same probe under a headless Weston (Wayland, ui's first choice), screenshot by weston's own tool.
    export XDG_RUNTIME_DIR=$RUNNER_TEMP/xdg; mkdir -p "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
    weston --backend=headless --renderer=pixman --width=1280 --height=900 --socket=wl-proof --debug >"$OUT/logs/weston.txt" 2>&1 &
    wpid=$!
    sleep 3
    ( unset DISPLAY; WAYLAND_DISPLAY=wl-proof "$OUT/uiprobe" >"$OUT/logs/uiprobe-wayland-run.txt" 2>&1 ) &
    sleep 8
    ( cd "$OUT/shots" && WAYLAND_DISPLAY=wl-proof weston-screenshooter >>"$OUT/logs/weston.txt" 2>&1; for f in wayland-screenshot*.png; do [ -f "$f" ] && mv "$f" linux-wayland-uiprobe.png; done )
    pkill -TERM -f "$OUT/uiprobe"; sleep 1
    echo "uiprobe on wayland: $(cat "$OUT/logs/uiprobe-wayland-run.txt" | head -20)"
    kill $wpid
    ;;
final)
    cd "$W"
    if [ -n "${PROOF_PATCHED:-}" ]; then mv package.lock "$OUT/logs/package.lock.committed"; rm -rf .blood; blood pkg lock >"$OUT/logs/final-lock.txt" 2>&1; fi
    blood pkg fetch >"$OUT/logs/final-fetch.txt" 2>&1; echo "fetch exit $?" >>"$OUT/logs/final-fetch.txt"
    blood build final.main -o "$W/final" >"$OUT/logs/final-build.txt" 2>&1; echo "build exit $?" >>"$OUT/logs/final-build.txt"
    tail -40 "$OUT/logs/final-build.txt"
    [ -x "$W/final" ] || exit 0
    FH=$RUNNER_TEMP/fhome
    mkdir -p "$FH/proj" "$FH/.final/logs"
    python3 -I "$W/proof/demo_log.py" "$FH/proj" "$FH/.final/logs/demo1.log"
    inject() { printf '%s\n' "$@" >"$FH/.final/inject"; }
    HOME=$FH FINAL_DEBUG=1 FINAL_FRAMES=1 FINAL_THEME=dark "$W/final" "$FH/proj" >"$OUT/logs/final-run.txt" 2>&1 &
    pid=$!
    sleep 12
    shot linux-final-first
    inject "select 0"; sleep 4; shot linux-final-chat
    inject "move 800 400" "wheel 4000"; sleep 2; shot linux-final-chat-top
    inject "new"; sleep 3; shot linux-final-new
    inject "models"; sleep 2; shot linux-final-models
    inject "key escape"; sleep 1
    inject "gallery"; sleep 4; shot linux-final-gallery
    inject "move 600 500" "wheel -1500"; sleep 2; shot linux-final-gallery-2
    inject "gallery"; sleep 1
    wid=$(xdotool search --name . 2>/dev/null | while read w; do [ "$(xdotool getwindowpid "$w" 2>/dev/null)" = "$pid" ] && echo "$w"; done | head -1)
    [ -n "$wid" ] || wid=$(xdotool search --onlyvisible --name '' 2>/dev/null | tail -1)
    echo "window: $wid $(xdotool getwindowgeometry "$wid" 2>&1 | tr '\n' ' ')" >"$OUT/logs/final-steps.txt"
    xdotool windowsize "$wid" 760 560; sleep 0.4; shot linux-final-resize-0.4s; sleep 2; shot linux-final-resize-small
    kill -0 $pid 2>/dev/null && echo "alive" >>"$OUT/logs/final-steps.txt"
    kill -TERM $pid; wait $pid; echo "exit $? (after SIGTERM)" >>"$OUT/logs/final-run.txt"
    sleep 1
    for f in frames frame-faults server.log notified; do [ -f "$FH/.final/$f" ] && cp "$FH/.final/$f" "$OUT/logs/final-home-$f.txt"; done
    ls -la "$FH/.final" >"$OUT/logs/final-home-ls.txt" 2>&1
    pgrep -af "final --serve" >>"$OUT/logs/final-steps.txt" 2>&1
    cat "$OUT/logs/final-run.txt" "$OUT/logs/final-steps.txt"; tail -5 "$OUT/logs/final-home-server.log.txt" 2>/dev/null
    ;;
esac
exit 0
