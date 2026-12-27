# E. The open-source project

Direction E of docs/toolkit/PLAN.md: `pkg/` as a project another person can use and trust. This
document is the design, every file in full, the checks with their expected results, the traps,
and the ordered tasks. The implementer copies the files byte for byte from the fenced blocks
(a block's fence is not part of the file; each file ends with one newline).

Everything below was run in a scratch copy of the branch `toolkit` at `bc6668c` (A, B, C and D
merged), with nothing written to the repository. Where a number of tests is given it is that
commit's; a later commit changes the count, not the verdict.

The placeholder name stays: `bloodkit` as an identifier, `Bloodkit` in prose. Neither it nor
BloomKit is treated as chosen (section 6).

## 1. Decisions, and where they differ from PLAN.md

1. **No dotted package names (PLAN 2.9, 3.1, 3.2, 5.E's E0 are dropped).** Blood refuses a
   fetched package whose namespace is not its name: "external package 'bloodkit.snap' cannot
   declare anything in namespace 'snap' (must be 'bloodkit.snap' or 'bloodkit.snap.*')". Inside
   one workspace the mismatch is allowed, which is why PLAN's appendix D saw it pass; through a
   Git fetch it is not. Blood has no import or alias, so dotted names would make every use
   `bloodkit.rx.Signal` and rewrite every source file of the app. The packages keep the names
   `rx`, `route`, `flow`, `edit`, `prim`, `probe`, `snap`. **Only the umbrella carries the
   toolkit's name.** E0 shrinks to three manifests, and no manifest or source of the app changes.
   The cost is stated in the README's limits: the names are short and shared.
2. **The umbrella works for all seven packages, at a price the consumer writes** (section 4): a
   direct `ui` dependency and two grants. PLAN's fallback (an umbrella of four) is not needed.
3. **`kit/` does not move to `pkg/kit/`** (PLAN 3.2, E4). Section 9.
4. **Two file names differ from PLAN**: the CI file is `pkg/gate.yml` (not `pkg/ci/gate.yml`) and
   the licence is `pkg/LICENSE.md` (not `pkg/LICENSE`). `layers_tests.blood` requires a row for
   every entry of `pkg/` whose name has no dot, and a row must be a folder; a dotted name needs
   none. GitHub recognises `LICENSE.md`.
5. **The example is `pkg/examples/tasks`, and is no member of the app's workspace** (PLAN 3.3
   says a member). The root workspace's `pkg/*` takes only folders that hold a `package.blood`
   themselves, so `pkg/examples` is skipped; the example is compiled only in `check.sh`'s tree,
   with a copy of the kit in its namespace. So it cannot break the app's gate, and the app's
   lock does not change. In the repository of its own it is a member and owns a committed copy
   of the kit (section 8).
6. **The logos leave the kit by a generic slot, not by deletion** (section 7): the kit keeps a
   face number `OWN` for an app's own marks and ships no font for it; the app registers its
   logo font there. Five files of the app change by one word each, so this waits for F.
7. **A README's `blood` block is read by its first line** (section 5), because A's, B's and D's
   READMEs carry three different kinds of block.
8. **`blood-lint.json` lists `prim.Layer` beside `rx.Signal`.** A asked for `rx.Signal`; C's
   `prim.Layer` draws the same advice. The file goes in `pkg/` (copied into `check.sh`'s tree)
   and at the repository's root.
9. **The gate holds lint to silence**, not only to exit 0: `blood lint` exits 0 with advice.
10. **`rename.sh` takes the name as prose writes it** and derives the identifier, so one word
    is enough for names of any length and capitalisation (section 6).

## 2. What was proved

| # | Claim | How | Result |
|---|---|---|---|
| P1 | Name-only sibling deps keep the app's gate green | root `blood check`, `blood pkg lock` | ok; `package.lock` byte-identical |
| P2 | New folders need rows in `layers_tests.blood` | test run without, then with | 3 of 4, then 4 of 4 |
| P3 | `sh pkg/check.sh` inside the app's repository, all seven steps | run on `bc6668c` plus this document's files | exit 0; 435 tests; consumer 1 test; rename both ways |
| P4 | The app's whole gate after every edit of this document (parts 1 and 2) | root `blood test`, `blood lint`, `blood build` | 1281 passed, 0 failed; lint exit 0, no line for `pkg/`; built |
| P5 | The split makes a tree that passes the gate standing alone | `sh pkg/split.sh <dir> --confirmed` | exit 0; 435 tests; `package.lock` written |
| P6 | A clone of that tree works with plain commands | `blood check`, `blood test`, `blood run app.main -- --site d` in it | ok; 362 passed; 3 pages |
| P7 | One dependency brings all seven packages | step 6 of `check.sh`: the README's own manifest against a Git repository of the tree | check ok, 1 test passed |
| P8 | The README's example is true | compiled and run by step 4 | exit 0 |
| P9 | The example compiles against the merged packages and its tests pass | steps 3 to 5 | 10 tests of its own, the kit's with them; pages written; `snap.audit` empty for each |
| P10 | The rename gives a passing tree and comes back to the same bytes | step 7 (Hemokit9, BloomKit, hemo, back) | inner gate passes; `diff -r` empty |
| P11 | The scan finds what it should | first runs | it stopped on pkg/route/history_tests.blood:184, and on more than twenty lines of `kit/` before part 2 |
| P12 | The kit works with the logo font gone | part 2's edits, then P4 and P5 | as above; the split copies no marks font and `check.sh` fails if one is found |
| P13 | `blood-lint.json` silences exactly the two answered advices | lint with no file, with `rx.Signal` only, with both | 2 lines, 1 line, none |
| P14 | A drifted copy of the kit in the example is caught | one line added to the copy | "examples/tasks/kit is not the kit" |

Not proved: section 18.

## 3. The layout

Inside this repository (until the split):

```text
pkg/
  README.md  LICENSE.md  CHANGELOG.md  CONTRIBUTING.md  THIRD_PARTY_NOTICES.md
  check.sh   rename.sh   split.sh      gate.yml         blood-lint.json  .gitignore
  all/            package.blood  bloodkit.blood  all_tests.blood      the umbrella
  rx/ route/ flow/ edit/ prim/ probe/ snap/                           the packages, each with README.md
  examples/tasks/ package.blood app.blood view.blood main.blood site.blood app_tests.blood README.md
kit/              the kit, namespace final, with its README.md
blood-lint.json   the same two names, for the app's own lint
```

The repository of its own, as `split.sh` writes it:

```text
README.md LICENSE.md CHANGELOG.md CONTRIBUTING.md THIRD_PARTY_NOTICES.md
check.sh rename.sh blood-lint.json .gitignore install.sh workspace.blood package.lock
.github/workflows/gate.yml
all/ rx/ route/ flow/ edit/ prim/ probe/ snap/
kit/                  namespace app
examples/tasks/       with kit/, its own copy
fonts/                Geist files and OFL.txt; no marks font
```

`check.sh` tells the two apart by a `workspace.blood` beside it. `split.sh` does not go along.

## 4. The umbrella, and what a consumer writes

`pkg/all` is package `bloodkit`: its manifest lists the seven packages by name and `ui`, and one
source file holds `NAME`, `VERSION` and `REPOSITORY`. Four rules of Blood 0.0.24 shape it, each
met as an error first:

- A package that reaches `ui` only through another gets no native-code right: "needs
  ui.WindowHost (.Ffi), which its external package was not granted". The umbrella therefore
  lists `ui` itself with `allow_ffi` and the callback.
- A grant cannot stand in for a direct dependency: "a direct dependency's authority stays on its
  Dep edge, not a grant". So a consumer that names `ui` (any app with a window) writes the `ui`
  line itself; one that does not writes `Grant { via: ["bloodkit", "ui"], ... }`.
- Host capabilities do not pass through an umbrella silently: `flow` (`.Fs`, `.Process`) and
  `snap` (`.Fs`) are refused in nine definitions unless the umbrella's own `Dep` lines carry
  `caps` **and** the consumer grants them. With the umbrella's `caps` in place, `blood pkg lock`
  prints the exact `Grant` lines a consumer is missing.
- A fetched package's sibling must be named, not pathed ("external package dependencies must
  use locked names, not paths"), and the fetched repository needs a `workspace.blood` at its
  root listing the packages ("workspace dependency 'rx' requires workspace.blood at the fetched
  repository root"). The consumer's manifest must pin `toolchain`, or Blood's own packages are
  not found ("official package 'html' not found in workspace.blood of fetched repository").

What a consumer writes is the README's Install block, and nothing else: `check.sh` step 6
takes that block, points its `.Git` source at a repository made of the tree, and locks, checks
and tests a package in another folder that names all seven packages and the umbrella's
`VERSION`. So the README cannot drift from what works.

## 5. The gate

`pkg/check.sh`, seven steps (its header says them). The rules an author must know:

- **Step 1, the scan.** Two lists. With capitals: the app's name as a word, `final-ui`,
  `FinalMarks`, `~/.final`. In any case: the four makers' names and their two companies', and
  the analytics provider's. It covers `pkg/` always and `kit/` once `kit_clean=1` (part 2 sets
  it; in the repository of its own it is always on). It also fails on any file named
  `*Marks*`, `marks.json` or `marks.py`. `check.sh` excludes itself, since it holds the lists.
- **Step 2.** Every `package.blood` says the umbrella's `VERSION`, and `CHANGELOG.md` has its
  section.
- **Steps 3 to 5 share one tree**: every package folder, `blood-lint.json`, each example with
  the kit copied into its namespace, and a package `d<n>` for each README program. One lock,
  one `blood check`, one `blood test`; then `blood lint`, where any `advice`, `warning` or
  `error` line fails the gate unless it is in a copied kit (the kit's 62 advices about its own
  signatures are the kit's to answer, and are not the packages').
- **Step 4, README blocks**, by the block's first line:
  - `namespace x`: a file of an app of its own. It becomes package `d<n>` with every package as
    a dependency, the namespace line rewritten to `d<n>`; `kit/README.md`'s gets a copy of the
    kit. One with `pub fn main()` and no `ui.WindowHost` is run and must exit 0. (rx, flow,
    probe, the root README, the kit.)
  - `Package {`: the consumer's manifest. Exactly one, in the root README.
  - anything else: a test file of that README's own package, written over its
    `readme_tests.blood` (route, snap: B's mirror file is thereby checked against the README).
  - A fragment that is not one of those is fenced as `text` (prim, edit).
- **Step 5.** Each example is run with `-- --site <dir>`; `index.html` must exist and hold no
  `<script`. The example's own tests assert the rest (section 8).
- **Step 6.** Section 4. The package cache is copied to the temporary tree and used from there
  (`BLOOD_PKG_CACHE`), so the person's cache gets no entry for a throwaway repository.
- **Step 7.** Section 6.

It takes about four minutes warm on this Mac. The app's own gate file
(`.github/workflows/gate.yml`) already runs `sh pkg/check.sh` last and does not change.

## 6. The name, and `rename.sh`

The name is written in exactly two forms: the identifier (`bloodkit`: the umbrella's package
name and namespace, the file `all/bloodkit.blood`, the repository in addresses) and the prose
form (`Bloodkit`). An all-capitals form is handled too, though no file uses one today. The
GitHub owner in addresses is the placeholder `OWNER`.

`sh pkg/rename.sh <Name> [<owner>]` takes the name **as prose writes it**:

- the identifier is its lowercase;
- the prose form is the word as given, or with its first letter raised when it has no capital
  (`hemokit` gives `Hemokit`), so the two forms always differ and every later rename can tell
  them apart;
- it reads the current forms from `all/package.blood` and from `NAME` and `REPOSITORY` in the
  umbrella's file, so it runs again from whatever it gave;
- it refuses a name that is not letters and digits, one equal to a package or folder name, one
  with no small letter, and one whose forms already occur in the files (a later rename could not
  tell them from text);
- it rewrites every text file under `pkg/` except itself and `check.sh` (which hold no form of
  the name), plus `kit/README.md` and `AGENTS.md` if they hold one, and moves the umbrella's
  file. It replaces through marks, so a new name that contains the old one is safe.

Step 7 of the gate renames a copy to `Hemokit9` (another length, a digit), requires that no
file holds the old name in any case, runs the whole gate on the renamed copy, renames to
`BloomKit` (capitals kept in prose, `bloomkit` as identifier), to `hemo` (prose `Hemo`),
refuses `Route`, renames back and requires `diff -r` to be empty.

For that to stay true: **write the name nowhere else.** Not in `AGENTS.md` (it says "the
toolkit"), not in the kit's sources, not in `check.sh` or `rename.sh`. No logo is designed and
nothing is registered.

## 7. The logos and the fonts

Today `kit/pixel.blood` maps `logo.claude`, `logo.openai`, `logo.antigravity`, `logo.grok` to
letters of `FinalMarks.ttf`, which `kit/theme.blood`'s `FACES` registers. An open kit must hold
neither the names nor the font.

Part 2 replaces that with one generic rule, proved by P4 and P12:

- `pub const OWN: u8 = 22`: a face left for an app's own marks. `FACES` has six entries and no
  marks font.
- A symbol named `own.<letters>` is drawn as those letters in `OWN` (`own_letters`).
- The app says `own.A` to `own.D` where it said `logo.*` (`models.blood`, `settings.blood`,
  `app_tests.blood`, `view/gallery.blood`) and registers its font once in `main.blood`:
  `r.font(OWN, "$fonts/FinalMarks.ttf")`. The window looks the same.
- `assets/fonts/FinalMarks.ttf`, `marks.json` and `marks.py` stay the app's. `split.sh` copies
  only `Geist*.ttf` and `OFL.txt`, and `check.sh` fails on a marks file by name.

The phones draw their logos from their own bundles (`ios/App/Pixel.swift`, Android's
`Marks.kt`) and read nothing of this; `ios/gen.swift` reads neither `FACES` nor `LOGOS`.

The same part takes the app's name out of the kit's comments and the makers' names out of its
tests' sample strings (26 replacements, section 12), and one account name out of a sample path.
`split.sh` also refuses to finish if the name of the account running it is in any file.

Geist ships under the OFL with `OFL.txt`; `THIRD_PARTY_NOTICES.md` says so.

## 8. The example

`pkg/examples/tasks`: a task list, about 440 lines in four source files, and 10 tests.

- `route`: `Screen` is an enum with `Tasks { show }`, `One { id }`, `Gallery`; the filter lives
  in the address (`/?show=open`); a missing task redirects through a guard.
- `rx`: tasks, filter and draft are signals; two memos (the shown list, the count left); an
  effect says when the tasks must be written; the rows are memoised by an `rx.Stamp`.
- `flow`: the list is a `Resource` asked for when `due`; `Kept` writes it; the kit's suspense
  boundary shows waiting and failure.
- `prim`: one `prim.Root` in the state, `prim.root` in `draw`, `Root.frame` in the loop.
- the kit: buttons, a labelled field, checkboxes, a switch, badges, the empty state, toasts;
  and a gallery screen with a row for each family.
- `snap`: `blood run app.main -- --site <dir>` writes `/`, `/tasks/2` and `/gallery` as static
  pages in both themes (`page_pair`), a file a route.
- `probe`: the tests type and press as a person does, read the address, hold the memos fresh
  after every message, check the tasks are written once a change, write the site into a
  `MemFs` and assert the file names, no `<script`, and an empty `snap.audit` for every page;
  and hold the gallery to the interaction model (`assert_model`).

Why a stranger would want the layers after reading it: the filter in the address, the tests
that read like a person's steps, and the same `draw` giving a window and a static site.

Its window was not opened in this work: the sandbox has no screen to look at. Everything the
tests and the site can show was shown. Opening it is task K3.

In the repository of its own the example owns a **committed copy** of the kit
(`examples/tasks/kit`), because Blood reads no symbolic link ("is a symbolic link, and a load
reads only a package's own regular files") and because the kit's tests run only inside a
package: with the example a workspace member, `blood test` at the root runs them. `check.sh`
fails when the copy differs from `kit/`.

## 9. The kit's move to `pkg/kit/`: not tonight, and not needed

Leave `kit/` where it is. `split.sh` places it at the new root by copying, so the move buys
nothing for the open-source project. It would cost path changes in `layers_tests.blood`,
`design_tests.blood`, both phone generators, `AGENTS.md`, the final-ui skill and `check.sh`,
in the same night F rewrites the app's files, for a folder that would still be compiled as
`namespace final`. PLAN's own risk list says to cut it first. After the split the app's `kit/`
is simply the app's copy, which is what copy-in means; whether the app later tracks the open
kit is a separate decision.

## 10. New files, in full (part 1)

Twenty-two files under `pkg/`, and one at the repository's root. `pkg/check.sh` replaces the
file that is there; the rest are new. None is executable by mode: each script is run with `sh`.

Notes before copying:

- `README.md`'s first `blood` block is the example of section 2's P8; its second is the
  consumer's manifest of P7. Change either only with the gate.
- `LICENSE.md` is MIT with the Git author's name as holder. **It is prepared, not chosen**: the
  licence and the holder's line are the owner's (section 17).
- `check.sh` is given with `kit_clean=0`. Part 2 changes that one line.
- `gate.yml` is the CI workflow of the repository of its own; here it is only a file that
  `split.sh` moves to `.github/workflows/`. It reads the compiler's pin from `workspace.blood`.
- In `all/bloodkit.blood`, `OWNER` is the placeholder for the GitHub account.

#### `pkg/all/package.blood`

```blood
Package {
    name: "bloodkit"
    version: "0.1.0"
    deps: [
        Dep { name: "rx" }
        Dep { name: "route" }
        Dep { name: "flow", caps: [.Fs, .Process] }
        Dep { name: "edit" }
        Dep { name: "prim" }
        Dep { name: "probe" }
        Dep { name: "snap", caps: [.Fs] }
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
    ]
}
```

#### `pkg/all/bloodkit.blood`

```blood
namespace bloodkit

// The umbrella: one dependency that brings rx, route, flow, edit, prim, probe and snap, each
// under its own name. It holds nothing else but what the toolkit is called and which release
// this is, which rename.sh and check.sh read.

/// The toolkit's name as prose writes it.
pub const NAME: str = "Bloodkit"

/// The release every package of the repository carries.
pub const VERSION: str = "0.1.0"

/// Where the repository lives.
pub const REPOSITORY: str = "https://github.com/OWNER/bloodkit"
```

#### `pkg/all/all_tests.blood`

```blood
namespace bloodkit

test "the umbrella brings every package under its own name" {
    let r = rx.Reactor.new()
    let n = r.signal(1u64)
    assert n.get(mut r) == 1
    assert route.Pattern.new("/a/:b") is .Some(_)
    assert flow.Resource<u64> {}.due(5, 1, 1)
    assert edit.Editor {}.text == ""
    assert prim.Root {}.caret_on()
    assert probe.contrast(0x000000, 0xffffff) > 20.0
    assert snap.file_of("out", "/docs") == .Some("out/docs/index.html")
    assert REPOSITORY.ends_with("/bloodkit") && NAME.lower() == "bloodkit" && !VERSION.is_empty()
}
```

#### `pkg/blood-lint.json`

```json
{ "affine": ["rx.Signal", "prim.Layer"] }
```

#### `pkg/.gitignore`

```text
.blood/
.tasks/
dist/
```

#### `pkg/check.sh`

````sh
#!/bin/sh
# The toolkit's gate. It builds a tree of its own from this folder alone, as a stranger's clone
# would be, and holds it to everything the documents claim:
#
#   1. nothing that ships names the application these packages came from, or holds a logo;
#   2. every package has one version, the umbrella's;
#   3. the packages lock, check, test and lint with no finding, standing alone;
#   4. every blood block of every README compiles; one with a main and no window is run;
#   5. the example app checks, its tests pass, and it writes its pages as static HTML;
#   6. a consumer in another folder, whose manifest is the README's own, fetches the umbrella
#      from a Git repository made of this tree and names every package;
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
# Whether the kit is held to step 1 while it lives in the larger repository: set to 1 by the
# change that takes the last private name out of kit/. In a repository of its own it always is.
kit_clean=0
[ "$alone" = 0 ] || kit_clean=1

# 1. Nothing private ships: names written with a capital, and makers' names in any case.
say "1 nothing private"
private='(^|[^A-Za-z])Final([^A-Za-z]|$)|final-ui|FinalMarks|~/\.final'
makers='claude|codex|openai|antigravity|grok|anthropic|posthog'
scan() {
    if grep -rnIE --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$private" "$@"; then die "a private name ships (above)"; fi
    if grep -rnIiE --exclude=check.sh --exclude-dir=.git --exclude-dir=.blood "$makers" "$@"; then die "a maker's name ships (above)"; fi
}
scan "$here"
[ "$kit_clean" = 0 ] || scan "$kit"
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
# Git repository made of this tree. The package cache is a copy, so the person's own is not written.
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
    cache=${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}
    [ ! -d "$cache" ] || cp -R "$cache" "$tree/cache"
    export BLOOD_PKG_CACHE=$tree/cache BLOOD_PKG_ALLOW_LOCAL=1
    cd "$tree/app"
    blood pkg lock >/dev/null
    blood check
    blood test
)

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
````

#### `pkg/rename.sh`

```sh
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
```

#### `pkg/split.sh`

```sh
#!/bin/sh
# Makes the repository of its own from this folder, in a new folder:
#
#   sh pkg/split.sh <new folder> --confirmed
#
# --confirmed says the owner has settled the two things only the owner can: the name
# (run rename.sh first) and the licence (LICENSE.md here is MIT, prepared and not yet chosen).
# It writes: this folder's content at the new root; workspace.blood with the compiler's pin;
# the CI workflow in its place; the kit in namespace "app" and a copy of it in each example; the
# kit's fonts with their licence
# and without the makers' logo font; Blood's installer for CI. Then it runs the gate there.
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
printf '%s\n' "split: $to is ready. Look at it, then: cd $to && git init && git add -A && git commit"
```

#### `pkg/gate.yml`

```yaml
# The gate on every push and pull request: Blood's own installer (public releases, no secrets),
# then check.sh, which locks, checks, tests and lints the packages, compiles every README,
# builds the example and a consumer, and runs the rename both ways. Blood has prebuilt
# toolchains for macOS on Apple silicon; ui's native code needs a desktop to build.
name: gate
on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: gate-${{ github.ref }}
  cancel-in-progress: true
jobs:
  gate:
    runs-on: macos-15
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v4
      - name: Install the pinned Blood
        run: |
          version=$(sed -n 's/.*toolchain: *"\([^"]*\)".*/\1/p' workspace.blood)
          sh install.sh --version "$version"
          echo "$HOME/.blood/bin" >> "$GITHUB_PATH"
      - name: Gate
        run: sh check.sh
```

#### `pkg/README.md`

````markdown
# Bloodkit

Small tested pieces for native apps in [Blood](https://github.com/anomalyco/blood): a reactive
core, a router, async data, behaviour primitives that make a `ui` view act as a web page does, a
test harness, static pages, and a component kit you copy into your app. Each piece stands alone,
has its tests beside it, and names nothing above it.

It is for people who build interfaces on the web with Solid, TanStack Router, a headless
primitives library and shadcn/ui, and want the same division of labour in Blood. It is version
0.1.0: read [Known limits](#known-limits) before you depend on it.

## An example

Three of the packages with no window: screens as typed routes, a title derived from signals,
and data that says when it is due to be fetched again. `check.sh` compiles this block and runs
it; it exits 0 only if every line of its last paragraph holds.

```blood
namespace demo

// A mail client's state with no window: its screens are typed routes, its title is derived from
// signals, and its inbox says when it is due to be fetched again. The same code runs in a test.

@derive(Copy, Eq, Show)
pub enum Screen { Inbox, Thread { id: u64 } }

impl route.Route for Screen {
    fn path(r: Screen) -> str {
        match r {
            .Inbox => "/",
            .Thread { id } => "/threads/$id",
        }
    }

    fn parse(at: route.Location) -> Option<Screen> {
        let thread = route.Pattern.new("/threads/:id")?
        if at.segments().is_empty() { return .Some(.Inbox) }
        .Some(.Thread { id: thread.matches(at.path)?.u64("id")? })
    }
}

// Sources in signals, derived values in memos, the reactor beside them: three places.
pub struct Src { at: rx.Signal<Screen>, unread: rx.Signal<u64> }
pub struct Derived { title: rx.Memo<str> }

pub fn derive(src: Src, mut d: Derived, mut r: rx.Reactor) {
    let _ = d.title.get(mut r) { mut r =>
        match src.at.get(mut r) {
            .Inbox => "Inbox (${src.unread.get(mut r)})",
            .Thread { id } => "Thread $id",
        }
    }
}

pub fn main() -> u8 {
    let r = rx.Reactor.new()
    let src = Src { at: r.signal(Screen.Inbox), unread: r.signal(3) }
    let d = Derived { title: r.memo("") }
    let nav = route.History.new(Screen.Inbox)
    let inbox = flow.Resource<u64> {}
    let titles: Vec<str> = []
    let asked: Vec<i64> = []
    // Each step is one event of an app: a link opened, an answer arriving, Back pressed.
    for now in 1..5i64 {
        if now == 2 { let _ = nav.open("/threads/7") }
        if now == 3 { inbox.got(5, now) }
        if now == 4 { let _ = nav.back() }
        // Ask for the inbox when it was never asked for, or its answer is 2 old.
        if inbox.due(now, 2, 2) {
            inbox.ask(now)
            asked.push(now)
        }
        if inbox.now is .Ready(n) { let _ = src.unread.set(mut r, n) }
        let _ = src.at.set(mut r, nav.now().to_owned())
        derive(src, mut d, mut r)
        titles.push(d.title.peek().to_owned())
    }
    // The title ran three times for four events: step 3 changed nothing the thread's title reads.
    let ok = titles == ["Inbox (3)", "Thread 7", "Thread 7", "Inbox (5)"] && d.title.runs() == 3 && asked == [1]
    if ok && route.round_trips(Screen.Thread { id: 7 }) && !nav.open("/threads/x") { 0 } else { 1 }
}
```

The same pieces with a window, the kit's components and tests are in
[examples/tasks](examples/tasks): a task list in about 440 lines of source and 10 tests.

## Install

There is no registry: a Blood package is fetched from Git. One dependency, the umbrella, brings
all seven packages, each under its own name (`rx.Signal`, `route.History`, ...).

```blood
Package {
    name: "myapp"
    toolchain: "0.0.24"
    deps: [
        Dep { name: "bloodkit", source: .Git { url: "https://github.com/OWNER/bloodkit.git", tag: "v0.1.0", path: "all" } }
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
        Dep { name: "ui.app", source: .Blood, allow_ffi: true }
    ]
    grants: [
        Grant { via: ["bloodkit", "flow"], caps: [.Fs, .Process] }
        Grant { via: ["bloodkit", "snap"], caps: [.Fs] }
    ]
}
```

Then `blood pkg lock`. The two grants are Blood's rule, not a choice of this toolkit: a package
that reaches the file system or starts processes through another package must be approved by
the app that fetches it. `flow` reads and writes small files (`Kept`) and runs child processes
(`Jobs`); `snap` writes pages (`site`). If a grant is missing, `blood pkg lock` prints the
line to add. `ui` is a direct dependency because an app with a window needs it anyway; a
package with no window of its own replaces that line with
`Grant { via: ["bloodkit", "ui"], allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }`.
`check.sh` builds a consumer from exactly this manifest.

One package alone is its folder: `Dep { name: "rx", source: .Git { url: "...", tag: "v0.1.0", path: "rx" } }`.
Add `caps: [.Fs, .Process]` to `flow`'s line and `caps: [.Fs]` to `snap`'s, and keep the `ui`
line for `prim`, `probe` and `snap`.

The kit is not a package. Copy [kit/](kit) into your app, give its files your namespace, and
own them; [kit/README.md](kit/README.md) has the four steps.

## The packages

| Package | What it gives | Its counterpart on the web | Depends on |
| --- | --- | --- | --- |
| [rx](rx) | signals, memos and effects by revision; stamps for memoised views | Solid's reactive core | `std` |
| [route](route) | typed routes, path and search params, guards, history | TanStack Router | `std` |
| [flow](flow) | a value fetched from elsewhere and when to ask again, the phases of a suspense boundary, child processes off the frame loop, small kept files, stepped motion | Solid's resources, TanStack Query's staleness | `std` |
| [edit](edit) | the model of a text editor: text, caret, selection, history | the state behind a `<textarea>` | `ui.doc` |
| [prim](prim) | behaviour with no look: focus and its ring, focus given back, layers that close on Escape and on a press outside, text selection, the caret, the pointer's shape, scrolling, roving arrows, placement | headless primitives, and what a browser does for them | `ui`, `edit` |
| [probe](probe) | tests of a view with no window: find by role and name, click, type, Tab, let time pass; one call that holds a view to the web's interaction model | Testing Library | `ui`, `prim` |
| [snap](snap) | one frame of a view as static HTML, and a site written from routes | static rendering (SSG, SSR without hydration) | `ui`, `html`, `route` |
| [kit](kit), copied | buttons, fields, checkboxes, switches, radio groups, menus, selects, dialogs, tooltips, toasts, rows, tabs, alerts, badges and more, in two themes | shadcn/ui | `ui`, `motion`, `flow`, `prim`, `edit` |

A package names only what its row lists. `rx`, `route` and `flow` need no window and run on a
server or in a terminal program as they are.

Each folder has a README with one program or test that `check.sh` compiles, the rules worth
knowing and what is left out.

## Known limits

- **Blood is young and so is this.** It is pinned to Blood 0.0.24 and tested on macOS on Apple
  silicon only. Any 0.x release of either may break an API. `rx`, `route`, `probe`, `snap` and
  `prim.Root` are new in this release; `flow`, `edit` and the rest of `prim` have run in one
  shipped application before it.
- **Nothing runs on a write.** A stored closure cannot capture in Blood, so `rx` cannot keep
  subscribers. A memo or an effect runs when you call it, if something it read has changed;
  an app calls its derive function once after each update. [rx/README.md](rx/README.md).
- **No hydration.** `snap` writes a frame: positioned boxes and real text, with no events and no
  script. For an interactive app in a browser use Blood's own `ui.web`.
  [snap/README.md](snap/README.md) lists what a page cannot show, each with a test.
- **The app connects `prim` in three places**, because `ui` has no hook after layout: a value in
  its state, one call in `draw`, one call after each frame. An app that cannot tell a press's
  click count loses two behaviours (a press on nothing does not clear a selection; a double
  click in a field does not select a word). [prim/README.md](prim/README.md).
- **`prim` and `snap` read parts of `ui` that it does not promise** (a frame's paint buffers, a
  node's marks). An upgrade of Blood can break them; their tests are where that shows.
- **Package names are short and shared.** Blood requires a fetched package's namespace to be its
  name, so the packages are called `rx`, `route`, `flow`, `edit`, `prim`, `probe` and `snap`,
  not `bloodkit.rx`. An app cannot also depend on another package of one of those names.
- **Installing takes grants written by hand** (above).
- **The kit is one look**: a pixel style in a dark and a light theme, set in Geist. Changing it
  is editing `kit/theme.blood` in your copy. Its components have been seen in one application's
  window; the new ones of this release (checkbox, switch, radio group, menu, select, dialog,
  tooltip, toast, progress, badge) are held by tests only.
- **One version for all.** Every package carries the repository's version and is released with
  its tag.

## Checking it

```text
sh check.sh
```

locks, checks, tests and lints the packages standing alone; compiles every `blood` block of
every README and runs the ones that are programs; checks and tests the example and has it write
its pages; builds a consumer from the manifest above against a Git repository made of this tree;
and renames the toolkit to another name and back. It needs Blood 0.0.24 (`workspace.blood` pins
it), `git` and a POSIX shell. [CONTRIBUTING.md](CONTRIBUTING.md) says how a change is made.

## Licence

MIT: [LICENSE.md](LICENSE.md). What it carries of others is in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
````

#### `pkg/LICENSE.md`

```markdown
MIT License

Copyright (c) 2026 Valerii Strilets

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

#### `pkg/CHANGELOG.md`

```markdown
# Changelog

Every package carries the repository's version. Until 1.0 any release may change an API; what
changed is said here.

## 0.1.0 (unreleased)

The first release.

- `rx`: signals, memos and effects by revision, with `Stamp` for the revision of a memoised view.
- `route`: path patterns, search params, typed routes through the `Route` trait, guards with
  redirects, and a bounded history with `admit`, `hold` and `land` for data that loads.
- `flow`: `Resource` with `due` and the suspense phases, `Jobs`, `Kept`, `Beats`.
- `edit`: the editor's model.
- `prim`: focus, layers, selection, scrolling, field presses, roving, placement and the rest of
  the behaviours, with `Root` as their one owner.
- `probe`: a headless page for any `ui.App`, readers of a frame, and the interaction model as
  one assertion.
- `snap`: `page`, `fragment`, `page_pair`, `site` and `audit`.
- The kit: the components listed in its README, in two themes.
- The umbrella package, the example app, and `check.sh` as the gate.
```

#### `pkg/CONTRIBUTING.md`

````markdown
# Contributing

## The gate

```text
sh check.sh
```

must pass before a change is merged; CI runs the same script. It builds a tree of its own in a
temporary folder, so it never writes here. Its header lists its seven steps. While you work,
`blood test rx` (or any package's folder) is the inner loop.

## How the repository is laid out

- A package is a folder at the root with a `package.blood`: `rx`, `route`, `flow`, `edit`,
  `prim`, `probe`, `snap`, and `all`, the umbrella. Its files are flat in the folder; each
  `x.blood` has its `x_tests.blood` beside it.
- `kit/` is not a package: an app copies it. Its files are in namespace `app` here.
- `examples/tasks` is an app on all of it. It has no copy of the kit in the repository;
  `check.sh` and its own README make one.
- `fonts/` holds the kit's fonts and their licence.

## Rules a change keeps

1. **A package names nothing above it.** The order is `rx`, `route`, `flow` (`std` only), `edit`
   (`ui.doc`), `prim` (`ui`, `edit`), `probe` (`ui`, `prim`), `snap` (`ui`, `html`, `route`), then
   the kit (`ui`, `motion`, `flow`, `prim`, `edit`). `prim` has no ink, font or radius of its
   own: a look is the kit's.
2. **A sibling is named, never pathed.** `Dep { name: "edit" }`, with no `source`: Blood refuses
   a fetched package whose dependency is a path.
3. **A package's namespace is its name.** Blood refuses anything else in a fetched package.
4. **Every claim has a test.** A README says what a test shows, and names its limits. Words
   such as fast, simple or powerful are not claims.
5. **Every `blood` block in a README compiles.** `check.sh` reads a block by its first line:
   `namespace x` makes it a file of an app of its own, depending on every package (a `main`
   that opens no window is run and must exit 0); `Package {` is the consumer's manifest, of
   which the root README has one; anything else is a test file of that README's own package,
   written as it would stand in `readme_tests.blood`. Fence what is only a fragment as `text`.
6. **Lint is silent.** `blood lint` prints nothing for the packages and the example. An advice
   answered on purpose is listed in `blood-lint.json`, with the reason in the type's comment.
7. **One version.** `VERSION` in `all/bloodkit.blood`, `version` in every `package.blood` and
   a section of `CHANGELOG.md` move together.
8. **The name is written two ways only**: `bloodkit` where it is an identifier (the umbrella's
   name, an address, a command) and `Bloodkit` in prose. `rename.sh` rewrites exactly those.
9. **Nothing of an application.** No app's name, paths, messages or types in a package or in
   the kit, and no logo or trademark of anyone in the repository.

## A new package

Make its folder with a `package.blood` (name, the repository's version, its dependencies by
name), its sources and tests, and a README with one block. Add it to `all/package.blood` (with
the `caps` it needs, which a consumer then grants), to the umbrella's test, to the table in
`README.md`, to rule 1 above and to `workspace.blood`.

## A new kit component

A plain function generic over the message type, in the file of its family, taking the theme
last among its values. It writes every state it has (rest, hover, pressed, focused, disabled)
itself: a view that uses it writes no style. One that takes a body is `@inline`. It gets a row
in the example's gallery (`examples/tasks/view.blood`), which puts it under the interaction
model's test and on the static gallery page, and a line in `kit/README.md`.

## Commits and releases

One change a commit, its message a sentence saying what is now true. A release is: the version
moved (rule 7), `sh check.sh` green on `main`, the tag `v<version>` pushed. The README's
install block names that tag.
````

#### `pkg/THIRD_PARTY_NOTICES.md`

```markdown
# Third-party notices

Bloodkit is built on these works of others. It ships no logo or trademark of any other party.

## Blood and its packages

https://github.com/anomalyco/blood, MIT License. The packages here depend on Blood's standard
library and on its packages `ui`, `ui.doc` and `html`; their tests on `verify`; the kit on
`motion`; the example on `ui.app`. They are fetched by Blood's package manager at the compiler's
release tag and are not copied into this repository. The kit's menus, checkboxes, tooltips and
toasts use the state machines of `ui.kit` as they are.

`install.sh`, which the CI workflow runs, is Blood's own installer, copied unchanged.

## Geist, Geist Mono and Geist Pixel

`fonts/`: Copyright (c) 2023 Vercel, in collaboration with basement.studio. Licensed under the
SIL Open Font License, Version 1.1, whose full text is `fonts/OFL.txt`. The fonts stay under
that licence whatever licence the rest has; an app that copies the kit and its fonts copies
`OFL.txt` with them.

## The ideas

The packages are counterparts of web libraries and copy no code of theirs: Solid (`rx`, `flow`),
TanStack Router (`route`), Testing Library (`probe`), shadcn/ui (the kit as a folder you copy).
```

#### `pkg/edit/README.md`

````markdown
# edit

The model of a text editor for Blood: its text, caret and selection, undo history and the edits
a keyboard makes, over `ui.doc` alone. It has no view and no window, so a server can keep a
draft in it and a terminal program can edit with it. `prim` draws it and takes its input
(`prim.draw_editor`); the kit's fields are that with a look.

```text
let e = edit.Editor {}
e.insert("Hello")
e.text == "Hello"
```

What it holds and does is in `editor.blood`, a comment a function; `editor_tests.blood` is the
list of what is promised. Not here: drawing, measuring, the pointer, the clipboard (the app
passes text in), rich text.
````

#### `pkg/examples/tasks/README.md`

````markdown
# Tasks

A task list on every layer at once, small enough to read in one sitting.

| File | What it shows |
| --- | --- |
| `app.blood` | the screens as a typed route enum (`route`), the tasks, the filter and the draft as signals with two memos (`rx`), the list as a resource (`flow`), and `update` |
| `view.blood` | `draw` on the kit's components, the list's rows memoised by an `rx.Stamp`, and the component gallery |
| `main.blood` | the window loop: the resource asked for when it is due, the tasks written when an effect says they changed, `prim.Root` called after each frame |
| `site.blood` | the same `draw` as static pages through `snap`, a file a route |
| `app_tests.blood` | its tests on `probe`: typing and pressing as a person does, the address of each screen, the memos' freshness, the written pages, and the gallery held to the interaction model |
| `kit/` | its own copy of the kit, as any app has; `check.sh` fails when it differs from the repository's |

From the repository's root:

```text
blood pkg lock
blood test examples/tasks             # its tests, and the kit's
blood run app.main                    # the window
blood run app.main -- --site dist     # its pages as static HTML, in dist/
```

The tasks are kept in `.tasks/tasks` in the folder it runs in.

The pages are frames, not an app: nothing on them presses. They are set in a fixed-width font,
which the frames were measured for, so the words fit their boxes; in the window the kit's own
font is used.
````

#### `pkg/examples/tasks/package.blood`

```blood
Package {
    name: "app"
    version: "0.1.0"
    entry: "app.main"
    deps: [
        Dep { name: "rx" }
        Dep { name: "route" }
        Dep { name: "flow" }
        Dep { name: "edit" }
        Dep { name: "prim" }
        Dep { name: "snap" }
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
        Dep { name: "ui.app", source: .Blood, allow_ffi: true }
        Dep { name: "motion", source: .Blood }
        Dep { name: "html", source: .Blood }
    ]
    test_deps: [Dep { name: "probe" }]
}
```

#### `pkg/examples/tasks/app.blood`

```blood
namespace app

// A task list on the toolkit. Its screens are typed routes (route), what it shows is derived
// from signals (rx), its list is loaded and kept as a resource (flow), and its controls behave
// as a web page's through one prim.Root. The look is the kit's, copied into kit/ beside this.

@derive(Eq, Show)
pub struct Task { id: u64, title: str, done: bool = false }

/// Which tasks the list shows: a search param of the list's address.
@derive(Copy, Eq, Show)
pub enum Filter { All, Open, Done }

pub fn Filter.word(f: Filter) -> str {
    match f {
        .All => "all",
        .Open => "open",
        .Done => "done",
    }
}

pub fn Filter.named(word: str) -> Option<Filter> {
    match word {
        "all" => .Some(.All),
        "open" => .Some(.Open),
        "done" => .Some(.Done),
        _ => .None,
    }
}

/// Where the app is. A variant is a route; its fields are the address's typed parts.
@derive(Copy, Eq, Show)
pub enum Screen {
    Tasks { show: Filter }
    One { id: u64 }
    Gallery
}

priv fn patterns() -> Vec<route.Pattern> {
    let out: Vec<route.Pattern> = []
    for text in ["/", "/tasks/:id", "/gallery"] {
        if route.Pattern.new(text) is .Some(p) { out.push(p) }
    }
    out
}

impl route.Route for Screen {
    fn path(r: Screen) -> str {
        match r {
            Screen.Tasks { show } => if show == Filter.All { "/" } else { route.href("/", route.Search.new().with("show", show.word())) },
            Screen.One { id } => "/tasks/$id",
            Screen.Gallery => "/gallery",
        }
    }

    fn parse(at: route.Location) -> Option<Screen> {
        let m = route.pick(patterns(), at.path)?
        match m.index {
            0 => .Some(Screen.Tasks { show: Filter.named(at.search.get("show") ?? "all")? }),
            1 => .Some(Screen.One { id: m.params.u64("id")? }),
            2 => .Some(Screen.Gallery),
            _ => .None,
        }
    }
}

/// The sources: plain values in signals.
pub struct Src { tasks: rx.Signal<Vec<Task>>, show: rx.Signal<Filter>, draft: rx.Signal<str> }

/// What is derived from them: the ids the list shows, and how many tasks are left to do.
pub struct Derived { shown: rx.Memo<Vec<u64>>, left: rx.Memo<u64> }

pub struct App {
    r: rx.Reactor,
    src: Src,
    d: Derived,
    /// Runs when the tasks changed since they were last written (the window loop writes them).
    saving: rx.Effect,
    nav: route.History<Screen>,
    /// The list as loaded from its file: how many tasks came, and when.
    loaded: flow.Resource<u64>,
    root: prim.Root,
    now: i64,
    dark: bool,
    next: u64,
}

pub fn App.new() -> App {
    let r = rx.Reactor.new()
    let src = Src { tasks: r.signal([]), show: r.signal(Filter.All), draft: r.signal("") }
    let d = Derived { shown: r.memo([]), left: r.memo(0) }
    let a = App { r, src, d, saving: rx.Effect.new(), nav: route.History.new(Screen.Tasks { show: Filter.All }), loaded: flow.Resource<u64> {}, root: prim.Root {}, now: 1, dark: true, next: 1 }
    derive(a.src, mut a.d, mut a.r)
    a
}

/// Every derived value, in order. Sources, derived values and the reactor are three places,
/// since a memo is written while its function reads the sources.
pub fn derive(src: Src, mut d: Derived, mut r: rx.Reactor) {
    let _ = d.shown.get(mut r) { mut r =>
        let show = src.show.get(mut r)
        let out: Vec<u64> = []
        for t in src.tasks.get_view(mut r) {
            if show == Filter.All || (show == Filter.Done) == t.done { out.push(t.id) }
        }
        out
    }
    let _ = d.left.get(mut r) { mut r =>
        let n: u64 = 0
        for t in src.tasks.get_view(mut r) { if !t.done { n += 1 } }
        n
    }
}

pub fn App.task(a: App, id: u64) -> Option<Task> {
    for t in a.src.tasks.peek() { if t.id == id { return .Some(t.clone()) } }
    .None
}

@derive(Eq)
pub enum Msg {
    Go { to: Screen }
    Back
    Draft { text: str }
    Add
    Toggle { id: u64 }
    Loaded { tasks: Vec<Task> }
    Failed { why: str }
    Flip
    Tap
    Drop { id: u64 }
    Focused { turn: prim.Turn }
}

/// The app's rule for who may go where: a task that is not there goes to the list.
priv fn admit(ids: Vec<u64>, to: Screen) -> route.Guard<Screen> {
    if to is Screen.One { id } && !ids.contains(id) { route.Guard.Redirect { to: Screen.Tasks { show: Filter.All } } } else { route.Guard.Pass }
}

pub fn update(mut a: App, move m: Msg, mut c: ui.Cmds<Msg>) {
    match m {
        Msg.Go { to } => {
            let ids: Vec<u64> = []
            for t in a.src.tasks.peek() { ids.push(t.id) }
            let _ = a.nav.go(to) { (_from: Screen, to: Screen) -> route.Guard<Screen> => admit(ids, to) }
        }
        Msg.Back => {
            let _ = a.nav.back()
        }
        Msg.Draft { text } => {
            let _ = a.src.draft.set(mut a.r, text)
        }
        Msg.Add => {
            let title = a.src.draft.peek().trim()
            if !title.is_empty() {
                let id = a.next
                a.next += 1
                a.src.tasks.update(mut a.r) { mut l => l.push(Task { id, title: title.clone() }) }
                let _ = a.src.draft.set(mut a.r, "")
                let _ = a.root.toast(.Success, "Added", "")
            }
        }
        Msg.Toggle { id } => a.src.tasks.update(mut a.r) { mut l =>
            for i in 0..l.len() { if l[i].id == id { l[i].done = !l[i].done } }
        },
        Msg.Loaded { tasks } => a.load(tasks),
        Msg.Failed { why } => a.loaded.fail(why, a.now),
        Msg.Flip => a.dark = !a.dark,
        Msg.Tap => {}
        Msg.Drop { id } => a.root.untoast(id),
        // The one message for focus: ui is asked for the focus the root wants.
        Msg.Focused { turn } => {
            let _ = a.root.took(turn, mut c)
        }
    }
    a.settle()
}

/// The list as it came from its file.
pub fn App.load(mut a: App, move tasks: Vec<Task>) {
    let n = tasks.len()
    for t in tasks { if t.id >= a.next { a.next = t.id + 1 } }
    let _ = a.src.tasks.set(mut a.r, tasks)
    a.loaded.got(n, a.now)
}

/// After every change: the filter is part of the address and the memos read it as a signal;
/// then every derived value is brought up to date.
pub fn App.settle(mut a: App) {
    if a.nav.now() is Screen.Tasks { show } { let _ = a.src.show.set(mut a.r, show) }
    derive(a.src, mut a.d, mut a.r)
}

/// The tasks as the text of their file, a task a line: its id, 0 or 1, its title.
pub fn encode(tasks: Vec<Task>) -> str {
    let out = ""
    for t in tasks { out.push("${t.id}\t${if t.done { "1" } else { "0" }}\t${t.title}\n") }
    out
}

pub fn decode(text: str) -> Vec<Task> {
    let out: Vec<Task> = []
    for line in text.split("\n") {
        let f = line.split("\t")
        if f.len() != 3 { continue }
        let id = try { std.num.parse_u64(f[0])? } catch { std.Malformed { .. } => continue, std.Overflow { .. } => continue }
        out.push(Task { id, title: f[2].clone(), done: f[1] == "1" })
    }
    out
}

/// The file's text when the tasks changed since it was last made, none when they did not: an
/// effect runs once, then only after a signal it read has changed.
pub fn unsaved(src: Src, mut saving: rx.Effect, mut r: rx.Reactor) -> Option<str> {
    let text = ""
    let ran = saving.run(mut r) { mut r => text = encode(src.tasks.get_view(mut r)) }
    if ran { .Some(text) } else { .None }
}
```

#### `pkg/examples/tasks/view.blood`

```blood
namespace app

/// What is open over the window, outermost first: nothing here, so the root lays no catcher.
pub fn layers(_a: App) -> Vec<prim.Layer<Msg>> { [] }

pub fn draw(_w: u64, a: App, mut v: ui.View<Msg>) {
    let t = (if a.dark { Theme.dark() } else { Theme.light() }).rooted(a.root)
    let vp = ui.Rect.new(0.0, 0.0, v.width(), v.height())
    v.stack("root", ui.Box { w: .Fill, h: .Fill, style: v.style(ui.Style { bg: .Some(t.body) }) }) { mut v =>
        prim.root(mut v, a.root, layers(a))
        v.col("page", ui.Box { w: .Fill, h: .Fill, gap: SPACE_4, pad: ui.Insets.all(SPACE_8) }) { mut v =>
            v.row("bar", ui.Box { w: .Fill, gap: SPACE_2, align: .Center }) { mut v =>
                button(mut v, "tasks", "", "Tasks", .Ghost, .Sm, .Some(Msg.Go { to: Screen.Tasks { show: Filter.All } }), t)
                button(mut v, "gallery", "", "Components", .Ghost, .Sm, .Some(Msg.Go { to: Screen.Gallery }), t)
                v.spacer("gap", .Fill, .Hug)
                button(mut v, "theme", "", if a.dark { "Light" } else { "Dark" }, .Outline, .Sm, .Some(Msg.Flip), t)
            }
            match a.nav.now() {
                Screen.Tasks { show } => tasks(mut v, a, show, t),
                Screen.One { id } => one(mut v, a, id, t),
                Screen.Gallery => gallery(mut v, t),
            }
        }
        toasts(mut v, "toasts", a.root.toasts, t, { id => Msg.Drop { id } })
        tip_layer(mut v, a.root, vp, t)
        if a.root.ring_at is .Some(at) { focus_ring(mut v, at, t) }
    }
}

priv fn words<M>(mut v: ui.View<M>, key: str, text: str, size: f32, ink: ui.Color) {
    v.text(key, text, v.style(ui.Style { font: ui.Font.sized(size, SANS), color: .Some(ink) }))
}

/// The list: a field to add a task, the filter, and the tasks the filter shows.
priv fn tasks(mut v: ui.View<Msg>, a: App, show: Filter, t: Theme) {
    let w = std.f32.min(v.width() - SPACE_8 * 2.0, 480.0)
    v.row("add", ui.Box { gap: SPACE_2, align: .End }) { mut v =>
        labelled(mut v, "new", "New task", "", "", t) { mut v =>
            v.col("room", ui.Box { w: .Fixed { pt: w - 80.0 } }) { mut v =>
                text_field(mut v, "title", "", "What needs doing?", a.src.draft.peek(), .Outline, false, false, .None, t, { move s => Msg.Draft { text: s } }) { mut v =>
                    v.on_key(ui.KeyIn.Enter, ui.Mods {}, Msg.Add)
                }
            }
        }
        button(mut v, "go", "", "Add", .Primary, .Default, if a.src.draft.peek().trim().is_empty() { .None } else { .Some(Msg.Add) }, t)
    }
    v.row("filter", ui.Box { gap: SPACE_1, align: .Center }) { mut v =>
        for f in [Filter.All, Filter.Open, Filter.Done] {
            let name = match f {
                .All => "All",
                .Open => "Open",
                .Done => "Done",
            }
            button(mut v, f.word(), "", name, if f == show { .Outline } else { .Ghost }, .Sm, .Some(Msg.Go { to: Screen.Tasks { show: f } }), t)
        }
        v.spacer("gap", .Fixed { pt: SPACE_2 }, .Hug)
        badge(mut v, "left", "${a.d.left.peek()} left", .Plain, t)
    }
    // What is loaded is a resource: nothing for a moment, then a skeleton, or the failure.
    let phase = a.loaded.phase(a.now)
    if phase != flow.Phase.Shown {
        suspense(mut v, "wait", phase, w, 96.0, true, t) { mut v => words(mut v, "why", "The tasks could not be read: ${a.loaded.why()}", TEXT_SM, t.muted) }
        return
    }
    if a.d.shown.peek().is_empty() {
        empty_state(mut v, "none", "", "Nothing here", if show == Filter.All { "Add the first task above." } else { "No task matches this filter." }, t) { mut _v => }
        return
    }
    // The rows are built again only when what they show changed: the revision is a stamp of
    // what this subtree reads.
    let rev = rx.Stamp.new().revs(a.r, [a.d.shown.id(), a.src.tasks.id()]).bool(a.dark).f32(w).finish()
    v.col_rev("rows", rev, ui.Box { gap: SPACE_1 }) { mut v =>
        for id in a.d.shown.peek() {
            let .Some(task) = a.task(id) else { continue }
            v.row_at("task", id, ui.Box { w: .Fixed { pt: w }, gap: SPACE_2, align: .Center }) { mut v =>
                checkbox(mut v, "done", task.title, if task.done { ui.kit.CheckState.Checked } else { ui.kit.CheckState.Unchecked }, .Some(Msg.Toggle { id }), t)
                v.spacer("gap", .Fill, .Hug)
                button_named(mut v, "open", "", "Open", "Open ${task.title}", .Ghost, .Sm, .Some(Msg.Go { to: Screen.One { id } }), t)
            }
        }
    }
}

/// One task, at its own address.
priv fn one(mut v: ui.View<Msg>, a: App, id: u64, t: Theme) {
    let .Some(task) = a.task(id) else { return }
    words(mut v, "title", task.title, TEXT_H1, t.fg)
    v.row("state", ui.Box { gap: SPACE_2, align: .Center }) { mut v =>
        badge(mut v, "is", if task.done { "Done" } else { "Open" }, if task.done { .Done } else { .Plain }, t)
        switch(mut v, "flip", "Done", task.done, .Some(Msg.Toggle { id }), t)
    }
    button(mut v, "back", "", "Back", .Outline, .Default, .Some(Msg.Back), t)
}

/// The kit's base set, a row a family: the page snap writes as the component gallery.
pub fn gallery(mut v: ui.View<Msg>, t: Theme) {
    v.col("gallery", ui.Box { gap: SPACE_4 }) { mut v =>
        words(mut v, "h-buttons", "Buttons", TEXT_SM, t.muted)
        v.row("buttons", ui.Box { gap: SPACE_2, align: .Center }) { mut v =>
            button(mut v, "primary", "", "Primary", .Primary, .Default, .Some(Msg.Tap), t)
            button(mut v, "outline", "", "Outline", .Outline, .Default, .Some(Msg.Tap), t)
            button(mut v, "ghost", "", "Ghost", .Ghost, .Default, .Some(Msg.Tap), t)
            button(mut v, "destructive", "", "Destructive", .Destructive, .Default, .Some(Msg.Tap), t)
            button(mut v, "off", "", "Disabled", .Outline, .Default, .None, t)
        }
        words(mut v, "h-checks", "Checkbox, switch and radio group", TEXT_SM, t.muted)
        v.row("checks", ui.Box { gap: SPACE_4, align: .Center }) { mut v =>
            checkbox(mut v, "check", "Checked", ui.kit.CheckState.Checked, .Some(Msg.Tap), t)
            checkbox(mut v, "uncheck", "Unchecked", ui.kit.CheckState.Unchecked, .Some(Msg.Tap), t)
            switch(mut v, "switch", "Switch", true, .Some(Msg.Tap), t)
        }
        radio_group(mut v, "radio", "Size", ["Small", "Medium", "Large"], 1, true, t) { _i => Msg.Tap }
        words(mut v, "h-form", "Field, progress, badges and rule", TEXT_SM, t.muted)
        labelled(mut v, "name", "Name", "As on your card", "A name is needed", t) { mut v =>
            v.col("room", ui.Box { w: .Fixed { pt: 240.0 } }) { mut v =>
                text_field(mut v, "f", "", "Name", "", .Outline, false, true, .None, t, { move _s => Msg.Tap }) { mut _v => }
            }
        }
        progress(mut v, "progress", "Uploading", 0.4, 240.0, t)
        v.row("badges", ui.Box { gap: SPACE_2, align: .Center }) { mut v =>
            badge(mut v, "plain", "Plain", .Plain, t)
            badge(mut v, "done", "Done", .Done, t)
            badge(mut v, "failed", "Failed", .Failed, t)
            badge(mut v, "strong", "Strong", .Strong, t)
        }
        rule(mut v, "rule", 240.0, t)
        empty_state(mut v, "empty", "", "Nothing here", "An empty state says what would be here.", t) { mut _v => }
    }
}
```

#### `pkg/examples/tasks/main.blood`

```blood
namespace app

// The window. `blood run app.main`, from the folder that holds `fonts`, opens it;
// `blood run app.main -- --site <folder>` writes its pages as static HTML instead (site.blood)
// and opens no window.

/// Where the tasks are kept: a file `tasks` in this folder.
priv const STORE: str = ".tasks"

pub fn main() -> u8 {
    provide { std.sys.Host } {
        let args = std.os.args()
        if args.len() >= 2 && args[0] == "--site" {
            return try { let _ = write_site(args[1])?; 0 } catch { std.sys.IoError { .. } => 1, snap.Unplaced { .. } => 1 }
        }
    }
    provide { ui.WindowHost, std.sys.Host } {
        let r = ui.app.Runner.open<u64, Msg>()
        defer r.close()
        for f in FACES { r.font(f.0, "fonts/${f.1}") }
        let a = App.new()
        let kept = flow.Kept { dir: STORE }
        while r.next(mut a, { _a, mut sh => sh.window(0u64, "Tasks", 560.0, 640.0) }, draw, update) {
            a.now = std.perf.now_ns().to_i64() + 1
            // The list is a resource: asked for at the start, and again a minute after it came
            // or ten seconds after it failed.
            if a.loaded.due(a.now, 60000000000, 10000000000) {
                a.loaded.ask(a.now)
                let _ = r.send(mut a, 0u64, Msg.Loaded { tasks: decode(kept.read("tasks")) }, update)
            }
            // The tasks are written when they changed (an effect), and only when the text
            // differs from what the file holds (`Kept`).
            if unsaved(a.src, mut a.saving, mut a.r) is .Some(text) && !a.loaded.pending() { let _ = kept.save("tasks", text) }
            // After each frame the root reads the scene once.
            let .Some(ix) = r.find_slot(0u64) else { continue }
            let out = prim.FrameOut {}
            if move r.take_slot(ix) is .Some(lw) {
                out = a.root.frame(mut lw.session.scene, prim.FrameIn { now: a.now }, layers(a), ui.Id.none())
                if out.cursor is .Some(shape) { let _ = lw.sh.set_cursor(shape) }
                r.restore_slot(ix, move lw)
            }
            if out.told() is .Some(turn) { let _ = r.send(mut a, 0u64, Msg.Focused { turn }, update) }
            if out.again { r.invalidate(0u64) }
        }
        0
    }
}
```

#### `pkg/examples/tasks/site.blood`

```blood
namespace app

// The same draw function as static pages: a file a route, written by snap. No hydration: the
// pages are frames, with real text, and nothing on them presses.

/// What the pages show: a list a reader can picture.
pub fn sample() -> App {
    let a = App.new()
    a.load([Task { id: 1, title: "Read the README", done: true }, Task { id: 2, title: "Copy the kit" }, Task { id: 3, title: "Write a view" }])
    a.now = a.now + flow.SUSPENSE_HOLD
    a.settle()
    a
}

priv fn frame(at: Screen, dark: bool) -> ui.Scene<Msg> {
    let a = sample()
    a.dark = dark
    a.nav.replace(at)
    a.settle()
    snap.still(a, 640.0, 900.0, snap.mono_text(), |s, mut v| draw(0u64, s, mut v))
}

/// One route's page, dark and light in one document, the reader's system picking.
pub fn render(at: Screen) -> html.Html {
    let title = match at {
        Screen.Tasks { .. } => "Tasks",
        Screen.One { .. } => "A task",
        Screen.Gallery => "Components",
    }
    snap.page_pair(frame(at, true), frame(at, false), options(title))
}

/// The page is set in a fixed-width font, which the frames were measured for (`snap.mono_text`),
/// so its words fit the boxes laid out for them; the kit's two faces are given that font list.
pub fn options(title: str) -> snap.Options {
    snap.Options { title: title.clone(), font: snap.MONO, crop: true, faces: [snap.Face { slot: SANS, family: snap.MONO }, snap.Face { slot: SANS_MEDIUM, family: snap.MONO, weight: 500 }] }
}

/// The routes written: the list, its open tasks, one task, and the component gallery.
pub fn pages() -> Vec<Screen> { [Screen.Tasks { show: Filter.All }, Screen.One { id: 2 }, Screen.Gallery] }

pub fn write_site(dir: str) -> Vec<str> needs { std.sys.Fs } fails { std.sys.IoError, snap.Unplaced } {
    snap.site(pages(), dir, render)?
}
```

#### `pkg/examples/tasks/app_tests.blood`

```blood
namespace app

// The app's tests, written on probe: a page with no window, driven as a person drives it.

impl ui.App<Msg> for App {
    fn draw(s: App, mut v: ui.View<Msg>) { draw(0u64, s, mut v) }
    fn on(mut s: App, msg: Msg, mut cmds: ui.Cmds<Msg>) { update(mut s, msg.clone(), mut cmds) }
}

/// A page on the app with three tasks loaded, the first done.
priv fn page() -> probe.Page<App, Msg> {
    let p = probe.open(sample(), 640.0, 900.0)
    p.redraw()
    p
}

test "a task is added by typing its title and pressing Add" {
    let p = page()
    assert probe.shows(p.scene, "2 left") && !probe.shows(p.scene, "Buy milk")
    p.fill("What needs doing?", "Buy milk")
    p.click_on(.Button, "Add")
    assert probe.shows(p.scene, "Buy milk") && probe.shows(p.scene, "3 left")
    assert p.app.state.src.draft.peek() == ""
    // Enter in the field adds too; an empty title adds nothing.
    p.fill("What needs doing?", "Water the plants")
    p.key(.Enter)
    assert probe.shows(p.scene, "Water the plants") && p.app.state.src.tasks.peek().len() == 5
    p.send(Msg.Add)
    assert p.app.state.src.tasks.peek().len() == 5
}

test "the filter is part of the address, and the list follows it" {
    let p = page()
    p.click_on(.Button, "Open")
    assert route.Route.path<Screen>(p.app.state.nav.now()) == "/?show=open"
    assert !probe.shows(p.scene, "Read the README") && probe.shows(p.scene, "Copy the kit")
    p.click_on(.Button, "Done")
    assert probe.shows(p.scene, "Read the README") && !probe.shows(p.scene, "Copy the kit")
    // Back and forward walk the filters that were shown.
    assert p.app.state.nav.back() && p.app.state.nav.now() == Screen.Tasks { show: Filter.Open }
}

test "checking a task counts it done, and its page says so" {
    let p = page()
    p.click_on(.Button, "Copy the kit")
    assert probe.shows(p.scene, "1 left")
    p.click_on(.Button, "Open Copy the kit")
    assert p.app.state.nav.now() == Screen.One { id: 2 } && probe.shows(p.scene, "Done")
    p.click_on(.Button, "Back")
    assert p.app.state.nav.now() == Screen.Tasks { show: Filter.All }
}

test "a task that is not there goes to the list" {
    let p = page()
    p.send(Msg.Go { to: Screen.One { id: 99 } })
    assert p.app.state.nav.now() == Screen.Tasks { show: Filter.All }
    assert route.resolve<Screen>("/tasks/2") == .Some(Screen.One { id: 2 })
    assert route.resolve<Screen>("/tasks/two") is .None && route.resolve<Screen>("/?show=late") is .None
}

test "every route's address names it again" {
    for r in [Screen.Tasks { show: Filter.All }, Screen.Tasks { show: Filter.Done }, Screen.One { id: 7 }, Screen.Gallery] {
        assert route.round_trips(r)
    }
}

test "after every message each memo is up to date" {
    let p = page()
    for m in [Msg.Toggle { id: 1 }, Msg.Go { to: Screen.Tasks { show: Filter.Open } }, Msg.Draft { text: "x" }, Msg.Add, Msg.Back] {
        p.send(m)
        assert p.app.state.d.shown.fresh(p.app.state.r) && p.app.state.d.left.fresh(p.app.state.r)
    }
    // A message that changes no task runs neither memo again.
    let runs = p.app.state.d.left.runs()
    p.send(Msg.Flip)
    assert p.app.state.d.left.runs() == runs
}

test "the tasks are written once for each change, and read back the same" {
    let a = sample()
    assert unsaved(a.src, mut a.saving, mut a.r) == .Some("1\t1\tRead the README\n2\t0\tCopy the kit\n3\t0\tWrite a view\n")
    assert unsaved(a.src, mut a.saving, mut a.r) is .None
    a.src.tasks.update(mut a.r) { mut l => l[1].done = true }
    let text = unsaved(a.src, mut a.saving, mut a.r) ?? ""
    assert decode(text) == a.src.tasks.peek().clone() && decode(text)[1].done
}

test "while the list is not loaded the page waits, and a failure is said" {
    let p = probe.open(App.new(), 640.0, 900.0)
    assert !probe.shows(p.scene, "Nothing here")
    p.send(Msg.Failed { why: "the disk is full" })
    assert probe.shows(p.scene, "The tasks could not be read: the disk is full")
}

test "the pages are written as static HTML, a file a route" {
    provide { std.sys.MemFs } {
        let files = write_site("dist")?
        assert files == ["dist/index.html", "dist/tasks/2/index.html", "dist/gallery/index.html"]
        let list = std.sys.Fs.read_text("dist/index.html")?
        assert list.contains("<title>Tasks</title>") && list.contains("Read the README") && list.contains("2 left")
        let gallery = std.sys.Fs.read_text("dist/gallery/index.html")?
        for name in ["Primary", "Outline", "Ghost", "Destructive", "Checked", "Switch", "Medium", "A name is needed", "Failed", "Strong", "Nothing here"] {
            assert gallery.contains(name)
        }
        assert !gallery.contains("<script")
    }
    // Nothing on these pages differs from the window's frame in a way snap knows of.
    for at in pages() { assert snap.audit(frame(at, true), options("")).is_empty() }
}

/// The gallery alone, as a page of its own: its state is plain, so probe can walk it.
@derive(Copy, Eq)
priv struct Shelf { dark: bool = true }

impl ui.App<Msg> for Shelf {
    fn draw(s: Shelf, mut v: ui.View<Msg>) {
        let t = if s.dark { Theme.dark() } else { Theme.light() }
        v.col("page", ui.Box { w: .Fill, h: .Fill, pad: ui.Insets.all(SPACE_8), style: v.style(ui.Style { bg: .Some(t.body) }) }) { mut v => gallery(mut v, t) }
    }
    fn on(mut _s: Shelf, _msg: Msg, mut _cmds: ui.Cmds<Msg>) {}
}

test "every component of the gallery behaves as a web page's would" {
    let p = probe.open(Shelf {}, 640.0, 900.0)
    p.assert_model(probe.Model {})
}
```

#### `blood-lint.json` (the repository's root)

The same content as `pkg/blood-lint.json`, for the app's own `blood lint`, as A.md section 9
asks. With it the app's lint prints no line for `pkg/` (it printed two).

```json
{ "affine": ["rx.Signal", "prim.Layer"] }
```

## 11. Edits to existing files (part 1)

**11.1 Three manifests: siblings by name.** A fetch refuses a path between siblings. The root
workspace lists `pkg/*`, so a bare name resolves there; `headless/package.blood` names only
`edit`, whose manifest does not change; the root `package.blood` keeps its `.Path` lines, which
are right for a root.

```text
pkg/prim/package.blood
old:     deps: [Dep { name: "edit", source: .Path { path: "../edit" } }, Dep { name: "ui", ...
new:     deps: [Dep { name: "edit" }, Dep { name: "ui", ...

pkg/probe/package.blood
old:     deps: [Dep { name: "prim", source: .Path { path: "../prim" } }, Dep { name: "ui", ...
new:     deps: [Dep { name: "prim" }, Dep { name: "ui", ...
old:     test_deps: [Dep { name: "edit", source: .Path { path: "../edit" } }]
new:     test_deps: [Dep { name: "edit" }]

pkg/snap/package.blood
old:     deps: [Dep { name: "route", source: .Path { path: "../route" } }, Dep { name: "ui", ...
new:     deps: [Dep { name: "route" }, Dep { name: "ui", ...
```

As one command, from the repository's root:

```sh
for p in prim probe snap; do sed -i '' -E 's/, source: \.Path \{ path: "[^"]*" \}//g' pkg/$p/package.blood; done
grep -c Path pkg/*/package.blood     # every count is 0
```

**11.2 `layers_tests.blood`: two rows**, in `layer_rules()`, before the `("kit", ...` row. They
must be in the same commit as `pkg/all` and `pkg/examples`, or that test fails.

```blood
        // The umbrella, and the examples' folder, which holds no package file of its own: nothing of the app.
        ("pkg/all", ["final", "flag"], []),
        ("pkg/examples", ["final", "flag"], []),
```

**11.3 `pkg/route/history_tests.blood`, line 184**: the scan's one finding in `pkg/`.

```text
old: // The app's panels as a history (the shape Final's overlays take): home is "nothing open", a
new: // The app's panels as a history: home is "nothing open", a
```

**11.4 `kit/README.md`**: its program's message type draws a lint advice once the gate holds
README programs to silence. (Part 2 replaces the whole file; this line is all part 1 needs.)

```text
old: @derive(Eq)
     pub enum Msg { Check, Open, Close, ...
new: @derive(Copy, Eq)
     pub enum Msg { Check, Open, Close, ...
```

**11.5 `AGENTS.md`, Layers section**: replace the sentence about `pkg/check.sh`. It does not
say the toolkit's name, on purpose.

```text
old: `pkg/check.sh` copies `pkg/` alone beside a workspace of its own and locks, checks, tests and lints it, as another project would see it, then copies `kit/` into an app of another namespace whose main is `kit/README.md`'s example, on those packages alone, and checks it and runs the kit's tests.

new: `pkg/check.sh` is the gate of what `pkg/` will be as a repository of its own (its header lists its seven steps): it scans what ships for the app's name and for any maker's, copies `pkg/` alone beside a workspace of its own and locks, checks, tests and lints it with no finding, compiles every `blood` block of every README there and of `kit/README.md` (the kit copied into an app of another namespace, with its tests run), builds and tests the example app (`pkg/examples/tasks`, which is no member of this workspace and is built only there) and has it write its pages, fetches the umbrella (`pkg/all`) into a consumer from a Git repository made of that tree, and renames the toolkit and back (`pkg/rename.sh`). `pkg/split.sh` makes that repository in another folder; publishing it is the owner's. A new folder under `pkg/` whose name has no dot needs its row in `layers_tests.blood`.
```

## 12. Edits that touch the app's files (part 2, after F is merged)

All of these were applied together in the scratch copy and the app's whole gate run (P4).

**12.1 The kit: 27 replacements.** Each `old` occurs once in its file.

**kit/theme.blood**

```text
old: /// Final's tokens (see the final-ui skill). Colors come only from here.
new: /// The kit's tokens. Colors come only from here.
```

**kit/theme.blood**

```text
old: /// The agents' own logos, a letter each (`logo_letter`; made by `assets/fonts/marks.py`).
pub const LOGOS: u8 = 22
new: /// A face the app may register for marks of its own: a symbol named `own.<letters>` is drawn as
/// those letters in it (`own_letters`). The kit has no font for it and `FACES` leaves it out.
pub const OWN: u8 = 22
```

**kit/theme.blood**

```text
old: pub const FACES: [(u8, str); 7] =
new: pub const FACES: [(u8, str); 6] =
```

**kit/theme.blood**

```text
old: , (LOGOS, "FinalMarks.ttf")]
new: ]
```

**kit/pixel.blood**

```text
old: // Final's drawing primitives, the pieces of its pixel style:
new: // The kit's drawing primitives, the pieces of its pixel style:
```

**kit/pixel.blood**

```text
old: /// The corner, the one every box has (Corners in the final-ui skill): how many
new: /// The corner, the one every box has: how many
```

**kit/pixel.blood**

```text
old: /// Final's own marks, 1 cell = 1 point.
new: /// The kit's own marks, 1 cell = 1 point.
```

**kit/pixel.blood**

```text
old: /// Final's own bitmap for an SF Symbol it draws itself
new: /// The kit's own bitmap for an SF Symbol it draws itself
```

**kit/pixel.blood**

```text
old: /// The letter of the `LOGOS` face that is the maker's own logo named `symbol`, "" for any other mark.
pub fn logo_letter(symbol: str) -> str {
    match symbol { "logo.claude" => "A", "logo.openai" => "B", "logo.antigravity" => "C", "logo.grok" => "D", _ => "" }
}
new: /// The letters of the `OWN` face that the app's own mark named `symbol` is drawn as: what follows
/// `own.`, "" for any other mark.
pub fn own_letters(symbol: str) -> str {
    if symbol.starts_with("own.") { symbol.replace("own.", "") } else { "" }
}
```

**kit/pixel.blood**

```text
old: in a box `side` points square: Final's bitmap of it where it
new: in a box `side` points square: the kit's bitmap of it where it
```

**kit/pixel.blood**

```text
old:     let logo = logo_letter(symbol)
new:     let logo = own_letters(symbol)
```

**kit/pixel.blood**

```text
old: font: ui.Font.sized(pt, LOGOS)
new: font: ui.Font.sized(pt, OWN)
```

**kit/pixel.blood**

```text
old: A mark Final has no bitmap of
new: A mark the kit has no bitmap of
```

**kit/button.blood**

```text
old: // Final's kit (see Components in the final-ui skill): components as plain functions over
new: // The kit: components as plain functions over
```

**kit/button.blood**

```text
old: drawn as Final's bitmap where it has one
new: drawn as the kit's bitmap where it has one
```

**kit/motion.blood**

```text
old: /// The house motion, in one place (the Motion section of the final-ui skill says where each
/// goes). A box
new: /// The house motion, in one place. A box
```

**kit/tabs.blood**

```text
old: // Tabs and the groups that hold them (Tabs and groups in the final-ui skill): a tab, the strip
new: // Tabs and the groups that hold them: a tab, the strip
```

**kit/ask.blood**

```text
old:  (the final-ui skill's Ask, under Components)
new: 
```

**kit/row.blood**

```text
old: "Live · Claude Code, Codex"
new: "Live · Alpha One, Beta"
```

**kit/kit_tests.blood**

```text
old: Application_Support/Claude/claude-code/versions
new: Application_Support/Alpha/alpha-one/versions
```

**kit/kit_tests.blood**

```text
old: @anthropic-ai/sdk
new: @alpha-ai/sdk
```

**kit/kit_tests.blood**

```text
old: "Claude Code не запустився 😕"
new: "Alpha One не запустився 😕"
```

**kit/kit_tests.blood**

```text
old: under: "Outside Final · feature
new: under: "Outside · feature
```

**kit/kit_tests.blood**

```text
old: let live = "Live · Claude Code, Codex"
new: let live = "Live · Alpha One, Beta"
```

**kit/kit_tests.blood**

```text
old: v.measure_text("Live · Claude Code", f)
new: v.measure_text("Live · Alpha One", f)
```

**kit/kit_tests.blood**

```text
old: assert some == "Live · Claude Code"
new: assert some == "Live · Alpha One"
```

**kit/kit_tests.blood**

```text
old: "mini:/home/letstri/Projects/qa-todo-blood"
new: "mini:/home/someone/Projects/qa-todo-blood"
```

**12.2 The app: 9 replacements**, so the logos are drawn as before.

**models.blood**

```text
old: Agent.Claude => "logo.claude",
new: Agent.Claude => "own.A",
```

**models.blood**

```text
old: Agent.Codex => "logo.openai",
new: Agent.Codex => "own.B",
```

**models.blood**

```text
old: Agent.Antigravity => "logo.antigravity",
new: Agent.Antigravity => "own.C",
```

**models.blood**

```text
old: Agent.Grok => "logo.grok",
new: Agent.Grok => "own.D",
```

**settings.blood**

```text
old: symbol: "logo.claude", under:
new: symbol: "own.A", under:
```

**app_tests.blood**

```text
old: by[0].symbol == "logo.claude"
new: by[0].symbol == "own.A"
```

**view/gallery.blood**

```text
old: chip(mut v, "list", "logo.claude",
new: chip(mut v, "list", "own.A",
```

**view/gallery.blood**

```text
old: chip(mut v, "open", "logo.claude",
new: chip(mut v, "open", "own.A",
```

**main.blood**

```text
old:         for f in FACES { r.font(f.0, "$fonts/${f.1}") }
        run(mut r, mut a)
new:         for f in FACES { r.font(f.0, "$fonts/${f.1}") }
        // The makers' logos, a letter each (assets/fonts/marks.py), in the kit's slot for an app's own marks.
        r.font(OWN, "$fonts/FinalMarks.ttf")
        run(mut r, mut a)
```

Then search what else names the old symbols, and update the wording where it does:
`grep -rn 'logo\.\|LOGOS\|logo_letter' --include='*.blood' --include='*.md' . .agents` should
show only file names such as `logo.svg` in `lib/` tests.

**12.3 `kit/README.md`, whole.** It says nothing of the app, tells an app how to start on the
kit from the repository of its own, and documents `OWN`.

````markdown
# The kit

Components for Blood's `ui`, as a folder you copy: like shadcn/ui it is no package. An app copies
`kit/` and owns it. It stands on the packages `flow`, `edit` and `prim` and on Blood's `ui` and
`motion`, and names nothing else, which `check.sh` proves by building the program below on a copy
of it in another namespace and running the kit's tests there.

`theme.blood` is the tokens: both themes' inks (`Theme.dark()`, `Theme.light()`), the type scale
(`TEXT_*`), spacing (`SPACE_*`), heights (`H_*`) and the faces (`SANS`, `MONO`, …, and `FACES`, each
face's font file). `pixel.blood` is the pixel style's primitives (the grid, the notched corner,
dithered fades and shadows, gauges, bitmap marks), `motion.blood` the stepped beats and the spring,
`inline.blood` text in runs laid into lines. The rest is a file a family, its tests beside it:
buttons, chips, fields, rows, alerts and notices, the asking card, tabs, the image viewer, the
suspense boundary, marks and the focus ring, each generic over the app's message type.

The base set, a file a family: `check.blood` (checkbox, switch, radio group), `panel.blood` (the
pop-up panel, menu, select, tooltip), `dialog.blood` (dialog, confirmation), `form.blood` (a field
with its label and error, progress, badge, empty state, rule), `toast.blood`, `list.blood` (a long
list that builds only the rows in view). Their state machines are Blood's own (`ui.kit.MenuState`,
`CheckState`, `TooltipState`, `ToastQueue`); their behaviour is `prim`'s, through one
`prim.Root` in the app's state, connected as the program below does. With it every control here
rings only for the keyboard, gives the keyboard back after a press, and every pop-up closes on
Escape and on a press outside and returns the keyboard to what opened it.

When to use which: an error belongs beside what caused it (`labelled`'s error line, an `alert`);
a toast is for something that happened elsewhere and needs no answer; a `confirm` only before
what cannot be undone. A component that takes a `body` is `@inline`, and a new one must be too.

A menu that opens over a dialog needs `prim.over(mut v, layers)` after the dialog; a radio
group's pick moves the keyboard with `Root.give(radio_id(group, i))`; a menu taller than the
window scrolls, its lit row kept in sight by `menu_lit`. An icon button's tooltip is for the eye
only: its own label is what a screen reader hears.

## Starting an app on it

1. Copy `kit/` into the app, and the `fonts` folder (Geist, under the OFL, with its `OFL.txt`)
   beside it.
2. Add the packages as the repository's README says under Install, and
   `Dep { name: "motion", source: .Blood }`.
3. Give its files the app's namespace, so its names are bare there:
   `sed -i '' '1s/^namespace .*/namespace myapp/' kit/*.blood`.
4. Register the faces as the window opens, as here. `blood test` runs the kit's tests too.

```blood
namespace myapp

// A window on the kit with the root connected: a button with a tooltip, a checkbox, and a menu
// that opens under a select, closes on Escape or a press outside, and gives the keyboard back.

@derive(Copy, Eq)
pub enum Msg { Check, Open, Close, Step { s: ui.kit.MenuState }, Take { i: u64 }, Saved, Drop { id: u64 }, Focused { turn: prim.Turn } }

pub struct App { root: prim.Root = prim.Root {}, check: ui.kit.CheckState = ui.kit.CheckState.Unchecked, menu: ui.kit.MenuState = ui.kit.MenuState {}, size: str = "" }

fn sizes() -> Vec<ui.kit.MenuEntry> { [ui.kit.MenuEntry.Action { id: "s", label: "Small" }, ui.kit.MenuEntry.Action { id: "m", label: "Medium" }, ui.kit.MenuEntry.Action { id: "l", label: "Large" }] }

/// What is open over the window, outermost first: the one list the root needs.
fn layers(a: App) -> Vec<prim.Layer<Msg>> {
    if !a.menu.open { return [] }
    [prim.Layer { scope: prim.Scope { root: panel_id(ui.key("root"), "menu"), home: menu_home(ui.key("root"), "menu") }, close: Msg.Close }]
}

fn draw(_w: u64, a: App, mut v: ui.View<Msg>) {
    let t = Theme.dark().rooted(a.root)
    let vp = ui.Rect.new(0.0, 0.0, v.width(), v.height())
    v.stack("root", ui.Box { w: .Fill, h: .Fill, style: v.style(ui.Style { bg: .Some(t.body) }) }) { mut v =>
        prim.root(mut v, a.root, layers(a))
        v.col("page", ui.Box { w: .Fill, h: .Fill, gap: SPACE_4, pad: ui.Insets.all(SPACE_8) }) { mut v =>
            checkbox(mut v, "check", "Remember me", a.check, .Some(Msg.Check), t)
            select(mut v, "size", "Size", a.size, "Choose a size", a.menu.open, 180.0, .Some(Msg.Open), t)
            button(mut v, "save", "", "Save", .Primary, .Default, .Some(Msg.Saved), t)
            tooltip(mut v, "Saves what you chose")
        }
        if a.menu.open {
            if a.root.rect(ui.key("root").child("page").child("size")) is .Some(anchor) {
                menu(mut v, "menu", anchor, vp, a.root, sizes(), a.menu, 180.0, t.body, t, { s => Msg.Step { s } }, { i => Msg.Take { i } })
            }
        }
        toasts(mut v, "toasts", a.root.toasts, t, { id => Msg.Drop { id } })
        tip_layer(mut v, a.root, vp, t)
        if a.root.ring_at is .Some(at) { focus_ring(mut v, at, t) }
    }
}

fn update(mut a: App, move m: Msg, mut c: ui.Cmds<Msg>) {
    match m {
        Msg.Check => a.check = if a.check is .Checked { ui.kit.CheckState.Unchecked } else { ui.kit.CheckState.Checked },
        Msg.Open => {
            a.menu = menu_opened(sizes())
            menu_lit(mut a.root, ui.key("root"), "menu", a.menu)
        }
        Msg.Close => a.menu = ui.kit.MenuState {},
        Msg.Step { s } => {
            a.menu = s
            menu_lit(mut a.root, ui.key("root"), "menu", s)
        }
        Msg.Take { i } => {
            if sizes()[i] is ui.kit.MenuEntry.Action { id: _, label, shortcut: _, disabled: _, destructive: _ } { a.size = label.clone() }
            a.menu = ui.kit.MenuState {}
        }
        Msg.Saved => {
            let _ = a.root.toast(.Success, "Saved", "")
        }
        Msg.Drop { id } => a.root.untoast(id),
        // The one message for focus: `ui` is asked for the focus the root wants; what `took`
        // returns is what focus left, for an app that ends something on a blur.
        Msg.Focused { turn } => {
            let _ = a.root.took(turn, mut c)
        }
    }
}

pub fn main() -> u8 {
    provide { ui.WindowHost } {
        let r = ui.app.Runner.open<u64, Msg>()
        defer r.close()
        for f in FACES { r.font(f.0, "fonts/${f.1}") }
        let a = App {}
        while r.next(mut a, { _a, mut sh => sh.window(0u64, "Kit", 480.0, 360.0) }, draw, update) {
            // After each frame: the root reads the scene once.
            let .Some(ix) = r.find_slot(0u64) else { continue }
            let out = prim.FrameOut {}
            if move r.take_slot(ix) is .Some(lw) {
                out = a.root.frame(mut lw.session.scene, prim.FrameIn { now: std.perf.now_ns().to_i64() }, layers(a), ui.Id.none())
                if out.cursor is .Some(shape) { let _ = lw.sh.set_cursor(shape) }
                r.restore_slot(ix, move lw)
            }
            if out.told() is .Some(turn) { let _ = r.send(mut a, 0u64, Msg.Focused { turn }, update) }
            if out.again { r.invalidate(0u64) }
            // A caret's blink, a tooltip's delay and a toast's end come by the clock alone.
            r.set_idle_wait_ms(out.wait_ms(60000))
        }
        0
    }
}
```

To retheme, change `theme.blood`, where every colour is and nowhere else: `Theme.dark()` and
`Theme.light()`, the scale, `FACES` for other fonts. Its tests hold each ink against the papers it
sits on (WCAG ratios), so a change that leaves a role unreadable fails there first.

`OWN` is a face left for the app's own marks, which the kit has no font for: register a font
there (`r.font(OWN, path)`) and a mark named `own.A` is drawn as the letter A of it, in any ink.

The one rule: a view writes no hover or press style; every interactive look is the kit's. A view
composes components and gives them its messages; a look that is missing is a new variant here,
with its states, never a style at the call site.
````

**12.4 `pkg/check.sh`**: the kit is now held to the scan.

```text
old: kit_clean=0
new: kit_clean=1
```

## 13. The split

`sh pkg/split.sh <new folder> --confirmed` writes the repository of its own into a folder that
does not exist yet, runs the gate there, and writes `package.lock`. It commits nothing, pushes
nothing, and leaves this repository untouched. It refuses while the gate fails, so before part
2 it stops at the scan of `kit/`.

The flag exists so the script is never run by accident. A **rehearsal** into a temporary folder
is part of task K2 and is not publishing. Publishing is the owner's, in this order:

1. Choose the name: `sh pkg/rename.sh <Name> <github owner>`, then `sh pkg/check.sh`.
2. Choose the licence: keep or replace `pkg/LICENSE.md` and its holder's line; if it is not
   MIT, change the README's last section and `THIRD_PARTY_NOTICES.md` to match.
3. `sh pkg/split.sh ../<name> --confirmed`.
4. Look at the tree. Then `cd ../<name> && git init && git add -A && git commit`, create the
   GitHub repository, push, and check that the `gate` workflow passes there.
5. Tag `v0.1.0`: the README's install block names that tag. Change `(unreleased)` in
   `CHANGELOG.md` to the date in the same commit.

History is not carried over: the new repository starts from one commit. Keeping `pkg/`'s
history (`git subtree split -P pkg`) would bring commits whose messages and other files name
the app, and would not bring `kit/`, which lives outside `pkg/`.

After the split the app can keep its `pkg/` as it is. Making the app depend on the published
repository instead is a later change and not part of this work.

## 14. Checks, with expected results

Run from the repository's root unless said. Counts are for `bc6668c` plus this document.

After part 1:

1. `grep -c Path pkg/*/package.blood` prints `0` for all eight manifests.
2. `blood pkg lock` then `git diff --stat package.lock`: no change.
3. `blood check`: `ok: check`.
4. `blood test layers_tests.blood`: `picked=4 ... passed=4 failed=0`.
5. `blood lint 2>&1 | grep 'lint\[' | grep -c '^pkg/'`: `0`.
6. `sh -n pkg/check.sh && sh -n pkg/rename.sh && sh -n pkg/split.sh`: silent, exit 0.
7. `sh pkg/check.sh`: exit 0, and these lines in order:
   `check: 1 nothing private`, `check: 2 one version (0.1.0)`,
   `check: 3 4 5 lock, check, test, lint (5 README programs)`, `ok: check`,
   `ok ... picked=435 ... passed=435 failed=0 ... refused=0`,
   `check: 6 a consumer of the umbrella`, `ok: check`, `ok ... picked=1 ... passed=1`,
   `check: 7 the rename`, `check: ok`. About four minutes.
8. The gate fails when it should (make each change in a throwaway copy, never committed):
   - the app's name written in a comment of `pkg/rx/rx.blood`: stops at step 1 with the line shown;
   - `version: "0.2.0"` in `pkg/rx/package.blood`: step 2, "says version";
   - `@derive(Copy, Eq)` back to `@derive(Eq)` in `kit/README.md`: "lint has findings";
   - `titles == [...]` made wrong in the root README's example: "the README program d1 did not exit 0";
   - `toolchain` removed from the README's manifest: "does not pin Blood".
9. `sh pkg/split.sh /tmp/x` (no flag): usage, exit 2, nothing written.
10. The whole gate of the app: `blood test` (`passed=1281 failed=0` at this commit),
    `blood check`, `blood lint` (exit 0), `blood build` (`ok: built final.main -> final`).

After part 2:

11. `grep -rnE "(^|[^A-Za-z])Final([^A-Za-z]|$)|final-ui|FinalMarks" kit`: nothing.
    `grep -rniE "claude|codex|openai|antigravity|grok|anthropic|posthog" kit`: nothing.
12. Check 10 again, all four commands. The window's model list and settings show the four
    logos as before (look at them: `blood run`, the model list).
13. `sh pkg/check.sh` with `kit_clean=1`: as check 7.
14. The rehearsal: `d=$(mktemp -d) && sh pkg/split.sh "$d/out" --confirmed`: exit 0; the gate's
    lines as in check 7; last line `split: ... is ready`.
    Then in `$d/out`:
    - `ls` shows no `split.sh`, shows `package.lock`, `.github/workflows/gate.yml`, `fonts/` with
      seven `Geist*.ttf` and `OFL.txt` and nothing else;
    - `blood check`: ok. `blood test`: `passed=362 failed=0`;
    - `blood run app.main -- --site "$d/site"`: exit 0, and `index.html`, `tasks/2/index.html`,
      `gallery/index.html` exist;
    - `head -1 kit/button.blood examples/tasks/kit/button.blood`: both `namespace app`;
    - `sh rename.sh BloomKit someone && head -1 README.md`: `# BloomKit`; the install block
      says `name: "bloomkit"` and `github.com/someone/bloomkit.git`. Remove `$d` afterwards.
15. `git status` in this repository after check 14: nothing new but what the tasks wrote.

## 15. Traps

Compiler and packaging (each met in this work, with Blood 0.0.24):

1. A fetched package's namespace must be its name. Do not try dotted names again.
2. `.Path` between siblings is refused on fetch; a bare `Dep { name: "x" }` needs a
   `workspace.blood` at the fetched repository's root.
3. Native-code rights do not pass through an umbrella; host capabilities need `caps` on the
   umbrella's `Dep` **and** a consumer `Grant`. A grant cannot replace a direct `Dep`.
4. A consumer without `toolchain:` cannot resolve Blood's own packages through a fetch.
5. `blood pkg lock` writes the fetched repository into the package cache. Use a copied cache
   (`BLOOD_PKG_CACHE`) for any experiment, as step 6 does; `file://` sources need
   `BLOOD_PKG_ALLOW_LOCAL=1`.
6. Blood loads no symbolic link inside a package: no linked `kit` or `fonts` in an example.
7. The root workspace's `pkg/*` makes any folder with a `package.blood` directly under `pkg/` a
   member of the app's workspace (`pkg/all` is one, harmlessly). Keep examples one level
   deeper so they are not.
8. `layers_tests.blood` fails on any entry of `pkg/` without a dot in its name that has no row,
   files included. Hence `LICENSE.md` and `gate.yml`, and no `pkg/ci`.
9. `blood lint` exits 0 with advice, and silently does nothing useful without a fresh lock
   (it prints one `error: package.lock ...` line). The gate greps its lines after `blood pkg lock`.
10. `edit.Editor` has a field `text`, not a method; `route.History.now()` and `rx.Memo.peek()`
    return views, so storing them takes `.to_owned()` (`.clone()` gives a view again).
11. `ui.Cmds` cannot be built outside `ui`, so code that must run without a window (the site
    writer) calls plain methods of the app (`App.load`, `App.settle`), not `update`.
12. `snap.audit` reports "face 17/16 has no font list" until `snap.Options.faces` names every
    face the frame uses; the example's `options` does.
13. A trailing closure cannot stand in an `if` condition, and an untyped literal cannot be
    interpolated; bind first.

Shell:

14. In this Mac's default locale `[A-Z]` also matches small letters. `rename.sh` turned an
    all-small name into a broken tree until it set `LC_ALL=C`. All three scripts set it; keep it.
15. `/bin/sh` here is bash 3.2: a script with a syntax error near its end can still exit 0
    after running the rest. Run `sh -n` on a script after any edit (check 6).
16. In a JavaScript or shell replacement string `$'` and `$&` are special. Copy the scripts
    from this document's blocks byte for byte rather than through a templating step; the
    `grep -q '^namespace hemo$'` line was once cut in two that way.
17. Neither `check.sh` nor `rename.sh` may contain the toolkit's name in any form: they are
    excluded from the rename, and step 7 greps the renamed copy for the old name.
18. `check.sh` must exclude itself from step 1, since it holds the forbidden words.

Process:

19. `kit/README.md`'s program is compiled in both parts. If part 2's kit edits land without the
    new README, nothing breaks; if the README lands without them, `OWN` is only prose, and
    nothing breaks either. Land them together anyway.
20. The scan lists are about this app. Do not add the owner's account name to a script that
    will be public; `split.sh` checks it at run time from `id -un` and stays behind.

## 16. Tasks, in order

**Part 1: beside the app's migration.** It writes under `pkg/`, plus one new file at the root
(`blood-lint.json`) and three small hunks in files the migration is unlikely to touch
(`layers_tests.blood`, `kit/README.md`, `AGENTS.md`). No `.blood` source of the app changes, and
after every task below the app's gate is green. If the migration's branch has touched
`layers_tests.blood` or `AGENTS.md`, take both sides: the hunks are additions.

- **E1.** Section 11.1 (three manifests). Checks 1 to 3. Commit.
- **E2.** One commit: `pkg/all/` (three files), both `blood-lint.json`, `pkg/examples/tasks/`
  (seven files), section 11.2's rows, 11.3's line, 11.4's line. Checks 3 to 5.
- **E3.** One commit: `pkg/check.sh` (replaced), `pkg/rename.sh`, `pkg/split.sh`, `pkg/gate.yml`,
  `pkg/.gitignore`, and the documents (`README.md`, `LICENSE.md`, `CHANGELOG.md`,
  `CONTRIBUTING.md`, `THIRD_PARTY_NOTICES.md`, `pkg/edit/README.md`). Checks 6 to 9.
- **E4.** Section 11.5 (`AGENTS.md`). Check 10, the whole gate. Commit.

If `check.sh` fails at step 1 or at lint on something A, B, C or D wrote after `bc6668c`, fix
that line where it is (a comment's wording, a missing `@derive(Copy)`) rather than loosen the
gate. If a README of another direction gains a `blood` block that is none of the three kinds,
fence it as `text`.

**Part 2: after the app's migration is merged** (it edits `models.blood`, `settings.blood`,
`main.blood`, `app_tests.blood`, `view/gallery.blood` and the kit).

- **K1.** One commit: sections 12.1 to 12.4. Checks 11 to 13.
- **K2.** The rehearsal, check 14, and check 15. Nothing to commit.
- **K3.** Open the example's window once, by hand, from the rehearsal's tree
  (`blood run app.main`): add a task by typing and Enter, check one, switch the filter, open a
  task, go back, open the gallery, Tab through it. This is the one thing no test here saw.
  Report what is wrong rather than fix the kit from the example.

**Not to do**: move `kit/`; rename any package; publish, push, tag or create a repository; add
a logo; write the toolkit's name into `AGENTS.md`, `check.sh` or `rename.sh`.

## 17. For the owner

1. **The name.** `bloodkit` is another Blood project's; BloomKit is a React component library's.
   One command sets any name: `sh pkg/rename.sh <Name> <github owner>`.
2. **The licence.** `pkg/LICENSE.md` is MIT, as Blood is, with "Valerii Strilets" as holder.
   Prepared only. The app's repository still has none, so what the kit and `flow`, `edit` and
   `prim` are published under is a decision about code that came from the app.
3. **Publishing**: the GitHub account and repository, the first push, the tag `v0.1.0`
   (section 13). Nothing here does any of it.
4. **Geist in the repository.** The OFL allows shipping the font files with `OFL.txt`; the
   alternative is to tell people where to download them.
5. **Whether "tested on macOS on Apple silicon only" is acceptable for a first release.** The
   README says it plainly.

## 18. Uncertain

- **The example's window was never opened** (K3). Its tests pass and its pages are written, but
  nobody has looked at it.
- **CI on GitHub** was not run: `gate.yml` is the app's workflow reduced to `install.sh` and
  `check.sh`. Whether `ui`'s native code builds and the tests run on a `macos-15` runner within
  30 minutes is known only for the app's own workflow.
- **A fetch over https** was not made: step 6 uses a `file://` repository with a `rev`. The
  README's `tag:` form was accepted by `blood pkg lock` in an earlier prototype, not in the gate.
- **Two toolkits' worth of short names.** If Blood's own packages ever include an `rx`, `route`
  or `flow`, the names collide and the only fix the language allows today is renaming a package
  and every use of it.
- **The static pages use a fixed-width font** so text fits the measured boxes. They show the
  layout honestly but not the kit's typeface; the example's README says so.
- **The claim "have run in one shipped application"** for `flow`, `edit` and `prim` is true of
  the app these came from; `prim.Root` and the kit's base set are new and the README says that.
- Counts and line numbers here are for `bc6668c`; the migration will move them.
