#!/bin/sh
# Drives a hidden test window of Final through every overlay, the Tab order and Escape, and keeps
# what it wrote: the focus file, the frame faults and what it would have opened, copied or shown in
# a menu. Run on a build before a step and on one after; f_compare.sh says whether they differ.
#
#   sh docs/toolkit/f_drive.sh <path to a built final> <out folder> [<steps file>]
#
# Everything lives in the out folder: a scratch HOME (its own server and ~/.final), a scratch git
# project, and a copy of the executable, so the only processes stopped are those started here.
# No agent is on its PATH: the model list says "Not installed", the same on every run.
set -eu
BIN=$1
OUT=$2
STEPS=${3:-$(dirname "$0")/f_steps.txt}
case "$OUT" in /*) ;; *) OUT=$PWD/$OUT ;; esac
rm -rf "$OUT"
mkdir -p "$OUT/home" "$OUT/proj" "$OUT/bin" "$OUT/got"
SRC=$(cd "$(dirname "$BIN")" && pwd)
cp "$BIN" "$OUT/bin/final"
for d in assets servers; do [ -e "$SRC/$d" ] && ln -s "$SRC/$d" "$OUT/bin/$d"; done
export HOME="$OUT/home"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
( cd "$OUT/proj" && git init -q -b main . && git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m first && git branch dev )
F="$HOME/.final"
mkdir -p "$F"
FINAL_DEBUG=1 FINAL_HIDE=1 FINAL_FRAMES=1 FINAL_THEME=dark FINAL_MOTION=still FINAL_OPEN=none FINAL_COPY=none \
FINAL_TERMINAL=none FINAL_TRASH= FINAL_AHEAD=off FINAL_CHAT= "$OUT/bin/final" "$OUT/proj" >"$OUT/window.log" 2>&1 &
WIN=$!
stop() {
    kill "$WIN" 2>/dev/null || true
    pkill -f "$OUT/bin/final" 2>/dev/null || true
}
trap stop EXIT INT TERM
# One inject line, taken whole: written aside and moved in, then waited for until the window took it.
say() {
    printf '%s\n' "$1" >"$F/inject.new"
    mv "$F/inject.new" "$F/inject"
    n=0
    while [ -e "$F/inject" ]; do
        n=$((n + 1))
        if [ "$n" -gt 400 ]; then echo "the window did not take: $1" >&2; exit 2; fi
        kill -0 "$WIN" 2>/dev/null || { echo "the window is gone at: $1" >&2; exit 3; }
        sleep 0.05
    done
}
# Frames for what the line caused: a hidden window draws only on an event.
settle() { k=0; while [ "$k" -lt "${1:-3}" ]; do say "hold off"; sleep 0.12; k=$((k + 1)); done; }
n=0
until [ -s "$F/frames" ]; do
    n=$((n + 1))
    if [ "$n" -gt 300 ]; then echo "no window after 30 s; see $OUT/window.log" >&2; exit 4; fi
    sleep 0.1
done
settle 10
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in
        'wait '*) settle "${line#wait }" ;;
        'mark '*) printf 'mark=%s\n' "${line#mark }" >>"$F/focus" ;;
        *) say "$line"; settle 3 ;;
    esac
done <"$STEPS"
settle 6
for f in focus frame-faults opened copied menu notified menubar; do if [ -e "$F/$f" ]; then cp "$F/$f" "$OUT/got/$f"; else : >"$OUT/got/$f"; fi; done
cp "$F/frames" "$OUT/frames.log" 2>/dev/null || true
stop
trap - EXIT INT TERM
echo "ok: $(wc -l <"$OUT/got/focus" | tr -d ' ') focus lines, $(wc -l <"$OUT/got/frame-faults" | tr -d ' ') frame faults in $OUT/got"
