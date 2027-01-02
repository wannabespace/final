#!/bin/sh
# Final on MarrowKit: its packages, fetched by Git, and kit/, Final's own copy of its kit.
#
#   sh kit.sh check         the gate's: every package is pinned, and kit/ is what kit/kit.lock says
#   sh kit.sh diff <src>    each kit file against MarrowKit's at <src>'s HEAD: who changed it since the copy
#   sh kit.sh pull <src>    takes them: "same" files whole, "own" ones merged, new ones added
#   sh kit.sh pin <ref>     the packages at a tag (v1.2.3) or a whole commit, locked
#   sh kit.sh local         work on both at once: the packages from kit-src/, a worktree of the clone
#
# <src> is kit-src or any clone of MarrowKit. "local" makes kit-src/ (ignored by Git) on the branch
# for-final, at the commit pinned, from the clone beside Final or at $MARROWKIT: edit and commit there,
# "pull kit-src", push, "pin <commit>", which takes kit-src/ away. headless/build.sh always takes the pinned edit.
#
# kit/kit.lock, a line a file: "same <file> <sha256>", MarrowKit's with this namespace (the sum is of all
# but its first line); "own <file> <why>", Final's to change; "out <file> <why>", not copied. Its "rev"
# is the commit the copy was taken from.
set -eu
export LC_ALL=C
cd "$(dirname "$0")"
url=https://github.com/wannabespace/marrowkit.git
packages="devtools native edit hotkeys prim router testing marrow updater"
manifests="package.blood headless/package.blood"
lock=kit/kit.lock
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

die() { echo "kit.sh: $*" >&2; exit 1; }
sum() { sed 1d "$1" | shasum -a 256 | cut -d' ' -f1; }
rev() { sed -n 's/^rev //p' "$lock"; }
kind() { awk -v f="$1" '$2 == f && $1 != "rev" { print $1 }' "$lock"; }
# MarrowKit's file $2 at commit $1 of $src, in Final's namespace, into $3; fails when it has none.
theirs() { git -C "$src" show "$1:kit/$2" 2>/dev/null > "$tmp/raw" && sed '1s/^namespace .*/namespace final/' "$tmp/raw" > "$3"; }

# In the manifests $1, what follows each package's name: a source, with NAME for its name, or nothing.
source_of() {
    for m in $1; do
        for p in $packages; do
            s=$(printf %s "$2" | sed "s/NAME/$p/")
            sed "s|Dep { name: \"$p\"\(, source: \.Git {[^}]*}\)\{0,1\}|Dep { name: \"$p\"$s|" "$m" > "$tmp/m" && cat "$tmp/m" > "$m"
        done
    done
}

# Every package of the manifests has MarrowKit's address.
pinned() {
    for m in $manifests; do
        for p in $packages; do
            line=$(grep -o "Dep { name: \"$p\"[^}]*" "$m") || continue
            case $line in *"url: \"$url\""*) ;; *) die "$m: $p is not pinned to MarrowKit: sh kit.sh pin <tag or commit>" ;; esac
        done
    done
}

# Every file of kit/ is what the lock says.
held() {
    awk '$1 == "same" { print $2, $3 }' "$lock" > "$tmp/same"
    while read -r f was; do
        [ -f "kit/$f" ] || die "kit/$f is gone"
        [ "$(sum "kit/$f")" = "$was" ] || die "kit/$f was changed here: change it in MarrowKit and pull, or say \"own $f <why>\" in $lock"
    done < "$tmp/same"
    for f in kit/*.blood; do case $(kind "$(basename "$f")") in same | own) ;; *) die "$f is not in $lock" ;; esac; done
}

# The clone $1 as $src, and every kit file of either side, each once, in $tmp/files.
clone() {
    src=$1
    git -C "$src" cat-file -e HEAD:kit/theme.blood 2>/dev/null || die "$src is no clone of MarrowKit"
    was=$(rev)
    git -C "$src" cat-file -e "$was^{commit}" 2>/dev/null || die "$src has not the commit of $lock ($was): fetch it"
    { git -C "$src" ls-tree --name-only HEAD kit/; ls kit/*.blood; } | sed -n 's|^kit/\(.*\.blood\)$|\1|p' | sort -u > "$tmp/files"
}

diff_kit() {
    clone "$1"
    while read -r f; do
        k=$(kind "$f")
        [ "$k" != out ] || continue
        if [ -z "$k" ]; then echo "new there      $f"; continue; fi
        theirs "$was" "$f" "$tmp/base" || continue
        if ! theirs HEAD "$f" "$tmp/new"; then echo "gone there     $f"; continue; fi
        ! cmp -s "$tmp/new" "kit/$f" || continue
        cmp -s "$tmp/base" "kit/$f" || echo "changed here   $f ($k)"
        cmp -s "$tmp/base" "$tmp/new" || echo "changed there  $f"
    done < "$tmp/files"
}

pull() {
    clone "$1"
    (held) || die "nothing pulled"
    echo "rev $(git -C "$src" rev-parse HEAD)" > "$tmp/lock"
    clash=""
    while read -r f; do
        case $(kind "$f") in
            out) ;;
            own)
                if theirs HEAD "$f" "$tmp/new" && theirs "$was" "$f" "$tmp/base"; then
                    git merge-file -L "Final's" -L before -L "MarrowKit's" "kit/$f" "$tmp/base" "$tmp/new" || clash="$clash kit/$f"
                fi ;;
            *)
                if theirs HEAD "$f" "$tmp/new"; then
                    cat "$tmp/new" > "kit/$f"
                    echo "same $f $(sum "kit/$f")" >> "$tmp/lock"
                else
                    rm "kit/$f"
                    echo "gone from MarrowKit, and from here: $f"
                fi ;;
        esac
    done < "$tmp/files"
    grep -E '^(own|out) ' "$lock" >> "$tmp/lock" || true
    cat "$tmp/lock" > "$lock"
    [ -z "$clash" ] || die "merged, with conflicts to settle:$clash"
}

verb=${1:-}
case "$verb $#" in
    "check 1") pinned; held ;;
    "diff 2") diff_kit "$2" ;;
    "pull 2") pull "$2" ;;
    "pin 2")
        # Blood refuses a pinned package while the workspace holds one of its name; Git keeps the branch, and refuses while work there is not committed.
        [ ! -e kit-src ] || git -C "$(git -C kit-src rev-parse --path-format=absolute --git-common-dir)" worktree remove "$PWD/kit-src"
        case $2 in v[0-9]*) at="tag: \"$2\"" ;; *) at="rev: \"$2\"" ;; esac
        source_of "$manifests" ", source: .Git { url: \"$url\", $at, path: \"NAME\" }"
        blood pkg lock ;;
    "local 1")
        if [ ! -e kit-src ]; then
            at=$(sed -n '/name: "prim"/,/}/s/^ *commit: "\(.*\)"/\1/p' package.lock)
            home=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
            from=$(cd "${MARROWKIT:-$home/../marrowkit}" && pwd) || die "no clone of MarrowKit beside Final: name it in MARROWKIT"
            if git -C "$from" show-ref -q --verify refs/heads/for-final; then git -C "$from" worktree add "$PWD/kit-src" for-final
            else git -C "$from" worktree add "$PWD/kit-src" -b for-final "$at"; fi
        fi
        source_of package.blood ""
        blood pkg lock ;;
    *) sed -n '2,/^set /s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
