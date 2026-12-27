#!/bin/sh
# Gives the toolkit another name, in one word:
#
#   sh rename.sh BloomKit            identifiers become bloomkit, prose says BloomKit
#   sh rename.sh hemokit             identifiers become hemokit, prose says Hemokit
#   sh rename.sh BloomKit someone    also sets the GitHub owner in every address
#
# The word is the name as prose writes it. Its lowercase is the identifier: the umbrella
# package's name and namespace, the repository's name in addresses, the name in commands. A word
# with no capital gets one in prose, so that the two forms always differ and the script can run
# again from any name it gave. It rewrites every text file of this folder but itself and
# check.sh, which hold no form of the name (and, inside a larger repository, ../kit/README.md
# and ../AGENTS.md), moves all/<name>.blood, and touches no package name but the umbrella's: rx,
# route, flow, edit, prim, probe and snap are not named after the toolkit. check.sh runs it
# both ways and compares the bytes.
set -eu
# Plain bytes: in other locales a range such as [A-Z] also takes small letters.
LC_ALL=C
export LC_ALL
here=$(cd "$(dirname "$0")" && pwd)
die() { printf '%s\n' "rename: $*" >&2; exit 2; }
[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: sh rename.sh <Name> [<github owner>]"
new=$1
case $new in
    ''|*[!A-Za-z0-9]*|[0-9]*) die "a name is letters and digits, starting with a letter: '$new'" ;;
esac
case $new in *[a-z]*) ;; *) die "a name needs a small letter, so that prose can tell it from its form in capitals: '$new'" ;; esac
old_id=$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$here/all/package.blood" | head -1)
[ -n "$old_id" ] && [ -f "$here/all/$old_id.blood" ] || die "all/package.blood names no umbrella with a file of its name"
old_prose=$(sed -n 's/^pub const NAME: str = "\([^"]*\)".*/\1/p' "$here/all/$old_id.blood")
old_owner=$(sed -n 's|^pub const REPOSITORY: str = "https://github.com/\([^/]*\)/.*|\1|p' "$here/all/$old_id.blood")
[ -n "$old_prose" ] && [ -n "$old_owner" ] || die "all/$old_id.blood holds no NAME or REPOSITORY"
upper() { printf '%s' "$1" | tr 'abcdefghijklmnopqrstuvwxyz' 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'; }
lower() { printf '%s' "$1" | tr 'ABCDEFGHIJKLMNOPQRSTUVWXYZ' 'abcdefghijklmnopqrstuvwxyz'; }
new_id=$(lower "$new")
case $new in
    *[A-Z]*) new_prose=$new ;;
    *) new_prose=$(upper "$(printf '%s' "$new" | cut -c1)")$(printf '%s' "$new" | cut -c2-) ;;
esac
old_caps=$(upper "$old_id")
new_caps=$(upper "$new_id")
[ "$new_prose" != "$new_caps" ] && [ "$new_prose" != "$new_id" ] || die "'$new' would be written one way as an identifier, in prose and in capitals; it needs both a capital and a small letter"
for taken in rx route flow edit prim probe snap kit all ui std app demo myapp html motion verify examples fonts; do
    [ "$new_id" != "$taken" ] || die "'$new_id' is the name of a package or a folder here"
done
new_owner=${2:-$old_owner}
case $new_owner in ''|*[!A-Za-z0-9-]*) die "a GitHub owner is letters, digits and hyphens: '$new_owner'" ;; esac

# The files: every text file here that holds a form of the old name or an address with the old
# owner, and the two documents of a larger repository that name the toolkit.
list=$(mktemp)
trap 'rm -f "$list" "$list.out"' EXIT
grep -rIlE --exclude=rename.sh --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$old_id|$old_prose|$old_caps|github(\.com/|:)$old_owner/" "$here" > "$list" || true
if [ ! -f "$here/workspace.blood" ]; then
    for f in "$here/../kit/README.md" "$here/../AGENTS.md"; do
        if [ -f "$f" ] && grep -qE "$old_id|$old_prose|$old_caps" "$f"; then printf '%s\n' "$f" >> "$list"; fi
    done
fi
# A new name whose forms the files already hold could not be told from them afterwards, so a
# later rename would rewrite words that were never the name.
if [ "$new_id" != "$old_id" ]; then
    taken=$(grep -rIlE --exclude=rename.sh --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$new_id|$new_prose|$new_caps" "$here" | head -3 || true)
    [ -z "$taken" ] || die "'$new_id' is already written in these files, as a word or inside one: $(printf '%s ' $taken)"
fi
# Old forms to marks no text holds, then marks to new forms, so a new name that contains an old
# one is not rewritten twice.
while IFS= read -r f; do
    sed -e "s|github\.com/$old_owner/|github.com/@@OWNER@@/|g" -e "s|github:$old_owner/|github:@@OWNER@@/|g" \
        -e "s/$old_caps/@@CAPS@@/g" -e "s/$old_prose/@@PROSE@@/g" -e "s/$old_id/@@ID@@/g" \
        -e "s/@@OWNER@@/$new_owner/g" -e "s/@@CAPS@@/$new_caps/g" -e "s/@@PROSE@@/$new_prose/g" -e "s/@@ID@@/$new_id/g" "$f" > "$list.out"
    cat "$list.out" > "$f"
done < "$list"
[ "$old_id" = "$new_id" ] || mv "$here/all/$old_id.blood" "$here/all/$new_id.blood"
printf '%s\n' "rename: $old_prose ($old_id) is now $new_prose ($new_id), at github.com/$new_owner/$new_id; $(wc -l < "$list" | tr -d ' ') files rewritten"
