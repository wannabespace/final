# Final on MarrowKit

How Final comes to stand on MarrowKit (`github.com/wannabespace/marrowkit`, private), for the agents
that build it. MarrowKit began as Final's `pkg/*` and `kit/`; since the split (Dec 27) both went on apart.
Read with: AGENTS.md (Layers, Focus and keys, Context menus), MarrowKit's `README.md`, `CONTRIBUTING.md`,
`kit/README.md` and, on its branch `ui-sdk-parity`, `docs/UI-SDK.md`.

## The way

1. **The packages are MarrowKit's, fetched by Git.** `pkg/` leaves Final whole. `flow`, `edit`, `prim`,
   `rx`, `route` (and `probe` for tests) are each
   `Dep { name: "prim", source: .Git { url: "https://github.com/wannabespace/marrowkit.git", tag: "v0.1.0", path: "prim" } }`
   (`rev: "<commit>"` until the first tag). `package.lock` pins the commit and each package's hash.
2. **The kit is Final's copy, as shadcn's components are**: `kit/` stays in Final, in `namespace final`,
   and Final owns it. It is MarrowKit's `kit/` with the first line changed and nothing else, checked by a
   lock file; what is Final's own look is `kit/theme.blood` and files MarrowKit does not have.
3. **What Final made better goes to MarrowKit first**, then comes back by a pull. No word of Final goes
   there (`check.sh private` holds it).
4. **Views are turned only where a person would notice** (section 4). Most are not.

## 1. The packages: what Blood allows (tried, Blood 0.0.24)

| Tried | Result |
| --- | --- |
| `.Git { url, rev, path: "prim" }` for each package, one manifest | works; `prim`'s sibling `edit` (named with no source there) follows the same commit; `blood check` passes |
| the same over `https://` to the private repository, `branch: "main"` | fetches with this Mac's Git credentials (`gh auth setup-git`); the lock records `refs/heads/main` and the commit |
| `file://` to a clone | works for the app's own deps; their siblings need `BLOOD_PKG_ALLOW_LOCAL=1` on every `blood` command |
| `.Path` to a folder outside the checkout, absolute or relative | refused: "does not resolve to a workspace member" |
| a workspace member outside the checkout | refused: "is not inside the checkout" |
| a symbolic link to MarrowKit inside the checkout | refused: "a package path is a real directory inside the checkout" |
| a real checkout of MarrowKit inside Final (`kit-src/`), members `"kit-src/*"`, deps named with no source | works; MarrowKit's own `workspace.blood` inside it does no harm |
| `"kit-src/*"` among the members while `kit-src/` is absent | works: the pattern names nothing |
| deps by `.Git` while `kit-src/` holds members of the same names | refused: "unexpected path on workspace dep" |

There is no override in Blood. So there are two states of the manifest, and one script flips all six deps:

- **Pinned** (what is committed, what CI and a release build): the `.Git` lines above.
  `workspace.blood` is `members: [".", "kit-src/*"]`, and `/kit-src/` is in `.gitignore`.
- **Local** (work on both at once): `sh kit.sh local` makes `kit-src/` a worktree of the clone beside Final
  (`git -C ../marrowkit worktree add "$PWD/kit-src" -b for-final`), rewrites the six deps to
  `Dep { name: "prim" }` (keeping `caps` and the rest of each line) and runs `blood pkg lock`. Edit
  `kit-src/prim`, `blood test` here, commit there. `sh kit.sh pin <tag|rev>` writes the `.Git` lines back,
  locks, and leaves `kit-src/` alone. A manifest left local cannot pass the gate elsewhere (no `kit-src/`),
  and `kit.sh`'s `check` verb, run by the gate, fails on a dep with no source.

Both compilers must be the same pin: `prim` reads parts of `ui` it does not promise (`prim/inside.blood`),
and a trial without the 0.0.24 pin failed there. Moving Blood is: MarrowKit first, a tag, then Final.

GitHub's runner: before the first `blood` command,
`git config --global url."https://x-access-token:${KIT_TOKEN}@github.com/wannabespace/marrowkit".insteadOf "https://github.com/wannabespace/marrowkit"`,
`KIT_TOKEN` a fine-grained token with read access to that one repository's contents. Not tried.

What else S1 touches: `headless/package.blood` takes the same `.Git` line for `edit`, and
`headless/build.sh` no longer copies `pkg/edit` nor writes a two-member workspace (its `blood pkg lock`
fetches it); `release/build.sh`'s inputs name `package.lock` in place of `pkg/edit/*`; `layers_tests.blood`
loses its `pkg/*` rows, the "a package with no row" loop and the docking test (they are MarrowKit's to hold;
add the docking one there if it is missing), and keeps `kit`, `server`, `term`; `design_tests.blood` drops
`pkg/prim/editor_view.blood` from its three lists; `.github/workflows/gate.yml` drops `sh pkg/check.sh`;
AGENTS.md's Layers and Blood workflow say what is here. `snap` and the umbrella were never Final's deps.

## 2. The kit: a copy with a lock

`kit/kit.lock`, plain text, written by `kit.sh` and read by one test:

```text
rev 5f0c…                     MarrowKit's commit this copy was taken from
same button.blood <sha256>    MarrowKit's file there, without its first line
own  theme.blood  Final's inks and scale
out  markdown.blood  its names (markdown, runs_text, column_widths) are lib/markdown.blood's
```

- `same`: Final's file is MarrowKit's with `namespace final`. The test (in `design_tests.blood`, some
  thirty lines: read, drop line one, hash, compare) fails when one was edited here.
- `own`: Final's to change. Today only `theme.blood` needs to be, and after S0 even it is the same; a
  component MarrowKit has no use for is a new file here, listed `own`.
- `out`: a kit file Final does not copy, with why.

So a look of Final's is never an edit of a component. It is, in this order: a token in `theme.blood`;
a variant or a parameter the component gains in MarrowKit (general there, Final passing its value); a
file of Final's own. A fix or a better behaviour goes to MarrowKit and comes back.

`kit.sh` (one POSIX script at Final's root, under a hundred lines; `<src>` is `kit-src/` or a clone):

| Verb | Does |
| --- | --- |
| `local`, `pin <ref>` | section 1 |
| `check` | the gate's: every dep has a source, every `same` file's hash holds (the test does this too) |
| `diff <src>` | each kit file against MarrowKit's at `<src>`'s HEAD, first lines aside: unchanged, changed there, changed here, new there |
| `pull <src>` | `same` files replaced by `<src>`'s with the namespace set; `own` files merged three ways (`git merge-file`, base: the file at `rev`), conflicts left marked; new files copied unless `out`; `rev` and the hashes written |

That is the least. `marrow` needs no `add`: the kit's files name each other (every one names the theme,
the pixel primitives and motion), so a component alone is not a unit, and the whole folder is copied.
`diff` and `pull` are worth lifting into `marrow kit` once a second app holds a copy; they are these
two verbs with the namespace as a parameter.

## 3. Every difference today (Final `4263b3b`, MarrowKit `f1f6154`)

Each is one-sided: Final moved on in six commits since the split, MarrowKit added three things. Nothing
conflicts. None of Final's holds a word of Final or of a maker (searched).

**MarrowKit takes (14).** General, and newer in Final:

| # | Where | What |
| --- | --- | --- |
| 1 | `prim/pointing.blood` and its tests (new) | `Pointing`, `LostPress`, `row_under`: a list's one highlight moved by the pointer, as a Mac's menu; a press whose release never came is let go. UI-SDK.md's "the pointer lights the row under it; a still pointer does not" is this |
| 2 | `prim/inside.blood` | `pointer_held` counts `input_grip` |
| 3 | `prim/dock.blood` and tests | `Dock.single`: one key a group; the middle takes its place or two groups change places |
| 4 | `prim/tiles.blood` | `Tiles.swap`, `Tiles.traded` |
| 5 | `prim/flight.blood` and tests | groups that change places are there at once |
| 6 | `kit/row.blood`, `kit_tests` | `lit_surface`, `Row.loose`: a row of a list with one highlight has no flat hover |
| 7 | `kit/tile.blood` | a tile on `lit_surface` |
| 8 | `kit/button.blood` | an icon button's width is its glyph box and padding, not its height |
| 9 | `kit/chip.blood` | a chip with no message is a word, not a dimmed control, to a screen reader |
| 10 | `kit/field.blood`, `kit_tests` | `title_edit` takes what it says (`said`); "Rename …" was English in the kit |
| 11 | `kit/motion.blood` | `land`: whole from its first frame, no fade |
| 12 | `kit/notice.blood`, `kit_tests` | `NOTICE_BAR_H` (a control's height), `TEXT_SM`, tighter padding |
| 13 | `kit/pixel.blood` | `GLYPH_GEAR`, twelve by twelve |
| 14 | `kit/theme.blood` | the dark `accent` at 0.013 |

11 to 14 are looks. They go too, since MarrowKit's one look is this one and a copy that starts with no
`own` change is the simplest to keep; from then on a look Final alone wants is `theme.blood`'s.
In MarrowKit this needs its examples' kit copies made again, `pnpm draw` in `site/` and `sh check.sh`.

**Final takes MarrowKit's (4, and the prose).**

| # | Where | What |
| --- | --- | --- |
| 15 | `prim/column.blood` and tests | rows of any height, only those in view built (comes with the package) |
| 16 | `kit/inline.blood` and tests | `flow_said`, `cut_bytes`, links marked, words said once |
| 17 | `snap/page.blood` | a clip's crop: Final never depended on `snap`; nothing to do |
| 18 | `kit/markdown.blood` and tests | listed `out` (section 4) |
| – | six READMEs, `all/`, `examples/`, `check.sh`, `split.sh`, `rename.sh`, `CONTRIBUTING.md` | MarrowKit's; Final's copies go with `pkg/` |

**Stays Final's (0 of code).** The 26 other kit files differ by their first line alone. `flow` and `edit`
are identical.

Coming, not there yet: on `components`, `prim/finder.blood`, `match.blood`, `command.blood`,
`kit/finder.blood`, and changes to `kit/row.blood` (`Row.found`), `kit/field.blood` (`FieldKind.Head`,
`field_with`), `kit/pixel.blood`, `prim/root.blood`, `focus.blood`, `layer.blood`, `field_press.blood`.
It meets S0 in `kit/row.blood` and `kit/pixel.blood`, in different lines. `ui-sdk-parity` holds two
documents and no code.

## 4. Final's views against the kit

What a person should feel: the keyboard of UI-SDK.md inside every control, and a Mac around it. Its
section 2 is the contract and Final keeps each exception there: a press leaves no focus on a button, a
modal is not closed by a stray click, disabled rows are skipped, text is edited by the system's keys.
Beyond it Final stays native where the Mac has the thing: context menus (`menu.m`, NSMenu), the menu
bar, the Open panel, the key's sheet, banners.

| Final's | The kit's | Verdict |
| --- | --- | --- |
| image viewer, dock, fields, title edit, segments, tiles, rows, alerts, notices, the asking card, suspense, file chips, the table sheet | the same files | already the kit's; they follow by `pull` |
| segments, tiles, the model card's levels | `segments`, `radio_group` after UI-SDK step 1 (one Tab stop, arrows pick) | **take, by pull** (S5). The largest gain by keyboard for no view code: Tab crosses a group in one press. `segments(seek)` becomes `segments(pick)` |
| the find lists: Line, project and machines, model search, / and @ (`found_by`, `slash_fit`, `Msg.MenuTo`, `round_step`) | `prim.Finder` (`components`): accents folded, fuzzy, Page keys by ten, the runs that answered in ink (`Row.found`), "3 results" said | **take the model, keep the dress** (S4): `Finder` under Final's own popover and rows, one list at a time, the Line list first. Not `command_dialog`: Final's lists open from their chips, have levels with a Back row, asides, rows that create, and lists that are still coming |
| `App.layers`, its own catcher, ring and pointer shape; no `prim.root` | `prim.root`, and after UI-SDK step 3 `Popup` with reasons | **wait** (S6). `view/lists.blood` says why `prim.root` is not drawn: a press outside closes one level only. Step 3 lists "one press closes every non-modal level"; adopt when it is there, not before |
| no tooltips | `tooltip`, `tip_layer` | **take after S6** (S): an icon button names itself under a resting pointer, as on a Mac. Needs `FrameOut.due` to reach `set_idle_wait_ms` |
| the transcript's Markdown (`lib/markdown.blood`, 703 lines) | `kit/markdown.blood` (936) | **no.** Final's comes a block at a time and fades from a byte (`fresh`), selects across replies (`prim.Selection` by tag), links paths it has checked, draws diffs, diagrams, formulas and shown files, leaves the question to the card, and is held by frame-fault and perf tests. The kit's would have to gain all of it first. Its names also collide with Final's, hence `out` |
| the sidebar's rows (`view/sidebar.blood`, 958 lines) | a sidebar on `components`, not written | **no.** Two-line rows, a draft row, a status mark, a grip, shelves, rename in place |
| context menus | a context menu, coming | **no.** NSMenu is the Mac's |
| confirmations as a page of their popover, the key's native sheet | `dialog`, `confirm` | **no** |
| banners (the system's), "Copied" in its button | `toasts` | **no.** Final has no toast, on purpose |
| the composer | `edit`, `prim`'s editor view; a textarea, coming | **no**: it is those packages already |
| checkbox, switch, menu, select, progress, badge, page, virtual list | in the copy, in the gallery | nothing to turn; they are held by `model_tests` and wait for a use |

## 5. The order

Each step passes Final's whole gate (`blood test`, `check`, `lint`, `build`, and `sh kit.sh check` in
`pkg/check.sh`'s place) and ships alone. S about a day, M two or three, L four or five.

| # | Step | Where | Size | Waits for |
| --- | --- | --- | --- | --- |
| S0 | MarrowKit takes 1 to 14; its gate; a commit on `main`, pushed, tagged or named by its commit | MarrowKit, a branch `from-final` | S | nothing: **tonight** |
| S1 | Packages by Git, `pkg/` gone, `kit.sh local|pin|check`, the files of section 1 | Final | M | S0 pushed (built against a `file://` commit meanwhile; the last commit writes the `https` lines) |
| S2 | `kit/kit.lock`, its test, `kit.sh diff|pull`; pull at S0's commit (brings 16; 18 `out`) | Final | S | S1 |
| S3 | `kit/README.md`, AGENTS.md and the final-ui skill say the three places a look lies | Final | S | S2 |
| S4 | `prim.Finder` under the Line list, then the others if it paid | Final | M each | `components` on MarrowKit's `main` |
| S5 | Pull after UI-SDK steps 1 and 2: one Tab stop a group, Enter never toggles | Final | S to M | those steps in MarrowKit |
| S6 | `prim.root` in `draw`, Final's catcher, ring and pointer code out; then tooltips | Final | L, then S | UI-SDK step 3 |

S0 with S1 is the first step and the largest gain for the least risk: two copies of 20,000 lines become
one, and nothing a person sees changes. S1 is risky only in the build's plumbing (the headless servers, the
release script), which its gate and one `headless/build.sh` run show.

Against Final's branches in flight: none of `own-compact`, `far-copies`, `page-inline` or `by-marrow` has
a commit in `pkg/` or `kit/`. S1 meets `own-compact` in `design_tests.blood`, `far-copies` and
`page-inline` in AGENTS.md, and `page-inline`'s uncommitted work in `package.blood`'s one line of deps and
in `kit/shown.blood`: after S2 that last one is a change to a `same` file, so it goes to MarrowKit or its
branch merges before S2. Land S1 between merges, not under one. In MarrowKit, S0 goes before `components`
merges, which then rebases over two files.

## Not worth doing

- Turning the transcript onto the kit's Markdown, the sidebar onto a kit sidebar, native menus onto the
  kit's, or popovers onto `command_dialog`: much risk, nothing a person would notice, some of it worse.
- An `add` command, a registry of components, or the kit as a package: Blood has no way to restyle a
  fetched package, and the copy is what makes the look Final's.
- A mirror of `pkg/` kept in Final "for convenience": the local state gives the same loop.
- Keeping `pkg/check.sh`, `split.sh`, `rename.sh` or the examples here: they made the repository that exists.
- Using `rx`'s signals, `route`'s paths or `snap` in Final because they are there.
