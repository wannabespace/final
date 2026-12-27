#!/bin/sh
# Makes the repository of its own from this folder, in a new folder:
#
#   sh pkg/split.sh <new folder> --confirmed
#
# --confirmed says the owner has settled the two things only the owner can: the name
# (run rename.sh first) and the licence (LICENSE.md here is MIT, prepared and not yet chosen).
# It writes: this folder's content at the new root; workspace.blood with the compiler's pin;
# the CI workflow in its place; the kit in namespace "app" and a copy of it in each example; the
# kit's fonts with their licence and without the makers' logo font; Blood's installer for CI.
# Then it runs the gate there.
# It commits nothing and pushes nothing: the new folder is a tree to look at, then "git init".
set -eu
LC_ALL=C
export LC_ALL
here=$(cd "$(dirname "$0")" && pwd)
die() { printf '%s\n' "split: $*" >&2; exit 2; }
[ $# -eq 2 ] && [ "$2" = "--confirmed" ] || die "usage: sh split.sh <new folder> --confirmed   (the name and the licence are the owner's to settle first)"
[ ! -f "$here/workspace.blood" ] || die "this folder is already a repository of its own"
root=$(cd "$here/.." && pwd)
[ ! -e "$1" ] || die "$1 is already there"
mkdir -p "$1"
to=$(cd "$1" && pwd)
(cd "$here" && tar cf - --exclude .blood --exclude split.sh .) | (cd "$to" && tar xf -)
# The licence's note that nobody has chosen it yet: --confirmed says somebody has.
sed '1{/^<!--/d;}' "$here/LICENSE.md" | sed '1{/^$/d;}' > "$to/LICENSE.md"
toolchain=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' "$root/workspace.blood")
members=""
for m in "$to"/*/package.blood "$to"/examples/*/package.blood; do
    d=$(dirname "$m")
    members="$members\"${d#"$to"/}\", "
done
printf 'Workspace {\n    members: [%s]\n    toolchain: "%s"\n}\n' "${members%, }" "$toolchain" > "$to/workspace.blood"
mkdir -p "$to/.github/workflows" "$to/kit" "$to/fonts"
mv "$to/gate.yml" "$to/.github/workflows/gate.yml"
for f in "$root"/kit/*.blood; do sed '1s/^namespace .*/namespace app/' "$f" > "$to/kit/$(basename "$f")"; done
# Each example owns a copy of the kit in its own namespace, as an app does.
for e in "$to"/examples/*/; do
    name=$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$e/package.blood" | head -1)
    mkdir "$e/kit"
    for f in "$to"/kit/*.blood; do sed "1s/^namespace .*/namespace $name/" "$f" > "$e/kit/$(basename "$f")"; done
done
cp "$root/kit/README.md" "$to/kit/"
cp "$root"/assets/fonts/Geist*.ttf "$root/assets/fonts/OFL.txt" "$to/fonts/"
cp "$root/install.sh" "$to/"
# Nothing of the person who made it: their account's name in no file (a path in a test, say).
if grep -rnI -e "$(id -un)" "$to"; then die "the account name $(id -un) is in the files above"; fi
sh "$to/check.sh"
# The lock a clone starts from: it names only Blood's own packages, at the pinned release.
(cd "$to" && blood pkg lock >/dev/null)
if grep -rqI 'github.com/OWNER/' "$to"; then printf '%s\n' "split: addresses still say github.com/OWNER: run rename.sh <Name> <github owner> before publishing"; fi
printf '%s\n' "split: $to is ready. Look at it, then: cd $to && git init && git add -A && git commit"
