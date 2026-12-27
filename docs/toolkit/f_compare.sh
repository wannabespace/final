#!/bin/sh
# Compares two runs of f_drive.sh: the one before a step and the one after it.
#
#   sh docs/toolkit/f_compare.sh <out folder before> <out folder after>
#
# Exit 0 when the window behaved the same: the focus file line for line (every move of the
# keyboard, every ring, every change of the pointer's shape), what it would have opened and copied,
# and the context menus, all equal; and no frame fault after that was not there before.
# A line "came=asked gone=true" says a focus asked for was given up after thirty frames; whether
# the next step came first is a matter of timing, so those lines are left out of the comparison,
# as is whatever follows the tour's last mark, "end".
set -eu
A=$1/got
B=$2/got
bad=0
focus() { sed '/^mark=end$/,$d' "$1" | grep -v 'came=asked gone=true' || true; }
focus "$A/focus" >"$1/focus.cmp"
focus "$B/focus" >"$2/focus.cmp"
if ! diff -u "$1/focus.cmp" "$2/focus.cmp" >"$2/focus.diff"; then
    echo "DIFFERENT: focus ($(grep -c '^[-+][^-+]' "$2/focus.diff") lines; see $2/focus.diff)"
    # The mark before each change names the part of the tour it is in.
    awk '/^ mark=/ { m = $0 } /^[-+][^-+]/ { if (m != "") { print m; m = "" } print }' "$2/focus.diff" | head -40
    bad=1
fi
for f in opened copied menu notified menubar; do
    if ! cmp -s "$A/$f" "$B/$f"; then
        echo "DIFFERENT: $f"
        diff "$A/$f" "$B/$f" | head -20
        bad=1
    fi
done
# A fault is "t <ms>: what": the time differs from run to run, what it says does not.
faults() { sed 's/^t [0-9]*: //' "$1" | sed 's/[0-9][0-9.]*/N/g' | sort -u; }
faults "$A/frame-faults" >"$1/faults.cmp"
faults "$B/frame-faults" >"$2/faults.cmp"
new=$(comm -13 "$1/faults.cmp" "$2/faults.cmp")
if [ -n "$new" ]; then
    echo "DIFFERENT: frame faults that were not there before:"
    echo "$new"
    bad=1
fi
if [ "$bad" = 0 ]; then echo "same: $(wc -l <"$1/focus.cmp" | tr -d ' ') focus lines, menus, opened, copied; no new frame fault"; fi
exit "$bad"
