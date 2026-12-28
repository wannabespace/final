#!/bin/sh
# The toolkit's gate. It builds a tree of its own from this folder alone, as a stranger's clone
# would be, and holds it to everything the documents claim:
#
#   1. nothing that ships names the application these packages came from or a person's folder or address, or
#      holds a logo;
#   2. every package has one version, the umbrella's;
#   3. the packages lock, check, test and lint with no finding, standing alone;
#   4. every blood block of every README compiles; one with a main and no window is run;
#   5. the example app checks, its tests pass, and it writes its pages as static HTML;
#   6. an app in another folder, made as the READMEs say (the root's manifest, with the root's
#      example as main.blood; then the kit copied and its program there), fetches the umbrella from a
#      Git repository made of this tree, runs, names every package and builds; and an app started
#      from each example as its README says, without its gallery and pages, checks and tests;
#   7. rename.sh gives a tree that passes this gate, and brings back the same bytes.
#
#   sh check.sh          everything
#   CHECK_INNER=1        set by step 7 for the renamed copy: skips step 7
#
# It runs where it is: as pkg/check.sh inside a larger repository (the kit is then ../kit and the
# compiler's pin ../workspace.blood), or at the root of the repository of its own.
set -eu
LC_ALL=C
export LC_ALL
here=$(cd "$(dirname "$0")" && pwd)
say() { printf '%s\n' "check: $*"; }
die() { printf '%s\n' "check: $*" >&2; exit 1; }

# Where it stands. A workspace.blood beside this script means the repository of its own.
if [ -f "$here/workspace.blood" ]; then
    alone=1; kit=$here/kit; pin=$here/workspace.blood
else
    alone=0; kit=$here/../kit; pin=$here/../workspace.blood
fi
toolchain=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' "$pin")
id=$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$here/all/package.blood" | head -1)
version=$(sed -n 's/^pub const VERSION: str = "\([^"]*\)".*/\1/p' "$here/all/$id.blood")
[ -n "$toolchain" ] && [ -n "$id" ] && [ -n "$version" ] || die "no toolchain pin, umbrella name or VERSION found"

# 1. Nothing private ships: names written with a capital, and makers' names in any case.
say "1 nothing private"
private='(^|[^A-Za-z])Final([^A-Za-z]|$)|final-ui|FinalMarks|~/\.final'
makers='claude|codex|openai|antigravity|grok|anthropic|posthog'
# A person's own folder or e-mail address. The fonts' licence and Blood's installer are others' texts.
person='/Users/[A-Za-z]|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z][A-Za-z]+'
scan() {
    if grep -rnIE --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$private" "$@"; then die "a private name ships (above)"; fi
    if grep -rnIiE --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$makers" "$@"; then die "a maker's name ships (above)"; fi
    if grep -rnIE --exclude=check.sh --exclude=install.sh --exclude=OFL.txt --exclude-dir=.git --exclude-dir=.blood "$person" "$@"; then die "a person's folder or address ships (above)"; fi
}
scan "$here"
scan "$kit"
if [ "$alone" = 1 ] && grep -rn --include='*.blood' '^namespace final$' "$here"; then die "a file is still in the application's namespace (above)"; fi
marks=$(find "$here" \( -name '*Marks*' -o -name 'marks.json' -o -name 'marks.py' \) -not -path '*/.git/*' | head -1)
[ -z "$marks" ] || die "a logo file ships: $marks"

# 2. One version.
say "2 one version ($version)"
for m in "$here"/*/package.blood "$here"/examples/*/package.blood; do
    v=$(sed -n 's/^ *version: *"\([^"]*\)".*/\1/p' "$m" | head -1)
    [ "$v" = "$version" ] || die "$m says version \"$v\", the umbrella $version"
done
grep -q "^## $version" "$here/CHANGELOG.md" || die "CHANGELOG.md has no section for $version"

# The tree: every package folder, the example with a copy of the kit in its namespace, and a
# package for each README block.
tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
members=""
for m in "$here"/*/package.blood; do
    p=$(basename "$(dirname "$m")")
    mkdir "$tree/$p"
    cp "$here/$p"/*.blood "$tree/$p/"
    members="$members\"$p\", "
done
cp "$here/blood-lint.json" "$tree/"
kit_into() { # <folder> <namespace>: the kit as an app copies it
    mkdir -p "$1"
    for f in "$kit"/*.blood; do sed "1s/^namespace .*/namespace $2/" "$f" > "$1/$(basename "$f")"; done
}
mkdir -p "$tree/examples"
for e in "$here"/examples/*/; do
    e=$(basename "$e")
    mkdir "$tree/examples/$e"
    cp "$here/examples/$e"/*.blood "$tree/examples/$e/"
    kit_into "$tree/examples/$e/kit" "$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$here/examples/$e/package.blood" | head -1)"
    # An example's own copy of the kit, where the repository holds one, is the kit.
    if [ -d "$here/examples/$e/kit" ]; then
        diff -r "$here/examples/$e/kit" "$tree/examples/$e/kit" >/dev/null || die "examples/$e/kit is not the kit: copy kit/*.blood over it, in the example's namespace"
    fi
    members="$members\"examples/$e\", "
done

# 4 (made here, checked with the rest). A README's blood blocks, by their first line:
#   "namespace x"  a file of an app of its own: package d<n>, with the kit when it is the kit's README;
#   "Package {"    the consumer's manifest of step 6;
#   anything else  a test file of that README's own package, in place of its readme_tests.blood.
deps='Dep { name: "rx" }, Dep { name: "route" }, Dep { name: "flow" }, Dep { name: "edit" }, Dep { name: "prim" }, Dep { name: "probe" }, Dep { name: "snap" }, Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }, Dep { name: "ui.app", source: .Blood, allow_ffi: true }, Dep { name: "motion", source: .Blood }, Dep { name: "html", source: .Blood }'
mkdir "$tree/docs" "$tree/blocks"
n=0
runs=""
read=""
for readme in "$here"/README.md "$here"/*/README.md "$kit"/README.md; do
    [ -f "$readme" ] || continue
    # In a repository of its own the kit's README is among the folders' already.
    case "$read" in *"|$readme|"*) continue ;; esac
    read="$read|$readme|"
    rm -f "$tree"/blocks/*
    awk -v dir="$tree/blocks" '/^```blood$/ { k++; on = 1; next } /^```$/ { on = 0 } on { print > (dir "/" k ".blood") }' "$readme"
    for b in "$tree"/blocks/*.blood; do
        [ -f "$b" ] || continue
        first=$(sed -n 1p "$b")
        case $first in
            "namespace "*)
                n=$((n + 1))
                d=$tree/docs/d$n
                mkdir "$d"
                sed "1s/.*/namespace d$n/" "$b" > "$d/main.blood"
                [ "$readme" != "$kit/README.md" ] || kit_into "$d/kit" "d$n"
                entry=""
                if grep -q '^pub fn main()' "$b"; then
                    entry="    entry: \"d$n.main\"
"
                    grep -q 'ui.WindowHost' "$b" || runs="$runs d$n"
                fi
                printf 'Package {\n    name: "d%s"\n%s    deps: [%s]\n}\n' "$n" "$entry" "$deps" > "$d/package.blood"
                ;;
            "Package {"*) cp "$b" "$tree/consumer.blood" ;;
            *)
                p=$(basename "$(dirname "$readme")")
                [ -f "$tree/$p/package.blood" ] || die "$readme: a blood block that is not a package's test must begin with a namespace line or Package {"
                { printf 'namespace %s\n\n' "$p"; cat "$b"; } > "$tree/$p/readme_tests.blood"
                ;;
        esac
    done
done
[ "$n" -gt 0 ] || die "no README block was found"
[ -f "$tree/consumer.blood" ] || die "README.md has no blood block that is the consumer's manifest"
printf 'Workspace { members: [%s"docs/*"], toolchain: "%s" }\n' "$members" "$toolchain" > "$tree/workspace.blood"

# 3, 4, 5. One lock, one check and one test run over the packages, the README blocks and the example.
cd "$tree"
say "3 4 5 lock, check, test, lint ($n README programs)"
blood pkg lock >/dev/null
blood check
blood test
lint=$(blood lint 2>&1 | grep -E '(advice|warning|error) lint\[' | grep -vE '^(examples|docs)/[^/]*/kit/' || true)
[ -z "$lint" ] || { printf '%s\n' "$lint"; die "lint has findings (above); blood-lint.json holds the answered ones"; }
for d in $runs; do blood run "$d.main" || die "the README program $d did not exit 0"; done
for e in "$tree"/examples/*/; do
    e=$(basename "$e")
    name=$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "examples/$e/package.blood" | head -1)
    blood run "$name.main" -- --site "$tree/site-$e" || die "the example $e did not write its pages"
    [ -s "$tree/site-$e/index.html" ] || die "the example $e wrote no index.html"
    if grep -q '<script' "$tree/site-$e"/index.html; then die "a static page holds a script"; fi
done

# 6. A consumer in a folder of its own, with the README's manifest, fetching the umbrella from a
# Git repository made of this tree.
say "6 a consumer of the umbrella"
mkdir "$tree/repo" "$tree/app"
packages=""
for m in "$here"/*/package.blood; do
    p=$(basename "$(dirname "$m")")
    mkdir "$tree/repo/$p"
    cp "$here/$p"/*.blood "$tree/repo/$p/"
    packages="$packages\"$p\", "
done
printf 'Workspace { members: [%s], toolchain: "%s" }\n' "${packages%, }" "$toolchain" > "$tree/repo/workspace.blood"
(
    cd "$tree/repo"
    git init -q .
    git add -A
    git -c user.name=check -c user.email=check@localhost commit -qm tree
)
rev=$(cd "$tree/repo" && git rev-parse HEAD)
sed "s|source: \.Git { url: \"[^\"]*\", tag: \"[^\"]*\", path: \"all\" }|source: .Git { url: \"file://$tree/repo\", rev: \"$rev\", path: \"all\" }|" "$tree/consumer.blood" > "$tree/app/package.blood"
grep -q "file://$tree/repo" "$tree/app/package.blood" || die "the README's manifest has no .Git source for the umbrella to point at this tree"
grep -q "toolchain: \"$toolchain\"" "$tree/app/package.blood" || die "the README's manifest does not pin Blood $toolchain"
app=$(sed -n 's/^ *name: *"\([^"]*\)".*/\1/p' "$tree/app/package.blood" | head -1)
# The package cache is a copy, so the person's own is not written. What another build is fetching just now stays there.
cache=${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}
[ ! -d "$cache" ] || rsync -a --exclude='*.blood-tmp-*' "$cache/" "$tree/cache/"
export BLOOD_PKG_CACHE="$tree/cache" BLOOD_PKG_ALLOW_LOCAL=1
# The root README's example, run as it says: main.blood beside that manifest.
awk '/^```blood$/ { k++; on = k == 1; next } /^```$/ { on = 0 } on' "$here/README.md" > "$tree/app/main.blood"
(cd "$tree/app" && blood pkg lock >/dev/null && blood run) || die "the README's example does not run as it says"
# The kit README's steps: the kit in the app's namespace, motion after ui.app, its program.
kit_into "$tree/app/kit" "$app"
sed '/name: "ui\.app"/a\
        Dep { name: "motion", source: .Blood }
' "$tree/app/package.blood" > "$tree/app/with" && mv "$tree/app/with" "$tree/app/package.blood"
awk '/^```blood$/ { on = 1; next } /^```$/ { on = 0 } on' "$kit/README.md" > "$tree/app/main.blood"
grep -q "^namespace $app$" "$tree/app/main.blood" || die "the kit README's program is not in the namespace of the README's manifest"
cat > "$tree/app/names_tests.blood" <<EOF
namespace $app

test "one dependency brings every package, by its own name" {
    let r = rx.Reactor.new()
    let n = r.signal(1u64)
    assert n.get(mut r) == 1
    assert route.Pattern.new("/a/:b") is .Some(_)
    assert flow.Resource<u64> {}.due(5, 1, 1)
    assert edit.Editor {}.text == ""
    assert prim.Root {}.caret_on()
    assert probe.contrast(0x000000, 0xffffff) > 20.0
    assert snap.file_of("out", "/docs") == .Some("out/docs/index.html")
    assert $id.VERSION == "$version"
}
EOF
(
    cd "$tree/app"
    blood pkg lock >/dev/null
    blood check
    blood test names_tests.blood
    blood build
)
# "Starting from it" in an example's README: its copy in the app's namespace, that manifest with
# html more, and the commands of that section's last block, which take the gallery and the pages out.
for e in "$here"/examples/*/; do
    to=$tree/start-$(basename "$e")
    mkdir "$to"
    cp "$e"/*.blood "$to/"
    kit_into "$to/kit" "$app"
    for f in "$to"/*.blood; do sed "1s/^namespace .*/namespace $app/" "$f" > "$to/with" && mv "$to/with" "$f"; done
    sed '/name: "motion"/a\
        Dep { name: "html", source: .Blood }
' "$tree/app/package.blood" > "$to/package.blood"
    awk '/^## / { here = $0 == "## Starting from it" } /^```text$/ { if (here) { out = ""; on = 1; next } } /^```$/ { on = 0 } on { out = out $0 "\n" } END { printf "%s", out }' "$e/README.md" > "$tree/leaner"
    grep -q '^rm ' "$tree/leaner" || die "${e}README.md does not say how to leave its gallery and pages out"
    (cd "$to" && sh -e "$tree/leaner" && blood pkg lock >/dev/null && blood check && blood test) || die "an app started from $e as its README says does not check"
done

# 7. The rename: another name gives a tree that passes this gate, no trace of the old name is
# left, and the old name brings back the same bytes.
if [ "${CHECK_INNER:-0}" = 0 ]; then
    say "7 the rename"
    prose=$(sed -n 's/^pub const NAME: str = "\([^"]*\)".*/\1/p' "$here/all/$id.blood")
    copy=$tree/renamed
    mkdir "$copy"
    if [ "$alone" = 1 ]; then
        (cd "$here" && tar cf - --exclude .git --exclude .blood .) | (cd "$copy" && tar xf -)
        root=$copy
    else
        mkdir "$copy/pkg" "$copy/kit"
        (cd "$here" && tar cf - --exclude .blood .) | (cd "$copy/pkg" && tar xf -)
        cp "$kit"/*.blood "$kit"/README.md "$copy/kit/"
        cp "$pin" "$copy/workspace.blood"
        root=$copy/pkg
    fi
    cp -R "$copy" "$tree/before"
    sh "$root/rename.sh" Hemokit9 >/dev/null
    if grep -rIil "$id" "$copy" | grep .; then die "rename.sh left the old name in the files above"; fi
    [ -f "$root/all/hemokit9.blood" ] || die "rename.sh did not move the umbrella's file"
    CHECK_INNER=1 sh "$root/check.sh" > "$tree/inner.log" 2>&1 || { tail -40 "$tree/inner.log"; die "the renamed tree does not pass"; }
    sh "$root/rename.sh" BloomKit >/dev/null
    grep -q 'pub const NAME: str = "BloomKit"' "$root/all/bloomkit.blood" || die "rename.sh did not keep the capitals of a name in prose"
    sh "$root/rename.sh" hemo >/dev/null
    grep -q 'pub const NAME: str = "Hemo"' "$root/all/hemo.blood" || die "rename.sh gave a name typed small no capital in prose"
    grep -q '^namespace hemo$' "$root/all/hemo.blood" || die "rename.sh wrote the prose form into an identifier"
    if sh "$root/rename.sh" Route >/dev/null 2>&1; then die "rename.sh took the name of a package"; fi
    sh "$root/rename.sh" "$prose" >/dev/null
    diff -r "$tree/before" "$copy" >/dev/null || { diff -r "$tree/before" "$copy" | head -20; die "renaming back did not bring the same bytes"; }
fi
say "ok"
